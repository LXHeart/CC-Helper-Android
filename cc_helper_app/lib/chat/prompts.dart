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
      '本机暂时跳不过去，请手动到「设置 → 应用 → CC Helper → 权限」里开启麦克风。';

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
