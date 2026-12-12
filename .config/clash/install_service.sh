#!/usr/bin/env bash
# 服务文件用链接装进 systemd，改这里的就是改在跑的那份，两边不会再对不上
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
mkdir -p ~/.config/systemd/user
for u in clash.service clash-healthlog.service clash-healthlog.timer; do
    ln -sfn "$PWD/$u" ~/.config/systemd/user/$u
done
systemctl --user daemon-reload
systemctl --user enable --now clash clash-healthlog.timer
