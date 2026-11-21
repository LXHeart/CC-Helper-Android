# DEV-review-20261117-01 架构/模型修订说明

日期：2026-11-17（Asia/Shanghai）。作者：架构师「立得住」`/root/arch_review_fixes`。职责包实读 `/Users/LXH/.codex/skills/fused-mp-dev-team`，磁盘 `2026-11-16-channel-boundaries-v4`；角色实际加载版本unknown；本段只写架构/模型/任务书及本次history，无业务源码/测试/GUI操作。N=2含主会话，未再委派。

## 1. 输入与快照

- C-019 / D-220；审查 `.e2e/reviews/2026-11-17-full-project-review.md`；QA `tests/DEV-review-20261117-01/qa-intake.md` 全文。原20场景错误复现与原证据均不变；它们不是修复PASS。
- HEAD `9000bd6402f5e5ab037e79ccf58f4644b5e257bd`；主理人/既有需求与测试档案差异保留。源码定位以符号为准，不延续旧 `1a00e72` 行号作当前定位。
- 改写前于2026-11-17 05:22:27 +08:00原样备份：
  - `DEV-review-20261117-01-before/architecture-v1.2.md`，37792字节，SHA-256 `c1ed26db276072bfef325c473e37d7e889db335a0da8d38433d82526a5866896`。
  - `DEV-review-20261117-01-before/data-model-v1.1.md`，13176字节，SHA-256 `3da0401e7dcae0ec0afe8b3b28c3d6d04c9fca97d5ef6a4663f125acf65e6e85`。
- 当前稿：architecture v2.0 / data-model v2.0 / tasks/T-review-001 v1.0。旧稿大量内容是已完成20261113周期施工清单与未裁文案，原样进history；新当前稿只承载现行模块/决定和本次必要修复，不改旧任务或旧证据。

## 2. 决定、原因与影响

| 变更 | 原依据/问题 | 当前结果与下游 |
|---|---|---|
| 读状态/写资格 | CR001/005：任意fail被视缺键；副本写fail仍覆盖原主键 | IF05新增三态原始读与业务读元信息；存在性未知禁写；副本读回校验成功才重置。mini/QA回归二次写与冷读 |
| 事务范围 | CR002/004/009：事务前改内存；todo读改写分离；唯一性队外 | IF06整个RMW排队；主库提交内定位/校验；分类冲突保输入。调用者全链迁移，不能只修helper |
| 真重试/坏字段 | CR008/010：旧ready不重新读；总览把非法数值当0/null | IF05新的只读重载，错误元信息传到卡片；完整导出IF01 v2不能伪造空数据 |
| 全量清空 | DQ001；expiry F05-AC11/F07-AC13与旧IF03部分删除矛盾 | **D-221已生效团队技术决定**：单完整本地撤销日志，准备失败零删除，失败回滚/恢复未完禁写，最终日志不存在才成功。IF03 v2取代mainDeleted业务判据；不接受部分删除、不改AC |
| 模块会话/生命周期 | CR003/006/007 | IF07按scope失效；weight值+单位成组；保存与取消分流；复用既有请求版本 |
| 图像产物 | CR011～015 | IF08绑定已测path、同序图片、同坐标缩放、逐格结果；独立B批，真实成品必需 |
| 过期当前值 | 原稿AS1/ARCH02未决、schema4→5待迁移、tools/tabBar仍在 | 引D213/D214已裁、生产schema5/todo1/35页/总览首屏；独立api-contract N/A说明精确为本次无新对接，不否认既有设备直连网络 |

最初候选A（单完整journal）/B（统一单信封迁移）/C（暂缓DQ实现）在咨询中交主理人；主理人据D-220确认A为授权内技术实现并落D-221，当前无待用户选择。B影响全部业务键和密钥隔离，非本批最小方案；C不关闭DQ。日志的新增容量、敏感副本、故障恢复成本已在架构§3.4/模型§2.5、§4列明。没有单独新进程/通用事务框架/数据库迁移或依赖。

本次安全/QA需特别核最终删除结果未知分支：日志存在则回滚，日志明确不存在且五键为空才提交成功；IO未知保闸门和旧视图，不能伪称成功或失败已恢复。永久存储不可读和原进程退出后内存草稿消失不构成可保证承诺，D221已记录边界；常规可恢复IO/配额/补偿失败必须逐点执行，不以该边界免验。

## 3. 源码与视觉阅读范围

