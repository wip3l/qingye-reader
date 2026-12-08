# 用户编号与注册时间 · 服务端增量更新包 · 2026-12-07

每个账号有一个按注册先后从 0 起连续发放的编号，App 里补零到至少五位显示（ID 00000、ID 00549，满十万后自然变六位）。
账号信息接口 `/v1/me`（以及登录、充值等返回账号快照的接口）多两个字段：`userNo`（整数）和 `registeredAt`（账号创建时间，毫秒），
App 用来显示编号、注册日期和“相遇天数”。**要先装好本更新再发布 App**；没装时新版 App 拿不到这两个字段，相关内容不显示，不影响使用。
旧版 App 不受影响。

- 规则：上线时现有账号按注册时间排序依次编号，注册时间相同的按账号内部 id 排，结果固定。之后每个新账号在注册成功时取下一个号，
  不跳号：华为登录每次都会尝试插入账号行（冲突时改为更新），所以不用数据库序列，改成计数表加插入后触发器，只有真的新建了账号才取号；
  注册事务回滚时号码一起退回。编号不改、不复用；注销只匿名化账号行，号码保留。
- 迁移 039：`app_users.user_no` 列与唯一索引、回填、计数表 `app_user_no_counter`、触发器 `app_users_assign_user_no`。
  触发器函数以执行迁移的 postgres 身份运行，服务账号不需要额外授权。回填时短暂锁住账号表的写入（只挡新注册与资料修改，读不受影响），
  几千个账号一般一秒内完成。迁移以事务执行，可以重复执行，已有编号不会变。
- 文件：只整份替换 `index.js`（账号快照多读两列），不新增模块、不修改环境文件。

适用当前服务器：运行目录 `/www/wwwroot/qingye.icynol.com`，服务 `legado-account.service`，
Node `/www/server/nodejs/v22.23.1/bin/node`，数据库 `legado_commerce`，环境文件 `/etc/legado-account.env`。
线上 `index.js` 应是 `qingye-huawei-membership-20261201` 装上的版本。

## 安装

上传 ZIP 到 `/root`，以 root 执行：

```bash
stage=$(mktemp -d /root/qingye-user-number.XXXXXX)
unzip -q /root/qingye-user-number-20261207.zip -d "$stage"
bash "$stage/update.sh" --check
bash "$stage/update.sh"
```

看到 `PASS: user numbers installed` 即完成。更新会短暂重启服务。

- `--check` 只做预检，不执行正式库迁移、不替换文件、不重启服务：
  - 去掉空白后比对线上 `index.js` 与上述版本，不一致时提示 `BASELINE_MISMATCH` 并退出（已装过本包的也认）。
  - 检查新 `index.js` 语法、返回 `userNo` / `registeredAt`、华为会员的接线仍在。
  - 在新建的临时数据库里跑包内完整迁移，用真实 PostgreSQL 检查：乱序插入的老账号按注册时间编号、同时注册的按 id 排、039 重复执行不改号；
    以服务账号身份注册能取号；老账号登录和回滚的注册不占号；8 个并发新注册夹着老账号登录，拿到 8 个连续的号；
    `index.js` 里的账号快照查询能读出编号和注册时间。跑完即删库删角色。
- 正式安装执行迁移后，在正式库上核对：没有缺号的账号、编号是 0 到 n−1 不重不漏、计数等于账号数、触发器在位；不满足时不替换文件。
- 文件替换或健康检查失败时，脚本会恢复原来的 `index.js` 并启动服务，数据库保留。
- 装好后检查：服务健康、`/v1/me` 和华为会员配置接口未登录返回 401、公网健康检查。

## 回滚

```bash
bash "$stage/rollback.sh" /root/qingye-user-number-backup.XXXXXX
```

回滚恢复原来的 `index.js`，账号快照不再返回编号和注册时间，App 随之不显示。列、计数表和触发器保留，新账号照样取号，重新安装后不会重新编号。
