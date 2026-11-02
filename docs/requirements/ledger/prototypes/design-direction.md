# 记账 · 模块视觉方向（最小有据版）

- 模块：ledger（记账）｜版本：2026-11-02（迁移批 B 新建）｜维护：视觉设计师席
- 性质：**本模块不设独立视觉方向**，沿用项目方向；本文件只登记沿用声明、采用状态与未验证项。方向依据与构图/字体/色彩关系全文见项目级权威：
  - 方向：[docs/requirements/project/prototypes/design-direction.md](../../project/prototypes/design-direction.md)（批 C 落位；当前源 `docs/requirements/optimize/设计系统-暖纸调性.md` §0–§1 与 `docs/design/01-视觉方向提案.md` 归档件）
  - 令牌：[docs/requirements/project/prototypes/design-tokens.md](../../project/prototypes/design-tokens.md)（批 C 落位；**本模块令牌文档不复制项目令牌表**，见 [design-tokens.md](design-tokens.md)）

## 沿用声明与采用依据

- ✅（授权决定 D-022，2026-10-30）全项目 r65 起换**暖纸调性**：主色梅子紫 `#4d3045` + 暖棕中性，身份色 12 个冻结不动。记账作为工具箱成员之一，**无模块级方向偏移、无独立候选方向**——本模块从未单独征集或拍板过视觉方向（原型 v0.1 直接套用当时的 App 既有调性，见下）。
- 采用状态（三个载体分开记，均为本席 2026-11-02 源码层实读）：

| 载体 | 状态 | 依据 |
|---|---|---|
| 生产实现 `miniprogram/pages/ledger/*` | ✅ 已随 r65 全项目换暖纸（主色 `#4d3045`） | `miniprogram/app.wxss:27`（全局 `--primary:#4d3045`）；页面按 D-053 落字面值，如 `add.wxss:18`、`stats.wxss:47` |
| 模块原型 `prototypes/prototype.html` v0.1（2026-10-25） | ⏳ **未随 r65 重绘**：仍是换色前的绿调 `--primary:#3F8265`（`prototype.html:24`），早于 D-022 五天 | r65 重绘范围是生产端全部页面与仓库根主原型，未含本模块原型；批 B 原型师记录（conversations 2026-11-02）核对版本自洽后未点名重绘 |
| 项目闸门 | ✅ 与本模块无绑定：`grep -rn "requirements/ledger" tools/` 零命中（盘点 ledger.md §二实测，本席复核），原型保持绿调**不构成闸门红项** | 迁移方案 §2.2 批 B 范围说明 |

## 代表页面

- 模块原型覆盖 12 个视图（mp-toolbox-entry / mp-ledger-home / mp-ledger-add / mp-ledger-category-picker / mp-ledger-voice-example / mp-ledger-voice-review / mp-ledger-image-review / mp-ledger-stats / mp-ledger-category-detail / mp-ledger-entry-detail / mp-ledger-settings + 评审面板），语音/识图为模拟识别（`prototype.html:8-10`）。入口：[prototype.html](prototype.html)。
- 工具箱完整页与今日总览的视觉归属项目级方向，不在本模块原型内重复表达（`prototype.html:11-13` 亦声明完整工具箱以仓库根 `prototype/index.html` 为准）。

## 未验证项与待决

- 🤔 **本席未目视任何渲染截图**（本模块原型的全部色彩/构图结论均来自 CSS/JS 源码层读取，不构成视觉品质判断；批 B 原型师浏览器走查亦因截图超时未取得画面）。需要画面级核验时由主理人安排可用能力。
- ⏳ **模块原型是否补绘为暖纸调性**：待用户/主理人拍板（不补绘则本原型停留在「需求评审用 v0.1 视图」，其绿调与生产不一致的事实已在上表登记，不误导）。本席只登记不擅改（改原型归原型师）。
- ⏳ **分类色板三套并存的收敛**（原型每类一色 / 生产统计 16 色板 / 设计系统 §6.2 OKLab 板）与「支出红未进生产」的口径：属令牌事实，登记于 [design-tokens.md](design-tokens.md)，收敛方向随 F05-Q2（评审确认具体色值）一并拍板。
