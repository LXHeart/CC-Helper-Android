// ============================================================================
// chat/prompts.dart —— **对话界面文案**（persona 文案轮 · 批 3）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §4 批 3「persona 文案轮」
//       + docs/android/requirements/agent-chat.md §3.1 PE-1~PE-6 / §4 降级口径
//       + docs/android/requirements/overview.md OV-2 / OV-3
//
// 【批 5 增补 · 语音输入文案】
//   依据：agent-chat §2.5（CHAT-AC-22~34）+ AD-012 ⑩⑬
//     · **置灰原因**必须有**非颜色线索**（不可点 + 说明文案；design-spec §2.6
//       ④ / V9）→ 每个置灰原因一条文案；
//     · **识别失败**如实给**可读原因**（四分类 → 文案；CHAT-AC-28），
//       **不猜值、不落库、无消息入流、无错误卡片**（OV-5 / OV-3）。
//
// 【批 3 做了什么（保留口径）】
//   ① **去掉「查到期」超承诺**（批 2 交接 §六登记项）：
//      旧文案「…帮你快速记账、记体重、**查到期**」承诺了规则模式**没有**的
//      查询能力——权威族（`ledger-ai` / `todo-ai` / `weight-ai` / `core`）里
//      **没有查询分支**，规则引擎只出 `expiry.add` / `ledger.add` / `weight.add`
//      三种写入口（见 `core_logic/rule/chat_rule_engine.dart`）。
//      → 新文案只承诺**已实现**的三件事：记账 / 记体重 / 登记物品；
//   ② **空流引导与规则模式引导同款措辞**：引导语不再出现「查」「看看」这类
//      暗示可查的动词，统一改成「按固定句式帮你**记**…」（OV-3 不说谎）；
//   ③ **OV-2 / OV-3 口径审计**（结论见文末「审计结论」）。
//
// 【与 `ai/prompts.dart` 的分工】
//   · `ai/prompts.dart` = **发给模型的行为规格**（persona / 工具规则）——
//     它不是界面文案（该文件自己的注释就写明这一点）；
//   · 本文件 = **面向用户的界面文案**（唯一一份，界面只从这里取）。
//   ⚠️ `ai/prompts.dart` 里同名的旧界面文案常量**批 3 未删**（该文件不在批 3
//     可写范围）→ 界面已不再引用它们；**已回报主理人**，待授权后清理。
// ============================================================================

import '../ai/asr_client.dart';

/// 对话界面文案（**只放面向用户的中文**）。
class ChatCopy {
  const ChatCopy._();

  /// 无 key 时的引导文案（CHAT-AC-01）。
  ///
  /// ⚠️ **只承诺规则模式真能做的事**（OV-3）：
  ///   规则模式只有三个写入口——`expiry.add`（登记物品）/ `ledger.add`（记账）/
  ///   `weight.add`（记体重）；**没有查询分支**，所以这里**不出现「查」字**。
  static const String noKeyGuide = '对话能力需要先配置模型密钥；没有密钥时，我可以按固定句式帮你记账、记体重、登记物品。';

  /// 无 key 时的隐私说明（**密钥只存本机**；OV-1 / OV-7）。
  static const String noKeyPrivacy = '密钥只存本机，设备直连服务商。';

  /// 规则模式的能力边界说明（**与引导文案同款措辞**：只说「记」，不说「查」）。
  static const String ruleModeScope =
      '本地规则模式只能按固定句式帮你记账、记体重、登记物品；想查数据请到数据中心翻看。';

  // ── 语音输入（AD-011 / AD-012 ⑫⑬ · CHAT-AC-22~34 · 批 5）────────────

  /// 语音入口置灰 · 未配置密钥（AD-011 ③ / AD-012 ⑩）。
  static const String voiceBlockedNoKey = '未配置密钥，语音不可用；可以先用文字输入。';

  /// 语音入口置灰 · 网络不通（AD-011 ③ / AD-012 ⑩）。
  static const String voiceBlockedOffline = '网络不通，语音不可用；可以先用文字输入。';

  /// 语音入口置灰 · 输入框已有手打文本（AD-012 ⑬ 规则①）。
  static const String voiceBlockedHandTyped = '输入框已有手打文本，语音不可用；整段清空后可再说。';

