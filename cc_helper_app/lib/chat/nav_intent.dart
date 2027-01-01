/// A local destination that can be opened from a chat command.
enum ChatNavTarget {
  /// The application settings page.
  settings('/settings'),

  /// The data center page.
  dataCenter('/data-center'),

  /// Source-linked local actions for the current day.
  today('/today'),

  /// Explicit personal memory managed by the user.
  personalMemory('/personal-memory'),

  /// 本机助手只接收显式导航，不附带对话或附件。
  localAssistant('/local-assistant'),

  /// 定时任务中心。
  tasks('/scheduled-tasks'),

  /// 工具箱和仅可在页面交互的五个工具。
  tools('/tools'),

  /// 随机密码生成。
  password('/tools/extra_password'),

  /// 番茄时钟。
  pomodoro('/tools/extra_pomodoro'),

  /// 手持弹幕。
  barrage('/tools/extra_barrage'),

  /// 记分牌。
  scoreboard('/tools/extra_scoreboard'),

  /// 屏幕尺子。
  ruler('/tools/extra_ruler');

  /// Creates a target with its route path.
  const ChatNavTarget(this.route);

  /// The route path used by the application router.
  final String route;
}

/// A locally recognized request to navigate from the chat page.
sealed class NavIntent {
  /// Creates a navigation intent.
  const NavIntent({
    required this.target,
    required this.bare,
    required this.matched,
  });

  /// The destination selected by the user's phrase.
  final ChatNavTarget target;

  /// Whether the input consisted only of the destination name.
  final bool bare;

  /// The trimmed phrase recognized by the parser.
  final String matched;
}

/// A command phrase that explicitly requests navigation.
final class NavigateTo extends NavIntent {
  /// Creates an explicit navigation command.
  const NavigateTo({required super.target, required super.matched})
    : super(bare: false);
}

/// A destination name without a navigation verb.
final class BareNavTarget extends NavIntent {
  /// Creates a bare destination intent.
  const BareNavTarget({required super.target, required super.matched})
    : super(bare: true);
}

/// Parses a supported settings or data-center navigation phrase locally.
///
/// The parser intentionally recognizes only short, direct commands. It does
/// not infer navigation from questions, negated instructions, or unrelated
/// phrases that merely mention a destination.
NavIntent? parseNavIntent(String raw) {
  final text = _normalizeNavigationText(raw);
  if (text.isEmpty || _isNegatedNavigation(text)) return null;

  for (final destination in _destinations.entries) {
    final target = destination.key;
    final aliases = destination.value;
    for (final alias in aliases) {
      if (_stripOuterPunctuation(text) == alias) {
        return BareNavTarget(target: target, matched: text);
      }
    }

    for (final alias in aliases) {
      final targetPattern = RegExp.escape(alias);
      final command = RegExp(
        '^(?:请问|请|麻烦你|麻烦|我想要|我想|我需要|能不能|能否|'
        '可以|可以帮我|请帮我|帮我|请你)?\\s*'
        '(?:打开|开启|进入|前往|去|跳转到|跳转|导航到|带我去|切换到|进|到)'
        '[\\s，,、]*$targetPattern(?:页面|界面|页)?'
        r'[\s，,、]*(?:看一下|看看|一下|吗|谢谢|吧)?'
        r'[\s。！!？?.,；;]*$',
      );
      if (command.hasMatch(text)) {
        return NavigateTo(target: target, matched: text);
      }
    }
  }
  return null;
}

const Map<ChatNavTarget, List<String>> _destinations =
    <ChatNavTarget, List<String>>{
      ChatNavTarget.settings: <String>['设置'],
      ChatNavTarget.tasks: ['定时任务中心'],
      ChatNavTarget.tools: ['工具箱'],
      ChatNavTarget.password: ['随机密码生成', '随机密码', '密码生成器'],
      ChatNavTarget.pomodoro: ['番茄时钟', '番茄钟'],
      ChatNavTarget.barrage: ['手持弹幕'],
      ChatNavTarget.scoreboard: ['记分牌', '计分牌'],
      ChatNavTarget.ruler: ['屏幕尺子'],
      ChatNavTarget.dataCenter: <String>['数据中心'],
      ChatNavTarget.today: <String>['今天', '今日事项', '日常安排'],
      ChatNavTarget.localAssistant: <String>['本机助手', '本地助手'],
      ChatNavTarget.personalMemory: <String>['个人记忆', '我的记忆'],
    };

String _normalizeNavigationText(String raw) {
  return raw
      .trim()
      .replaceAll('，', ',')
      .replaceAll('。', '.')
      .replaceAll('！', '!')
      .replaceAll('？', '?')
      .replaceAll('；', ';')
      .replaceAll('：', ':');
}

String _stripOuterPunctuation(String text) {
  return text.replaceAll(RegExp(r'^[\s,、.!?;:]+|[\s,、.!?;:]+$'), '');
}

bool _isNegatedNavigation(String text) {
  return RegExp(r'^(?:不要|别|不必|不用|无需|不需要|我不想|暂时不|先不|不能|不可以)').hasMatch(text);
}
