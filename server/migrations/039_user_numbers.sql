-- 用户编号：按注册先后从 0 起连续发放，客户端补零到至少五位显示（ID 00000、ID 00001…）。
-- 编号不改、不复用：注销只匿名化账号行，不删行，号码随行保留。
--
-- 不用序列：华为登录每次都执行 INSERT ... ON CONFLICT DO UPDATE，列默认值在冲突判断之前求值，
-- 老用户每登录一次都会白白取走一个号。改为计数表 + AFTER INSERT 触发器：只有真的插入了新行才取号，
-- 计数行的行锁让并发注册排队；注册事务回滚时计数一起回滚，号码不跳。
-- user_no 由插入后的触发器补写，所以不能设 NOT NULL，只加唯一约束。

BEGIN;

ALTER TABLE app_users ADD COLUMN IF NOT EXISTS user_no BIGINT;

CREATE TABLE IF NOT EXISTS app_user_no_counter (
  id BOOLEAN PRIMARY KEY DEFAULT TRUE CHECK (id),
  next_no BIGINT NOT NULL CHECK (next_no >= 0)
);

-- 回填期间挡住新注册（允许读），保证回填、计数与触发器之间没有漏网的新行。
LOCK TABLE app_users IN SHARE ROW EXCLUSIVE MODE;

-- 已有编号的保持不变（重复执行时什么都不改），没有编号的接在最大号后面按注册时间排；
-- 注册时间相同的按账号 id 排，结果固定。
WITH base AS (
  SELECT COALESCE(max(user_no), -1) AS last_no FROM app_users
), ordered AS (
  SELECT u.id, base.last_no + ROW_NUMBER() OVER (ORDER BY u.created_at, u.id) AS no
  FROM app_users u CROSS JOIN base
  WHERE u.user_no IS NULL
)
UPDATE app_users u SET user_no = ordered.no FROM ordered WHERE u.id = ordered.id;

CREATE UNIQUE INDEX IF NOT EXISTS app_users_user_no_key ON app_users(user_no);

INSERT INTO app_user_no_counter (id, next_no)
SELECT TRUE, COALESCE(max(user_no), -1) + 1 FROM app_users
ON CONFLICT (id) DO UPDATE SET next_no = GREATEST(app_user_no_counter.next_no, EXCLUDED.next_no);

-- 以函数属主（执行迁移的 postgres）身份运行：不论哪个角色建账号都能取号，不会因为缺计数表权限让注册整个失败。
CREATE OR REPLACE FUNCTION assign_app_user_no() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp AS $$
DECLARE assigned BIGINT;
BEGIN
  IF NEW.user_no IS NOT NULL THEN
    RETURN NULL;
  END IF;
  UPDATE app_user_no_counter SET next_no = next_no + 1 WHERE id RETURNING next_no - 1 INTO assigned;
  IF assigned IS NULL THEN
    RAISE EXCEPTION 'app_user_no_counter is empty';
  END IF;
  UPDATE app_users SET user_no = assigned WHERE id = NEW.id;
  RETURN NULL;
END
$$;

DROP TRIGGER IF EXISTS app_users_assign_user_no ON app_users;
CREATE TRIGGER app_users_assign_user_no
  AFTER INSERT ON app_users
  FOR EACH ROW EXECUTE FUNCTION assign_app_user_no();

COMMIT;