  /// 语音入口置灰 · 麦克风权限被拒（CHAT-AC-27 → 就地引导去系统设置）。
  static const String voiceBlockedPermission = '麦克风权限未开启，语音不可用；点此去系统设置开启。';

  /// 「去系统设置」跳不动时的手动路径（**如实说跳不动**）。
  static const String voicePermissionManualPath =
      '本机暂时跳不过去，请手动到「设置 → 应用 → CC → 权限」里开启麦克风。';

  /// 识别中提示。
  static const String voiceRecognizing = '正在识别…';

  /// 整理中提示。
  static const String voicePolishing = '正在整理语音…';

  /// 语音整理完成并直发。
  static const String voicePolishedAndSent = '语音已整理并发送。';

  /// 相机入口暂不可用（授权冻结项）。
  static const String cameraNotAvailable = '拍照暂不可用。';

  /// 文件入口暂不可用（授权冻结项）。
  static const String attachNotAvailable = '添加文件暂不可用。';

  // ── 对话附件 ───────────────────────────────────────────────────────────────
  //
  // 【失败文案】前 8 条与原生错误码一一对应（见 attachment_channel.dart 的映射）；
  // 后 4 条只在 Dart 侧产生。一句话、可直接读出、不回显内部细节。

  /// 原生已有在途调用（`busy`）。
  static const String attachmentBusy = '上一个附件还没处理完，请稍候再试。';

  /// 设备上没有能拍照的应用（`no_camera`）。
  static const String attachmentNoCamera = '没有可用的相机应用。';

  /// 不在白名单里的文件，含压缩包（`unsupported_type`）。
  static const String attachmentUnsupportedType =
      '不支持的文件类型：目前可以添加图片、PDF、文本（txt / md / csv / json）和 Word（docx）文档；压缩包请先解压再选。';

  /// 源文件超过 20MB（`too_large`）。
  static const String attachmentTooLarge = '文件超过 20MB，添加不了。';

  /// 图片解码失败，含内存不足（`decode_failed`）。
  static const String attachmentDecodeFailed = '这张图片读不出来，请换一张再试。';

  /// PDF 需要密码（`pdf_encrypted`）。
  static const String attachmentPdfEncrypted = '这份 PDF 加了密，请先解除密码再添加。';

  /// PDF 已损坏或不是有效的 PDF（`pdf_damaged`）。
  static const String attachmentPdfDamaged = '这份 PDF 打不开，可能已损坏或不是有效的 PDF。';

  /// 已打开文档，页面未能渲染。
  static const String attachmentPdfRenderFailed = '无法渲染 PDF 页面，请稍后重试。';

  /// 缓存写入失败。
  static const String attachmentPdfSaveFailed = '无法保存 PDF 页面，请检查存储空间后重试。';

  /// 读写失败（`io_failed`）。
  static const String attachmentIoFailed = '附件没读取成功，请再试一次。';

  /// 整体超时：2 分钟内原生没有回结果。
  static const String attachmentTimeout = '读取附件超时了，请再试一次。';

  /// 其它未归类失败，或原生返回的结构不符合契约。
  static const String attachmentFailed = '附件没添加成功，请再试一次。';

  /// 所选图片超过每条消息的剩余配额。
  static const String attachmentImageQuotaExceeded =
      '每条消息最多添加 9 张图片，多出的图片没有添加。';

  /// 所选非图片文件超过每条消息的剩余配额。
  static const String attachmentFileQuotaExceeded =
      '每条消息最多添加 3 个文件，多出的文件没有添加。';

  /// 图片与文件两套配额都已用完。
  static const String attachmentAllQuotasReached =
      '这条消息的图片和文件数量都已达到上限。';

  /// 发送时缓存文件已经不在了（系统清过缓存）。
  ///
  /// ⚠️ 这句只在发送 / 重试时落到**失败气泡**上：那时输入区的附件条已随发送
  ///    清空，气泡上只有「重试 / 放弃」→ 文案只指向做得到的事（重新添加附件），
  ///    不叫用户去点一个此刻并不存在的「移除」。
  static const String attachmentFileMissing = '附件文件已失效，请重新添加附件后再发送。';

