import 'dart:io';
import 'dart:ui' as ui;
import 'package:cc_helper_app/theme/app_theme.dart';
import 'package:cc_helper_app/tokens/app_tokens.dart';
import 'package:cc_helper_app/widgets/line_icons.dart';
import 'package:cc_helper_app/data_center/habit_calendar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// Static design prototypes, not production implementation or phone evidence.
const output = '/Users/LXH/claude/CC-Helper-Android/docs/development/plans/2026-12-07-cross-app-preview';
final t = AppTokens.light;
TextStyle ts(double size, {bool bold = false, String color = 'text'}) => TextStyle(fontFamily:'Inter',fontSize:size,fontWeight:bold ? FontWeight.w600 : FontWeight.w400,color:t.color(color),height:1.4);
Widget label(String text, {double size=14,bool bold=false,String color='sub'}) => Text(text,style:ts(size,bold:bold,color:color));
Widget gap(double n)=>SizedBox(height:n);
Widget card(List<Widget> children,{double padding=16}) => Container(padding:EdgeInsets.all(padding),decoration:BoxDecoration(color:t.color('card'),borderRadius:BorderRadius.all(t.radius('r-xl'))),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:children));
Widget section(String title, {String? count}) => Padding(padding:const EdgeInsets.fromLTRB(4,22,4,8),child:Row(children:[Expanded(child:label(title,bold:true)),if(count!=null)label(count)]));
Widget chip(String text,bool selected)=>Container(padding:const EdgeInsets.symmetric(horizontal:17,vertical:10),decoration:BoxDecoration(color:t.color(selected?'blue':'card'),borderRadius:BorderRadius.all(t.radius('r-pill'))),child:label(text,size:15,bold:true,color:selected?'chart-text':'text-2'));
Widget action(String text)=>Container(constraints:const BoxConstraints(minHeight:44),alignment:Alignment.center,padding:const EdgeInsets.symmetric(horizontal:8),child:label(text,size:14,bold:true,color:'blue-d'));
Widget item(String icon,String title,String subtitle,String verb,{bool divider=false})=>Column(children:[if(divider)Padding(padding:const EdgeInsets.only(left:38),child:Divider(height:1,color:t.color('line'))),Padding(padding:const EdgeInsets.symmetric(vertical:13),child:Row(children:[(icon=='todo' ? Container(width:22,height:22,decoration:BoxDecoration(border:Border.all(color:t.color('text'),width:1.8),borderRadius:BorderRadius.circular(5))) : LineIcon(icon,size:22,color:t.color('text'))),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[label(title,size:17,bold:true,color:'text'),gap(3),label(subtitle,size:14)])),const SizedBox(width:4),verb.isEmpty?LineIcon('chev',size:17,color:t.color('faint')):action(verb)]))]);
Widget shell(String title,List<Widget> children,{String? right})=>Scaffold(backgroundColor:t.color('bg'),body:Column(children:[Padding(padding:const EdgeInsets.fromLTRB(23,14,23,8),child:Row(children:[label('9:41',size:13,bold:true,color:'text'),const Spacer(),label('预览 · 示例数据',size:11)])),Padding(padding:const EdgeInsets.symmetric(horizontal:16,vertical:8),child:Row(children:[Container(width:44,height:44,decoration:BoxDecoration(color:t.color('card'),shape:BoxShape.circle),child:LineIcon('back',size:22,color:t.color('text'))),Expanded(child:Center(child:label(title,size:18,bold:true,color:'text'))),right==null?const SizedBox(width:44):action(right)])),Expanded(child:SingleChildScrollView(padding:const EdgeInsets.fromLTRB(16,12,16,24),child:Column(crossAxisAlignment:CrossAxisAlignment.stretch,children:children))),Padding(padding:const EdgeInsets.symmetric(vertical:10),child:Container(height:4,width:110,decoration:BoxDecoration(color:t.color('text'),borderRadius:BorderRadius.circular(4))))]));

Widget schedule(bool byDate)=>shell('日常安排',[
 Row(children:[chip('今天',false),const SizedBox(width:8),chip('未来7天',true),const SizedBox(width:8),chip('未定日期',false)]),gap(20),
 label('12月8日—14日',size:17,bold:true,color:'text'),gap(4),label('4 项待处理 · 2 项待办 · 2 件物品'),
 if(byDate)...[
  section('明天 · 12月8日',count:'2 项'),card([item('todo','取快递','待办 · 18:00','完成'),item('box','牛奶','物品 · 当天到期','查看',divider:true)],padding:14),
  section('12月9日 · 周三',count:'1 项'),card([item('todo','缴网费','待办 · 当天截止','完成')],padding:14),
  section('12月11日 · 周五',count:'1 项'),card([item('box','酸奶','物品 · 当天到期','查看')],padding:14),
 ]else...[
  section('待办',count:'2 项'),card([item('todo','取快递','12月8日 · 18:00','完成'),item('todo','缴网费','12月9日 · 当天截止','完成',divider:true)],padding:14),
  section('物品到期',count:'2 件'),card([item('box','牛奶','12月8日 · 到期','查看'),item('box','酸奶','12月11日 · 到期','查看',divider:true)],padding:14),
 ],gap(18),Align(alignment:Alignment.centerLeft,child:action('查看今天的习惯')),
]);

