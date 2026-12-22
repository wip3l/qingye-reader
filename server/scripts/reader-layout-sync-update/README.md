# 各设备排版云同步 · 服务端增量更新包

App 把每台设备的阅读排版（字号、间距、边距、页眉页脚、字体名与标题样式）用同步类型 `reader_layout` 上传，一台设备一项。
没更新的服务端不认识这个类型，会拒收（`INVALID_ENTITY_TYPE`）；App 遇到时先不传排版、其余数据照常同步，每 6 小时再试一次。

更新只在 `sync.js` 的同步类型白名单里加一项，没有数据库迁移，也不修改环境文件。
它建立在“阅读记录合并云同步”（`qingye-read-merge-sync-20261129`）之上：线上 `sync.js` 必须已经装过那个包，否则预检提示
`BASELINE_MISMATCH` 并退出。

适用运行目录 `/www/wwwroot/qingye.icynol.com`，服务 `legado-account.service`，Node `/www/server/nodejs/v22.23.1/bin/node`。

## 安装

上传 ZIP 到 `/root`，以 root 执行：

```bash
stage=$(mktemp -d /root/qingye-reader-layout-sync.XXXXXX)
unzip -q /root/qingye-reader-layout-sync-20261221.zip -d "$stage"
bash "$stage/update.sh" --check
bash "$stage/update.sh"
```

看到 `PASS: device reader layout sync installed` 即完成。更新会短暂重启服务。

- `--check` 只做预检，不替换文件、不重启服务：把补丁打到线上 `sync.js` 的副本上，线上模块和已知版本不一致时提示
  `BASELINE_MISMATCH` 并退出；再在 `/tmp` 的临时运行副本里加载，确认排版类型能通过、原有类型照常、未知类型仍被拒绝。
- 补丁可以重复执行；已经装过时提示 `Already installed`，不会重启。
- 替换或健康检查失败时，脚本会恢复原模块并启动服务。

## 回滚

```bash
bash "$stage/rollback.sh" /root/qingye-reader-layout-sync-backup.XXXXXX
```

回滚恢复原来的 `sync.js`。已经上传的排版留在库里；回滚后 App 会再次停止上传排版。

包内文件：`update.sh` 更新、`rollback.sh` 回滚、`common.sh` 公共设置、`patch.mjs` 打补丁、`patch.json` 补丁内容、
`check.mjs` 预检、`runtime/` 打完补丁后的参考模块、`src/` 源码、`RELEASE.json`、`SHA256SUMS`。
