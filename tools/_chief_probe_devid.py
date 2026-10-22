# -*- coding: utf-8 -*-
"""诊断：断言串「把这台设备的多次使用记在一起」为何在文件里找不到（grep -c = 0）。"""
import io, os

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
P = os.path.join(ROOT, "prototype", "index.html")
s = io.open(P, encoding="utf-8").read()

target = "把这台设备的多次使用记在一起"
print("直接 count:", s.count(target))

# 逐字符找「多次使用记在一起」的位置并打印前后文 + 码位
key = "多次使用记在一起"
i = s.find(key)
print("key 位置:", i)
print("上下文:", repr(s[i-40:i+20]))
print("target 在这一段里吗:", target in s[i-40:i+20])

# 打印这段的每个字符的码位
seg = s[i-20:i+10]
print("码位:", [(c, hex(ord(c))) for c in seg])

t2 = "把你这台设备的多次使用记在一起"
print("带「把你」的 count:", s.count(t2))
print("「这台设备」count:", s.count("这台设备"))
print("「设备」的 count:", s.count("设备"))
