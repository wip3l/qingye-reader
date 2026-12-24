# 华为支付按促销价付款 · 服务端增量更新包 · 2026-12-24

华为后台给终身会员、终身超级会员设的“促销优惠”，要应用下单时带上优惠标识和服务端签名才会生效。装好本更新后，
新版 App 的会员页直接显示促销价，并按促销价付款。**要先装好本更新再发布 App**；没装时新版 App 照旧显示并收取原价。
旧版 App 不受影响：仍按 ¥129 / ¥249 付款，多出的点数留作充值点。

- 新接口 `POST /v1/membership/huawei/offer`（需登录）：用现有的 IAP 私钥给优惠签名，有效期 10 分钟。
  促销价低于服务端当前活动价时不签，避免付了款却开不出会员。
- `GET /v1/membership/huawei/config` 多返回 `offersSupported: true`，新版 App 看到它才使用促销价。
- 华为订单按**付款时**的活动价开通：活动最后付的款，到账晚了也能开通。付款前 15 分钟内活动刚结束的，仍按结束前的价。
- 文件：整份替换 `index.js`、`iap.js`、`huaweiMembership.js`、`membershipService.js`。没有数据库迁移，不改环境文件。

华为后台的促销价要和 `membership_promotions` 的点数对应（1 元 = 10 点），时间也要一致：

```sql
SELECT id, sku, price_points / 10.0 AS yuan, starts_at AT TIME ZONE 'Asia/Shanghai' AS starts,
       ends_at AT TIME ZONE 'Asia/Shanghai' AS ends
FROM membership_promotions WHERE ends_at > now() ORDER BY sku, starts_at;
```

适用当前服务器：运行目录 `/www/wwwroot/qingye.icynol.com`，服务 `legado-account.service`，
Node `/www/server/nodejs/v22.23.1/bin/node`，环境文件 `/etc/legado-account.env`。
线上 `index.js` 应是 `qingye-user-number-20261207` 装上的版本，`iap.js`、`huaweiMembership.js` 是
`qingye-huawei-membership-20261201` 的，`membershipService.js` 是 `qingye-membership-tier-20261124` 的。

## 安装

上传 ZIP 到 `/root`，以 root 执行：

```bash
stage=$(mktemp -d /root/qingye-huawei-offer.XXXXXX)
unzip -q /root/qingye-huawei-offer-20261224.zip -d "$stage"
bash "$stage/update.sh" --check
bash "$stage/update.sh"
```

看到 `PASS: Huawei promotional offers installed` 即完成。更新会短暂重启服务。

- `--check` 只做预检，不替换文件、不重启服务：
  - 去掉空白后比对线上四个文件与上述版本，不一致时提示 `BASELINE_MISMATCH` 并退出（已装过本包的文件也认）。
  - 在 `/tmp` 的临时运行副本里带服务环境加载新模块，用配置的 IAP 私钥签一个优惠并核对各字段（不联网），
    检查新接口未登录返回 401、`index.js` 已接上签名。
  - 在新建的临时数据库里用真实 PostgreSQL 和模拟的华为接口检查开通、续费、退款、并发上报，以及促销价订单：
    活动中付款、活动结束后才到账都能开通，早已结束的旧价只留作充值点。跑完即删库删角色，不连接正式库。
- 文件替换或健康检查失败时，脚本会恢复原来的文件并启动服务。
- 装好后检查：服务健康，新旧接口未登录都返回 401，公网健康检查。

## 回滚

```bash
bash "$stage/rollback.sh" /root/qingye-huawei-offer-backup.XXXXXX
```

回滚恢复原来的四个文件，新版 App 随即改回显示并收取原价。

## 上线后

第一笔促销价订单到账后核对实付与优惠标识：

```sql
SELECT sku, price_fen, verified_payload->>'offerId' AS offer, membership_order_id IS NOT NULL AS opened,
       membership_error, created_at
FROM iap_membership_orders WHERE product_type = 1 ORDER BY created_at DESC LIMIT 10;
```

`price_fen` 应是 6450 / 12450（元旦起 7740 / 14940），`opened` 为 `t`。
