# T-review-001 · CR1 技术释义（AD-009、AD-001）

2026-11-18，架构师立得住，周期 `DEV-review-20261117-01`。本批沿用 architecture v2.1 的 IF-project-03 v2、05 v1、07 v1、08 v1，data-model v2.0 和 kit 2026-11-06-3。未决的是 F-02 AC-05 的平台实物证据。原需求和首轮裁定继续有效。[修改单](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/worklist-round-1.md) · [原反例 R-C-001、009](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/reviews/DEV-review-20261117-01/round-1-correct.md) · [F-02 B8、连续导出、AC-05](../../../requirements/kit/requirements/F-02-图片处理内核.md) · [主契约](../architecture.md) · [模型](../data-model.md)

从项目根执行 `python3 /Users/LXH/.codex/skills/fused-mp-dev-team/scripts/baseline_manifest.py --root . --verify docs/development/project/tests/DEV-review-20261117-01/review-input-baseline.json`，525 项相符，`changed_files=[]`，聚合 SHA-256 `9fc2300292b0a463db56c0b012f495c8193564a075de732120ea471d736e07ab`。

## AD-009 · 导出文件的所有权与退出条件

微信文件系统的读写权限表对“本地临时文件”列为读有、写无，对 `wx.env.USER_DATA_PATH` 中的本地用户文件列为读写均有。`wx.canvasToTempFilePath` 成功只交付 `res.tempFilePath`。官方描述系统在小程序退出后按占用条件清理，路径在下次启动可能失效，没有“离开一页或开始下一批即收回”的保证。协议头在 IDE 和客户端可不同，分类须看创建 API、创建者和当前用途。[官方文件系统：本地临时文件、读写权限、清理策略](https://developers.weixin.qq.com/miniprogram/dev/framework/ability/file-system.html) · [官方 Canvas 返回值](https://developers.weixin.qq.com/miniprogram/dev/api/canvas/wx.canvasToTempFilePath.html)

| 对象 | mini 可以实施、QA 可以观察的行为 |
| --- | --- |
| 用户选图、当前预览、已存入相册的作品 | 用户选择的输入按借用处理，即便测试源恰在 `USER_DATA_PATH`。预览或后续格仍使用期间保留来源。清理只针对本批生成物，不删除用户源图和相册作品。 |
| Canvas 返回的平台 tmp | 当前消费结束即释放路径引用。新批前使上一批闲置结果失效，离页后迟到回调不再发布结果、不再发起新保存。不得改写 `http://tmp` / `wxfile://`、拼接磁盘路径或绕过拒删。释放引用不证明文件消失。 |
| 业务实际创建的可写工作文件 | 仅按创建时取得的确切路径清理。普通失败、取消、离页或下一批开始前，对不再使用的文件调用官方 `unlink`。遇明确文件不存在可结束，其他拒绝或 IO 错误保留为清理未确认。不能遍历清空用户目录。当前冻结的 `img`、`collage`、`kit-img` 导出链没有创建这类副本，仅删除测试夹具不能证明业务清理。 |
| 在途导出、相册保存、仍有效的压缩结果 | 导出锁沿用现有批次。相册成功或失败回调前保留该次输入，卸载也不提前删。回调结束后按来源释放或删除。压缩仍可重试保存时保留本次已测路径；被替换或失效即撤销旧保存资格。路径读/验失败时保留预览，提示重新生成，零相册调用。 |

在基线的两个九格批次中，C 的替身收到 18 次保存、0 次删除，能重现没有显式删除请求。IDE 的 `unlinkSync(http://tmp/…)` 实际返回 `permission denied`。B2 留有 18 条平台输出路径，另有 4 个 QA 自建源文件逐一移除。B-02 记录了 15 个平台输出及 6 个自建源文件的清理。两份清单都没有测出平台回收时间或实际配额变化。[B1 原始拒删](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/qa-b1-retry-run2-and-expire.stdout) · [B1 失效与拒保存](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/qa-b1-record.md) · [B2 恢复清单](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/qa-b2-restore.stdout) · [B2 记录](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/qa-b2-record.md) · [B-02 记录](https://github.com/LXHeart/CC-Helper-Android-history/blob/main/docs/development/project/tests/DEV-review-20261117-01/qa-b-02-record.md)

**QA 验法。** 在同一页用合成图连续导出两批九格，按批记录实际产物来源、格号、相册回调顺序、旧路径可达性及应用自己创建的文件数。加一次普通保存失败、未保存即离页，并在一次相册回调挂起时离页再释放，检查源图可读、旧结果不复活、迟到导出不启动相册。测试文件归 QA 单独收尾。对业务自建文件，核对各自成功创建、最后消费完成、精确删除及复查明确不存在；业务创建数为零时据实记零。对平台 tmp 可对原路径做只读 `access/stat`，分别记录仍存在、明确不存在、其他错误。单次不存在只证明该时点的该路径，读失败桩可验失效出口，不能作为真实目录清空证据。[官方 unlink](https://developers.weixin.qq.com/miniprogram/dev/api/file/FileSystemManager.unlink.html) · [官方 access](https://developers.weixin.qq.com/miniprogram/dev/api/file/FileSystemManager.access.html)

**原 AC-05 的有界探针。** 官方 `FileSystemManager.saveFile` 明文说明移动临时文件，成功后原 `tempFilePath` 不可用，并可指定目标 `filePath`。若需验证能否覆盖原 AC，可由 mini/QA 在目标 SDK 仅用一个新生成且无人消费的 Canvas 结果，按原路径调用该 API 移入本次自建的用户文件，核返回路径、原路径明确不存在、新路径可读，再用 `unlink` 删除新路径并复查。移动失败即保留错误，停止该探针。该方式与复制后删除副本的结果不同。产品若采用，须计入用户文件配额、移动失败及中断残留，且在测量/预览/保存消费前确定最终路径。本席未实测移动，未要求批量创建持久文件。平台文件系统可观察结果仍不足时，009 保留 DISPUTE，主理人只就“是否接受自建文件零残留、平台 tmp 交系统清理”转需求决策。C 复核原反例，替代验法另由 T 核证。[官方 saveFile](https://developers.weixin.qq.com/miniprogram/dev/api/file/FileSystemManager.saveFile.html)

## AD-001 · 原文已恢复，最后一次读库失败

**mini 可沿既有状态实施。** IF-03 的 `failed` 承诺“原态已恢复且可继续”，条件包括业务可写资格。五键已逐项验等、日志已确认清除，只说明补偿落盘完成。此时最后一次真实业务读报错，对本次 `clearAll()` 返回 `ok:false, status:"recoveryRequired", recoveryRequired:true`，`reason` 表示等待读库，`failures` 只放安全标签。IF-05 同时发布 `ioError / writable:false` 和读取错误提示。维护保持阻断，保留同进程已验证旧视图、计数和草稿，禁止正常导出、普通写及再次清空。`outcomeUnknown` 专用于提交结果未知，`busy` 用于操作在途。[主契约 §3.1–3.4、§3.9](../architecture.md)

设置和总览沿现有“重试恢复”进入 `recoverPendingClear()`。用已有进程内回滚方向及旧快照记住“尚待读回”，每次显式重试做一次新盘读。有日志的补偿/核验未完成分支按模型保全日志；在本反例的无日志分支只恢复读取资格，零重建日志、零补写、零删除、零 seed。重读仍失败就保持同一状态。读回业务可写且与已恢复状态一致，才发布最新 ready、解除闸门、返回原操作的 `failed`，无全清成功提示或会话失效。进程在此间退出则按既有无日志启动读盘，只有真实读成功才放行业务写；临时草稿只在同一进程内保留。无需新状态枚举、持久键或迁移。[模型 §3–4](../data-model.md)

**复核出口。** QA 从已可写的合成数据执行清空，让 prefs 删除失败，保留补偿和五键验等成功，仅在日志已确认删除后的业务读注入故障。故障保持跨一次显式重试，既要命中真实读，也要证明写被拒且旧原文、同进程草稿未变。撤故障后从同一入口再读，核验 `failed`、可写、日志仍缺失及零成功提示，再提交一笔无关合法修改，冷读旧数据与新修改均在。保留原始返回/状态、读写顺序及等价比对，不记录密钥原文。实施交 mini 公共存储，QA 回归后由 C 复核。本任务书仅完成契约解释，两项修复和独立核证仍待执行。
