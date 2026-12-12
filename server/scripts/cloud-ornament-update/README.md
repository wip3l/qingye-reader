# 书柜摆件云同步 · 服务端增量更新包 · 2026-12-12

终身超级会员自己添加的书柜摆件（“我的摆件”）改为通过云文件同步，一件摆件一个文件。
**App 的这个版本要在本更新装好之后再发布**；没装时 App 上传摆件会被拒绝（记成同步问题），书籍、字体和自定义主题不受影响。

- 云文件新增类型 `ORNAMENT`，附加信息新增 `ornamentId`（摆件标识，`u` 加 3～24 位小写字母数字，摆件文件必须带）
  与 `modifiedAt`（修改时间，毫秒数字串；两台设备都改了同一件时以后改的为准）。
- 权限不变：上传、下载与其他云文件一样，只限有效的终身超级会员；列表与删除在会员失效后仍可用。
- 迁移 040：`cloud_files` 与 `cloud_file_tombstones` 的类型检查加上 `ORNAMENT`。事务执行、可重复执行，旧代码照常工作。
- 摆件文件与书籍、字体、主题共用 1GB 存储空间和每月 1GB 下载额度。

适用当前服务器：运行目录 `/www/wwwroot/qingye.icynol.com`，服务 `legado-account.service`，
Node `/www/server/nodejs/v22.23.1/bin/node`，数据库 `legado_commerce`。不修改环境文件。
线上 `cloudFileService.js` 需已装过自定义主题云同步更新（qingye-cloud-theme-20261116）。

## 安装

上传 ZIP 到 `/root`，以 root 执行：

```bash
stage=$(mktemp -d /root/qingye-cloud-ornament.XXXXXX)
unzip -q /root/qingye-cloud-ornament-20261212.zip -d "$stage"
bash "$stage/update.sh" --check
bash "$stage/update.sh"
```

看到 `PASS: bookcase ornament cloud files installed` 即完成。更新会短暂重启服务。

- `--check` 只做预检：把四处改动打到线上 `cloudFileService.js` 的副本上。每处改动只认它要改的那一句、忽略空白差异，已有的跳过；
  找不到时提示 `BASELINE_MISMATCH` 并写明是哪一处，然后退出。打好的副本在内存里实际运行，检查摆件标识与修改时间规则、
  上传准备与列表、非终身超级会员被拒，以及主题和书籍上传照旧；不执行迁移、不替换文件、不重启服务。
- 正式安装先执行迁移并核对两个类型检查都含 `ORNAMENT`，再替换模块、重启服务。
- 文件替换或健康检查失败时，脚本会恢复原 `cloudFileService.js` 并启动服务，数据库保留。
- 装好后检查：服务健康、`/v1/cloud-files/summary` 未登录返回 401、公网健康检查。

## 回滚

```bash
bash "$stage/rollback.sh" /root/qingye-cloud-ornament-backup.XXXXXX
```

回滚恢复原来的 `cloudFileService.js`。迁移放宽的类型检查和已上传的摆件文件保留：旧代码不会再接收新的摆件上传，
已有摆件文件照常占用空间、可在 App 云空间页删除。

包内文件：`update.sh` 更新、`rollback.sh` 回滚、`common.sh` 公共设置、`patch.mjs` 打补丁（含四处改动）、
`check.mjs` 预检、`runtime/` 打在主题云同步版本上的参考结果（只供核对）、`src/` 源码、`migrations/` 本次迁移、`RELEASE.json`、`SHA256SUMS`。
