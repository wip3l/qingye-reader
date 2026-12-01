# 华为支付开通会员 · 服务端增量更新包 · 2026-12-01

会员除了用充值点兑换，还可以在鸿蒙版里直接用华为支付开通：月度、年度是华为自动续期订阅，终身、终身超级是一次性购买。
**要先装好本更新再发布 App**；没装时新版 App 拿不到华为会员商品，只显示充值点开通，不影响使用。旧版 App 不受影响。

- 规则：每笔华为订单先按实付记入充值点（1 元 = 10 点），再在同一事务里按正常报价开通会员（续费顺延、升级抵扣、
  活动价、自动用券都与点数开通一致）。实付点数用不完或开通不了（已有终身会员、存在退款欠款、超级会员云服务未开）时，
  点数留在充值点。终身首发半价期间，华为按 ¥129 / ¥249 原价收款，多出的点数同样留作充值点。
- 续费：订阅每次续费是华为的一笔新订单。服务端每 10 分钟扫一遍，一天内到期或正在重试扣费的订阅每小时向华为查一次，
  查到新订单就顺延会员并向华为确认发货（不确认发货华为下一期扣不了费）；其余订阅每天查一次。App 打开会员页时也会补报。
  不需要在 AGC 配置服务端通知地址。
- 退款：用户申请退款（撤销原因 1）的订单按充值退款的规则冲正，扣回充值点，扣不回的记欠款，欠款期间会员权益暂停。
  订阅订单的其他撤销原因（可能是切换套餐）只记日志 `Huawei membership order revoked; check by hand`，需人工核对。
  终身订单每 6 小时查一次退款。
- 账号归属：下单时把账号 ID 的哈希作为 developerPayload 交给华为；订阅的续费只归首次购买的账号，
  同一华为账号下的其他轻页账号拿这笔订单来报会被拒绝。
- 迁移 038：新表 `iap_membership_orders`（华为会员订单）、`iap_membership_subscriptions`（订阅归属与最近状态），并给服务所用角色授权。
- 新接口：`GET /v1/membership/huawei/config`（商品与 developerPayload）、`POST /v1/membership/huawei/deliver`（上报 purchaseData）。都需登录。
  账号快照多一个 `huaweiSubscription`（自动续费状态、到期时间、下期价格）。
- 文件：整份替换 `index.js`、`accountAuth.js`（注销清单登记两张新表）、`iap.js`（新增订阅状态查询与确认发货，
  原有充值逻辑不变），新增 `huaweiMembership.js`。不修改环境文件，沿用现有的 `HUAWEI_IAP_*` 配置。

适用当前服务器：运行目录 `/www/wwwroot/qingye.icynol.com`，服务 `legado-account.service`，
Node `/www/server/nodejs/v22.23.1/bin/node`，数据库 `legado_commerce`，环境文件 `/etc/legado-account.env`。
线上 `index.js`、`accountAuth.js` 应是 `qingye-sync-history-20261126` 装上的版本，`iap.js` 是首次部署的版本。

## 安装

上传 ZIP 到 `/root`，以 root 执行：

```bash
stage=$(mktemp -d /root/qingye-huawei-membership.XXXXXX)
unzip -q /root/qingye-huawei-membership-20261201.zip -d "$stage"
bash "$stage/update.sh" --check
bash "$stage/update.sh"
```

看到 `PASS: Huawei membership purchase installed` 即完成。更新会短暂重启服务。

- `--check` 只做预检，不执行正式库迁移、不替换文件、不重启服务：
  - 去掉空白后比对线上三个文件与上述版本，不一致时提示 `BASELINE_MISMATCH` 并退出（已装过本包的文件也认）。
  - 在 `/tmp` 的临时运行副本里带服务环境加载新模块：检查导出与商品映射、用配置的 IAP 私钥签一个请求令牌（不联网）、
    两个新接口未登录返回 401、注销清单与 `index.js` 的接线。
  - 在新建的临时数据库里跑包内完整迁移，用真实 PostgreSQL 和模拟的华为接口检查：038 可重复执行、新表授权给服务账号
    （用临时角色模拟）、每张带 `user_id` 的表都在注销清单里；终身订单只开通一次、重复上报算重复、别的账号报不了；
    8 个并发上报同一订单只入账一次；已有终身时付款全数留作充值点；首发半价期间多出的点数留作充值点；
    订阅首购、对账接住续费并确认发货、续费退款冲正一次成欠款、续费不归别的账号；终身退款冲正。跑完即删库删角色。
- 迁移以事务执行，可以重复执行；执行后检查服务所用角色能读写新表。
- 文件替换或健康检查失败时，脚本会恢复原来的文件、删掉新增模块并启动服务，数据库保留。
- 装好后检查：服务健康，两个新接口和 `/v1/iap/credit` 未登录都返回 401，公网健康检查。

## 回滚

```bash
bash "$stage/rollback.sh" /root/qingye-huawei-membership-backup.XXXXXX
```

回滚恢复原来的三个文件并删掉 `huaweiMembership.js`，新接口和续费对账随之停止。两张新表和已有记录保留，旧代码不使用它们。
回滚期间已经发生的华为续费不会自动顺延会员，重新安装后对账会补上。

## 上线后

```sql
-- 华为会员订单：开通的、留作充值点的、已退款的
SELECT sku, count(*) AS orders, count(membership_order_id) AS opened,
       count(*) FILTER (WHERE membership_order_id IS NULL) AS kept_as_points,
       count(reversed_at) AS refunded, sum(price_fen) / 100.0 AS yuan
FROM iap_membership_orders GROUP BY sku ORDER BY sku;

-- 订阅：自动续费中的、快到期的
SELECT product_id, status, auto_renew, count(*), min(expires_at) AS next_expiry
FROM iap_membership_subscriptions GROUP BY 1, 2, 3 ORDER BY 1, 2, 3;
```

日志里的 `Huawei subscription shipping confirmation failed` 表示确认发货失败，下一轮对账会重试；
`Huawei membership subscription check failed` 是查询华为失败，同样会重试。

包内文件：`update.sh` 更新、`rollback.sh` 回滚、`common.sh` 公共设置、`check.mjs` 预检、`huawei-membership-pg-check.mjs`
真实数据库检查、`CODE_SUMS` 替换前后的代码校验和、`runtime/` 新模块、`src/` 源码、`migrations/` 本次迁移、
`test-migrations/` 临时库用的完整迁移、`RELEASE.json`、`SHA256SUMS`。