  /// PDF 里没有可读取的页面。
  static const String attachmentPdfNoPages = '这份 PDF 里没有可读取的页面。';

  /// 文本类附件没有抽出任何文字。
  static const String attachmentTextEmpty = '这个文件里没有可读取的文字。';

  // 【输入区与发送链路】（任务三：接入聊天）

  /// 调起相机 / 文件选择器期间（原生在途）：两个入口置灰的原因（不只靠颜色）。
  static const String attachmentReading = '正在读取附件，稍等一下。';

  /// 附件条的移除钮（无障碍标签）。
  static const String attachmentRemove = '移除附件';

  /// 附件条的无障碍读法：`附件：文件名，大小或页数`。
  static String attachmentBarLabel(String name, String detail) =>
      '附件：$name，$detail';

  /// PDF 的页数读法（附件条副标题用）。
  static String attachmentPagesLabel(int pages) => '$pages 页';

  /// 附件条副标题尾注：附件内容会随请求发给用户配置的服务商（方向 C 原型文案）。
  static const String attachmentEgressNote = '随问题发送给你配置的 AI 服务';

  /// 输入区下方的免责文案（方向 C 原型 `disc()`；提案 §5 第 5 条已裁决「添加」）。
  static const String aiDisclaimer = 'AI 生成可能有误，注意核实';

  /// 原话为空（只发了附件）时用的占位：`[附件：文件名]`。
  ///
  /// 历史与气泡里存的就是它；图片 / PDF 发送当轮的文字部分也用它
  /// （让模型知道附的是什么）。
  static String attachmentPlaceholder(String name) => '[附件：$name]';

  /// 附件读出来了，但原话为空、附件里也没有可发的内容（如图片整体超限被丢）。
  static const String attachmentNothingToSend = '附件里没有可发送的内容，请换一个再试。';

  /// 没配密钥时发了带附件的消息：本地规则模式读不了附件，如实说明没处理。
  static const String attachmentRuleMode =
      '本地规则模式读不了附件，这条消息没有处理；配好模型密钥后重新发送就可以了。';

  /// 模型降级时带附件的消息没有被规则兜底接管，如实说明没处理。
  static const String attachmentRuleFallback =
      '这条消息带了附件，本地规则模式读不了，所以没有处理；稍后点「重试」。';

  // 【发给模型的说明文字】（出现在发送当轮的 user 内容里，不进历史）
  //   `{name}` 等占位符由 attachment_rules.dart 的纯函数替换。

  /// Text attachment header (kept for attachment rules and display-only references).
  static const String attachmentTextHeader = '【附件：{name}】';

  /// 文本被截断时接在正文末尾的说明（`{total}` = 原文字数，`{kept}` = 保留字数）。
  static const String attachmentTextTruncatedNote =
      '（内容过长，已截断：原文共 {total} 字，这里只保留前 {kept} 字。）';

  /// PDF 页数超过上限、后面的页没有附上时的说明。
  static const String attachmentPagesDroppedNote =
      '（这份 PDF 共 {total} 页，只附上了前 {kept} 页。）';

  /// 图片 / PDF 页因为总量超过上限、从末尾丢掉时的说明。
  static const String attachmentImagesDroppedNote =
      '（图片内容超过上限，有 {dropped} 张没能附上，只附了前 {kept} 张。）';

  /// 整条消息的图片压缩到最小档仍放不进模型额度（8 MiB）。
  static const String attachmentImageBudgetExceeded =
      '图片总量超过了模型可接收的上限，压缩后仍无法发送；请减少图片后重试。';

  /// 发送前正在压缩整条消息的图片。
  static const String attachmentCompressing = '正在压缩图片，请稍候…';

  /// 全屏图片预览里，缓存文件已经不在。
  static const String attachmentPreviewMissing = '图片已失效，请重新添加。';

  /// 附件缓存整目录被清掉，草稿里未发送的附件随之移除。
  static const String attachmentCacheCleared = '缓存已清理，未发送的附件已移除。';

  // ── 相册页 ─────────────────────────────────────────────────────────────────

  /// 相册查询失败。
  static const String attachmentAlbumUnavailable =
      '读取本机相册失败，请重试或改用系统照片选择器。';

