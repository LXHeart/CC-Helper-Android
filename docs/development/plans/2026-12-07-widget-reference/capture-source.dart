import 'dart:io';
import 'dart:ui' as ui;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Static proposals. Native widgets, business commands and configuration are not implemented here.
const output='/Users/LXH/claude/CC-Helper-Android/docs/development/plans/2026-12-07-widget-reference';
var t=AppTokens.light;
TextStyle ts(double size,{bool bold=false,String color='text'})=>TextStyle(fontFamily:'Inter',fontSize:size,fontWeight:bold?FontWeight.w600:FontWeight.w400,color:t.color(color),height:1.35);
Widget txt(String s,{double size=14,bool bold=false,String color='text'})=>Text(s,style:ts(size,bold:bold,color:color));
Widget gap(double n)=>SizedBox(height:n);
Widget icon(String s,{double size=20,String color='text'})=>LineIcon(s,size:size,color:t.color(color));
Widget card(Widget child,{double? height})=>Container(height:height,padding:const EdgeInsets.all(16),decoration:BoxDecoration(color:t.color('card'),borderRadius:BorderRadius.all(t.radius('r-xl'))),child:child);
Widget title(String name,String glyph,{String? right})=>Row(children:[icon(glyph),const SizedBox(width:8),Expanded(child:txt(name,size:16,bold:true)),if(right!=null)txt(right,size:12,color:'sub')]);
Widget button(String text,{bool filled=false})=>Container(height:40,alignment:Alignment.center,decoration:BoxDecoration(color:t.color(filled?'blue':'blue-bg'),borderRadius:BorderRadius.all(t.radius('r-xs'))),child:txt(text,size:14,bold:true,color:filled?'chart-text':'blue-d'));
Widget task(String name,String sub,String glyph,bool completable)=>Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Row(children:[(completable?Container(width:20,height:20,decoration:BoxDecoration(border:Border.all(color:t.color('text'),width:1.7),borderRadius:BorderRadius.circular(5))):icon(glyph,size:21)),const SizedBox(width:10),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[txt(name,size:16,bold:true),gap(2),txt(sub,size:12,color:'sub')])),const SizedBox(width:8),txt(completable?'完成':'查看',size:14,color:'blue-d')]));
List<Widget> taskRows()=>[task('取快递','待办 · 今天 16:00','todo',true),Divider(height:1,color:t.color('line')),task('牛奶','物品 · 今天到期','box',false)];
Widget habit({bool embedded=false})=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[title('阅读','check'),gap(12),txt('今天未打卡',size:14,bold:true),gap(4),txt('截至昨日连续 4 天',size:11,color:'sub'),const Spacer(),button('打卡',filled:true)]);
Widget ledger()=>Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[title('支出','yen'),gap(9),txt('今天',size:12,color:'sub'),txt('¥36.00',size:25,bold:true),gap(5),txt('本月 ¥386.00',size:12,color:'sub'),const Spacer(),Align(alignment:Alignment.centerLeft,child:txt('查看本月明细',size:12,color:'blue-d'))]);
Widget shortcut()=>card(Row(mainAxisAlignment:MainAxisAlignment.spaceAround,children:[for(final pair in [('yen','记账'),('todo','待办'),('note','笔记'),('filter','工具')])Column(mainAxisSize:MainAxisSize.min,children:[icon(pair.$1,size:23,color:'blue-d'),gap(6),txt(pair.$2,size:13)])]),height:88);
Widget design(bool modular,bool dark){t=dark?AppTokens.dark:AppTokens.light;return Scaffold(backgroundColor:t.color('bg'),body:Padding(padding:const EdgeInsets.fromLTRB(16,24,16,20),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[txt('12月7日 · 周一',size:23,bold:true),gap(5),txt('桌面排布示意 · 所有内容均为示例',size:12,color:'sub'),gap(24),
if(modular)...[
card(Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[title('日常安排','calendar',right:'今天 · 3 项'),gap(7),...taskRows(),const Spacer(),txt('还有阅读待打卡 · 查看全部',size:12,color:'blue-d')]),height:216),gap(12),
Row(children:[Expanded(child:card(habit(),height:184)),const SizedBox(width:12),Expanded(child:card(ledger(),height:184))]),
]else...[
card(Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:[title('日常概览','calendar',right:'今天 · 3 项'),gap(7),...taskRows(),gap(10),txt('查看全部安排',size:12,color:'blue-d'),gap(15),Divider(height:1,color:t.color('line')),gap(16),Expanded(child:Row(crossAxisAlignment:CrossAxisAlignment.stretch,children:[Expanded(child:habit(embedded:true)),Container(width:1,margin:const EdgeInsets.symmetric(horizontal:14),color:t.color('line')),Expanded(child:ledger())]))]),height:412)
],gap(12),shortcut(),gap(20),txt(modular?'分开添加 · 各自配置 · 任意摆放':'一张概览 · 集中查看 · 统一配置',size:15,bold:true),gap(7),txt('两版功能与示例数据相同；尺寸为目标格数。\n日常安排仍可按日期混排或按模块分组。',size:12,color:'sub'),const Spacer(),txt('设计方案，尚未实现为 Android 桌面组件',size:11,color:'sub')])));}
void main(){TestWidgetsFlutterBinding.ensureInitialized();setUpAll(()async{final bytes=File('/System/Library/Fonts/Hiragino Sans GB.ttc').readAsBytesSync();for(final family in ['Inter','Roboto','Ahem']){await(FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();}await(FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync())))).load();});
for(final name in ['modular-light','combined-light','modular-dark','combined-dark']){testWidgets('capture $name',(tester)async{tester.view.physicalSize=const Size(390,780);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);final key=GlobalKey();final page=design(name.startsWith('modular'),name.endsWith('dark'));final theme=buildTheme(t);await tester.pumpWidget(RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:theme.copyWith(textTheme:theme.textTheme.apply(fontFamily:'Inter')),home:page)));await tester.pumpAndSettle();expect(tester.takeException(),isNull);await tester.runAsync(()async{final b=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;final im=await b.toImage(pixelRatio:2);final data=await im.toByteData(format:ui.ImageByteFormat.png);await File('$output/$name.png').writeAsBytes(data!.buffer.asUint8List());im.dispose();});await tester.pumpWidget(const SizedBox.shrink());});}}
