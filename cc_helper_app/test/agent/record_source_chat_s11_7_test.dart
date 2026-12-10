// ============================================================================
// test/agent/record_source_chat_s11_7_test.dart —— 录入来源第三值 `chat`
// （S11-7 · AD-039①）
// ----------------------------------------------------------------------------
// 依据：docs/android/history/decisions.md AD-039①（修订 agent-tools §8
//       「写侧首期仅 manual/voice」）。
//
// 【覆盖】
//   ① 各域来源白名单放行 `chat`（todo / ledger / weight 的 L1 归一化 +
//     notes 命令层归一化），集外仍收敛 manual（旧数据兼容不变）；
//   ② 旧备份（只含 manual / voice）导入 → 照常读入、来源如实展示
//     （存量不迁移）；新导出 → 再导入往返无损（chat 原样保留）；
//   ③ 详情页「来源」标签三态（手动 / 语音 / 对话）+ 笔记列表徽标；
//   ④ 接线：打字对话轮（send 默认）→ ctx.source=chat 落库；语音轮
//     （source: voice）→ 仍记 voice（AD-011 口径不回退）。
//
// 【兼容性说明】备份「导入」= 把备份携带的信封 JSON 写回存储键
//   （main / todo / notes 三键），再经真实读路径（StorageSession.load →
//   各持久仓储 / NotesStore.loadState）读出——导入面没有任何 source 校验，
//   兼容性完全由读侧归一化决定，故按键还原即等价于导入。
// ============================================================================

import 'dart:convert';

import 'package:cc_helper_app/agent/commands/notes_commands.dart';
import 'package:cc_helper_app/agent/data_repositories.dart';
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/agent/in_memory_data.dart';
import 'package:cc_helper_app/agent/kit_service.dart';
import 'package:cc_helper_app/agent/persisted_data.dart';
import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:cc_helper_app/core_logic/core/core.dart' show setDB;
import 'package:cc_helper_app/core_logic/ledger/ledger.dart';
import 'package:cc_helper_app/core_logic/todo/todo.dart';
import 'package:cc_helper_app/core_logic/weight/weight.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/data_center/module_detail_page.dart';
import 'package:cc_helper_app/storage/envelope.dart';
import 'package:cc_helper_app/storage/queue.dart';
import 'package:cc_helper_app/storage/storage_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_raw_store.dart';
import '../support/mocks.dart';

/// 主信封键（与 `StorageKeys.main` 同值；直写字面量便于构造「旧备份」）。
const String kMainKey = 'shelf-life-manager-v1';

/// 让事件循环把挂起的微任务跑完（控制器内部有 `unawaited` 的异步路径）。
Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// 在给定内存盘上装配真实会话 + 持久仓储（与 persisted_data_test 同构）。
Future<(StorageService, StorageSession, ToolServices)> _sessionOver(
  FakeRawStore store,
) async {
  setDB(null);
  final queue = SerialWriteQueue();
  final service = StorageService(
    rawStore: store,
    todoStore: TodoStore(rawStore: store, queue: queue),
    queue: queue,
  );
  final session = StorageSession(service);
  await session.load();
  final services = buildPersistedToolServices(session: session);
  return (service, session, services);
}