  /// 相册权限被拒说明（不强迫开放整个相册）。
  static const String attachmentAlbumPermissionDenied =
      '没有相册访问权限。可以用系统照片选择器挑选照片，不必开放整个相册。';

  /// 相册权限被永久拒绝说明。
  static const String attachmentAlbumPermissionBlocked =
      '相册访问权限已关闭。可以到系统设置里开启，或直接用系统照片选择器选图。';

  /// 本机相册里没有照片。
  static const String attachmentAlbumEmpty = '相册里还没有照片。';

  /// 相册页的操作与说明。
  static const String attachmentAlbumTitle = '选择照片';

  /// 相册页「所有照片」分组标题。
  static const String attachmentAlbumAllPhotos = '所有照片';

  /// 相册页「允许访问相册」按钮。
  static const String attachmentAlbumAllow = '允许访问相册';

  /// 相册页「用系统照片选择器」按钮。
  static const String attachmentAlbumSystemPicker = '用系统照片选择器';

  /// 相册页「去系统设置」按钮。
  static const String attachmentAlbumOpenSettings = '去系统设置';

  /// 相册页「加载更多」按钮。
  static const String attachmentAlbumLoadMore = '加载更多';

  /// 相册页「重试」按钮。
  static const String attachmentAlbumRetry = '重试';

  /// 相册页「取消」按钮。
  static const String attachmentAlbumCancel = '取消';

  /// 相册页关闭预览无障碍标签。
  static const String attachmentAlbumClosePreview = '关闭预览';

  /// 相册页底部「完成 N / M」按钮文案。
  static String attachmentAlbumDone(int selected, int limit) =>
      '完成 $selected / $limit';

  /// 附件面板里的照片计数。
  static String attachmentPhotoCount(int used, int limit) => '$used / $limit 张';

  /// 相册页勾选超过剩余配额时的提示。
  static String attachmentAlbumLimitReached(int remaining) =>
      remaining <= 0 ? '图片数量已达上限。' : '最多还能选择 $remaining 张图片。';

  /// 相册页正在打开 / 查询。
  static const String attachmentAlbumOpening = '正在打开相册…';

  // ── 输入区附件面板 ─────────────────────────────────────────────────────────

  /// 面板动作：相机。
  static const String attachmentPanelCamera = '相机';

  /// 面板动作：相册。
  static const String attachmentPanelAlbum = '相册';

  /// 面板动作：文件。
  static const String attachmentPanelFile = '文件';

  /// 面板照片区标题。
  static const String attachmentPanelPhotos = '照片';

  /// 面板照片区「全部」入口。
  static const String attachmentPanelAll = '全部';

  /// 面板照片区「允许」按钮。
  static const String attachmentPanelAllow = '允许';

  /// 面板照片区「系统选择器」兜底按钮。
  static const String attachmentPanelSystemPicker = '系统选择器';

  /// 面板照片区：未申请权限时的说明。
  static const String attachmentPanelRecentHint = '允许访问相册后，可直接挑选最近照片';

  /// 面板照片区：权限被拒时的说明。
  static const String attachmentPanelDeniedHint =
      '未获得相册权限，可用系统照片选择器选图';

  /// 面板照片区：本机没有照片。
  static const String attachmentPanelNoPhotos = '相册里还没有照片';

  /// 面板照片区：最近照片读取失败。
  static const String attachmentPanelRecentError = '最近照片读取失败';

  /// 面板照片区：重试按钮。
  static const String attachmentPanelRetry = '重试';

  /// 面板照片区：图片筛选标签。
  static const String attachmentFilterImage = '图片';

  /// 手势中断（**丢弃本次录音**，不发识别请求）。
  static const String voiceCancelled = '已取消这次录音。';

  /// 语音内容超过输入长度限制，回填草稿供用户精简。
  static const String voiceTooLongFilled = '语音内容超过 2000 字，已填入输入框；请精简后发送。';

  /// 录音启动失败。
  static const String voiceRecordFailed = '麦克风没启动成功，请再试一次，或直接打字。';

  /// 识别失败 · 无有效语音（CHAT-AC-28：空文本 / 静音）。
  static const String voiceNoValidSpeech = '没听清，没有识别到内容。再按住说一次，或直接打字。';

