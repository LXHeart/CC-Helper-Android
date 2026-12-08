#!/usr/bin/env python3
# ============================================================================
# capture.py —— 用真机浏览器渲染原型并裁出干净画布
# ----------------------------------------------------------------------------
# 为什么走真机：本机 Chrome 无头模式在沙箱里起不来（crashpad / mac_util 权限拒绝），
# 内置浏览器扩展未连接。adb 上挂着真机（Android 15），走「本机静态服务 + adb reverse」
# 让真机 Chrome 渲染原型页面，再按洋红标记带自动裁切出 375x812 画布。
#
# 用法：python3 capture.py <shot-id> [<shot-id> ...]
# ============================================================================
import subprocess
import sys
import time
from pathlib import Path

import importlib.util

HERE = Path(__file__).resolve().parent
spec = importlib.util.spec_from_file_location('pa', HERE / 'prepare_assets.py')
pa = importlib.util.module_from_spec(spec)
spec.loader.exec_module(pa)

DEVICE = 'b395b4ae'
PORT = 8781
OUT = HERE / 'shots'


def sh(cmd, **kw):
    return subprocess.run(cmd, shell=True, capture_output=True, text=True, **kw).stdout


def open_shot(shot):
    # 支持 'id@scrollN' 语法：把画布内滚动区下移 N 像素（拍摄折叠线以下的内容）
    scroll = 0
    if '@' in shot:
        shot, sv = shot.split('@', 1)
        scroll = int(sv)
    url = f'http://127.0.0.1:{PORT}/index.html?fit=1&scroll={scroll}#shot={shot}'
    sh(f"adb -s {DEVICE} shell 'am start -a android.intent.action.VIEW -d \"{url}\"'")
    time.sleep(2.2)


def grab_raw():
    raw = subprocess.run(['adb', '-s', DEVICE, 'exec-out', 'screencap', '-p'],
                         capture_output=True).stdout
    return raw


def find_magenta(w, h, ch, buf):
    """返回洋红标记带的行号列表（取每条带的中位行）。"""
    rows = []
    for y in range(h):
        base = y * w * ch
        cnt = 0
        for x in range(0, w, 12):
            o = base + x * ch
            r, g, b = buf[o], buf[o + 1], buf[o + 2]
            if r > 200 and g < 60 and b > 200:
                cnt += 1
        if cnt > (w // 12) * 0.8:
            rows.append(y)
    bands = []
    for y in rows:
        if bands and y - bands[-1][-1] <= 3:
            bands[-1].append(y)
        else:
            bands.append([y])
    return [b[len(b) // 2] for b in bands]


def crop_to_canvas(raw, out_path):
    tmp = Path('/tmp/cc-brand-raw.png')
    tmp.write_bytes(raw)
    w, h, ch, buf = pa.read_png(tmp)
    bands = find_magenta(w, h, ch, buf)
    if len(bands) < 2:
        # 没找到标记带 → 原样保存（便于人工判断）
        out_path.write_bytes(raw)
        return None, w, h
    # 标记带本身不要留在成品里：上边界往下切 4px，下边界往上切 4px
    top, bottom = bands[0] + 4, bands[-1] - 4
    x0, x1 = 0, w
    for x in range(w):
        hit = False
        for y in range(top, bottom, 4):
            o = (y * w + x) * ch
            r, g, b = buf[o], buf[o + 1], buf[o + 2]
            if r > 230 and g > 230 and b > 230:
                hit = True
                break
        if hit:
            x0 = x
            break
    for x in range(w - 1, -1, -1):
        hit = False
        for y in range(top, bottom, 4):
            o = (y * w + x) * ch
            r, g, b = buf[o], buf[o + 1], buf[o + 2]
            if r > 230 and g > 230 and b > 230:
                hit = True
                break
        if hit:
            x1 = x + 1
            break
    # 画布居中：固定从中心切 817 宽（与视口缩放后的画布一致），
    # 保证所有镜头尺寸相同、能拼成对比图。
    half = 817 // 2
    x0c = max(0, (w - 817) // 2)
    x1c = min(w, x0c + 817)
    cw, chh, cbuf = pa.crop(w, h, ch, buf, (x0c, top, x1c, bottom))
    pa.write_png(out_path, cw, chh, ch, cbuf)
    return (cw, chh), w, h


def main():
    OUT.mkdir(exist_ok=True)
    shots = sys.argv[1:] or ['brand-empty-light']
    for s in shots:
        name = s.split('@', 1)[0]
        open_shot(s)
        raw = grab_raw()
        dims, rw, rh = crop_to_canvas(raw, OUT / f'{name}.png')
        print(f'{name}: canvas={dims} raw={rw}x{rh}')


if __name__ == '__main__':
    main()
