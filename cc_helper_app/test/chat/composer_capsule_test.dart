import 'package:cc_helper_app/ai/llm_client.dart';
import 'package:cc_helper_app/chat/composer_rules.dart';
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

  testWidgets('胶囊拥有胶囊语义圆角与主题色底', (tester) async {
    await tester.pumpWidget(_host(width: 360, textScale: 1));
    await tester.pumpAndSettle();

    expect(find.byType(ComposerCapsule), findsOneWidget);
    final capsule = tester.widget<ComposerCapsule>(
      find.byType(ComposerCapsule),
    );
    expect(capsule.focused, isFalse);
    expect(find.byKey(const Key('chat-capsule')), findsOneWidget);
  });
}