  /// 识别失败 · 网络类（连不上）。
  static const String voiceNetworkFailed = '网络连不上，识别没成功。再按住说一次，或直接打字。';

  /// 识别失败 · 超时。
  static const String voiceTimeoutFailed = '识别超时了。再按住说一次，或直接打字。';

  /// 识别失败 · 鉴权类（密钥无效 / 未配置）。
  static const String voiceAuthFailed = '密钥无效或未配置，识别没成功。到设置里检查一下密钥。';

  /// 识别失败 · 超限类（时长 / 体积）。
  static const String voiceLimitFailed = '这段录音超出识别上限，没能识别。';

  /// 识别失败 · 额度类（限流 / 套餐用量到上限）。
  ///
  /// 上游对「请求过频」与「Token Plan 用量到上限」都回 HTTP 429（业务码 2056），
  /// 两者的下一步都是等额度恢复 → 合并成一句（2026-12-09 真机实测）。
  static const String voiceRateLimited = '请求太频繁或套餐用量到了上限，识别没成功。稍后再试，或直接打字。';

  /// 识别失败 · 额度类（余额不足）。
  static const String voiceBalanceFailed = 'MiniMax 账户余额不足，识别没成功。充值后再试，或直接打字。';

  /// 识别失败 · 其它（结构错 / 未知）。
  static const String voiceFailed = '语音识别没成功。再按住说一次，或直接打字。';

  /// 识别错误分类 → **面向用户的中文原因**（CHAT-AC-28：如实、可读）。
  ///
  /// ⚠️ **不回显上游报文**（不回显密钥 / trace_id / 原始报错），只给可读分类。
  static String voiceFailureCopy(AsrError error) {
    return switch (error) {
      NoKey() => voiceAuthFailed,
      Auth() => voiceAuthFailed,
      Network() => voiceNetworkFailed,
      Timeout() => voiceTimeoutFailed,
      NoValidSpeech() => voiceNoValidSpeech,
      TooLong() => voiceLimitFailed,
      PayloadTooLarge() => voiceLimitFailed,
      // 额度类不是「再说一次」能解决的（重试只会再撞一次上限）→ 如实说原因。
      // `statusCode` 原值承载上游 HTTP 码（429 / 402）或 base_resp 业务码（2056 / 1008）。
      HttpOther(statusCode: 429 || 2056) => voiceRateLimited,
      HttpOther(statusCode: 402 || 1008) => voiceBalanceFailed,
      HttpOther() => voiceFailed,
      BadResponse() => voiceFailed,
      Unknown() => voiceFailed,
    };
  }

  /// 审计结论（**persona 文案轮 · 批 3**）。
  ///
  /// | 文案 | 结论 |
  /// | --- | --- |
  /// | 无 key 引导 | **已改**（去掉「查到期」；补上「登记物品」这个真实能力） |
  /// | 无 key 隐私说明 | 合格（只说本机 + 直连，不承诺别的） |
  /// | 规则模式覆盖不到时的说明 | 合格（「理解不了、怕记错不乱猜」+ 给手填出口） |
  /// | 范围外话题引导 | 合格（明说能力边界，不冒充通用助手） |
  /// | 密钥相关请求 | 合格（不回显，只引导去设置页看掩码） |
  /// | 失败原因分类文案 | 合格（分网络/鉴权/超时/结构错，如实不粉饰） |
  /// | 规则模式的成功/失败复述 | **合格**（成功才说「已经记上了」；失败说「没记上 + 原因」） |
  /// | persona 系统提示词 | 合格（不猜、不假成功、不可逆先确认、数字只取工具结果） |
  ///
  /// ⚠️ **两处遗留（本轮不可写，留给持有者）**：
  ///   ① `ai/prompts.dart` 的 `noKeyGuide` / `noKeyPrivacy` 仍是旧文案（界面已
  ///      不再引用，但**留着会误导下一手**）→ 待授权清理；
  ///   ② `chat/chat_controller.dart` 的规则模式成功复述对**所有** ok 结果都加
  ///      「已经记上了」——当前规则路径只有写入口，成立；将来若把查询类工具
  ///      接进规则路径，这句会变成**假成功** → 届时按「是否写操作」分文案。
}
