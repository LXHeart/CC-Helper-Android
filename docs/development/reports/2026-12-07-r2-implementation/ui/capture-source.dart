import 'dart:io';
import 'dart:ui' as ui;
import 'package:cc_helper_app/agent/domain_models.dart';
import 'package:cc_helper_app/data_center/data_center_controller.dart';
import 'package:cc_helper_app/data_center/data_center_models.dart';
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cc_helper_app/data_center/module_list_page.dart';
void main(){
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(()async{
    final bytes=File('/System/Library/Fonts/Hiragino Sans GB.ttc').readAsBytesSync();
    for(final family in ['Inter','Roboto','PingFang SC','Ahem']){
      await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();
    }
  });
  final records=<LedgerRecord>[
    for(final row in [
      ['a','2026-12-07',2850,'food','餐饮','午餐'],
      ['b','2026-12-06',12000,'transport','交通','交通卡充值'],
      ['c','2026-12-05',800000,'salary','工资','工资'],
      ['d','2026-12-04',35900,'shopping','购物','生活用品'],
      ['e','2026-11-30',65000,'shopping','购物','冬季外套'],
      ['f','2026-11-28',4900,'food','餐饮','晚餐'],
    ]) LedgerRecord(id:row[0] as String,dateKey:row[1] as String,amountCents:row[2] as int,categoryId:row[3] as String,categoryName:row[4] as String,note:row[5] as String,direction:row[3]=='salary'?LedgerDirection.income:LedgerDirection.out),
  ];
  for(final variant in ['actual-light','actual-dark','actual-large']){
    testWidgets('capture $variant',(tester) async {
      tester.view.physicalSize=variant=='actual-large'?const Size(320,720):const Size(390,844);tester.view.devicePixelRatio=1;
      addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
      final key=GlobalKey();final theme=buildTheme(variant=='actual-dark'?AppTokens.dark:AppTokens.light);
      await tester.pumpWidget(ProviderScope(overrides:[ledgerListProvider.overrideWith((ref)async=>DataCenterRead.data(LedgerListData(records:records,months:['2026-12','2026-11'])))],child:RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:theme.copyWith(textTheme:theme.textTheme.apply(fontFamily:'Inter'),primaryTextTheme:theme.primaryTextTheme.apply(fontFamily:'Inter'),filledButtonTheme:FilledButtonThemeData(style:theme.filledButtonTheme.style!.copyWith(textStyle:WidgetStateProperty.all(const TextStyle(fontFamily:'Inter',fontSize:15,fontWeight:FontWeight.w600))))),builder:(context,child)=>MediaQuery(data:MediaQuery.of(context).copyWith(textScaler:TextScaler.linear(variant=='actual-large'?2:1)),child:child!),home:const ModuleListPage(module:DataCenterModule.ledger)))));
      await tester.pumpAndSettle();expect(tester.takeException(),isNull);
      final boundary=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(()async{
        final image=await boundary.toImage(pixelRatio:2);final bytes=await image.toByteData(format:ui.ImageByteFormat.png);
        await File('/Users/LXH/claude/CC-Helper-Android/docs/development/reports/2026-12-07-r2-implementation/ui/ledger-$variant.png').writeAsBytes(bytes!.buffer.asUint8List());image.dispose();
      });
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
