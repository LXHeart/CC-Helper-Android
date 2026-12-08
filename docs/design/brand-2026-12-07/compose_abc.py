#!/usr/bin/env python3
# ============================================================================
# compose_abc.py —— 把三版入口页排法拼成一张并排对比图
# ----------------------------------------------------------------------------
# 五格：A 设置 / A 数据中心 / B 上半 / B 下半 / C 入口大卡。
# 标签用内置 5x7 点阵字体绘制（不依赖任何字体文件）。
# 用法：python3 compose_abc.py
# ============================================================================
import importlib.util
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('pa', HERE / 'prepare_assets.py')
pa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pa)

SHOTS = HERE / 'shots'
PANELS = [
    ('hub-a-settings-light.png', 'A  SETTINGS'),
    ('hub-a-datacenter-light.png', 'A  DATA'),
    ('hub-b-stacked-light.png', 'B  TOP'),
    ('hub-b-stacked-lower-light.png', 'B  LOWER'),
    ('hub-c-cards-light.png', 'C  CARDS'),
]
TARGET_W = 430
GAP = 16
PAD = 18
LABEL_H = 46          # 标签区高
SCALE = 4             # 点阵字放大倍数

# 5x7 点阵字体（本对比图用到的字符）
FONT = {
    'A': ['01110', '10001', '10001', '11111', '10001', '10001', '10001'],
    'B': ['11110', '10001', '10001', '11110', '10001', '10001', '11110'],
    'C': ['01110', '10001', '10000', '10000', '10001', '10001', '01110'],
    'D': ['11110', '10001', '10001', '10001', '10001', '10001', '11110'],
    'E': ['11111', '10000', '10000', '11110', '10000', '10000', '11111'],
    'I': ['11111', '00100', '00100', '00100', '00100', '00100', '11111'],
    'L': ['10000', '10000', '10000', '10000', '10000', '10000', '11111'],
    'N': ['10001', '11001', '11001', '10101', '10011', '10011', '10001'],
    'O': ['01110', '10001', '10001', '10001', '10001', '10001', '01110'],
    'P': ['11110', '10001', '10001', '11110', '10000', '10000', '10000'],
    'R': ['11110', '10001', '10001', '11110', '10100', '10010', '10001'],
    'S': ['01111', '10000', '10000', '01110', '00001', '00001', '11110'],
    'T': ['11111', '00100', '00100', '00100', '00100', '00100', '00100'],
    'W': ['10001', '10001', '10001', '10101', '10101', '11011', '10001'],
    '-': ['00000', '00000', '00000', '11111', '00000', '00000', '00000'],
    ' ': ['00000'] * 7,
}


def draw_text(buf, w, ch, x0, y0, text, rgb, scale=SCALE):
    """在 RGBA 缓冲上画点阵文字。"""
    cx = x0
    for ch_ in text:
        glyph = FONT.get(ch_)
        if glyph:
            for gy in range(7):
                row = glyph[gy]
                for gx in range(5):
                    if row[gx] == '1':
                        for sy in range(scale):
                            for sx in range(scale):
                                px = cx + gx * scale + sx
                                py = y0 + gy * scale + sy
                                if 0 <= px < w:
                                    o = (py * w + px) * ch
                                    buf[o], buf[o + 1], buf[o + 2] = rgb
                                    buf[o + 3] = 255
        cx += 6 * scale
    return cx


def main():
    tiles = []
    for name, label in PANELS:
        path = SHOTS / name
        if not path.exists():
            raise SystemExit('缺少截图：' + name)
        w, h, ch, buf = pa.read_png(path)
        th = int(h * TARGET_W / w)
        rw, rh, rb = pa.resize(w, h, ch, buf, TARGET_W, th)
        tiles.append((label, rw, rh, rb))

    tile_h = max(t[2] for t in tiles)
    total_w = PAD * 2 + TARGET_W * len(tiles) + GAP * (len(tiles) - 1)
    total_h = PAD * 2 + LABEL_H + tile_h

    canvas = bytearray(total_w * total_h * 4)
    for i in range(0, len(canvas), 4):
        canvas[i], canvas[i + 1], canvas[i + 2], canvas[i + 3] = 0xF5, 0xF6, 0xF8, 255

    def blit(src, sw, sh, dx, dy):
        for y in range(sh):
            so = y * sw * 4
            do = ((dy + y) * total_w + dx) * 4
            canvas[do:do + sw * 4] = src[so:so + sw * 4]

    x = PAD
    for label, tw, th, tb in tiles:
        # 标签：字母用深色，后半段用次级灰
        head, _, tail = label.partition(' ')
        lx = draw_text(canvas, total_w, 4, x, PAD + 10, head, (0x16, 0x18, 0x1C))
        draw_text(canvas, total_w, 4, lx, PAD + 10, tail, (0x6B, 0x70, 0x79))
        blit(tb, tw, th, x, PAD + LABEL_H)
        x += tw + GAP

    out = SHOTS / 'compare-abc.png'
    pa.write_png(out, total_w, total_h, 4, canvas)
    print('wrote', out, total_w, 'x', total_h)


if __name__ == '__main__':
    main()
