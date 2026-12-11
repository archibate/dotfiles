#!/usr/bin/env python3
"""生成 dark.css：改了底色、字色或鲜艳度以后跑一次 `python3 gen.py`，再去扩展页点刷新。

整页盖一层颜色矩阵：亮度反过来，鲜艳度放大 K 倍，再把 0..1 映射到 BG..FG。
图片、视频再盖一层逆矩阵（不含 BG..FG 那步），翻回原色后只剩轻微变暗。
鲜艳度放大是为了让图片那层的中间结果装得下：暗的颜色本来就没法很鲜艳，
不放大的话鲜黄色会在中途被削成米色。
"""

import os

BG = (0x1A, 0x1B, 0x26)  # Tokyo Night 底色，白底网页会变成这个
FG = (0xDC, 0xE2, 0xF8)  # 黑字会变成这个；照片最亮也只能亮到这里，太暗照片会蒙一层淡紫雾
K = 2.5                  # 鲜艳度放大倍数：越大照片越准，网页自己的彩色越艳

W = (0.2126, 0.7152, 0.0722)  # 亮度权重


def inv3(m):
    a, b, c = m[0]
    d, e, f = m[1]
    g, h, i = m[2]
    det = a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
    adj = [
        [e * i - f * h, c * h - b * i, b * f - c * e],
        [f * g - d * i, a * i - c * g, c * d - a * f],
        [d * h - e * g, b * g - a * h, a * e - b * d],
    ]
    return [[x / det for x in row] for row in adj]


def matrix_values(m, off):
    rows = [m[r] + [0.0, off[r]] for r in range(3)] + [[0.0, 0.0, 0.0, 1.0, 0.0]]
    return " ".join(f"{v:.4f}" for row in rows for v in row)


def svg_filter(values):
    return (
        "data:image/svg+xml,<svg xmlns='http://www.w3.org/2000/svg'>"
        "<filter id='f' color-interpolation-filters='sRGB'>"
        f"<feColorMatrix type='matrix' values='{values}'/></filter></svg>#f"
    )


bg = [v / 255 for v in BG]
fg = [v / 255 for v in FG]

# P0(x) = K·x − (K+1)·亮度(x) + 1：亮度反过来，鲜艳度 ×K
p0 = [[K * (r == c) - (K + 1) * W[c] for c in range(3)] for r in range(3)]
# 整页：P0 之后把每个通道 0..1 拉到 bg..fg
page = [[(fg[r] - bg[r]) * p0[r][c] for c in range(3)] for r in range(3)]
page_off = [(fg[r] - bg[r]) + bg[r] for r in range(3)]
# 图片：P0 的逆，跟整页那层叠起来就是原图压进 bg..fg
media = inv3(p0)
media_off = [-sum(media[r][c] for c in range(3)) for r in range(3)]

MEDIA = "img, video, canvas, embed, object, iframe, svg image"
# 写在 style 属性里的背景图（B 站空间头图就是这样贴的）；样式表里的背景图光靠 CSS 认不出来
INLINE_BG = '[style*="background"][style*="url("]'
FLIP = svg_filter(matrix_values(media, media_off))

css = f"""/* gen.py 生成的，别手改 */
html:not([data-crow-off]) {{
  filter: url("{svg_filter(matrix_values(page, page_off))}") !important;
}}
/* 最底下垫一张白纸，没背景色的网页翻过来也是暗的。不能直接涂在 html 上：
   那样 body 的背景不再往画布上传，会盖住 z-index 为负的东西（B 站空间头图） */
html:not([data-crow-off])::before {{
  content: "" !important;
  position: fixed !important;
  inset: 0 !important;
  z-index: -2147483647 !important;
  background: #fff !important;
  pointer-events: none !important;
}}
html:not([data-crow-off]) :is({MEDIA}, {INLINE_BG}) {{
  filter: url("{FLIP}") !important;
}}
/* 已经翻回原色的块里面的图片别再翻一次 */
html:not([data-crow-off]) {INLINE_BG} :is({MEDIA}, {INLINE_BG}) {{
  filter: none !important;
}}
/* 全屏的那一块被浏览器拎到最上层，整页那层颜色管不到它，里面的图片视频照原样放 */
html:not([data-crow-off]) :is(:fullscreen, :fullscreen *):is({MEDIA}, {INLINE_BG}) {{
  filter: none !important;
}}
"""

with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "dark.css"), "w") as f:
    f.write(css)
print("dark.css 写好啦")
