part of 'extra_tools_pages.dart';

/// 使用设备安全随机源生成可复制密码。
class ExtraPasswordPage extends StatefulWidget {
  /// 创建密码生成页面。
  const ExtraPasswordPage({super.key});

  @override
  State<ExtraPasswordPage> createState() => _PasswordState();
}

class _PasswordState extends _FormState<ExtraPasswordPage> {
  double _length = 16;
  bool _upper = true;
  bool _lower = true;
  bool _digits = true;
  bool _symbols = true;
  bool _exclude = true;
  String? _password;

  void _change(VoidCallback action) {
    setState(() { action(); _password = null; });
    clearResult();
  }

  @override
  Widget build(BuildContext context) => _toolPage(context, '随机密码生成器', [
    _slider('密码长度：${_length.round()} 位', _length, 6, 64, 58, (value) => _change(() => _length = value)),
    _toggle('大写字母', _upper, (value) => _change(() => _upper = value)),
    _toggle('小写字母', _lower, (value) => _change(() => _lower = value)),
    _toggle('数字', _digits, (value) => _change(() => _digits = value)),
    _toggle('符号', _symbols, (value) => _change(() => _symbols = value)),
    _toggle('排除易混字符 0 O I l 1', _exclude, (value) => _change(() => _exclude = value)),
    _button('生成密码', () => run(() {
      _password = generatePassword(PasswordOptions(
        length: _length.round(),
        uppercase: _upper,
        lowercase: _lower,
        digits: _digits,
        symbols: _symbols,
        excludeConfusing: _exclude,
      ));
      return _password!;
    }), id: 'generate', primary: true),
    if (_password != null) Text('强度：${passwordStrength(_password!)}（仅为长度和字符池估算）'),
    ...output,
    const Text('每种勾选字符至少出现一次。密码仅在本页内存中显示，不记录、不联网。复制后请注意系统剪贴板隐私。'),
  ]);
}

/// 具有明确计时器生命周期的番茄钟与倒计时。
class ExtraPomodoroPage extends StatefulWidget {
  /// 创建番茄钟。
  const ExtraPomodoroPage({super.key});

  @override
  State<ExtraPomodoroPage> createState() => _PomodoroState();
}

class _PomodoroState extends _FormState<ExtraPomodoroPage> {
  Timer? _timer;
  String _stage = 'focus';
  int _total = 25 * 60;
  int _remaining = 25 * 60;
  int _completed = 0;
  int _lastTick = 0;
  bool _finished = false;

  void _pause() {
    _timer?.cancel();
    _timer = null;
    if (mounted) setState(() {});
  }

  void _reset(int seconds) {
    _pause();
    setState(() { _total = seconds; _remaining = seconds; _finished = false; });
  }

  void _start() {
    if (_timer != null || _remaining == 0) return;
    _lastTick = 0;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final passed = timer.tick - _lastTick;
      _lastTick = timer.tick;
      setState(() {
        _remaining = math.max(0, _remaining - passed).toInt();
        if (_remaining == 0) {
          timer.cancel();
          _timer = null;
          _finished = true;
          if (_stage == 'focus') _completed++;
        }
      });
    });
    setState(() => _finished = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _tokens(context);
    return _toolPage(context, '番茄时钟 / 倒计时', [
      _choice('阶段', _stage, const {'focus': '专注 25 分钟', 'short': '短休 5 分钟', 'long': '长休 15 分钟', 'custom': '自定义倒计时'}, (value) {
        _pause();
        setState(() => _stage = value);
        if (value == 'short') {
          _reset(300);
        } else if (value == 'long') {
          _reset(900);
        } else if (value == 'focus') {
          _reset(1500);
        } else {
          _reset(25 * 60);
        }
      }),
      if (_stage == 'custom') ...[
        field('custom-minutes', '自定义分钟数（1–180）', initial: '25', numeric: true),
        _button('应用分钟数', () => run(() {
          final minutes = integer('custom-minutes');
          if (minutes < 1 || minutes > 180) throw const FormatException('自定义分钟数须为 1–180');
          _reset(minutes * 60);
          return '已设置 $minutes 分钟';
        })),
      ],
      Center(
        child: SizedBox.square(
          dimension: 240,
          child: CustomPaint(
            painter: _TimerPainter(1 - _remaining / _total, t.color('blue'), t.color('line')),
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(formatDuration(_remaining), key: const ValueKey('countdown'), style: TextStyle(fontSize: 36, color: t.color('text'), fontFeatures: const [FontFeature.tabularFigures()])),
                ),
              ),
            ),
          ),
        ),
      ),
      Text(_finished ? '本阶段已完成' : _timer == null ? '尚未开始或已暂停' : '正在计时', key: const ValueKey('timer-status')),
      Text('本页已完成番茄：$_completed'),
      _actions([
        _button('开始', _timer == null && _remaining > 0 ? _start : null, id: 'start', primary: true),
        _button('暂停', _timer == null ? null : _pause, id: 'pause'),
        _button('重置', () => _reset(_total), id: 'reset'),
      ]),
      ...output,
      const Text('离开本页即停止计时，不发送后台通知。完成专注阶段计为一个番茄；切换阶段会重置当前倒计时。'),
    ]);
  }
}

class _TimerPainter extends CustomPainter {
  const _TimerPainter(this.progress, this.foreground, this.track);
  final double progress;
  final Color foreground;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()..style = PaintingStyle.stroke..strokeWidth = 10..strokeCap = StrokeCap.round..color = track;
    canvas.drawOval(rect.deflate(8), paint);
    paint.color = foreground;
    canvas.drawArc(rect.deflate(8), -math.pi / 2, progress * 2 * math.pi, false, paint);
  }

  @override
  bool shouldRepaint(_TimerPainter oldDelegate) => oldDelegate.progress != progress || oldDelegate.foreground != foreground || oldDelegate.track != track;
}

