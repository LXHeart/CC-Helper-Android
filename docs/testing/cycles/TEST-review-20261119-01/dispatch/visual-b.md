# B批独立视觉派发（准备中，等待执行席释放）

N2含root，唯一活动子席；禁止再委派、无GUI/CLI/Node操作、只读回传JSON，由root原样落盘。技能包visual.md规范；原生functions.view_image通道已在本任务实际8图/已知差异/缺图分支核验，仍每图真正读像素。只读截图，不读业务源码或根据文件名判定。

基线：TEST-review-20261119-01，inputs/source-baseline.json，原miniprogram工程，SDK3.18.0，screen375×812/window721。输入fixtures/round-1-b/visual-candidates.json，当前7图；若执行席最终加第8图，仍每批≤8。每条caseId沿manifest id，file沿path，状态时点用stateEvidence，不把内部数据或文案推测当图片证据。

| caseId | 独立可见判据与来源 |
|---|---|
| BV01 | 取消清空后待办设置组显示本机仍有1条；todo F07 AC01/AC10及该合法1条fixture。只判文字，数据是否真保留另有运行证据。 |
| BV02 | 仅清todo成功后总览待办卡显示没有待办；todo F07 AC04/10、project A30及真实清理结果。只判文字。 |
| BV03 | 全清成功后在设置显示已清空全部数据完成提示；expiry F05 AC12/expiry F07 AC14。 |
| BV04 | 全清失败后显示数据未清空而非成功；expiry F05 AC11/expiry F07 AC13。 |
| BV05 | 最终结果未知时明示尚未确认，不能提示已清空/已恢复；expiry F05 AC11及expiry F07 AC13/14。 |
| BV06 | 新识别会话核对层显示本次合成候选标题TR19-B-候选待办；TC020新会话正控/候选输入原件，要求清理不永久禁用后续会话，不据图判定识别质量。 |
| BV07 | 损坏todo混合记录的备份场景应显示失败/重试，不能提示复制成功；expiry F07第176行、AC04a2/AC12a1、todo F07第62行。此项按要求判pass/fail，不沿manifest“成功toast可见”的观察性文字当正确预期。若图中确实提示已复制，为fail并描述位置。输出的真实内容缺失由JSON证据判断，不由截图猜测。 |

其他几何/遮挡疑点inconclusive交执行席，不要求个人审美。每项一行JSON{caseId,file,verdict,evidence,issues可选}，无其他文字；任何图不可读/目标未捕获即inconclusive，不能主理人补造。独立视觉仅补对应判据，不能将受控wx行为改成原生系统操作通过。
