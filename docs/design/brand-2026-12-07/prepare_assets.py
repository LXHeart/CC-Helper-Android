#!/usr/bin/env python3
# ============================================================================
# prepare_assets.py —— 品牌资产准备（纯标准库，无第三方依赖）
# ----------------------------------------------------------------------------
# 做什么：
#   1. 从一张带透明通道的 1254x1254 原图切出「头部特写」与「整卡」两块素材；
#   2. 用盒式滤波缩放到目标尺寸并输出 RGBA PNG；
#   3. 输出「桌面启动器图标」候选（整卡满幅 + 头部居中两种构图）。
#
# 为什么不用 PIL/numpy：本机没有这两个包（sips 只能居中裁剪、不能自由偏移裁剪）。
# 这里的解码 / 编码 / 缩放都是几十行标准库代码，可复现、可审。
#
# 用法：python3 prepare_assets.py <源 PNG> <输出目录>
# ============================================================================
import struct
import sys
import zlib
from pathlib import Path

# --- 素材构图参数（源图 1254x1254 坐标系）------------------------------------
# head: 头部特写（应用内吉祥物头像 / 启动器圆形遮罩用）
# card: 整卡（桌面启动器方形遮罩用，保留皇冠、爱心、小熊）
CROPS = {
    'head': (270, 230, 970, 930),
    'card': (0, 0, 1254, 1254),
}


def read_png(path):
    data = Path(path).read_bytes()
    assert data[:8] == b'\x89PNG\r\n\x1a\n', '不是 PNG'
    pos, idat, w, h, bd, ct = 8, b'', 0, 0, 0, 0
    while pos < len(data):
        ln = struct.unpack('>I', data[pos:pos + 4])[0]
        typ = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + ln]
        pos += 12 + ln
        if typ == b'IHDR':
            w, h, bd, ct, _, _, interlace = struct.unpack('>IIBBBBB', chunk)
            assert bd == 8 and ct in (2, 6) and interlace == 0, '只支持 8bit RGB/RGBA 非隔行'
        elif typ == b'IDAT':
            idat += chunk
        elif typ == b'IEND':
            break
    raw = zlib.decompress(idat)
    ch = 4 if ct == 6 else 3
    stride = w * ch
    out = bytearray()
    prev = bytearray(stride)
    i = 0
    for _ in range(h):
        f = raw[i]
        i += 1
        line = bytearray(raw[i:i + stride])
        i += stride
        if f == 1:
            for x in range(ch, stride):
                line[x] = (line[x] + line[x - ch]) & 255
        elif f == 2:
            for x in range(stride):
                line[x] = (line[x] + prev[x]) & 255
        elif f == 3:
            for x in range(stride):
                a = line[x - ch] if x >= ch else 0
                line[x] = (line[x] + ((a + prev[x]) >> 1)) & 255
        elif f == 4:
            for x in range(stride):
                a = line[x - ch] if x >= ch else 0
                b = prev[x]
                c = prev[x - ch] if x >= ch else 0
                pa, pb, pc = abs(b - c), abs(a - c), abs(a + b - 2 * c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[x] = (line[x] + pr) & 255
        out += line
        prev = line
    return w, h, ch, out


def write_png(path, w, h, ch, buf):
    ct = 6 if ch == 4 else 2
    raw = bytearray()
    stride = w * ch
    for y in range(h):
        raw.append(0)
        raw += buf[y * stride:(y + 1) * stride]

    def chunk(typ, payload):
        return (struct.pack('>I', len(payload)) + typ + payload
                + struct.pack('>I', zlib.crc32(typ + payload) & 0xFFFFFFFF))

    png = b'\x89PNG\r\n\x1a\n'
    png += chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, ct, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(bytes(raw), 9))
    png += chunk(b'IEND', b'')
    Path(path).write_bytes(png)


def crop(w, h, ch, buf, box):
    x0, y0, x1, y1 = box
    cw, chh = x1 - x0, y1 - y0
    out = bytearray()
    for y in range(y0, y1):
        out += buf[(y * w + x0) * ch:(y * w + x1) * ch]
    return cw, chh, out


def resize(w, h, ch, buf, tw, th):
    """盒式滤波缩放（alpha 一律预乘，避免半透明边缘出白边 / 黑边）。

    ⚠️ 口径：RGB **恒定按预乘累加**（color * alpha），alpha 单独累加；
       输出时 RGB = 预乘和 / alpha 和、alpha = alpha 和 / 像素数。
       早期版本对 alpha=255 的像素走「不预乘」分支、却仍按 alpha 和做归一化，
       全不透明图会被除以 255 → 整张压成黑色（2026-12-07 拼图发黑的根因）。
    """
    out = bytearray(tw * th * ch)
    for ty in range(th):
        sy0 = ty * h // th
        sy1 = max(sy0 + 1, (ty + 1) * h // th)
        for tx in range(tw):
            sx0 = tx * w // tw
            sx1 = max(sx0 + 1, (tx + 1) * w // tw)
            acc = [0] * 3          # 预乘后的 RGB 累加
            a_sum = 0             # alpha 累加
            n = 0
            for sy in range(sy0, sy1):
                base = sy * w * ch
                for sx in range(sx0, sx1):
                    o = base + sx * ch
                    if ch == 4:
                        a = buf[o + 3]
                        for k in range(3):
                            acc[k] += buf[o + k] * a
                        a_sum += a
                    else:
                        for k in range(3):
                            acc[k] += buf[o + k]
                        a_sum += 255
                    n += 1
            o = (ty * tw + tx) * ch
            if a_sum == 0:
                out[o:o + 4] = bytes([0, 0, 0, 0])
            else:
                for k in range(3):
                    out[o + k] = min(255, acc[k] // a_sum)
                out[o + 3] = min(255, a_sum // n) if ch == 4 else 255
    return tw, th, out


def main():
    src = sys.argv[1]
    outdir = Path(sys.argv[2])
    outdir.mkdir(parents=True, exist_ok=True)
    w, h, ch, buf = read_png(src)
    print(f'source {w}x{h} channels={ch}')
    for name, box in CROPS.items():
        cw, chh, cbuf = crop(w, h, ch, buf, box)
        write_png(outdir / f'src-{name}.png', cw, chh, ch, cbuf)
        print(f'  {name}: {cw}x{chh} → {outdir / f"src-{name}.png"}')
    # 启动器候选：整卡 512 预览 + 头部特写 512 预览
    cw, chh, cbuf = crop(w, h, ch, buf, CROPS['card'])
    for size in (512, 192, 144, 96, 72, 48):
        rw, rh, rbuf = resize(cw, chh, ch, cbuf, size, size)
        write_png(outdir / f'launcher-card-{size}.png', rw, rh, ch, rbuf)
        print(f'  launcher-card-{size}.png {rw}x{rh}')
    cw, chh, cbuf = crop(w, h, ch, buf, CROPS['head'])
    for size in (512, 192):
        rw, rh, rbuf = resize(cw, chh, ch, cbuf, size, size)
        write_png(outdir / f'launcher-head-{size}.png', rw, rh, ch, rbuf)
        print(f'  launcher-head-{size}.png {rw}x{rh}')
    print('done')


if __name__ == '__main__':
    main()