/// 抛硬币与多面骰子，历史仅保留在当前页面。
class ExtraCoinDicePage extends StatefulWidget {
  /// 创建硬币骰子页面。
  const ExtraCoinDicePage({super.key});

  @override
  State<ExtraCoinDicePage> createState() => _CoinDiceState();
}

class _CoinDiceState extends _FormState<ExtraCoinDicePage> {
  String _mode = 'coin';
  int _heads = 0;
  int _tails = 0;
  String _sides = '6';
  double _count = 1;
  final List<String> _history = <String>[];

  @override
  Widget build(BuildContext context) => _toolPage(context, '抛硬币 & 掷骰子', [
    _choice('玩法', _mode, const {'coin': '抛硬币', 'dice': '掷骰子'}, (value) { setState(() => _mode = value); clearResult(); }),
    if (_mode == 'coin') Text('本次统计：正面 $_heads 次 / 反面 $_tails 次') else ...[
      _choice('骰子面数', _sides, const {'4': '4 面', '6': '6 面', '8': '8 面', '10': '10 面', '12': '12 面', '20': '20 面'}, (value) { setState(() => _sides = value); clearResult(); }),
      _slider('骰子颗数：${_count.round()}', _count, 1, 6, 5, (value) { setState(() => _count = value); clearResult(); }),
    ],
    _button(_mode == 'coin' ? '抛一次' : '掷骰子', () => run(() {
      late final String value;
      if (_mode == 'coin') {
        final heads = tossCoin();
        if (heads) { _heads++; } else { _tails++; }
        value = heads ? '正面' : '反面';
      } else {
        final dice = rollDice(count: _count.round(), sides: int.parse(_sides));
        value = '每颗点数：${dice.join('、')}\n总和：${dice.fold<int>(0, (sum, item) => sum + item)}';
      }
      _history.insert(0, '${_mode == 'coin' ? '硬币' : '$_sides 面骰'}：$value');
      if (_history.length > 10) _history.removeLast();
      return value;
    }), id: 'generate', primary: true),
    _button('清空本次统计与历史', () { setState(() { _heads = 0; _tails = 0; _history.clear(); }); clearResult(); }),
    ...output,
    if (_history.isNotEmpty) const Text('最近历史'),
    for (final entry in _history) Text(entry),
  ]);
}

/// 支持无重复抽样的随机整数生成器。
class ExtraRandomNumberPage extends StatefulWidget {
  /// 创建随机数页面。
  const ExtraRandomNumberPage({super.key});

  @override
  State<ExtraRandomNumberPage> createState() => _RandomNumberState();
}

class _RandomNumberState extends _FormState<ExtraRandomNumberPage> {
  bool _duplicates = true;

  @override
  Widget build(BuildContext context) => _toolPage(context, '随机数生成', [
    field('minimum', '最小值', initial: '1', numeric: true),
    field('maximum', '最大值', initial: '100', numeric: true),
    field('count', '生成个数（1–100）', initial: '10', numeric: true),
    _toggle('允许重复', _duplicates, (value) { setState(() => _duplicates = value); clearResult(); }),
    const Text('包含区间两端，范围限制为正负十亿。关闭重复时使用无放回抽样。'),
    _button('生成随机数', () => run(() => generateRandomNumbers(
      minimum: integer('minimum'), maximum: integer('maximum'), count: integer('count'), allowDuplicates: _duplicates,
    ).join('、')), id: 'generate', primary: true),
    ...output,
  ]);
}

/// 二至四队的记分牌，支持逐步撤销。
class ExtraScoreboardPage extends StatefulWidget {
  /// 创建记分牌。
  const ExtraScoreboardPage({super.key});

  @override
  State<ExtraScoreboardPage> createState() => _ScoreboardState();
}

class _ScoreboardState extends _FormState<ExtraScoreboardPage> {
  ScoreBoard _board = ScoreBoard(2);
  static const List<String> _names = ['红队', '蓝队', '三队', '四队'];

  @override
  Widget build(BuildContext context) {
    final t = _tokens(context);
    return _toolPage(context, '记分牌', [
      _choice('队伍数量', '${_board.scores.length}', const {'2': '2 队', '3': '3 队', '4': '4 队'}, (value) => setState(() => _board = ScoreBoard(int.parse(value)))),
      const Text('更改队伍数量会重新开局；每次加减分与全部归零均可撤销。分数范围为正负 999999。队名可直接编辑。'),
      _actions([
        _button('撤销上一步', _board.canUndo ? () => setState(() => _board = _board.undo()) : null, id: 'undo'),
        _button('全部归零', () => setState(() => _board = _board.reset()), id: 'reset'),
      ]),
      for (var i = 0; i < _board.scores.length; i++)
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(color: t.color('card'), borderRadius: BorderRadius.all(t.radius('r-xl'))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              field('team-$i', '队名 ${i + 1}', initial: _names[i]),
              const SizedBox(height: 12),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('${_board.scores[i]}', key: ValueKey('score-$i'), style: TextStyle(fontSize: 64, fontWeight: FontWeight.w700, color: t.color('text'), fontFeatures: const [FontFeature.tabularFigures()])),
              ),
              const SizedBox(height: 12),
              _actions([
                for (final delta in [1, 2, 3, -1])
                  Semantics(
                    label: '${controller('team-$i', _names[i]).text} ${delta > 0 ? '加' : '减'} ${delta.abs()} 分',
                    child: _button('${delta > 0 ? '+' : ''}$delta', () => setState(() => _board = _board.add(i, delta)), id: 'score-$i-$delta'),
                  ),
              ]),
            ],
          ),
        ),
    ]);
  }
}
