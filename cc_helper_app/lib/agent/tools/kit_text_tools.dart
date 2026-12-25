part of 'kit_tools.dart';

/// `kit.text` —— 开发者工具与文本处理。
class KitTextTool extends _KitActionTool {
  /// 构造工具。
  const KitTextTool()
    : super(
        id: 'kit.text',
        description:
            '本地文本与开发工具：JSON 格式化、Base64、URL 编解码、时间戳、Cron、'
            '颜色格式、哈希、UUID、进制转换、全角半角、去重排序、字符统计、'
            '文本差异、中英文空格、摩斯电码。先选 action；输入输出都只在设备本地处理。',
        jsonSchema: _schema,
      );

  static const List<String> _actions = <String>[
    'json_format',
    'base64',
    'urlcode',
    'timestamp',
    'cron',
    'color',
    'hash',
    'uuid',
    'radix',
    'fullwidth',
    'dedupe',
    'char_count',
    'text_diff',
    'pangu',
    'morse',
  ];

  static const Map<String, Object> _schema = <String, Object>{
    'type': 'object',
    'properties': <String, Object>{
      'action': <String, Object>{
        'type': 'string',
        'enum': _actions,
        'description':
            'json_format JSON；base64；urlcode URL；timestamp 时间戳；cron；'
            'color 颜色；hash 摘要；uuid；radix 进制；fullwidth 全半角；'
            'dedupe 去重排序；char_count 字符统计；text_diff 文本差异；'
            'pangu 中英文空格；morse 摩斯电码。',
      },
      'value': <String, Object>{
        'type': 'string',
        'description': '要转换、计算或排版的文本。',
      },
      'direction': <String, Object>{
        'type': 'string',
        'enum': <String>[
          'encode',
          'decode',
          'to_unix',
          'to_date',
          'half_to_full',
          'full_to_half',
        ],
        'description':
            'base64 / urlcode / morse 用 encode 或 decode；timestamp 用 to_unix '
            '或 to_date；fullwidth 用 half_to_full 或 full_to_half。',
      },
      'original': <String, Object>{
        'type': 'string',
        'description': 'text_diff 原文本。',
      },
      'updated': <String, Object>{
        'type': 'string',
        'description': 'text_diff 修改后的文本。',
      },
      'spaces': <String, Object>{
        'type': 'integer',
        'minimum': 0,
        'maximum': 8,
        'description': 'json_format 缩进空格数；0 为压缩，默认 2。',
      },
      'algorithm': <String, Object>{
        'type': 'string',
        'enum': <String>['md5', 'sha1', 'sha256', 'all'],
        'description': 'hash 算法；默认 sha256，all 输出三种摘要。',
      },
      'count': <String, Object>{
        'type': 'integer',
        'minimum': 1,
        'maximum': 10,
        'description': 'uuid 生成数量，1–10；默认 1。',
      },
      'uppercase': <String, Object>{
        'type': 'boolean',
        'description': 'uuid 是否转大写；默认 false。',
      },
      'removeDashes': <String, Object>{
        'type': 'boolean',
        'description': 'uuid 是否去掉连字符；默认 false。',
      },
      'fromBase': <String, Object>{
        'type': 'integer',
        'description': 'radix 源进制，支持 2 / 8 / 10 / 16 / 32 / 36。',
      },
      'toBase': <String, Object>{
        'type': 'integer',
        'description': 'radix 目标进制，支持 2 / 8 / 10 / 16 / 32 / 36。',
      },
      'sortOrder': <String, Object>{
        'type': 'string',
        'enum': <String>['asc', 'desc'],
        'description': 'dedupe 排序方向；默认 asc。',
      },
      'ignoreCase': <String, Object>{
        'type': 'boolean',
        'description': 'dedupe 是否忽略大小写；默认 true。',
      },
      'trim': <String, Object>{
        'type': 'boolean',
        'description': 'dedupe 是否去掉每行首尾空白；默认 true。',
      },
    },
    'required': <String>['action'],
  };

  @override
  String get actionQuestion => '要处理 JSON、编码、时间戳、哈希、文本差异，还是其他文本任务？';

