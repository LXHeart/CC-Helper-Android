#!/usr/bin/env python3
# ============================================================================
# regen_assets.py —— 用修好的缩放函数重算全部品牌素材
# ----------------------------------------------------------------------------
# 用法：python3 regen_assets.py <源 PNG>
# ============================================================================
import importlib.util
import shutil
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('pa', HERE / 'prepare_assets.py')
pa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pa)


def main():
    src = sys.argv[1]
    assets = HERE / 'assets'
    prev = HERE / 'preview' / 'assets'

    # 1) 切图（整卡 / 头部特写）
    w, h, ch, buf = pa.read_png(src)
    print(f'source {w}x{h} ch={ch}')
    for name, box in (('card', pa.CROPS['card']), ('head', pa.CROPS['head'])):
        cw, chh, cbuf = pa.crop(w, h, ch, buf, box)
        pa.write_png(assets / f'src-{name}.png', cw, chh, ch, cbuf)
        print(f'  src-{name}.png {cw}x{chh}')

    # 2) 桌面图标候选（整卡）
    cw, chh, cbuf = pa.crop(w, h, ch, buf, pa.CROPS['card'])
    for size in (512, 192, 144, 96, 72, 48):
        rw, rh, rb = pa.resize(cw, chh, ch, cbuf, size, size)
        pa.write_png(assets / f'launcher-card-{size}.png', rw, rh, ch, rb)
        print(f'  launcher-card-{size}.png {rw}x{rh}')

    # 3) 吉祥物头像（头部特写）
    cw, chh, cbuf = pa.crop(w, h, ch, buf, pa.CROPS['head'])
    for size in (512, 192, 144, 96, 72, 48):
        rw, rh, rb = pa.resize(cw, chh, ch, cbuf, size, size)
        pa.write_png(assets / f'launcher-head-{size}.png', rw, rh, ch, rb)
        print(f'  launcher-head-{size}.png {rw}x{rh}')

    # 4) 同步到原型目录（原型引用的文件名）
    prev.mkdir(parents=True, exist_ok=True)
    shutil.copy(assets / 'launcher-card-512.png', prev / 'icon-card.png')
    shutil.copy(assets / 'launcher-card-192.png', prev / 'icon-card-192.png')
    shutil.copy(assets / 'launcher-card-48.png', prev / 'icon-card-48.png')
    shutil.copy(assets / 'launcher-head-512.png', prev / 'mascot-head.png')
    shutil.copy(assets / 'launcher-head-192.png', prev / 'mascot-head-192.png')
    shutil.copy(assets / 'launcher-head-48.png', prev / 'mascot-head-48.png')
    for size in (144, 96, 72):
        shutil.copy(assets / f'launcher-head-{size}.png', prev / f'mascot-head-{size}.png')
    print('  preview/assets 已同步')


if __name__ == '__main__':
    main()
