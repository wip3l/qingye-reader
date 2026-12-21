# 专属主题领取后长期有效 · 服务端增量更新包 · 2026-12-21

终身超级会员领取的专属主题（曜金藏书、星穹御藏）不再一年到期：领取一次就一直有效，跟随终身超级会员身份。
会员失效（退款欠款、被限制）时主题随之不可用，恢复后不用重新领取。**先装本更新，再发布新版 App。**
旧版 App 不用更新也能用：它们按日期判断，看到的到期日是 9999 年 12 月 31 日。

- 领取：服务端把领取记录的到期日写成北京时间 9999-12-31 23:59:59（`theme_entitlements.expires_at` 不能为空，
  用这个日期表示长期）。已经是长期的再领取不做任何改动；还是一年期的（本更新前领取的）再领取会改成长期。
  领取仍要求有效的终身超级会员、不扣点数。
- 迁移 041：把所有专属主题（`theme_catalog.acquisition = 'SUPER_CLAIM'`）的领取记录改成同一个日期，包括已经过了一年的；
  点数兑换的主题不受影响。领取流水 `membership_theme_claims` 保留原样。事务执行、可重复执行，旧代码照常工作。
- 文件：只整份替换 `superThemeService.js`，不新增模块、不修改环境文件。

适用当前服务器：运行目录 `/www/wwwroot/qingye.icynol.com`，服务 `legado-account.service`，
Node `/www/server/nodejs/v22.23.1/bin/node`，数据库 `legado_commerce`，环境文件 `/etc/legado-account.env`。
线上 `superThemeService.js` 应是星穹御藏更新（qingye-celestial-vault-20261107）装上的版本。

## 安装

上传 ZIP 到 `/root`，以 root 执行：

```bash
stage=$(mktemp -d /root/qingye-super-theme-permanent.XXXXXX)
unzip -q /root/qingye-super-theme-permanent-20261221.zip -d "$stage"
bash "$stage/update.sh" --check
bash "$stage/update.sh"
```

看到 `PASS: exclusive themes long-term installed` 即完成。更新会短暂重启服务。

- `--check` 只做预检，不执行正式库迁移、不替换文件、不重启服务：
  - 去掉空白后比对线上 `superThemeService.js` 与上述版本，不一致时提示 `BASELINE_MISMATCH` 并退出（已装过本包的也认）；
    线上 `themeCatalog.js` 要列着两套专属主题。
  - 新模块和线上其他模块放在一起实际加载，核对长期日期与迁移内容。
  - 在新建的临时数据库里跑包内完整迁移，用真实 PostgreSQL 检查：041 把一年期和已过期的专属主题领取改成长期、
    点数兑换的不变、重复执行不改；新领取是长期、之后再领不改、一年期的再领会升级、非终身超级会员被拒；
    账号快照的查询能把这个日期读成毫秒数。跑完即删库。
  - 只读统计正式库里专属主题领取有多少条已是长期、多少条带日期（迁移会改的就是后者）。
- 正式安装先执行迁移，核对正式库里不再有带日期的专属主题领取，再替换模块、重启服务。
- 文件替换或健康检查失败时，脚本会恢复原 `superThemeService.js` 并启动服务，数据库保留。
- 装好后检查：服务健康、`/v1/me` 与领取接口未登录返回 401、公网健康检查。

## 回滚

```bash
bash "$stage/rollback.sh" /root/qingye-super-theme-permanent-backup.XXXXXX
```

回滚恢复原来的 `superThemeService.js`。已改成长期的领取保留（旧代码看到没到期，不会再改）；回滚后新领取又是一年期。

包内文件：`update.sh` 更新、`rollback.sh` 回滚、`common.sh` 公共设置、`check.mjs` 预检、
`super-theme-permanent-pg-check.mjs` 真实数据库检查、`runtime/` 新模块、`src/` 源码、`migrations/` 本次迁移、
`test-migrations/` 临时库用的完整迁移、`CODE_SUMS`、`RELEASE.json`、`SHA256SUMS`。
