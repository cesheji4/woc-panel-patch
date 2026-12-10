#!/bin/sh
# 面板 v1.7.1 补丁包：
#   - 管理员互相回收 + reset-admin CLI（issue #193 / PR #194 内容）
#   - 看门狗按工作集(anon)判定 + soft 连续两次确认（issue #198）
# 面板镜像升级或容器重建后，执行本脚本重新注入（原版会被新镜像覆盖）
set -e
SRC=/home/ai/panel-patch
echo '[patch] 注入 store.ts / index.ts / reset-admin.ts / package.json / docker.ts'
sudo -n docker cp $SRC/store.ts       woc-panel:/app/src/store.ts
sudo -n docker cp $SRC/index.ts       woc-panel:/app/src/index.ts
sudo -n docker cp $SRC/reset-admin.ts woc-panel:/app/src/reset-admin.ts
sudo -n docker cp $SRC/docker.ts      woc-panel:/app/src/docker.ts
sudo -n docker cp $SRC/package.json   woc-panel:/app/package.json
sudo -n docker restart woc-panel >/dev/null
sleep 8
echo '[patch] 完成，HTTP:' $(curl -s -o /dev/null -w '%{http_code}' http://127.0.0.1:36080/)
