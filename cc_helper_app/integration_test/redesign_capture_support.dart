// ============================================================================
// integration_test/redesign_capture_support.dart —— 「逐页截图装置」辅助层
// ----------------------------------------------------------------------------
// 依据：docs/design/redesign-2026-11-30（改版前后逐页对比的验收基础）。
//
// 【本文件是什么】
//   redesign_capture_test.dart 的辅助层：铺数据 / 截图通道 / 文字抄录 /
//   溢出收集 / 站点运行器。**只新增测试装置文件**，不改 lib/ 与已有测试。
//
// 【替身口径（与既有集成测试同源，不另起一套）】
//   · 存储：`test/support/fake_raw_store.dart` 的 FakeRawStore → StorageSession
//     （与 test/data_center/data_center_test.dart `_buildSession` 同形）；
//   · LLM：`test/support/mocks.dart` 的 ScriptedLlmClient + FakeKeyStore；
//   · ASR / 录音：`test/chat/voice_fakes.dart` 的 FakeAsrClient / FakeVoiceRecorder；
//   · 通知口：`test/notify/notify_fakes.dart` 的 FakeNotifyGateway；
//   · 轻偏好：`SharedPreferences.setMockInitialValues(...)`（进程内，不碰设备偏好）。
//   六类业务数据经 **真实仓储 / 命令层** 落进内存信封（对话工具与数据中心
//   读同一份：`toolServicesProvider` / `fileKeyStoreProvider` 都从
//   `storageSessionProvider` 派生，见 chat_controller.dart:157 与
//   settings/key_store.dart:151）。
//
// 【截图通道】
//   应用根部包 RepaintBoundary → `toImage(pixelRatio: 2)` → PNG 字节 →
//   写到设备上应用自己的缓存目录 `cache/redesign-capture/` → 由
//   `tool/redesign_capture.sh` 用 `adb pull` 取回。
//
// 【确定性】
//   · 主题切换只走应用自己的三档状态机（`appThemeModeProvider`），不碰系统设置；
//   · 种子数据全部相对「设备本地今天」生成（跨日结构不变，日期字面量随日变化）；
//   · 偏好每次 pump 前按阶段重置 → 今日简报闸可控；
//   · LLM / ASR / 通知全部是脚本化替身 → 零网络、零平台通知。
// ============================================================================
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cc_helper_app/agent/chat_history.dart';
import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/app.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/notify/todo_deep_link.dart'
    show todoDeepLinkNavigatorKey;
import 'package:cc_helper_app/settings/notification_permission.dart';
import 'package:cc_helper_app/storage/envelope.dart' show StorageKeys;
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show RenderBox, RenderRepaintBoundary;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../test/chat/voice_fakes.dart';
import '../test/notify/notify_fakes.dart';
import '../test/support/fake_raw_store.dart';
import '../test/support/mocks.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 日期工具（**全部相对设备本地今天**）
// ─────────────────────────────────────────────────────────────────────────────