Widget toolsPage()=>shell('工具',[
 card([Row(children:[LineIcon('search',size:22,color:t.color('sub')),const SizedBox(width:12),label('搜索工具或功能',size:17)])],padding:16),
 section('本地工具',count:'8 类'),
 card([
  item('filter','单位换算','长度、重量、温度等',''),
  item('calendar','日期计算','计算两个日期的间隔','',divider:true),
  item('scale','BMI 计算','输入身高与体重','',divider:true),
  item('spark','随机选择','从候选项中抽取','',divider:true),
  item('yen','金融计算','房贷、复利与定投','',divider:true),
  item('note','文本处理','编码、转换与校验','',divider:true),
  item('moon','农历查询','公历、农历与节气','',divider:true),
  item('user','亲属称谓','按关系查找称呼','',divider:true),
 ],padding:14)
]);

Widget conversion()=>shell('单位换算',[
 Row(children:[chip('长度',true),const SizedBox(width:8),chip('重量',false),const SizedBox(width:8),chip('温度',false),const SizedBox(width:8),action('更多')]),
 section('输入'),card([label('数值'),gap(8),label('182',size:24,bold:true,color:'text'),gap(14),Divider(height:1,color:t.color('line')),item('filter','厘米（cm）','当前单位','选择'),Divider(height:1,color:t.color('line')),item('filter','米（m）','换算为','选择')]),gap(16),
 Container(padding:const EdgeInsets.symmetric(vertical:13),decoration:BoxDecoration(color:t.color('blue'),borderRadius:BorderRadius.all(t.radius('r-pill'))),child:Center(child:label('换算',size:17,bold:true,color:'chart-text'))),
 section('结果'),card([label('1.82 米',size:25,bold:true,color:'text'),gap(8),label('182 厘米 = 1.82 米'),gap(12),Align(alignment:Alignment.centerLeft,child:action('复制结果'))]),gap(8),Align(alignment:Alignment.centerRight,child:action('重置输入'))
]);

Widget habits()=>shell('阅读',[
 card([Row(children:[Expanded(child:label('今天已打卡',size:17,bold:true,color:'text')),label('连续 2 天',size:14)]),gap(4),label('创建于 2026年11月10日')]),
 section('记录回顾'),card([
  label('2026年12月 · 截至7日',size:14),gap(12),
  Row(children:[Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[label('本月已打卡'),gap(5),label('5 天',size:22,bold:true,color:'text')])),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[label('本月可记录'),gap(5),label('7 天',size:22,bold:true,color:'text')])),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[label('累计已打卡'),gap(5),label('18 天',size:22,bold:true,color:'text')]))]),gap(12),label('本月计入12月1日—7日；累计从创建日起计算。',size:13)
 ]),
 const HabitHistoryCalendar(habitId:'demo',createdAtLocalDay:'2026-11-10',todayKey:'2026-12-07',checkins:[{'habitId':'demo','dateKey':'2026-12-01'},{'habitId':'demo','dateKey':'2026-12-03'},{'habitId':'demo','dateKey':'2026-12-04'},{'habitId':'demo','dateKey':'2026-12-06'},{'habitId':'demo','dateKey':'2026-12-07'}]),
 gap(12),Align(alignment:Alignment.centerLeft,child:action('撤销今日打卡'))
]);

void main(){
 TestWidgetsFlutterBinding.ensureInitialized();
 setUpAll(()async{final bytes=File('/System/Library/Fonts/Hiragino Sans GB.ttc').readAsBytesSync();await(FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(File('/opt/homebrew/share/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf').readAsBytesSync())))).load();for(final family in ['Inter','Roboto','PingFang SC','Ahem']){await(FontLoader(family)..addFont(Future.value(ByteData.sublistView(bytes)))).load();}});
 for(final name in ['schedule-date','schedule-module','tools','conversion','habits']){
  testWidgets('prototype capture $name',(tester)async{
   tester.view.physicalSize=const Size(390,844);tester.view.devicePixelRatio=1;addTearDown(tester.view.resetPhysicalSize);addTearDown(tester.view.resetDevicePixelRatio);
   final key=GlobalKey();final theme=buildTheme(t);final page=switch(name){'schedule-date'=>schedule(true),'schedule-module'=>schedule(false),'tools'=>toolsPage(),'conversion'=>conversion(),_=>habits()};
   await tester.pumpWidget(ProviderScope(child:RepaintBoundary(key:key,child:MaterialApp(debugShowCheckedModeBanner:false,theme:theme.copyWith(listTileTheme:theme.listTileTheme.copyWith(titleTextStyle:ts(17),subtitleTextStyle:ts(14)),textTheme:theme.textTheme.apply(fontFamily:'Inter'),primaryTextTheme:theme.primaryTextTheme.apply(fontFamily:'Inter')),home:page))));
   await tester.pumpAndSettle();expect(tester.takeException(),isNull);
   await tester.runAsync(()async{final boundary=key.currentContext!.findRenderObject()! as RenderRepaintBoundary;final capture=await boundary.toImage(pixelRatio:2);final bytes=await capture.toByteData(format:ui.ImageByteFormat.png);await File('$output/$name.png').writeAsBytes(bytes!.buffer.asUint8List());capture.dispose();});
   await tester.pumpWidget(const SizedBox.shrink());
  });
 }
}
