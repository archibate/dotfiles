# 小乌鸦暗色 🐦‍⬛

按网站记住的暗色开关。点工具栏的月牙（或 `Alt+Shift+D`），当前网站变成 Tokyo Night 暗色，再点一下变回来，不用刷新；点亮过的网站下次打开自动变暗，没点过的网站小乌鸦不进去。

做法是往网页上盖一层 `dark.css`：整页过一个颜色矩阵（亮度反过来、鲜艳度放大、映射到 Tokyo Night 的底色和字色），图片和视频再过一个逆矩阵翻回原色。网页自己的脚本一行都不碰，像 Dark Mode 扩展那样替换 `attachShadow`、`insertRule` 会把 Kimi 这类网页弄成黑屏。

- 装载：`~/.config/chromium-flags.conf` 里的 `--load-extension` 每次启动 Chromium 都会带上它
- 调颜色：改 `gen.py` 顶上的 `BG`、`FG`、`K`，跑 `python3 gen.py`，再到 `chrome://extensions` 点小乌鸦的刷新
- 记住的网站存在扩展自己的 `storage.local`（`sites` 列表），按主机名记，`www.` 去掉；子域名分开记
- 背景图：写在 `style` 属性里的（B 站空间头图那种）会翻回原色；写在样式表里的认不出来，会跟着整页反色
- iframe 里的内容跟外层一起翻
- 全屏的那一块（视频播放器）会被浏览器拎到最上层，整页的颜色管不到它，所以全屏时里面的图片视频照原色放
