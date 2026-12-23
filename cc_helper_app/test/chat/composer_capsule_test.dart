import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
import 'package:cc_helper_app/chat/prompts.dart';
import 'package:cc_helper_app/chat/widgets/chat_composer.dart';
import 'package:cc_helper_app/chat/widgets/composer_capsule.dart';
import 'package:cc_helper_app/chat/voice_polish_providers.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'voice_fakes.dart';

Widget _host({required double width, required double textScale}) {
  return ProviderScope(
    overrides: [voicePolisherProvider.overrideWithValue(FakeVoicePolisher())],
    child: MaterialApp(
      theme: buildTheme(AppTokens.light),
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
              child: ChatComposer(
                initialText: '',
                voiceAvailability: AgentAvailability.normal,
                voiceRecorder: FakeVoiceRecorder(),
                asrClient: FakeAsrClient(),
                onSend: (String _, DraftOrigin _) {},
                onDraftChanged: (String _, DraftOrigin _) {},
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('320dp 宽与 2× 字号：胶囊无溢出且右缘不超过 320dp', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_host(width: 320, textScale: 2));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final rect = tester.getRect(find.byKey(const Key('chat-capsule')));
    expect(rect.right, lessThanOrEqualTo(320));
    expect(find.byKey(const Key('chat-camera-button')), findsOneWidget);
    expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
  });

  testWidgets('有稿时固定加号右侧显示亮蓝发送钮，320dp 仍无溢出', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(_host(width: 320, textScale: 2));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('chat-input')), '记一笔午餐');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    final attach = tester.getRect(find.byKey(const Key('chat-attach-button')));
    final sendFinder = find.byKey(const Key('chat-send-button'));
    final send = tester.getRect(sendFinder);
    expect(find.byKey(const Key('chat-attach-button')), findsOneWidget);
    expect(send.left, greaterThanOrEqualTo(attach.right));
    expect(send.width, greaterThanOrEqualTo(44));
    expect(send.height, greaterThanOrEqualTo(44));

    final decoration =
        tester
                .widget<Container>(
                  find.descendant(
                    of: sendFinder,
                    matching: find.byType(Container),
                  ),
                )
                .decoration!
            as BoxDecoration;
    expect(decoration.color, AppTokens.light.color('send'));
    expect(decoration.shape, BoxShape.circle);
  });

  testWidgets('曜石灵岛输入壳：card 表面、细描边、轻投影', (tester) async {
    await tester.pumpWidget(_host(width: 360, textScale: 1));
    await tester.pumpAndSettle();

    expect(find.byType(ComposerCapsule), findsOneWidget);
    expect(find.byKey(const Key('chat-capsule')), findsOneWidget);
    // 装饰断言落在真实渲染的 Container 上（不是替身）：改圆角 / 底色 / 投影令牌，
    // 这里必须失败。
    const tokens = AppTokens.light;
    final decoration =
        tester
                .widget<Container>(find.byKey(const Key('chat-capsule')))
                .decoration!
            as BoxDecoration;
    expect(
      decoration.borderRadius,
      BorderRadius.all(tokens.radius('r-composer')),
      reason: '曜石灵岛输入壳圆角取 r-composer',
    );
    expect(decoration.color, tokens.color('card'));
    expect(decoration.border, Border.all(color: tokens.color('line')));
    final capsuleRect = tester.getRect(find.byKey(const Key('chat-capsule')));
    final cameraRect = tester.getRect(
      find.byKey(const Key('chat-camera-button')),
    );
    final attachRect = tester.getRect(
      find.byKey(const Key('chat-attach-button')),
    );
    expect(capsuleRect.height, greaterThanOrEqualTo(58));
    expect(
      capsuleRect.height,
      lessThanOrEqualTo(60),
      reason: '单行胶囊维持原型比例，字体取整允许1-2dp',
    );
    expect(cameraRect.left - capsuleRect.left, 14);
    expect(capsuleRect.right - attachRect.right, 8);
    expect(cameraRect.height, greaterThanOrEqualTo(44));
    expect(attachRect.height, greaterThanOrEqualTo(44));
    expect(decoration.boxShadow, tokens.shadow('sh1'), reason: '输入壳使用轻投影');
  });

  testWidgets('输入区下方常驻免责文案「AI 生成可能有误，注意核实」', (tester) async {
    await tester.pumpWidget(_host(width: 360, textScale: 1));
    await tester.pumpAndSettle();

    // 提案 §5 第 5 条已裁决「添加」；文案唯一来源 ChatCopy.aiDisclaimer。
    expect(find.text(ChatCopy.aiDisclaimer), findsOneWidget);
    expect(find.byKey(const Key('chat-ai-disclaimer')), findsOneWidget);
    // 免责行在胶囊下方（原型 disc 在 composer 之后）。
    expect(
      tester.getTopLeft(find.byKey(const Key('chat-ai-disclaimer'))).dy,
      greaterThanOrEqualTo(
        tester.getBottomLeft(find.byKey(const Key('chat-capsule'))).dy,
      ),
    );
  });
}