  @override
  Future<ToolResult> runAction(
    String action,
    Map<String, Object> args,
    ToolContext ctx,
  ) async {
    switch (action) {
      case 'json_format':
        return _jsonFormat(args);
      case 'base64':
        return _encoded(args, ctx, kind: 'base64', fallback: 'encode');
      case 'base64_encode':
        return _encoded(args, ctx, kind: 'base64', fallback: 'encode');
      case 'base64_decode':
        return _encoded(args, ctx, kind: 'base64', fallback: 'decode');
      case 'urlcode':
        return _encoded(args, ctx, kind: 'urlcode', fallback: 'encode');
      case 'url_encode':
        return _encoded(args, ctx, kind: 'urlcode', fallback: 'encode');
      case 'url_decode':
        return _encoded(args, ctx, kind: 'urlcode', fallback: 'decode');
      case 'timestamp':
        return _timestamp(args, ctx);
      case 'cron':
        return _cron(args, ctx);
      case 'color':
        return _color(args);
      case 'hash':
        return _hash(args);
      case 'uuid':
        return _uuid(args);
      case 'radix':
        return _radix(args, ctx);
      case 'fullwidth':
        return _fullwidth(args);
      case 'dedupe':
        return _dedupe(args);
      case 'char_count':
        return _charCount(args);
      case 'text_diff':
        return _textDiff(args);
      case 'pangu':
        return _pangu(args);
      case 'morse':
        return _morse(args);
      default:
        return unsupportedAction(action, _actions);
    }
  }