核读 `storage.js` 的readMain/load/writeCorruptedCopy/queue/save/commit/commitInternal/clearAll/exportBackup/prefs；完整todo-store；app初始化；settings清todo/全清/会话；ai密钥；todo列表完成/撤销/清除已完成及所有调用搜索；ledger删除/重试；分类两个入口；weight onLoad/onShow/回填/reloadUnit/保存/导航；overview重试/四卡聚合；img压缩/保存；collage调序/plan/draw/export；kit-img exportCanvas/saveToAlbum、kit.stitchPlan。识别版本守卫按recogSeq/formVersion/invalidate符号定点核对，未重审网络协议。

需求按QA映射核对expiry F05/F07失败全保留、project A17/A29单卡/只读重试、weight来源表和输入组、kit F03/F04规则。词汇表 `docs/requirements/GLOSSARY.md` 读取今日总览/设备直连/全量清空相关条目。原型读取kit renderCollage/doCompress/doExport及view-id运行时注入，视觉依据仍指project/weight/kit当前design-direction与design-tokens；本席无截图/视觉验收。

## 4. 平台事实定点核对（2026-11-17）

先尝试web工具检索/打开官方页，工具未返回可用正文；改用本地Python urllib读取官方HTTPS页面，识别gzip后解压、HTML正文提取。未用第三方事实替代官方口径。首轮getStorage网络握手超时、其余响应未解压不能作为读取成功；后续重新解压并取得下列正文，均已核对相关段落。本段不将页面读取当作真实API执行。

| 官方页面定位（code为来源地址） | 读取结果与用于本方案的结论 |
|---|---|
| `https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.getStorage.html` | 正文提供异步读取和success/fail及data，没有可依赖的缺键错误码枚举；因此不硬编码合成errMsg为唯一不存在判据 |
| `https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.getStorageInfo.html` | success有keys、currentSize、limitSize；利用成功keys枚举确认某键不存在，枚举失败保持未知 |
| `https://developers.weixin.qq.com/miniprogram/dev/api/storage/wx.setStorage.html` | 正文列单键1MB/总10MB；还提示存储可能受系统空间清理影响。日志实际写/读回成功才准删除，不能仅按预算估算放行 |
| `https://developers.weixin.qq.com/miniprogram/dev/api/canvas/wx.canvasToTempFilePath.html` | quality只对JPEG生效且范围(0,1]；canvas type2d传节点；destWidth/Height默认受像素密度影响。B批明确实际输出尺寸，成品实测；本批JPG/PNG范围不扩格式支持 |
| `https://developers.weixin.qq.com/miniprogram/dev/api/media/image/wx.saveImageToPhotosAlbum.html` | 保存需要writePhotosAlbum授权，filePath可为临时文件；支持直接保存已测path。此页不提供本项目已授权/隐私声明或设备相册成功证据 |

风险适用表写architecture§4，六份platform-risks文件均存在。旧文件中的schema4/无AppID/全L3状态属于历史记录，本次仅以实际代码/C019更新当前架构，平台/真机历史结论不覆写。未联网重核无关BMI/法律/订阅等，未扩大本批验收范围。

## 5. 证据影响、验证与交接

- 旧IF03“mainDeleted后部分失败保空库”、旧M11只验failures、todo只验顺序写的证据不支持新契约，标受影响待复核；不得改写旧报告。CR007取消预期必须由QA按真实来源表翻转，保原红例；CR003补完整onShow链，图片用独立夹具避免原R11状态污染R12/R13。
- 本架构仅读代码/文档，未运行产品测试、微信界面、相册或恢复演练；当前所有修复TC/适用原生/成品为NOT-RUN。作者核查不是独立三审/QA。
- 设计出口：三个当前文档完整、D221已引用、快照保全、相对链接/UTF-8/差异边界检查完成后回传；下一责任mini执行T-review-001 A1，QA按固定段续派。本席回传后停止写入。

定稿机械核验：当前四稿与两份原样快照均UTF-8严格解码成功、U+FFFD=0、无行尾空格，git diff --check通过；baseline_manifest全清单exit 1，变化仅本席architecture/data-model与主理人活动WORKING-CONTEXT/expiry F07当前值，未隐瞒非零退出。另按初始清单逐个核验457个miniprogram/tools文件，SHA-256全部一致；源码/测试没有本席改动。任务/视觉路径存在，todo独立导出exportedAt实际为毫秒，已按源码更正共有时间约定，未更改生产格式。
