# BASELINE — r22 评审基线（只读快照实测值）

> 快照目录：`docs/snapshots/r22-20261022-2236/`
> 布局：**嵌套**（`docs/` `prototype/` `tools/` `config/`），三闸可在快照目录内**直接实跑**（无需复刻）。
> 下列全部为**实测值**（`stat` + `wc -l` + 在快照内实跑），不是估算。

## 文件实测

| 文件 | mtime | 行数 |
|---|---|---|
| `README.md` | 2026-10-22 22:37:18 | **415** |
| `config/minimax.example.json` | 2026-10-22 22:37:18 | **20** |
| `docs/PRD.md` | 2026-10-22 22:37:18 | **2886** |
| `docs/GLOSSARY.md` | 2026-10-22 22:37:18 | **160** |
| `docs/官方口径台账.md` | 2026-10-22 22:37:18 | **172** |
| `docs/decisions/ADR-001-工具箱导航层级.md` | 2026-10-22 22:37:18 | **62** |
| `docs/decisions/ADR-002-语音录入的服务端边界.md` | 2026-10-22 22:37:18 | **78** |
| `prototype/index.html` | 2026-10-22 22:37:18 | **2179** |
| `prototype/core.js` | 2026-10-22 22:37:18 | **587** |
| `tools/selfcheck.js` | 2026-10-22 22:37:18 | **5023** |
| `tools/mutation-check.js` | 2026-10-22 22:37:18 | **1172** |
| `tools/dod_coverage_check.js` | 2026-10-22 22:37:18 | **552** |
| `tools/asr-proxy.js` | 2026-10-22 22:37:18 | **198** |
| `tools/asr-selftest.js` | 2026-10-22 22:37:18 | **147** |

> ⚠️ **快照里没有 `config/minimax.local.json`** —— 那是**含真实密钥**的本地私有文件，
> **绝不进仓库、绝不进快照**（PRD §14.6 / DoD 77 / DoD 90）。
> 快照里只有 `config/minimax.example.json`（**无密钥的格式模板**）+ `.gitignore` ——
> 后者是 DoD 77 断言要检查的对象（它必须显式排除 `config/*.local.json`）。
> ⚠️ r22 起快照多了 **`tools/asr-proxy.js` / `tools/asr-selftest.js`**（本地 ASR 代理与端到端自测）
> 与 **`docs/官方口径台账.md`**（§14.4 官方口径核实底账）—— 后者是 DoD 89 断言要读的，缺了快照内自检会红。

## 三闸（**在快照目录内实跑**）

```
$ node tools/selfcheck.js
✅ 全部自检通过                      （✓ 204 / ✗ 0）

$ node tools/mutation-check.js
变异 149 条 | 抓到 149 条 | 漏网 0 条

$ node tools/dod_coverage_check.js
  ✅ 无阻塞问题
```

- **断言数**：**204**
- **变异**：变异 149 条 | 抓到 149 条 | 漏网 0 条
- **DoD 数**：**90**（§13，编号 1..90 连续；上界由 `tools/selfcheck.js` 从 PRD 文本**解析**，不硬编码）
- **本轮新增**：**语音识别真的通了** ——
  ① `tools/asr-proxy.js`（本地 ASR 代理：只回环 / 读本地私有配置 / 不落盘 / 只回纯文本）；
  ② `tools/asr-selftest.js`（端到端自测：TTS 合成 → 代理 → 真 ASR → 既有 `parseVoiceText` 解析）；
  ③ **DoD 90**（代理密钥边界 + 识别失败不谎报 + 端口口径一致）与变异 M142–M149；
  ④ DoD 75 扩 ④（中文数字**千 / 百位** + 年份合法区间）与变异 M148–M149。
- **实测事实**：本机 `node tools/asr-selftest.js` 真实跑通 ——
  「纯牛奶，生产日期是**两千零二十六年**十月一日，保质期六个月。」→ 解析出 `2026-10-01` + `6 个月`。
- **§14.4 迁移清单主表行数**：**41 行**（本轮未改主表）
- **原型行数**：`prototype/index.html` **2179 行** + `prototype/core.js` **587 行** = **2766 行**
  （本轮原型**只加了一处诚实性修正**：模拟识别必须标注）