  ToolResult _jsonFormat(Map<String, Object> args) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段 JSON', 'value', '要格式化哪段 JSON？');
    }
    final spaces = _intOrDefault(args, 'spaces', 2);
    if (spaces < 0 || spaces > 8) {
      return failed('这个缩进设置不认识', '缩进空格数只能是 0 到 8。');
    }
    final result = devJsonFormat(value, <String, dynamic>{'spaces': spaces});
    if (result['ok'] != true) {
      return failed(
        '这段 JSON 格式无效',
        '不是合法 JSON；位置 ${result['pos']}，'
            '第 ${result['line']} 行第 ${result['col']} 列。',
      );
    }
    return okResult(
      '${result['out']}',
      note: spaces == 0 ? 'JSON 已压缩并校验通过。' : 'JSON 已格式化并校验通过。',
    );
  }

  ToolResult _encoded(
    Map<String, Object> args,
    ToolContext ctx, {
    required String kind,
    required String fallback,
  }) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段文本', 'value', '要处理哪段文本？');
    }
    final direction = (asString(args['direction']) ?? fallback)
        .trim()
        .toLowerCase();
    if (direction != 'encode' && direction != 'decode') {
      return failed('编解码方向不认识', 'direction 只能是 encode 或 decode。');
    }
    final action = kind == 'base64' ? 'base64_$direction' : 'url_$direction';
    return outcomeResult(
      ctx.requireServices().kit.text(<String, Object>{
        'action': action,
        'value': value,
      }),
      failureSummary: '这段文本处理不了',
    );
  }

  ToolResult _timestamp(Map<String, Object> args, ToolContext ctx) {
    final value = _textArg(args, 'value')?.trim();
    if (value == null || value.isEmpty) {
      return needsInput('还差一个日期或时间戳', 'value', '要转换哪个日期或时间戳？');
    }
    final direction = (asString(args['direction']) ?? 'to_unix')
        .trim()
        .toLowerCase();
    if (direction != 'to_unix' && direction != 'to_date') {
      return failed(
        '时间戳方向不认识',
        'direction 只能是 to_unix（日期转时间戳）或 to_date（时间戳转日期）。',
      );
    }
    return outcomeResult(
      ctx.requireServices().kit.text(<String, Object>{
        'action': 'timestamp',
        'direction': direction,
        'value': value,
      }),
      failureSummary: '这个时间转换不了',
    );
  }

  ToolResult _cron(Map<String, Object> args, ToolContext ctx) {
    final expression = _textArg(args, 'value')?.trim() ?? '';
    if (expression.isEmpty) {
      return needsInput(
        '还差一个 Cron 表达式',
        'value',
        'Cron 表达式是什么？标准五段：分、时、日、月、周。',
      );
    }
    if (RegExp(r'\d{19,}').hasMatch(expression)) {
      return failed('Cron 表达式无效', '字段数值超出可解析范围。');
    }
    try {
      final parsed = devCronParse(expression);
      if (parsed['ok'] != true) {
        return failed('Cron 表达式无效', '需要五段「分 时 日 月 周」字段。');
      }
      final now = ctx.clock();
      final next = devCronNext(expression, now.millisecondsSinceEpoch, 5);
      if (next['ok'] != true) {
        return failed('表达式未来没有触发时间', '未来四年内没有匹配的触发时刻。');
      }
      final times = (next['times']! as List).cast<int>();
      final formatted = times
          .map((milliseconds) {
            final date = devFormatDateTime(milliseconds, <String, Object>{
              'tzOffsetMinutes': now.timeZoneOffset.inMinutes,
            });
            return '${date['out']}';
          })
          .join('\n');
      final sets = (parsed['sets']! as List).cast<List<int>>();
      const names = <String>['分钟', '小时', '日期', '月份', '星期'];
      final description = List<String>.generate(
        sets.length,
        (index) => '${names[index]} ${sets[index].join(', ')}',
      ).join('；');
      return okResult(
        '解析结果：$description\n近期触发时间：\n$formatted',
        note: '按设备本地时区计算，预览最多五次。',
      );
    } on FormatException {
      return failed('Cron 表达式无效', '字段数值超出可解析范围。');
    }
  }

  ToolResult _color(Map<String, Object> args) {
    final value = _textArg(args, 'value')?.trim() ?? '';
    if (value.isEmpty) {
      return needsInput('还差一个颜色值', 'value', '请输入 HEX、RGB 或 HSL 颜色。');
    }
    final parsed = devColorParse(value);
    if (parsed['ok'] != true) {
      return failed('这个颜色值不认识', '请输入 HEX、RGB 或 HSL 格式的颜色。');
    }
    final rgb = (parsed['rgb']! as List).cast<int>();
    final hsl = (parsed['hsl']! as List).cast<int>();
    return okResult(
      'HEX ${parsed['hex']}\n'
      'RGB rgb(${rgb.join(', ')})\n'
      'HSL hsl(${hsl[0]}, ${hsl[1]}%, ${hsl[2]}%)',
      note: '按 sRGB 与 HSL 的通用公式换算。',
    );
  }

  ToolResult _hash(Map<String, Object> args) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段文本', 'value', '要对哪段文本计算摘要？');
    }
    final algorithm = (asString(args['algorithm']) ?? 'sha256')
        .trim()
        .toLowerCase();
    if (algorithm == 'all') {
      final result = devHashAll(value);
      return okResult(
        'MD5 ${result['md5']}\n'
        'SHA1 ${result['sha1']}\n'
        'SHA256 ${result['sha256']}',
        note: '对 ${result['bytes']} 个 UTF-8 字节计算摘要。',
      );
    }
    if (!devHashAlgs.contains(algorithm)) {
      return failed('这个摘要算法不认识', '可选 md5、sha1、sha256 或 all。');
    }
    final result = devHash(value, algorithm);
    if (result['ok'] != true) {
      return failed('这段文本算不出摘要', '无法计算所选哈希摘要。');
    }
    return okResult(
      '${result['hex']}',
      note: '${algorithm.toUpperCase()} 摘要，输入为 UTF-8 文本。',
    );
  }

  ToolResult _uuid(Map<String, Object> args) {
    final count = _intOrDefault(args, 'count', 1);
    if (count < 1 || count > 10) {
      return failed('生成数量不对', 'UUID 数量只能是 1 到 10。');
    }
    final uppercase = asBool(args['uppercase']) ?? false;
    final removeDashes = asBool(args['removeDashes']) ?? false;
    final values = <String>[];
    for (var index = 0; index < count; index++) {
      final bytes = List<int>.generate(
        16,
        (_) => math.Random.secure().nextInt(256),
      );
      final generated = devUuidV4(bytes);
      if (generated['ok'] != true) {
        return failed('UUID 生成不了', '随机数生成失败，请稍后再试。');
      }
      var uuid = '${generated['uuid']}';
      if (uppercase) uuid = uuid.toUpperCase();
      if (removeDashes) uuid = uuid.replaceAll('-', '');
      values.add(uuid);
    }
    return okResult(
      values.join('\n'),
      note: 'UUID v4，共 ${values.length} 个，使用系统安全随机源生成。',
    );
  }

  ToolResult _radix(Map<String, Object> args, ToolContext ctx) {
    final value = _textArg(args, 'value')?.trim();
    if (value == null || value.isEmpty) {
      return needsInput('还差一个数字', 'value', '要转换哪个进制数？');
    }
    final fromBase = asInt(args['fromBase']);
    final toBase = asInt(args['toBase']);
    if (fromBase == null || toBase == null) {
      return needsInput(
        '还差进制信息',
        fromBase == null ? 'fromBase' : 'toBase',
        '源进制和目标进制分别是多少？支持 2、8、10、16、32、36。',
      );
    }
    return outcomeResult(
      ctx.requireServices().kit.text(<String, Object>{
        'action': 'radix',
        'value': value,
        'fromBase': fromBase,
        'toBase': toBase,
      }),
      failureSummary: '这个进制转换不了',
    );
  }

  ToolResult _fullwidth(Map<String, Object> args) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段文本', 'value', '要转换哪段文本？');
    }
    final rawDirection = (asString(args['direction']) ?? 'half_to_full')
        .trim()
        .toLowerCase();
    final toFull = rawDirection == 'half_to_full' || rawDirection == 'encode';
    final toHalf = rawDirection == 'full_to_half' || rawDirection == 'decode';
    if (!toFull && !toHalf) {
      return failed('转换方向不认识', 'direction 只能是 half_to_full 或 full_to_half。');
    }
    final result = toHalf ? devFullToHalf(value) : devHalfToFull(value);
    if (result['ok'] != true) {
      return failed('这段文本转换不了', '文本过长，无法处理。');
    }
    return okResult(
      '${result['text']}',
      note: '${toHalf ? '全角转半角' : '半角转全角'}，共转换 ${result['changed']} 个字符。',
    );
  }

  ToolResult _dedupe(Map<String, Object> args) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段文本', 'value', '要处理哪段多行文本？');
    }
    final ignoreCase = asBool(args['ignoreCase']) ?? true;
    final trim = asBool(args['trim']) ?? true;
    final result = devDedupeSort(value, <String, Object>{
      'ignoreCase': ignoreCase,
      'trim': trim,
    });
    if (result['ok'] != true) {
      return failed('这段文本去不了重', '文本过长，无法去重。');
    }
    final lines = (result['lines']! as List).cast<String>();
    final order = (asString(args['sortOrder']) ?? 'asc').toLowerCase();
    if (order != 'asc' && order != 'desc') {
      return failed('排序方向不认识', 'sortOrder 只能是 asc 或 desc。');
    }
    final output = order == 'desc' ? lines.reversed.toList() : lines;
    return okResult(
      output.join('\n'),
      note:
          '原 ${result['total']} 行，保留 ${result['unique']} 行，'
          '去重 ${result['dup']} 行，清理空行 ${result['blank']} 行。',
    );
  }

  ToolResult _charCount(Map<String, Object> args) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段文本', 'value', '要统计哪段文本？');
    }
    final result = devCharCount(value);
    if (result['ok'] != true) {
      return failed('这段文本统计不了', '文本过长，无法统计。');
    }
    return okResult(
      '总字符数：${result['codePoints']}\n'
      '中文字符：${result['han']}\n'
      '英文及其他词段：${result['words']}\n'
      '行数：${result['lines']}\n'
      'UTF-8 字节数：${result['bytes']}\n'
      '空白字符：${result['spaces']}',
      note: '字符数按 Unicode 码点统计。',
    );
  }

  ToolResult _textDiff(Map<String, Object> args) {
    final original = _textArg(args, 'original');
    final updated = _textArg(args, 'updated');
    if (original == null || updated == null) {
      return needsInput(
        '还差一篇用于对比的文本',
        original == null ? 'original' : 'updated',
        '请同时提供原文和修改后的文本。',
      );
    }
    try {
      return okResult(
        compareTextLines(original, updated).report,
        note: '按原始行顺序输出行级 LCS 差异；+ 为新增，- 为删除，= 为未变。',
      );
    } on FormatException catch (error) {
      return failed('这两段文本没法对比', error.message);
    }
  }

  ToolResult _pangu(Map<String, Object> args) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段文本', 'value', '要排版哪段文本？');
    }
    final result = addPanguSpacing(value);
    return okResult(
      result.text,
      note: '在汉字与半角英文、数字交界处插入 ${result.adjustments} 个空格。',
    );
  }

  ToolResult _morse(Map<String, Object> args) {
    final value = _textArg(args, 'value');
    if (value == null) {
      return needsInput('还差一段文本', 'value', '要编码或解码哪段内容？');
    }
    final direction = (asString(args['direction']) ?? 'encode')
        .trim()
        .toLowerCase();
    if (direction != 'encode' && direction != 'decode') {
      return failed('摩斯方向不认识', 'direction 只能是 encode 或 decode。');
    }
    try {
      return okResult(
        direction == 'encode' ? encodeMorse(value) : decodeMorse(value),
        note: '字母之间用空格分隔，单词之间用 / 分隔。',
      );
    } on FormatException catch (error) {
      return failed('这段摩斯电码处理不了', error.message);
    }
  }
}