void main() {
  group('① 来源归一化白名单 · 三值（AD-039①）', () {
    test('todo：todoNormalizeSource 放行 chat / voice / manual，集外收敛 manual', () {
      expect(todoNormalizeSource('chat'), todoSourceChat);
      expect(todoNormalizeSource('voice'), todoSourceVoice);
      expect(todoNormalizeSource('manual'), todoSourceManual);
      // 旧数据兼容：集外 / 空 / null 仍收敛 manual（行为不变）。
      expect(todoNormalizeSource('weird'), todoSourceManual);
      expect(todoNormalizeSource(''), todoSourceManual);
      expect(todoNormalizeSource(null), todoSourceManual);
    });

    test('ledger：ledgerMakeEntry 放行 chat（voice / image 原样，集外收敛 manual；白名单在 make 而非 validate）', () {
      Map<String, dynamic> build(String source) =>
          ledgerMakeEntry(<String, dynamic>{
            'type': 'expense',
            'amountFen': 1200,
            'date': '2026-11-28',
            'note': '',
            'categoryId': 'food',
            'source': source,
          })!;

      expect(build('chat')['source'], ledgerSourceChat);
      expect(build('voice')['source'], ledgerSourceVoice);
      expect(build('image')['source'], ledgerSourceImage);
      expect(build('weird')['source'], ledgerSourceManual);
      // 旧数据无 source 字段 → manual（行为不变）。
      expect(
        ledgerMakeEntry(<String, dynamic>{
          'type': 'expense',
          'amountFen': 1200,
          'date': '2026-11-28',
        })!['source'],
        ledgerSourceManual,
      );
    });

    test('weight：weightMakeRecord 放行 chat（voice 原样，集外收敛 manual）', () {
      Map<String, dynamic> make(String source) =>
          weightMakeRecord(<String, dynamic>{
            'text': '70.5',
            'unit': 'kg',
            'date': '2026-11-28',
            'today': '2026-11-28',
            'note': '',
            'source': source,
          });

      expect(make('chat')['ok'], isTrue);
      expect((make('chat')['record']! as Map)['source'], weightSourceChat);
      expect((make('voice')['record']! as Map)['source'], weightSourceVoice);
      expect((make('weird')['record']! as Map)['source'], weightSourceManual);
    });

    test('notes：命令层归一化放行 chat（voice 原样，缺省 / 集外收敛 manual）', () async {
      Future<String> sourceOf(String? source) async {
        final commands = NotesCommands(NotesStore(rawStore: FakeRawStore()));
        final outcome = source == null
            ? await commands.add(body: '哨兵正文')
            : await commands.add(body: '哨兵正文', source: source);
        expect(outcome.ok, isTrue, reason: 'source=$source 应正常落库');
        return ((outcome.data! as Map<String, dynamic>)['note']
                as Map<String, dynamic>)['source']
            as String;
      }

      expect(await sourceOf('chat'), 'chat');
      expect(await sourceOf('voice'), 'voice');
      expect(await sourceOf(null), 'manual');
      expect(await sourceOf('weird'), 'manual');
    });
  });

  group('② 旧备份导入 / 新导出往返（persisted · AD-039① 兼容）', () {
    test('旧备份（只含 manual / voice）导入 → 照常读入，来源如实展示（存量不迁移）', () async {
      // 一份「chat 之前」的备份恢复到盘上的形态：主信封（账目 voice + manual、
      // 体重 voice）+ 待办信封（v1 形状 voice 任务）+ 笔记信封（voice 笔记）。
      final store = FakeRawStore(<String, Object>{
        kMainKey: jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'items': <dynamic>[],
          'weights': <dynamic>[
            <String, dynamic>{
              'id': 'w_old_1',
              'weightG': 70500,
              'unit': 'kg',
              'date': '2026-11-20',
              'note': '',
              'source': 'voice',
              'edited': false,
              'createdAt': 1700000000000,
            },
          ],
          'ledgerEntries': <dynamic>[
            <String, dynamic>{
              'id': 'led_old_1',
              'type': 'expense',
              'amountFen': 1200,
              'categoryId': 'food',
              'date': '2026-11-20',
              'note': '',
              'source': 'voice',
              'edited': false,
              'rawText': '',
              'createdAt': 1700000000000,
            },
            <String, dynamic>{
              'id': 'led_old_2',
              'type': 'expense',
              'amountFen': 3500,
              'categoryId': 'food',
              'date': '2026-11-21',
              'note': '',
              'source': 'manual',
              'edited': false,
              'rawText': '',
              'createdAt': 1700000001000,
            },
          ],
        }),
        TodoStore.todoKey: jsonEncode(<String, dynamic>{
          'version': 1,
          'updatedAt': 0,
          'tasks': <dynamic>[
            <String, dynamic>{
              'id': 't_old_1',
              'title': '取快递',
              'dueISO': '2030-06-20',
              'repeat': 'none',
              'note': '',
              'source': 'voice',
              'done': false,
              'doneAt': null,
              'createdAt': 1700000000000,
            },
          ],
        }),
        StorageKeys.notes: jsonEncode(<String, dynamic>{
          'version': 1,
          'updatedAt': 0,
          'notes': <dynamic>[
            <String, dynamic>{
              'id': 'n_old_1',
              'title': null,
              'body': 'SENB-旧备份哨兵正文',
              'createdAt': 1700000000000,
              'updatedAt': 1700000000000,
              'source': 'voice',
            },
          ],
        }),
      });
      final (_, _, services) = await _sessionOver(store);

      // 账目：voice / manual 原样（不迁移、不收敛）。
      // ⚠️ 列表按日期**降序**（led_old_2 在前）→ 按 id 取，不依赖顺序。
      final ledger = await services.ledger.list();
      expect(ledger, hasLength(2));
      final sourceById = <String, RecordSource>{
        for (final LedgerRecord r in ledger) r.id: r.source,
      };
      expect(sourceById['led_old_1'], RecordSource.voice);
      expect(sourceById['led_old_2'], RecordSource.manual);

      // 体重：voice 原样。
      final weights = await services.weight.list();
      expect(weights, hasLength(1));
      expect(weights.first.source, RecordSource.voice);

      // 待办：voice 原样（读侧 todoNormalizeSource 放行集）。
      final todos = await services.todo.list();
      expect(todos, hasLength(1));
      expect(todos.first.source, RecordSource.voice);

      // 笔记：voice 原样。
      final notes = await NotesStore(rawStore: store).loadState();
      expect(notes.state, 'ok');
      expect(notes.notes, hasLength(1));
      expect(notes.notes.first.source, 'voice');
    });

    test('新导出 → 再导入往返无损：chat 原样保留，manual / voice 不受影响', () async {
      // ① 写入三域 + chat 笔记（同一内存盘）。
      final writeStore = FakeRawStore();
      final (service, _, services) = await _sessionOver(writeStore);
      await services.ledger.add(
        const LedgerRecord(
          id: '',
          amountCents: 4500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-28',
          source: RecordSource.chat,
        ),
      );
      await services.ledger.add(
        const LedgerRecord(
          id: '',
          amountCents: 1200,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-28',
          source: RecordSource.voice,
        ),
      );
      await services.todo.add(
        const TodoRecord(id: '', title: '对话建的待办', source: RecordSource.chat),
      );
      await services.weight.add(
        const WeightEntry(
          id: '',
          grams: 68000,
          dateKey: '2026-11-28',
          source: RecordSource.chat,
        ),
      );
      final noteOutcome = await NotesCommands(
        NotesStore(rawStore: writeStore, queue: service.queue),
      ).add(body: 'SENB-对话轮笔记哨兵', source: 'chat');
      expect(noteOutcome.ok, isTrue);

      // ② 真实导出（16 键备份本体；不含密钥，含对话历史 · P0-5）。
      final backup = await service.exportBackup();
      expect(backup.ok, isTrue, reason: backup.reason);
      final payload = jsonDecode(backup.json!) as Map<String, dynamic>;

      // ③ 「导入」= 把备份携带的信封写回新盘的三键（见文件头兼容性说明），
      //    再经真实读路径读出。
      final restoredStore = FakeRawStore(<String, Object>{
        kMainKey: jsonEncode(payload),
        TodoStore.todoKey: jsonEncode(payload['todo']),
        StorageKeys.notes: jsonEncode(payload['notes']),
      });
      final (_, _, reloaded) = await _sessionOver(restoredStore);

      // 账目：chat / voice 都原样（往返无损）。
      final ledger = await reloaded.ledger.list();
      expect(ledger.map((LedgerRecord r) => r.source).toSet(), <RecordSource>{
        RecordSource.chat,
        RecordSource.voice,
      });

      // 待办：chat 原样。
      final todos = await reloaded.todo.list();
      expect(todos, hasLength(1));
      expect(todos.first.source, RecordSource.chat);

      // 体重：chat 原样。
      final weights = await reloaded.weight.list();
      expect(weights, hasLength(1));
      expect(weights.first.source, RecordSource.chat);

      // 笔记：chat 原样。
      final notes = await NotesStore(rawStore: restoredStore).loadState();
      expect(notes.state, 'ok');
      expect(notes.notes.first.source, 'chat');
    });
  });

  group('③ 详情页「来源」标签三态（AD-039①：chat → 对话）', () {
    testWidgets('账目详情：chat → 对话', (tester) async {
      final (_, session, services) = await _sessionOver(FakeRawStore());
      // add 会归一化并重新生成 id，页面按返回值回读真实 id（探针实证：传入 id 不保真）。
      final chatRec = await services.ledger.add(
        const LedgerRecord(
          id: 'led_chat',
          amountCents: 3500,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-28',
          source: RecordSource.chat,
        ),
      );
      await _pumpDetail(tester, session, DataCenterModule.ledger, chatRec.id);
      await _scrollDetailTo(tester, find.text('对话'));
      expect(find.text('来源'), findsOneWidget);
      expect(find.text('对话'), findsOneWidget);
    });

    testWidgets('账目详情：voice → 语音；manual → 手动（旧口径不回退）', (tester) async {
      final (_, session, services) = await _sessionOver(FakeRawStore());
      final voiceRec = await services.ledger.add(
        const LedgerRecord(
          id: 'led_voice',
          amountCents: 1200,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-28',
          source: RecordSource.voice,
        ),
      );
      final manualRec = await services.ledger.add(
        const LedgerRecord(
          id: 'led_manual',
          amountCents: 900,
          direction: LedgerDirection.out,
          categoryId: 'food',
          categoryName: '餐饮',
          dateKey: '2026-11-28',
          source: RecordSource.manual,
        ),
      );
      await _pumpDetail(tester, session, DataCenterModule.ledger, voiceRec.id);
      await _scrollDetailTo(tester, find.text('语音'));
      expect(find.text('语音'), findsOneWidget);
      await _pumpDetail(tester, session, DataCenterModule.ledger, manualRec.id);
      await _scrollDetailTo(tester, find.text('手动'));
      expect(find.text('手动'), findsOneWidget);
    });

    testWidgets('笔记详情：chat（String source）→ 对话', (tester) async {
      final store = FakeRawStore(<String, Object>{
        StorageKeys.notes: jsonEncode(<String, dynamic>{
          'version': 1,
          'updatedAt': 0,
          'notes': <dynamic>[
            <String, dynamic>{
              'id': 'n_chat',
              'title': null,
              'body': 'SENB-对话笔记哨兵',
              'createdAt': 1700000000000,
              'updatedAt': 1700000000000,
              'source': 'chat',
            },
          ],
        }),
        kMainKey: jsonEncode(<String, dynamic>{
          'schemaVersion': 5,
          'items': <dynamic>[],
        }),
      });
      final (_, session, _) = await _sessionOver(store);
      // 先走一次真实读路径，确认盘上 chat 笔记可读（NotesStore 不收敛它）。
      final notes = await NotesStore(rawStore: store).loadState();
      expect(notes.notes.first.source, 'chat');
      await _pumpDetail(tester, session, DataCenterModule.notes, 'n_chat');
      // 正确性审 F-03 修复后：statusLabel 徽标 + 「来源」行各一处「对话」。
      expect(find.text('对话'), findsNWidgets(2));
    });

    test('笔记列表副行来源标签：chat → 对话（与详情同口径）', () {
      const note = Note(
        id: 'n1',
        body: '正文',
        createdAt: 0,
        updatedAt: 0,
        source: 'chat',
      );
      // ⚠️ 方向 C：来源并入副行「来源 对话」（dc-list-notes 镜头），
      //   右值不再出来源 → 旧行值徽标断言随镜头改写（dc_restyle_test 同口径）。
      expect(noteRow(note).value, isNull);
      expect(noteRow(note).subtitle, contains(' · 来源 对话'));
      expect(
        noteRow(
          const Note(
            id: 'n2',
            body: '正文',
            createdAt: 0,
            updatedAt: 0,
            source: 'voice',
          ),
        ).subtitle,
        contains(' · 来源 语音'),
      );
      expect(
        noteRow(
          const Note(
            id: 'n3',
            body: '正文',
            createdAt: 0,
            updatedAt: 0,
            source: 'manual',
          ),
        ).subtitle,
        isNot(contains('来源')),
      );
    });
  });

  group('④ 接线：打字轮 = chat / 语音轮 = voice（AD-039① / AD-011）', () {
    /// 规则模式容器（零网络；与 voice_composer_widget_test 复验用例同构）。
    ProviderContainer ruleModeContainer(ToolServices services) {
      final container = ProviderContainer(
        overrides: [
          keyStoreProvider.overrideWithValue(FakeKeyStore(null)),
          toolServicesProvider.overrideWithValue(services),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('打字轮：send 默认（chat_page 打字路径不传 source）→ 条目与落库均 chat', () async {
      final ledger = InMemoryLedgerRepository();
      final container = ruleModeContainer(
        ToolServices(
          ledger: ledger,
          expiry: InMemoryExpiryRepository(),
          todo: InMemoryTodoRepository(),
          weight: InMemoryWeightRepository(),
          kit: const TransitionalKitService(),
        ),
      );

      final controller = container.read(chatControllerProvider.notifier);
      controller.send('记午饭 25 打车 15');
      await _settle();

      // 消息条目来源 = chat（chat_state 层）。
      final entries = container.read(chatControllerProvider).entries;
      expect(
        entries.first.source,
        RecordSource.chat,
        reason: '打字对话轮条目记 chat（AD-039①）',
      );
      // 规则路径 ctx.source 链路：落库的账目 = chat。
      final records = await ledger.list();
      expect(records, hasLength(1));
      expect(records.first.source, RecordSource.chat);
    });

    test('语音轮：send(source: voice) → 落库仍 voice（AD-011 不回退）', () async {
      final ledger = InMemoryLedgerRepository();
      final container = ruleModeContainer(
        ToolServices(
          ledger: ledger,
          expiry: InMemoryExpiryRepository(),
          todo: InMemoryTodoRepository(),
          weight: InMemoryWeightRepository(),
          kit: const TransitionalKitService(),
        ),
      );

      final controller = container.read(chatControllerProvider.notifier);
      controller.send('记午饭 20 打车 15', source: RecordSource.voice);
      await _settle();

      final entries = container.read(chatControllerProvider).entries;
      expect(entries.first.source, RecordSource.voice);
      final records = await ledger.list();
      expect(records.first.source, RecordSource.voice);
    });
  });
}

/// 泵一个模块详情页（与 todo_detail_pending_test 同构的注入面）。
///
/// ⚠️ 放大表面（字段列表较长，「来源」行在列表尾部；避免滚动依赖）。
Future<void> _pumpDetail(
  WidgetTester tester,
  StorageSession session,
  DataCenterModule module,
  String id,
) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [storageSessionProvider.overrideWithValue(session)],
      child: MaterialApp(
        home: ModuleDetailPage(module: module, id: id),
      ),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 50));
  await tester.pumpAndSettle();
}

/// 详情列表懒建：把目标行滚进视口（与既有详情测试同口径）。
Future<void> _scrollDetailTo(WidgetTester tester, Finder finder) async {
  final listFinder = find
      .descendant(
        of: find.byType(ModuleDetailPage),
        matching: find.byType(Scrollable),
      )
      .first;
  await tester.scrollUntilVisible(finder, 200, scrollable: listFinder);
  await tester.pumpAndSettle();
}
