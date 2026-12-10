# woc-panel-patch

WechatOnCloud（WOC）面板 v1.7.1 的运行期补丁包，共两组修复。面板容器用 `tsx src/index.ts` 直跑 TS 源码，所以替换 `/app/src/*.ts` 后 `docker restart woc-panel` 即生效，无需编译。

## 1. 管理员权限回收 + 强密码重置（issue #193，原 PR #194）

旧行为有两个洞：

- `DELETE /api/admin/users/:id`、`POST /api/admin/users/:id/disable` 对 `role=admin` 一律拒绝，临时开出的管理员只能手改 `accounts.json` 回收，收不回来就是永久后门。
- 离线找回（`resetPassword: true`）只能把密码重置成 `PANEL_ADMIN_PASSWORD`，默认 `wechat`；面板容器挂着 docker.sock，一个默认弱口令等于宿主 root。

改动：

- `store.ts`：`resetPassword` 标记支持 bcrypt 哈希（`$2a/$2b/$2y$`），直接装新密码；`setDisabled` / `deleteUser` 增加 `actorId`，允许回收其他管理员，保留「不能操作自己」「至少保留一个可用管理员」两条硬约束。
- `index.ts`：两个管理接口把当前管理员 id 传给 store。
- 新增 `src/reset-admin.ts` + `npm run reset-admin -- <用户名> <新密码>`（`--list` 列账号）：写 `resetPassword: <bcrypt hash>` 标记，由面板启动时消费，写坏只会跳过。
- `package.json`：加 `reset-admin` script。

## 2. 看门狗按工作集判定（issue #198）

旧 `instanceMemoryMB()` 用 `usage - inactive_file`，把 `active_file` 和可回收 slab 也当占用，page cache 一涨就误判泄漏，健康实例被 soft 自愈「删容器重建」，微信掉登录态。

改动：

- `docker.ts`：新增 `instanceMemoryDetail()`，工作集 = `anon + slab_unreclaimable + kernel_stack`，page cache 不计；拿不到 `anon` 时（cgroup v1）回退为扣除全部可回收缓存。`instanceMemoryMB()` 改为它的包装。
- `index.ts`：watchdog 用新指标，日志带 `anon/file/usage` 明细；soft 阈值需连续两次 tick（默认 300s 间隔，即 10 分钟）超标才动手，避开瞬时尖峰。

实测对比（同一时刻 7 个实例，旧算法 → 新算法）：微信 536→404、微信 1 957→626、微信 2 254→202、微信 3 786→521、Chromium 1 357→240、微信 4 316→179、QQ 292→254。旧算法虚高 25%–50%。

## 部署（10.0.0.120 现状）

补丁已注入 `woc-panel` 容器并生效，原文件备份在宿主 `/home/ai/panel-patch/orig/`。

面板镜像升级或容器重建后，原版会覆盖补丁，跑一次：

```sh
/home/ai/panel-patch/apply.sh
```

等价手动操作：

```sh
docker cp src/store.ts       woc-panel:/app/src/store.ts
docker cp src/index.ts       woc-panel:/app/src/index.ts
docker cp src/reset-admin.ts woc-panel:/app/src/reset-admin.ts
docker cp src/docker.ts      woc-panel:/app/src/docker.ts
docker cp src/package.json   woc-panel:/app/package.json
docker restart woc-panel
```

## 内容

- `patch.diff`：相对官方 v1.7.1（commit e014fd1）的完整 diff，5 文件 +216 −32。
- `src/`：替换用的最终文件。
- `apply.sh`：注入 + 重启 + 探活。

## 验证记录

- 管理员删除自己 / 禁用自己 / 删除最后一个可用管理员 → 全部拒绝；删除其他管理员 → 成功；`reset-admin --list` 正常。
- 看门狗：新指标下 7 个实例工作集 179–626 MiB，soft 阈值 1500 MiB，hard 5000 MiB 兜底。
- 面板重启后 HTTP 200，实例容器不受影响。