/// 「YYYY-MM-DD」。
String isoOf(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// 设备本地今天零点。
DateTime todayLocal() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// 相对今天 offsetDays 的「YYYY-MM-DD」。
String isoFromToday(int offsetDays) =>
    isoOf(todayLocal().add(Duration(days: offsetDays)));

// ─────────────────────────────────────────────────────────────────────────────
// 铺数据
// ─────────────────────────────────────────────────────────────────────────────

/// 种子数据里需要被站点体引用的业务 id（物品 / 待办）。
class CaptureSeedIds {
  /// 构造。
  const CaptureSeedIds({
    required this.yogurtItemId,
    required this.pickupTodoId,
    required this.standupTodoId,
  });

  /// 「酸奶 500g」的物品 id（确认卡站点用）。
  final String yogurtItemId;

  /// 「取快递」的待办 id（撤销窗口站点用）。
  final String pickupTodoId;

  /// 「周五站会准备」的待办 id（详情页站点用）。
  final String standupTodoId;
}

/// 一次铺数据的结果：会话 + 种子 id。
class CaptureSeed {
  /// 构造。
  const CaptureSeed({required this.session, required this.ids});

  /// 装载完成、已铺好数据的存储会话。
  final StorageSession session;

  /// 种子 id。
  final CaptureSeedIds ids;
}

const CaptureSeedIds _emptyIds = CaptureSeedIds(
  yogurtItemId: '',
  pickupTodoId: '',
  standupTodoId: '',
);

/// 六类模块 + 会话历史的**内存会话**（`withData=false` → 空库）。
///
/// 数据口径（相对今天）：
/// · 物品：已过期 ×3（其一「先别提醒」）/ 即将到期 ×2 / 时间充足 ×4 /
///   生产日期+保质期 / 开封后期限 / 已处理 / 日期无效 —— 覆盖列表行特殊文案；
/// · 待办：已逾期 / 今天到期（带截止时刻 + 提前 1 小时提醒）/ 今天到期（无时刻）/
///   以后 / 每周重复 / 已完成 / 无日期；
/// · 记账：跨近 6 个月（趋势折线卡有数据）、含收入；
/// · 体重：近 30 天 6 条 + 身高 / 目标体重 / 目标日期；
/// · 笔记：4 条（含长正文、带标题、不同来源）；
/// · 习惯：跨 3 个月的「晨间拉伸」（含今天）/ 2 周的「背 20 个单词」（今天未打卡）/
///   新建的「23 点前放下手机」（无打卡）—— 打卡历史以信封 JSON 预置
///   （命令层只能打卡今天）；
/// · 会话历史：昨天的 3 轮问答（纯文本；卡片不落历史）。
///
/// [apiKey] 非空时写进 `StorageKeys.aiKey`（设置页读这里显示掩码）。
Future<CaptureSeed> buildSeededSession(
  FakeRawStore store, {
  required bool withData,
  String? apiKey,
}) async {
  if (apiKey != null && apiKey.isNotEmpty) {
    store.seed(StorageKeys.aiKey, jsonEncode(apiKey));
  }
  if (withData) {
    // 习惯信封（含历史打卡）必须在 load 之前预置。
    final checkins = <Map<String, Object>>[];
    for (var day = -88; day <= 0; day++) {
      // 晨间拉伸：除 -40 / -41 两天外全部打卡（连续 40 天）。
      if (day == -40 || day == -41) continue;
      checkins.add(<String, Object>{
        'habitId': 'h_stretch',
        'dateKey': isoFromToday(day),
        'updatedAt': todayLocal()
            .add(Duration(days: day, hours: 7))
            .millisecondsSinceEpoch,
      });
    }
    for (var day = -14; day <= -1; day++) {
      if (day % 3 == 0) continue;
      checkins.add(<String, Object>{
        'habitId': 'h_words',
        'dateKey': isoFromToday(day),
        'updatedAt': todayLocal()
            .add(Duration(days: day, hours: 21))
            .millisecondsSinceEpoch,
      });
    }
    store.seed(
      StorageKeys.habits,
      jsonEncode(<String, Object>{
        'version': 1,
        'habits': <Map<String, Object>>[
          <String, Object>{
            'id': 'h_stretch',
            'name': '晨间拉伸 10 分钟',
            'createdAtLocalDay': isoFromToday(-88),
          },
          <String, Object>{
            'id': 'h_words',
            'name': '背 20 个单词',
            'createdAtLocalDay': isoFromToday(-14),
          },
          <String, Object>{
            'id': 'h_sleep',
            'name': '23 点前放下手机',
            'createdAtLocalDay': isoFromToday(-2),
          },
        ],
        'checkins': checkins,
        'updatedAt': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  if (!withData) {
    return CaptureSeed(session: session, ids: _emptyIds);
  }

  // ── 物品 + 分类 ──────────────────────────────────────────────────────────
  final expiry = PersistedExpiryRepository(session: session);
  final beauty = await expiry.addCategory('美妆');
  final categoryNameOf = <String, String>{
    'c_food': '食品',
    'c_daily': '日用',
    'c_med': '药品',
    beauty.id: beauty.name,
  };
  Future<ExpiryRecord> addItem(
    String name,
    String categoryId, {
    String? direct,
    String? prod,
    int? shelfVal,
    String shelfUnit = 'd',
    String? open,
    int? openVal,
    String openUnit = 'm',
    String? ackAt,
    String? handledAt,
  }) {
    return expiry.add(
      ExpiryRecord(
        id: '',
        name: name,
        categoryId: categoryId,
        categoryName: categoryNameOf[categoryId] ?? categoryId,
        productionDate: prod,
        shelfLifeValue: prod == null ? null : shelfVal,
        shelfLifeUnit: prod == null ? null : shelfUnit,
        openDate: open,
        openLifeValue: open == null ? null : openVal,
        openLifeUnit: open == null ? null : openUnit,
        directExpiryDate: direct,
        ackAt: ackAt,
        handledAt: handledAt,
      ),
    );
  }

  final yogurt = await addItem('酸奶 500g', 'c_food', direct: isoFromToday(-5));
  await addItem('纯牛奶 1L', 'c_food', direct: isoFromToday(-2));
  await addItem('全麦面包 400g', 'c_food', direct: isoFromToday(2));
  await addItem('鲜鸡蛋 10 枚', 'c_food', direct: isoFromToday(5));
  await addItem('洗发水 750ml', 'c_daily', direct: isoFromToday(90));
  await addItem('牙膏 120g', 'c_daily', direct: isoFromToday(150));
  await addItem('进口切达奶酪 200g', 'c_food', prod: isoFromToday(-20), shelfVal: 60);
  await addItem(
    '开封的橄榄油 500ml',
    'c_food',
    open: isoFromToday(-10),
    openVal: 2,
    openUnit: 'm',
  );
  await addItem(
    '牛奶 250ml',
    'c_food',
    direct: isoFromToday(-1),
    ackAt: isoFromToday(-1),
  );
  await addItem(
    '维生素 C 片',
    'c_med',
    direct: isoFromToday(-30),
    handledAt: isoFromToday(-29),
  );
  await addItem('厨房纸巾 2 提', 'c_daily');
  await addItem('婴儿润肤露 200ml', beauty.id, direct: isoFromToday(200));

  // ── 记账（跨近 6 个月）────────────────────────────────────────────────────
  final ledger = PersistedLedgerRepository(session: session);
  Future<void> addLedger(
    int fen,
    String categoryId,
    String categoryName,
    int offsetDays, {
    LedgerDirection direction = LedgerDirection.out,
    String note = '',
    RecordSource source = RecordSource.manual,
  }) async {
    await ledger.add(
      LedgerRecord(
        id: '',
        amountCents: fen,
        direction: direction,
        categoryId: categoryId,
        categoryName: categoryName,
        dateKey: isoFromToday(offsetDays),
        note: note,
        source: source,
      ),
    );
  }

  await addLedger(
    3500,
    'food',
    '餐饮',
    0,
    note: '午餐 · 公司楼下',
    source: RecordSource.chat,
  );
  await addLedger(600, 'transport', '交通', 0, note: '地铁');
  await addLedger(1800, 'food', '餐饮', -1, note: '拿铁');
  await addLedger(12850, 'daily', '日用', -3, note: '周末超市采购');
  await addLedger(320000, 'housing', '居家', -10, note: '12 月房租');
  await addLedger(
    1200000,
    'salary',
    '工资',
    -15,
    direction: LedgerDirection.income,
    note: '11 月工资',
  );
  await addLedger(7900, 'study', '学习', -40, note: '两本设计书');
  await addLedger(4500, 'entertainment', '娱乐', -75, note: '电影票');
  await addLedger(8800, 'telecom', '通信', -110, note: '话费充值');
  await addLedger(26000, 'shopping', '购物', -140, note: '冬季外套');
  await addLedger(1200, 'social', '人情', -165, note: '同事婚礼红包');

  // ── 体重 ─────────────────────────────────────────────────────────────────
  final weight = PersistedWeightRepository(session: session);
  await weight.saveProfile(
    const WeightProfile(
      unit: 'kg',
      heightCm: 175,
      targetWeightKg: 65,
      targetDate: '2027-03-01',
    ),
  );
  for (final (offsetDays, grams) in const <(int, int)>[
    (-30, 73400),
    (-24, 72900),
    (-17, 72500),
    (-10, 72100),
    (-4, 71800),
    (0, 71500),
  ]) {
    await weight.add(
      WeightEntry(id: '', grams: grams, dateKey: isoFromToday(offsetDays)),
    );
  }

  // ── 待办 ─────────────────────────────────────────────────────────────────
  final todo = PersistedTodoRepository(session: session);
  await todo.add(
    TodoRecord(
      id: '',
      title: '续交宽带费（已拖两天，今晚前处理）',
      note: '运营商 App → 续费 → 选年付',
      dueDate: isoFromToday(-2),
      source: RecordSource.manual,
    ),
  );
  final standup = await todo.add(
    TodoRecord(
      id: '',
      title: '周五站会准备',
      note: '把改版前截图整理成一页',
      dueDate: isoFromToday(0),
      dueTime: '10:00',
      reminder: const <String, dynamic>{
        'mode': 'offset',
        'sound': 'sound',
        'offset': '1h',
      },
      source: RecordSource.manual,
    ),
  );
  final pickup = await todo.add(
    TodoRecord(
      id: '',
      title: '取快递',
      note: '驿站 8 号柜',
      dueDate: isoFromToday(0),
      source: RecordSource.voice,
    ),
  );
  await todo.add(
    TodoRecord(
      id: '',
      title: '体检预约',
      note: '',
      dueDate: isoFromToday(7),
      source: RecordSource.manual,
    ),
  );
  await todo.add(
    TodoRecord(
      id: '',
      title: '每周复盘：记一笔本周花销',
      note: '',
      dueDate: isoFromToday(3),
      repeat: 'weekly',
      source: RecordSource.manual,
    ),
  );
  final doneTask = await todo.add(
    TodoRecord(
      id: '',
      title: '买牛奶和鸡蛋',
      note: '',
      dueDate: isoFromToday(-1),
      source: RecordSource.manual,
    ),
  );
  await todo.complete(doneTask.id);
  await todo.add(
    const TodoRecord(
      id: '',
      title: '整理相册',
      note: '把 11 月的照片按地点分好',
      source: RecordSource.manual,
    ),
  );

  // ── 笔记 ─────────────────────────────────────────────────────────────────
  final notes = NotesCommands(service.notesStore);
  await notes.add(
    title: '改版验收要点',
    body: '1. 每页浅 / 深两套都拍；\n2. 小字不能被截断；\n3. 320dp + 2.0 倍字号无溢出。',
  );
  await notes.add(body: '地铁上想到的：对话页顶栏的衬线品牌字在深色下对比度偏低，改版时要量一下。', source: 'chat');
  await notes.add(
    title: '下周菜谱',
    body: '周一：番茄牛腩、清炒西兰花\n周二：麻婆豆腐、紫菜蛋花汤\n周三：咖喱鸡饭、拌黄瓜\n周四：韭菜鸡蛋饺子\n周五：外食',
  );
  await notes.add(
    body:
        '很长的会议记录，用来检查列表行副标题与详情页正文在窄屏下的换行表现。'
        '产品说改版要「更现代一点」，但不能牺牲可读性：正文行高不能压、按钮热区不能小于 44、'
        '数字要继续走 tabular。设计侧先出三张方向稿（暖纸底 + 梅子紫的延续、'
        '降低装饰密度的克制版、引入更强层次的高对比版），周三评审。'
        '评审前要把改版前截图全部拍齐，作为逐页对比的基线。',
    source: 'voice',
  );

  // ── 会话历史（昨天的 3 轮）───────────────────────────────────────────────
  final history = PersistedChatHistorySource(rawStore: store);
  final yesterday = todayLocal().subtract(const Duration(hours: 20));
  for (var i = 0; i < 3; i++) {
    final at = yesterday.add(Duration(minutes: 3 * i));
    await history.append(
      ChatHistoryEntry(
        id: 'seed-u$i',
        role: 'user',
        text: const <String>['记一笔咖啡 18 元', '这周花了多少？', '加个待办：明天取干洗'][i],
        createdAt: at,
      ),
    );
    await history.append(
      ChatHistoryEntry(
        id: 'seed-a$i',
        role: 'agent',
        text: const <String>[
          '记好了：餐饮支出 ¥18.00，记在今天。',
          '本周支出合计 ¥466.50，其中日用占了一半。',
          '已记下待办「明天取干洗」，截止明天。',
        ][i],
        createdAt: at.add(const Duration(seconds: 2)),
      ),
    );
  }

  return CaptureSeed(
    session: session,
    ids: CaptureSeedIds(
      yogurtItemId: yogurt.id,
      pickupTodoId: pickup.id,
      standupTodoId: standup.id,
    ),
  );
}

// ─────────────────────────────────────────────────────────────────────────────
// 设备侧输出目录
// ─────────────────────────────────────────────────────────────────────────────

/// 设备上 `cache/redesign-capture/` 的写入器（PNG / 文本 / 清单 / 日志）。
class CaptureStore {
  CaptureStore._(this.dir);

  /// 输出目录。
  final Directory dir;

  final StringBuffer _log = StringBuffer();

  /// 打开（**清空旧产物**，保证每次运行产物都是本次的）。
  ///
  /// [subdir] = 产物子目录（拍摄用 `capture` / 溢出扫描用 `sweep`）——
  /// **分开的理由**：`flutter test` 每次运行都会重装 APK，两轮跑在同一台设备上
  /// 必须各写各的目录，否则后一轮的「清空旧产物」会把前一轮的结果删掉。
  /// 分目录后两轮产物可以在设备上共存，宿主脚本逐轮取回。
  static Future<CaptureStore> open({required String subdir}) async {
    Directory base;
    try {
      base = await getApplicationCacheDirectory();
    } on Object {
      base = await getTemporaryDirectory();
    }
    final dir = Directory('${base.path}/redesign-capture/$subdir');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await dir.create(recursive: true);
    return CaptureStore._(dir);
  }

  /// 设备上的绝对路径（宿主脚本据此 `adb pull`）。
  String get devicePath => dir.path;

  /// 写二进制（先写 `.tmp` 再原子改名：宿主脚本会在测试运行期间轮询
  /// `adb pull`，最终文件名出现时内容一定是完整的）。
  Future<void> writeBytes(String name, Uint8List bytes) async {
    final target = File('${dir.path}/$name');
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  }

  /// 写文本（同样先写 `.tmp` 再原子改名）。
  Future<void> writeText(String name, String text) async {
    final target = File('${dir.path}/$name');
    final temp = File('${target.path}.tmp');
    await temp.writeAsString(text, flush: true);
    await temp.rename(target.path);
  }

  /// 追加一行日志并落盘。
  void log(String line) {
    _log.writeln('${DateTime.now().toIso8601String()} $line');
    File('${dir.path}/run.log').writeAsStringSync(_log.toString(), flush: true);
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 截图通道
// ─────────────────────────────────────────────────────────────────────────────

/// 根部 RepaintBoundary → PNG 字节（`pixelRatio` 固定 2）。
Future<Uint8List> captureRoot(
  GlobalKey<State<StatefulWidget>> rootKey, {
  double pixelRatio = 2,
}) async {
  final render = rootKey.currentContext?.findRenderObject();
  if (render is! RenderRepaintBoundary) {
    throw StateError('capture root is not a RenderRepaintBoundary: $render');
  }
  final image = await render.toImage(pixelRatio: pixelRatio);
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw StateError('PNG encode returned null');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    image.dispose();
  }
}

/// 读 PNG IHDR 的宽高（字节 16–24，大端）；不是 PNG 返回 null。
({int width, int height})? pngSize(Uint8List bytes) {
  if (bytes.length < 24) return null;
  const sig = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  for (var i = 0; i < 8; i++) {
    if (bytes[i] != sig[i]) return null;
  }
  int be32(int at) =>
      (bytes[at] << 24) |
      (bytes[at + 1] << 16) |
      (bytes[at + 2] << 8) |
      bytes[at + 3];
  return (width: be32(16), height: be32(20));
}

// ─────────────────────────────────────────────────────────────────────────────
// 文字抄录
// ─────────────────────────────────────────────────────────────────────────────

class _TextRow {
  const _TextRow(this.top, this.left, this.text);

  final double top;
  final double left;
  final String text;
}

Rect? _globalRect(Element element) {
  final render = element.renderObject;
  if (render is! RenderBox || !render.attached || !render.hasSize) return null;
  final origin = render.localToGlobal(Offset.zero);
  return origin & render.size;
}

/// 抄下当前视口内的可见文字（控件树：Text / EditableText / Tooltip / 带语义标签的 Icon），
/// 按从上到下、从左到右排序，每行一条。
List<String> visibleTextLines(WidgetTester tester) {
  final screen = Size(
    tester.view.physicalSize.width / tester.view.devicePixelRatio,
    tester.view.physicalSize.height / tester.view.devicePixelRatio,
  );
  final viewport = Offset.zero & screen;
  final rows = <_TextRow>[];
  final seen = <String>{};
  void add(Element element, String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;
    final rect = _globalRect(element);
    if (rect == null || !rect.overlaps(viewport)) return;
    final key =
        '${rect.top.toStringAsFixed(1)}|${rect.left.toStringAsFixed(1)}|$trimmed';
    if (!seen.add(key)) return;
    rows.add(_TextRow(rect.top, rect.left, trimmed));
  }

  for (final element in find.byType(Text, skipOffstage: true).evaluate()) {
    final widget = element.widget as Text;
    add(element, widget.data ?? widget.textSpan?.toPlainText() ?? '');
  }
  for (final element
      in find.byType(EditableText, skipOffstage: true).evaluate()) {
    final widget = element.widget as EditableText;
    add(element, widget.controller.text);
  }
  for (final element in find.byType(Tooltip, skipOffstage: true).evaluate()) {
    final widget = element.widget as Tooltip;
    add(element, '[提示] ${widget.message}');
  }
  for (final element in find.byType(Icon, skipOffstage: true).evaluate()) {
    final widget = element.widget as Icon;
    final label = widget.semanticLabel;
    if (label != null) add(element, '[图标] $label');
  }
  rows.sort((_TextRow a, _TextRow b) {
    final byTop = a.top.compareTo(b.top);
    return byTop != 0 ? byTop : a.left.compareTo(b.left);
  });
  return <String>[for (final row in rows) row.text];
}

// ─────────────────────────────────────────────────────────────────────────────
// 溢出收集（RenderFlex overflowed）
// ─────────────────────────────────────────────────────────────────────────────

/// 一条溢出记录。
class OverflowRecord {
  /// 构造。
  const OverflowRecord({
    required this.pixels,
    required this.direction,
    required this.message,
    required this.creator,
  });

  /// 溢出像素。
  final double pixels;

  /// 溢出方向（bottom / right / …）。
  final String direction;

  /// 错误原文首行。
  final String message;

  /// 出事的 RenderFlex 的 creator 链（截断）。
  final String creator;

  /// 转 JSON。
  Map<String, Object> toJson() => <String, Object>{
    'pixels': pixels,
    'direction': direction,
    'message': message,
    'creator': creator,
  };
}

final RegExp _overflowPattern = RegExp(
  r'overflowed by ([\d.]+) pixels on the (\w+)',
);

/// 出事的 RenderFlex 的控件链（由内向外，最多 [limit] 层）——定位用。
String _creatorChain(Element element, {int limit = 12}) {
  final names = <String>[element.widget.runtimeType.toString()];
  element.visitAncestorElements((Element ancestor) {
    names.add(ancestor.widget.runtimeType.toString());
    return names.length < limit;
  });
  return names.join(' ← ');
}

/// 把 FlutterError 里的 RenderFlex 溢出挑出来（其余错误原样转给上一个处理器）。
class OverflowCollector {
  OverflowCollector() : _previous = FlutterError.onError;

  final FlutterExceptionHandler? _previous;
  final List<OverflowRecord> records = <OverflowRecord>[];
  final List<String> otherErrors = <String>[];

  /// 装上。
  void install() {
    FlutterError.onError = (FlutterErrorDetails details) {
      final message = details.exceptionAsString();
      final matches = _overflowPattern.allMatches(message);
      if (matches.isEmpty) {
        otherErrors.add(message.split('\n').first);
        _previous?.call(details);
        return;
      }
      // 一次溢出可能同时报两处（"…on the bottom and … on the right"）→ 逐条记。
      final creator = _creatorFrom(details);
      for (final match in matches) {
        records.add(
          OverflowRecord(
            pixels: double.parse(match.group(1)!),
            direction: match.group(2)!,
            message: message.split('\n').first,
            creator: creator,
          ),
        );
      }
    };
  }

  /// 卸下（恢复上一个处理器）。
  void uninstall() {
    FlutterError.onError = _previous;
  }

  /// 从错误详情里抽出出事的控件链（拿不到就返回空串，不影响像素统计）。
  ///
  /// 两条来源都要试：
  ///  · `DiagnosticsDebugCreator` —— 值就是 [DebugCreator]（framework.dart:7397）；
  ///  · `describeForError(...)` 产出的节点 —— 值是出事的 RenderObject。
  static String _creatorFrom(FlutterErrorDetails details) {
    var chain = '';
    try {
      final collector = details.informationCollector;
      final nodes = collector == null
          ? const <DiagnosticsNode>[]
          : collector();
      for (final node in nodes) {
        if (node is! DiagnosticsProperty<Object>) continue;
        final value = node.value;
        if (value is DebugCreator) {
          chain = _creatorChain(value.element);
        } else if (value is RenderObject) {
          final creator = value.debugCreator;
          if (creator is DebugCreator) {
            chain = _creatorChain(creator.element);
          }
        }
        if (chain.isNotEmpty) break;
      }
    } on Object {
      // 定位信息拿不到不影响像素统计。
    }
    return chain.length > 240 ? '${chain.substring(0, 240)}…' : chain;
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// 站点运行器
// ─────────────────────────────────────────────────────────────────────────────

/// 一次截图的产物信息。
class ShotInfo {
  /// 构造。
  const ShotInfo({
    required this.file,
    required this.width,
    required this.height,
    required this.bytes,
    required this.textLines,
  });

  /// 文件名（不带目录）。
  final String file;

  /// 像素宽。
  final int width;

  /// 像素高。
  final int height;

  /// 字节数。
  final int bytes;

  /// 抄录到的可见文字行数。
  final int textLines;

  /// 转 JSON。
  Map<String, Object> toJson() => <String, Object>{
    'file': file,
    'width': width,
    'height': height,
    'bytes': bytes,
    'textLines': textLines,
  };
}

/// 站点清单里的一条。
class StationRecord {
  /// 构造。
  StationRecord(this.id);

  /// 站点 id（= 页面 id 或「页面id-」前缀）。
  final String id;

  /// 站点呈现的状态。
  String state = '';

  /// 浅色产物。
  ShotInfo? light;

  /// 深色产物。
  ShotInfo? dark;

  /// 运行期错误（站点体抛出的异常）。
  final List<String> errors = <String>[];

  /// 转 JSON。
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'state': state,
    'light': light?.toJson(),
    'dark': dark?.toJson(),
    'errors': errors,
  };
}

/// 扫描结果里的一条。
class SweepRecord {
  /// 构造。
  SweepRecord(this.id);

  /// 站点 id。
  final String id;

  /// 该站点期间记录到的溢出。
  final List<OverflowRecord> overflows = <OverflowRecord>[];

  /// 站点体抛出的异常。
  final List<String> errors = <String>[];

  /// 转 JSON。
  Map<String, Object> toJson() => <String, Object>{
    'id': id,
    'overflowCount': overflows.length,
    'maxPixels': overflows.fold<double>(
      0,
      (double m, OverflowRecord r) => r.pixels > m ? r.pixels : m,
    ),
    'overflows': <Map<String, Object>>[
      for (final record in overflows) record.toJson(),
    ],
    'errors': errors,
  };
}

/// 站点落点前的准备（每个主题各调一次）。用于「弹层 / 菜单会冻结展示时的主题」的
/// 场景：切主题后必须关掉再重开，深色截图里才是真的深色弹层。
typedef ArriveCallback = Future<void> Function(AppThemeMode mode);

/// 两阶段（空库 / 铺数据）**共享**的站点账本。
///
/// 为什么要共享：每个阶段都会重新装载应用（新的 [CaptureContext]），若站点
/// 清单挂在 context 上，增量落盘时后一个阶段会覆盖前一个阶段的清单 →
/// 设备中途消失就只剩最后阶段的记录。挂在账本上则两阶段累积落盘。
class CaptureLedger {
  /// 构造。
  CaptureLedger({required this.store, required this.collector});

  /// 输出目录。
  final CaptureStore store;

  /// 溢出收集器（跨阶段共享 → 溢出总数是全程的）。
  final OverflowCollector collector;

  /// 站点清单（按执行顺序，跨阶段累积）。
  final List<StationRecord> stations = <StationRecord>[];

  /// 扫描结果（按执行顺序，跨阶段累积）。
  final List<SweepRecord> sweeps = <SweepRecord>[];

  /// 清单的附加字段（设备信息等）。
  Map<String, Object> extra = <String, Object>{};

  /// 站点清单里按 id 找（找不到就新建）。
  StationRecord station(String id) {
    for (final record in stations) {
      if (record.id == id) return record;
    }
    final record = StationRecord(id);
    stations.add(record);
    return record;
  }

  /// 写出当前累积的清单 + 扫描结果。
  Future<void> flush() async {
    const encoder = JsonEncoder.withIndent('  ');
    await store.writeText(
      'manifest.json',
      encoder.convert(<String, Object>{
        ...extra,
        'stations': <Map<String, Object?>>[
          for (final record in stations) record.toJson(),
        ],
      }),
    );
    await store.writeText(
      'overflow-sweep.json',
      encoder.convert(<String, Object>{
        ...extra,
        'collectorTotal': collector.records.length,
        'overflowCount': collector.records.length,
        'otherErrors': collector.otherErrors,
        'stations': <Map<String, Object>>[
          for (final record in sweeps) record.toJson(),
        ],
      }),
    );
  }
}

/// 站点运行上下文：持有 tester / 容器 / 根 key / 输出目录 / 模式。
class CaptureContext {
  /// 构造。
  CaptureContext({
    required this.tester,
    required this.container,
    required this.rootKey,
    required this.store,
    required this.sweep,
    required this.collector,
    required this.llm,
    required this.seedIds,
    required this.ledger,
  });

  /// WidgetTester。
  final WidgetTester tester;

  /// 根 ProviderScope 的容器（主题 / 对话控制器都从这里拿）。
  final ProviderContainer container;

  /// 根部 RepaintBoundary 的 key。
  final GlobalKey<State<StatefulWidget>> rootKey;

  /// 输出目录。
  final CaptureStore store;

  /// 是否为「320dp + 2.0 倍字号」扫描模式（不截图，只记溢出）。
  final bool sweep;

  /// 溢出收集器。
  final OverflowCollector collector;

  /// 跨阶段共享的站点账本（增量落盘的落点）。
  final CaptureLedger ledger;

  /// 脚本化 LLM（每条消息前追加两段响应：工具轮 + 续轮）。
  final ScriptedLlmClient llm;

  /// 种子 id（空库阶段全为空串）。
  final CaptureSeedIds seedIds;

  /// 站点清单（按执行顺序，跨阶段累积 → 账本）。
  List<StationRecord> get stations => ledger.stations;

  /// 扫描结果（按执行顺序，跨阶段累积 → 账本）。
  List<SweepRecord> get sweeps => ledger.sweeps;

  int _sweepMark = 0;

  /// 根导航器。
  NavigatorState get navigator => todoDeepLinkNavigatorKey.currentState!;

  /// 日志。
  void log(String line) {
    store.log('${sweep ? '[sweep]' : '[shoot]'} $line');
  }

  /// 等到画面稳定（30 秒上限；超时退化为再等 500ms）。
  Future<void> settle() async {
    try {
      await tester.pumpAndSettle(
        const Duration(milliseconds: 100),
        EnginePhase.sendSemanticsUpdate,
        const Duration(seconds: 30),
      );
    } on FlutterError catch (error) {
      log('pumpAndSettle timed out: ${error.message.split('\n').first}');
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  /// 主题切换（**只走应用三档状态机**）。
  Future<void> setTheme(AppThemeMode mode) async {
    if (container.read(appThemeModeProvider) == mode) return;
    await container.read(appThemeModeProvider.notifier).setMode(mode);
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
  }

  /// 回到根路由并关掉所有弹层 / 菜单 / 页面。
  Future<void> resetToRoot() async {
    final nav = navigator;
    if (nav.canPop()) {
      nav.popUntil((Route<dynamic> route) => route.isFirst);
    }
    await settle();
  }

  /// 关掉最上层（弹层 / 菜单 / 页面）。
  Future<void> pop() async {
    if (navigator.canPop()) navigator.pop();
    await settle();
  }

  /// 推一个命名路由。
  Future<void> pushNamed(String route) async {
    unawaited(navigator.pushNamed<void>(route));
    await settle();
  }

  /// 主纵向滚动视图：**视口最长**的纵向 Scrollable。
  ///
  /// 不能取「第一个纵向 Scrollable」—— 输入框（EditableText）内也有一条纵向
  /// Scrollable，且在控件树里排在列表之前（数据中心列表页的搜索框就是这样）。
  ScrollableState? primaryScrollable() {
    ScrollableState? best;
    var bestExtent = 0.0;
    for (final state in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    )) {
      if (state.position.axis != Axis.vertical ||
          !state.position.hasContentDimensions) {
        continue;
      }
      final extent = state.position.viewportDimension;
      if (extent > bestExtent) {
        best = state;
        bestExtent = extent;
      }
    }
    return best;
  }

  /// 主滚动视图的 finder（供 drag / ensureVisible 用）。
  Finder? primaryScrollableFinder() {
    final state = primaryScrollable();
    return state == null ? null : find.byWidget(state.widget);
  }

  /// 等软键盘真正收起（`viewInsets.bottom` 归零；上限 3 秒）。
  ///
  /// 集成测试里输入框走**真实平台通道**（`IntegrationTestWidgetsFlutterBinding`
  /// 不注册 TestTextInput，integration_test.dart:99）→ 聚焦即弹系统输入法；
  /// 截图虽只含 Flutter 图层，但 `resizeToAvoidBottomInset` 会把版面压扁。
  Future<void> waitForKeyboardHidden() async {
    final deadline = DateTime.now().add(const Duration(seconds: 3));
    while (DateTime.now().isBefore(deadline)) {
      final bottom =
          tester.view.viewInsets.bottom / tester.view.devicePixelRatio;
      if (bottom <= 0.5) break;
      await tester.pump(const Duration(milliseconds: 100));
    }
    await settle();
  }

  /// 主滚动视图跳到 offset（夹到范围内）。
  Future<void> jumpTo(double offset) async {
    final state = primaryScrollable();
    if (state == null) return;
    final position = state.position;
    position.jumpTo(offset.clamp(0.0, position.maxScrollExtent));
    await settle();
  }

  /// 主滚动视图滚到底（惰性列表落定后再校一次）。
  Future<void> jumpToBottom() async {
    final state = primaryScrollable();
    if (state == null) return;
    state.position.jumpTo(state.position.maxScrollExtent);
    await settle();
    state.position.jumpTo(state.position.maxScrollExtent);
    await settle();
  }

  /// 滚到 finder 可见（惰性列表也适用）。
  ///
  /// [delta] 的符号只是**首选方向**（正 = 往列表尾部滚）；已贴底时自动改往
  /// 上找，一个方向找完还没出现再反向找一次 —— 「展开字段」「放弃按钮」
  /// 这类目标可能落在当前视口上方。
  Future<void> scrollUntilVisible(Finder finder, {double delta = 300}) async {
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder.first);
      await settle();
      return;
    }
    final state = primaryScrollable();
    final scrollable = primaryScrollableFinder();
    if (state == null || scrollable == null) {
      throw StateError(
        'scrollUntilVisible: no scrollable, finder not found: $finder',
      );
    }
    final position = state.position;
    var direction = delta;
    if (position.pixels >= position.maxScrollExtent - 1) {
      direction = -delta.abs();
    } else if (position.pixels <= position.minScrollExtent + 1) {
      direction = delta.abs();
    }
    Future<bool> sweep(double d) async {
      for (var i = 0; i < 40 && finder.evaluate().isEmpty; i++) {
        await tester.drag(scrollable, Offset(0, -d));
        await settle();
      }
      return finder.evaluate().isNotEmpty;
    }

    var found = await sweep(direction);
    if (!found) found = await sweep(-direction);
    if (!found) {
      throw StateError('scrollUntilVisible: finder not found: $finder');
    }
    await tester.ensureVisible(finder.first);
    await settle();
  }

  /// 横向滚动容器里滚到 finder 可见（chips 行是横向 ListView，屏幕外的
  /// 子项**不会构建**，直接 tap 会 finder 0 个）。
  ///
  /// [within]：目标所在的横向行里的一个**已构建**锚点（页面上有多条横向
  /// chips 行时优先滚这一行）。锚点本身也可能已被滚出构建范围 —— 这时按
  /// 「所有横向 Scrollable 依次尝试」兜底，不会直接抛 No element。
  Future<void> scrollHorizontallyUntilVisible(
    Finder finder, {
    Finder? within,
    double delta = 200,
  }) async {
    if (finder.evaluate().isNotEmpty) {
      await tester.ensureVisible(finder.first);
      await settle();
      return;
    }
    ScrollableState? horizontalFrom(Element element) {
      ScrollableState? found;
      element.visitAncestorElements((Element ancestor) {
        final state = ancestor is StatefulElement ? ancestor.state : null;
        if (state is ScrollableState &&
            state.position.axis == Axis.horizontal) {
          found = state;
          return false;
        }
        return true;
      });
      return found;
    }

    final states = <ScrollableState>[];
    void addRow(ScrollableState? state) {
      if (state != null && !states.contains(state)) states.add(state);
    }

    if (within != null && within.evaluate().isNotEmpty) {
      addRow(horizontalFrom(within.first.evaluate().first));
    }
    for (final state in tester.stateList<ScrollableState>(
      find.byType(Scrollable),
    )) {
      if (state.position.axis == Axis.horizontal &&
          state.position.hasContentDimensions) {
        addRow(state);
      }
    }
    if (states.isEmpty) {
      throw StateError(
        'scrollHorizontallyUntilVisible: no horizontal scrollable, '
        'finder not found: $finder',
      );
    }
    for (final state in states) {
      final row = find.byWidget(state.widget);
      for (var i = 0; i < 12 && finder.evaluate().isEmpty; i++) {
        await tester.drag(row, Offset(-delta, 0));
        await settle();
      }
      if (finder.evaluate().isNotEmpty) {
        await tester.ensureVisible(finder.first);
        await settle();
        return;
      }
    }
    throw StateError(
      'scrollHorizontallyUntilVisible: finder not found: $finder',
    );
  }

  /// 输入文字（不收键盘；要截键盘下的版面时直接用）。
  ///
  /// ⚠️ **不用 `tester.enterText`**：集成测试跑在真机绑定上，`hideKeyboard()`
  ///   取消焦点后输入连接会换新的 client id，而 `TestTextInput` 仍指着旧连接
  ///   → 后续 `enterText` 静默丢弃（实测 2026-12-01：第 2 条消息起输入框仍是
  ///   上一条草稿，发送钮把旧草稿又发了一次；LLM 请求序号全部错位）。
  ///   这里走 `EditableTextState.userUpdateTextEditingValue` —— 与系统输入法
  ///   更新文本同一条路径（会触发 onChanged / 草稿回写），且不依赖输入连接。
  Future<void> type(Finder finder, String text) async {
    await tester.ensureVisible(finder.first);
    await settle();
    final editable = find.descendant(
      of: finder.first,
      matching: find.byType(EditableText),
    );
    if (editable.evaluate().isEmpty) {
      throw StateError('type: no EditableText under $finder');
    }
    final state = tester.state<EditableTextState>(editable.first);
    state.userUpdateTextEditingValue(
      TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      ),
      null,
    );
    await settle();
  }

  /// 取消焦点 → 键盘收起（并等到系统报告的键盘 inset 归零）。
  Future<void> hideKeyboard() async {
    FocusManager.instance.primaryFocus?.unfocus();
    await settle();
    await waitForKeyboardHidden();
  }

  /// 点一下（先滚到可见）。
  Future<void> tap(Finder finder) async {
    if (finder.evaluate().isEmpty) {
      throw StateError('tap: finder not found: $finder');
    }
    await tester.ensureVisible(finder.first);
    await settle();
    await tester.tap(finder.first);
    await settle();
  }

  /// 按文字点。
  Future<void> tapText(String text) => tap(find.text(text));

  /// 等第 [index] 个 LLM 请求真正发出（`ScriptedLlmClient(autoClose: false)` 的流
  /// 要手动灌事件，与 test/chat/chat_widget_test.dart「排队式」用例同一种驱动）。
  Future<StreamController<LlmEvent>> _awaitCall(int index) async {
    final deadline = DateTime.now().add(const Duration(seconds: 15));
    while (llm.controllers.length <= index) {
      if (DateTime.now().isAfter(deadline)) {
        throw StateError(
          'LLM call #$index never arrived (got ${llm.controllers.length})',
        );
      }
      await tester.pump(const Duration(milliseconds: 50));
    }
    return llm.controllers[index];
  }

  /// 给第 [index] 个请求灌事件并收流。
  Future<void> feed(int index, List<LlmEvent> events) async {
    final controller = await _awaitCall(index);
    for (final event in events) {
      controller.add(event);
    }
    await tester.pump(const Duration(milliseconds: 50));
    await controller.close();
    await settle();
    await tester.pump(const Duration(milliseconds: 400));
    await settle();
  }

  /// 在对话输入框打字并发送，**先不灌事件**（请求挂起 → 「正在处理…」；前面还有
  /// 在途请求时 → 「排队中」）。返回这条消息占用的请求序号，稍后用 [feed] 放行。
  /// 不等待请求真正发出——排队中的消息要等前面的放行才会发。
  Future<int> sendHold(String text) async {
    final index = _alloc();
    await type(find.byKey(const Key('chat-input')), text);
    await tap(find.byKey(const Key('chat-send-button')));
    await hideKeyboard();
    return index;
  }

  /// 下一个请求序号。对话是**串行队列**（一条处理完才轮到下一条），所以序号按
  /// 「消息发出顺序 × 每条消息的请求数」预先分配，与请求真正发出的顺序一致。
  int _nextIndex = 0;

  int _alloc() {
    final index = _nextIndex;
    _nextIndex += 1;
    return index;
  }

  /// 在对话输入框打字并发送（走真实输入框 + 发送钮，与 tool_flow_test 同路）。
  ///
  /// [toolResponse] = 第一段（`toolCallEvents(...)` 或纯文本 / 失败事件）；
  /// [continuation] = 工具执行后的续轮文本（默认「记好了」）；第一段不含工具调用时
  /// 没有续轮，此参数忽略。
  Future<void> send(
    String text, {
    required List<LlmEvent> toolResponse,
    List<LlmEvent>? continuation,
  }) async {
    final index = _alloc();
    // 工具轮之后必有续轮请求（tool_flow_test：`llm.callCount == 2`）。
    final continuationIndex =
        toolResponse.any((LlmEvent e) => e is ToolCallStart) ? _alloc() : null;
    await type(find.byKey(const Key('chat-input')), text);
    await tap(find.byKey(const Key('chat-send-button')));
    await hideKeyboard();
    await feed(index, toolResponse);
    if (continuationIndex != null) {
      await feed(
        continuationIndex,
        continuation ?? <LlmEvent>[const TextDelta('记好了'), const Done()],
      );
    }
  }

  /// 站点落点：稳定后浅 / 深各拍一张并抄录文字（扫描模式只记溢出）。
  ///
  /// [arrive]：每个主题落点前各调一次（弹层 / 菜单类站点用它「关掉再重开」）。
  Future<void> station(
    String id, {
    required String state,
    ArriveCallback? arrive,
  }) async {
    await settle();
    final record = _stationRecord(id);
    record.state = state;
    if (sweep) {
      // 扫描也要**真的落点**：弹层 / 菜单站点的溢出只有打开后才可能出现。
      // 不切主题（扫描与主题无关），但 arrive 仍要跑一次。
      if (arrive != null) {
        try {
          await arrive(AppThemeMode.light);
          await settle();
        } on Object catch (error) {
          record.errors.add(
            'sweep-arrive: ${error.toString().split('\n').first}',
          );
          log('sweep station $id arrive failed: $error');
        }
      }
      _recordSweep(id);
      return;
    }
    for (final dark in <bool>[false, true]) {
      final mode = dark ? AppThemeMode.dark : AppThemeMode.light;
      try {
        await setTheme(mode);
        if (arrive != null) await arrive(mode);
        await settle();
        final shot = await _shoot(id, dark: dark);
        if (dark) {
          record.dark = shot;
        } else {
          record.light = shot;
        }
        log(
          'station $id ${dark ? 'dark' : 'light'} ok (${shot.width}x${shot.height}, ${shot.bytes} bytes)',
        );
      } on Object catch (error, stack) {
        record.errors.add(
          'capture(${dark ? 'dark' : 'light'}): ${error.toString().split('\n').first}',
        );
        log(
          'station $id ${dark ? 'dark' : 'light'} capture failed: $error\n$stack',
        );
      }
    }
  }

  /// 站点体执行器：异常记录到站点清单，不中断整轮。
  Future<void> guard(String id, Future<void> Function() body) async {
    final record = _stationRecord(id);
    final sweepsBefore = sweeps.length;
    try {
      await body();
    } on Object catch (error, stack) {
      final message = error is StateError
          ? error.message
          : error.toString().split('\n').first;
      record.errors.add(message);
      log('station $id body failed: $message\n$stack');
      if (sweep && sweeps.length == sweepsBefore) {
        final sweepRecord = SweepRecord(id)
          ..errors.add(message)
          ..overflows.addAll(collector.records.sublist(_sweepMark));
        _sweepMark = collector.records.length;
        sweeps.add(sweepRecord);
      }
      // 复原：关掉可能残留的弹层 / 页面。
      try {
        FocusManager.instance.primaryFocus?.unfocus();
        await resetToRoot();
      } on Object {
        // 忽略复原失败。
      }
    }
    await checkpoint();
  }

  /// 每站完成后把清单落盘（**增量保存**）。
  ///
  /// ⚠️ 为什么必须增量：设备（模拟器）可能在长跑中被宿主 OOM 杀掉
  /// （实测 2026-12-01：拍摄轮跑完、溢出扫描轮跑到一半时设备消失，
  /// `flutter test` 以 "did not complete" 收场）。若只在最后写一次清单，
  /// 设备一死就**全盘皆失**；增量落盘则已完成的站点仍在磁盘上，
  /// 宿主脚本取回时能拿到已完成的部分。
  Future<void> checkpoint() async {
    try {
      await ledger.flush();
    } on Object catch (error) {
      log('checkpoint failed: ${error.toString().split('\n').first}');
    }
  }

  StationRecord _stationRecord(String id) => ledger.station(id);

  void _recordSweep(String id) {
    final record = SweepRecord(id)
      ..overflows.addAll(collector.records.sublist(_sweepMark));
    _sweepMark = collector.records.length;
    sweeps.add(record);
  }

  Future<ShotInfo> _shoot(String id, {required bool dark}) async {
    final png = await captureRoot(rootKey, pixelRatio: 2);
    final size = pngSize(png);
    if (size == null) throw StateError('$id: PNG signature missing');
    final name = dark ? '$id-dark' : id;
    await store.writeBytes('$name.png', png);
    final lines = visibleTextLines(tester);
    await store.writeText('$name.txt', '${lines.join('\n')}\n');
    log(
      'shot $name: ${size.width}x${size.height} ${png.length} bytes, ${lines.length} text lines',
    );
    return ShotInfo(
      file: '$name.png',
      width: size.width,
      height: size.height,
      bytes: png.length,
      textLines: lines.length,
    );
  }

  /// 写出清单 + 溢出扫描结果（宿主脚本据此生成画廊）。
  ///
  /// [extra] 会被记进账本，之后每次 [checkpoint] 复用同一份附加字段。
  Future<void> writeManifest({required Map<String, Object> extra}) async {
    ledger.extra = extra;
    await ledger.flush();
  }
}

/// 应用根部的 overrides（与既有集成测试同一组替身）。
List<Override> captureOverrides({
  required StorageSession session,
  required String? apiKey,
  required ScriptedLlmClient llm,
}) {  return <Override>[
    storageSessionProvider.overrideWithValue(session),
    keyStoreProvider.overrideWithValue(FakeKeyStore(apiKey)),
    llmClientProvider.overrideWithValue(llm),
    asrClientProvider.overrideWithValue(FakeAsrClient(text: '记一笔午餐 35')),
    voiceRecorderProvider.overrideWithValue(
      FakeVoiceRecorder(audio: Uint8List(32)),
    ),
    notifyGatewayProvider.overrideWithValue(
      FakeNotifyGateway(
        permission: NotificationPermissionState.allowed,
        exactAllowed: false,
      ),
    ),
  ];
}

/// 以给定会话 / 密钥 / LLM 脚本装载应用（根部包 RepaintBoundary）。
///
/// [prefs]：本阶段的轻偏好初值（进程内 mock，不碰设备偏好）。
Future<CaptureContext> pumpCaptureApp(
  WidgetTester tester, {
  required CaptureStore store,
  required String? apiKey,
  required bool withData,
  required bool sweep,
  required OverflowCollector collector,
  required CaptureLedger ledger,
  Map<String, Object> prefs = const <String, Object>{},
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{...prefs});
  final raw = FakeRawStore();
  final seed = await buildSeededSession(
    raw,
    withData: withData,
    apiKey: apiKey,
  );
  final llm = ScriptedLlmClient(autoClose: false);
  final rootKey = GlobalKey<State<StatefulWidget>>(
    debugLabel: 'redesign-capture-root',
  );
  // ⚠️ **必须先卸载上一阶段的应用**：同一进程里连续 `pumpWidget` 两次同型树
  //    （ProviderScope → RepaintBoundary → const CcHelperApp）会被 Element
  //    **原地复用** —— 阶段 A 的对话页状态（草稿 / 滚动 / 导航栈）和已缓存
  //    的 provider 值跟着进来，阶段 B 拍到的仍是阶段 A 最后那一帧（实测
  //    2026-12-01：阶段 B 全部站点 PNG md5 与阶段 A 打字态完全相同，文字
  //    抄录仍是「未配置密钥」）。先 pump 空树把旧应用连 ProviderScope 一起
  //    销毁，再挂新树。
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
  await tester.pumpWidget(
    ProviderScope(
      // 每次装载都是全新的元素树（UniqueKey 永不复用），防止跨阶段串状态。
      key: UniqueKey(),
      overrides: captureOverrides(
        session: seed.session,
        apiKey: apiKey,
        llm: llm,
      ),
      child: RepaintBoundary(key: rootKey, child: const CcHelperApp()),
    ),
  );
  final container = ProviderScope.containerOf(
    tester.element(find.byType(CcHelperApp)),
    listen: false,
  );
  final context = CaptureContext(
    tester: tester,
    container: container,
    rootKey: rootKey,
    store: store,
    sweep: sweep,
    collector: collector,
    llm: llm,
    seedIds: seed.ids,
    ledger: ledger,
  );
  // 首帧 + 历史装载 + 前台扫描 + 简报闸落定。
  await context.settle();
  await tester.pump(const Duration(milliseconds: 1200));
  await context.settle();
  return context;
}
