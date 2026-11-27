# 批 9 开发移交（2026-11-27 · S8b 交付门完成）

> 移交对象：主理人 → 用户实机验证。本 README 为唯一交接入口；细节以链接文档为准，不在本文重复。
> 状态：**实现全部切片已交付，QA 交付门回归完成（S8b），待用户实机验证后作 Android 周期完成判定。**

## 一、范围与确认基线

| 基线 | 版本/编号 | 说明 |
| --- | --- | --- |
| 业务确认 | AD-027（2026-11-26 整版确认） | 批 9 需求整稿+原型整体确认；**不等于 12 条专业候选逐项复核**（Q6 口径维持，候选按候选口径落码、分层验收登记） |
| 需求稿 | `requirements/batch9-draft/01-analyst-requirements.md` **2026-11-26-8** | 134 AC = 122 独立 + 12 专业候选（§16）；分母不变 |
| 设计规格 | `docs/design/design-spec.md` **2026-11-26-b9-3** | 含 Q7 accent-6/7 令牌（S7 同期交付） |
| 原型 | `docs/design/prototypes/index.html` 2026-11-26-b9 修订4（AD-028 停靠条避让） | 走查证据见 `WALKTHROUGH-RECORD-b9.md`、`DESIGN-REVIEW-b9.md` |
| 工程设计 | `docs/android/architecture/batch9-engineering-design.md` 2026-11-26-1 | S1~S8 切片、Q1/Q2 由 AD-029 裁定，Q3~Q10 实现期处置见 RESULTS §5.6 |
| 业务裁定 | AD-018~029 | 已答 D12/D23/D24/D25 等全部折入需求稿；明细见 `history/decisions.md` |

## 二、范围（本批做了什么）

结果卡动作同排、六个月支出折线图、内部日期卡精简；新增笔记/每日习惯两域；六类数据中心手动离线管理；待办可选时刻+本地提醒（自建 alarm 桥、发布门八关、消费账、DST 消歧）；三渠道分条分组通知+通知直完+深链；六类只读桌面小组件；笔记出网隐私门（OutboundGuard 双层防线+首次说明+端点指纹）；「账目→记账」文案收敛与令牌换装（S8a）。**不做**：D13~D15 未请求扩展、语音（批 8 体系遗留）、生产部署。

## 三、代码基线

| 项 | 值 |
| --- | --- |
| 工作区 | **未提交工作树**（批 9 全部改动在工作区，未 commit/push；以实际 `git status` 为准） |
| 上一提交点 | `d87d905`（批 8 用户裁定落账） |
| Release APK | `cc_helper_app/build/app/outputs/flutter-apk/app-release.apk`（60,820,936 B） |
| SHA-256 | `20070484e0688fa39eb140ba4c1a033716e6b4aabb531c80ae3df5fd7181f86f`（2026-11-27 20:20 构建） |
| 全量门禁 | flutter analyze **0**；flutter test **1092/1092 绿**（S8b 复跑，`docs/testing/cycles/2026-11-27-batch9/gate-full-test.log`） |

## 四、已验边界（可如实声明）

- **模拟器层**：跨片冒烟全链路一次通过（对话诚实降级→数据中心建带提醒待办→改系统时间 exact 到点分条成组发布→飞行模式通知直完落库→widget 同源刷新→数据中心编辑改截止新 revision 重排→深链落当前详情）；证据 `.walkthrough-s8b/`（22 件+还原留证）。批 9 各片走查证据 `.walkthrough/`（S5）、`.walkthrough-s5b/`、`.walkthrough-s6/`。
- **组件层**：134 AC 中 107 条主层为组件/确定性测试覆盖（全量绿复跑）；12 条专业候选全部组件层（候选口径）。
- **设备走查层**：26 条 AC 主层有模拟器走查证据（AC-MATRIX §九）。
- **缺陷**：D-B9-01/02 均关闭（S5b）；各片自修缺陷台账见 RESULTS §四；本轮 S8b 零新缺陷。

## 五、未验边界（不得对外声明为已验）

- **真实 LLM 出网链路**：本机无用户 key，对话-工具真实模型序列（CHAT-AC-39 主层未验 + CHAT/TOOL 10 条辅注归 NR-5）、笔记出网真实请求（NOTE 组 10 条辅注归 NR-5）、S7 遗留两条（守卫违规自然触发/在途说明体验）均未验 → **NR-5**。
- **真机/OEM 面**：通知声音可听（NR-1）、exact 授权链与 OEM 限制（NR-2）、强停/重启/Doze（NR-3）、真实时区/DST/农历边缘（NR-4）、launcher widget（NR-7）、组折叠 OEM（NR-8）、强制浅色（NR-9）——全部「待验（真机）」。
- **性能与升级**：AD-015 真机性能复测（NR-10）；todo v1→v2 升级迁移真机路径（NR-11，Q2 口径：迁移后默认无提醒）。
- 批 8 体系遗留原样继承：语音 8 条 BLOCKED、PRO-AC-11（7 天留存）NOT-VERIFIED——不混入批 9 计数。
- 12 条专业候选未经用户逐项确认（整版确认≠逐项复核）。

## 六、下一批/下一步入口

1. **用户实机验证**：入口=REAL-DEVICE-MATRIX §〇（APK 路径+SHA+安装注意），逐项步骤与缺陷判据见 NR-1~NR-11。执行结果按「前置登记→步骤→预期→判据」记录。
2. **Android 周期完成判定**：真机矩阵+用户实机确认后由主理人给出（`android_user_confirmation` 留空待填）；在此之前下一平台**暂不推进**（沿批 8 用户裁定口径）。
3. **提交策略**：批 9 代码当前未提交；建议在用户接受移交或真机验证启动后由主理人统一落账提交（本 QA 不提交不推送）。
4. **零散回流项**（不阻断移交，登记在 RESULTS §五）：S8a 空态句号差异待设计裁决；S6 restore 后 refreshNow 预留注释（升级/恢复路径注意）；launcher 3x3 vs 4x2 设计核对；commander 数据源等价声明架构席复核（另行派发，非本 QA 范围）。

## 七、证据与文档索引

| 材料 | 路径 |
| --- | --- |
| 全量回归结果 | `docs/testing/cycles/2026-11-27-batch9/RESULTS.md` |
| 134 条 AC 分层矩阵 | `docs/testing/cycles/2026-11-27-batch9/AC-MATRIX.md` |
| 必须真机矩阵 | `docs/testing/cycles/2026-11-27-batch9/REAL-DEVICE-MATRIX.md` |
| 门禁日志 | 同目录 `gate-full-test.log`、`gate-release-build.log` |
| S8b 冒烟证据 | `.walkthrough-s8b/`（01~22 + 00-RESTORE-NOTE.txt） |
| 切片走查证据 | `.walkthrough/`（S5）、`.walkthrough-s5b/`（S5b）、`.walkthrough-s6/`（S6） |
| 批 9 检查点 | `docs/android/WORKING-CONTEXT.md` 批 9 段（S1~S8a 逐片条目） |
