-- 华为应用内直购会员：月度、年度是自动续期订阅，终身、终身超级是非消耗型商品。
-- 每笔华为订单先按实付记入充值点（1 元 = 10 点），再在同一事务里按正常报价开通会员；开通不了或实付有剩余时，
-- 剩下的点数留在充值点。退款按充值退款的规则冲正（扣回充值点，扣不回的记欠款）。
-- 订阅每次续费是一笔新订单（purchaseOrderId 不同），purchaseToken 在整个订阅期内不变，所以不进 iap_orders。

BEGIN;

CREATE TABLE IF NOT EXISTS iap_membership_orders (
  purchase_order_id TEXT PRIMARY KEY,
  purchase_token TEXT NOT NULL,
  user_id UUID NOT NULL REFERENCES app_users(id) ON DELETE RESTRICT,
  product_id TEXT NOT NULL,
  -- 1 非消耗型，2 自动续期订阅（华为 productType）。
  product_type SMALLINT NOT NULL CHECK (product_type IN (1, 2)),
  sku TEXT NOT NULL CHECK (sku IN ('MONTHLY', 'ANNUAL', 'LIFETIME', 'SUPER_LIFETIME')),
  -- 订阅组的代 ID（subGroupGenerationId），非消耗型为空。
  subscription_generation_id TEXT,
  price_fen INTEGER NOT NULL CHECK (price_fen > 0),
  credited_points BIGINT NOT NULL CHECK (credited_points > 0),
  debt_offset_points BIGINT NOT NULL DEFAULT 0,
  -- 开通成功时的会员订单；为空表示点数留在了充值点（例如已有终身会员时的续费）。
  membership_order_id UUID REFERENCES membership_orders(id),
  membership_error TEXT,
  verified_payload JSONB NOT NULL,
  -- 已向华为确认发货（订阅由服务端确认；非消耗型由客户端 finishPurchase，这里只记服务端确认的）。
  shipped_at TIMESTAMPTZ,
  order_status TEXT,
  last_checked_at TIMESTAMPTZ,
  reversed_at TIMESTAMPTZ,
  reversed_points BIGINT NOT NULL DEFAULT 0,
  debt_points BIGINT NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (debt_offset_points >= 0 AND debt_offset_points <= credited_points),
  CHECK (reversed_points >= 0 AND reversed_points <= credited_points),
  CHECK (debt_points >= 0 AND debt_points <= credited_points)
);

CREATE INDEX IF NOT EXISTS iap_membership_orders_user_idx ON iap_membership_orders(user_id, created_at DESC);
CREATE INDEX IF NOT EXISTS iap_membership_orders_generation_idx
  ON iap_membership_orders(subscription_generation_id) WHERE subscription_generation_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS iap_membership_orders_check_idx
  ON iap_membership_orders((COALESCE(last_checked_at, created_at))) WHERE reversed_at IS NULL AND product_type = 1;

-- 一条订阅（同一订阅组的一代）归属哪个账号，以及华为那边最近一次查到的状态，用来定时查续费和显示“自动续费中”。
CREATE TABLE IF NOT EXISTS iap_membership_subscriptions (
  generation_id TEXT PRIMARY KEY,
  user_id UUID NOT NULL REFERENCES app_users(id) ON DELETE CASCADE,
  purchase_order_id TEXT NOT NULL,
  purchase_token TEXT NOT NULL,
  product_id TEXT NOT NULL,
  -- 华为订阅状态：1 生效中、2 已到期、3 尝试扣费、5 撤销。
  status TEXT NOT NULL,
  expires_at TIMESTAMPTZ,
  auto_renew BOOLEAN NOT NULL DEFAULT FALSE,
  renew_product_id TEXT,
  renewal_price_fen INTEGER,
  last_checked_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS iap_membership_subscriptions_user_idx ON iap_membership_subscriptions(user_id, expires_at DESC);
CREATE INDEX IF NOT EXISTS iap_membership_subscriptions_due_idx ON iap_membership_subscriptions(expires_at)
  WHERE status IN ('1', '3');

-- 迁移以 postgres 执行，新表归 postgres 所有；服务账号（现有表的属主）要能读写。
DO $$
DECLARE application_role NAME;
BEGIN
  SELECT tableowner INTO application_role FROM pg_tables
    WHERE schemaname='public' AND tablename='point_wallets';
  IF application_role IS NOT NULL AND application_role <> current_user THEN
    EXECUTE format('GRANT SELECT, INSERT, UPDATE ON TABLE iap_membership_orders TO %I', application_role);
    EXECUTE format('GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE iap_membership_subscriptions TO %I', application_role);
  END IF;
END
$$;

COMMIT;
