# -*- coding: utf-8 -*-
"""Chief 收尾：README 断言数同步 + PRD 添加页布局图去必填星号。"""
import io

s = io.open("README.md", encoding="utf-8").read()
n = s.count("81 项断言")
s = s.replace("（81 项断言）", "（84 项断言）").replace("输出 81 项断言结果。", "输出 84 项断言结果。")
io.open("README.md", "w", encoding="utf-8").write(s)
print("README 更新 %d 处" % n)

p = io.open("docs/PRD.md", encoding="utf-8").read()
before = p
p = p.replace("│ 生产日期 *      请选择生产日期 📅│", "│ 生产日期        请选择生产日期 📅│")
p = p.replace("│ 保质期 *      请输入 |年|月|天 │", "│ 保质期          请输入 |年|月|天 │")
io.open("docs/PRD.md", "w", encoding="utf-8").write(p)
print("PRD 布局图更新:", "是" if p != before else "未命中（可能已改过）")
