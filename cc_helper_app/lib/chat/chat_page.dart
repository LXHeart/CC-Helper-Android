// ============================================================================
// chat/ · 对话页（消息流、输入区、卡片组件、溢出菜单）
// ----------------------------------------------------------------------------
// 依据：docs/android/architecture/development-plan.md §1.1 目录树
//
// 【归属】批 1（client-chat-b1）主写；批 0 只落**空壳骨架**（§4 批 0 退出条件：
//   「骨架 APK 在 AVD 装载运行（空壳对话页）」）。
//
// 【纪律】
//   · UI 三包（chat / settings / data_center）**只消费** `agent/cards.dart` 与 `tokens/`，
//     **不直接碰存储与网络**（§1.1 末段分层纪律）；
//   · edge-to-edge：target 35+ 由 Flutter 引擎承接，消费 `MediaQuery.padding/viewInsets`
//     + `SafeArea`（CHAT-AC-21 必做）。
//
// ⚠️ 批 0 骨架：无消息流、无输入区、无工具调用；仅一个可运行占位壳。
// ============================================================================

import 'package:material_ui/material_ui.dart';

import '../tokens/app_tokens.dart';

/// 对话页（批 0 空壳骨架）。
class ChatPage extends StatelessWidget {
  /// 构造对话页。
  const ChatPage({super.key});

  @override
  Widget build(BuildContext context) {
    final tokens = AppTokens.of(Theme.of(context).brightness);
    return Scaffold(
      backgroundColor: tokens.color('bg'),
      appBar: AppBar(
        backgroundColor: tokens.color('bg'),
        foregroundColor: tokens.color('text'),
        title: Text(
          'CC Helper',
          style: TextStyle(
            fontSize: AppFontScale.h2.size,
            fontWeight: AppFontScale.h2.weight,
            color: tokens.color('text'),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: Text(
            // TODO(批 1)：消息流 + 输入区（语音钮 / 互斥态）+ 卡片组件 + 溢出菜单。
            '对话页骨架（批 0 占位）',
            style: TextStyle(
              fontSize: AppFontScale.body.size,
              color: tokens.color('text-sub'),
            ),
          ),
        ),
      ),
    );
  }
}
