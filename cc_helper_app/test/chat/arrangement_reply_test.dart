import 'package:cc_helper_app/chat/chat_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('日常安排隐藏空描述，保留失败和单项查询', () {
    String clean(String text) => cleanArrangementReply(text, '打开日常安排');
    expect(clean('日程：没有，待办：没有。'), '今天暂无安排');
    expect(clean('**日程：** 暂无\n- 待办：写周报\n- 习惯：无'), '- 待办：写周报');
    expect(clean('日程：没有，待办：读取失败。'), '待办：读取失败。');
    expect(cleanArrangementReply('日程：没有', '查日程'), '日程：没有');
    expect(clean('日程：没有收到材料的跟进'), '日程：没有收到材料的跟进');
  });

  test('省略真机模型生成的口语空句，有卡片时不补空提示', () {
    const prompt = '打开日常安排，看看今天有什么';
    const reply = '今天没有日程，也没有到期待办。';
    expect(cleanArrangementReply(reply, prompt), '今天暂无安排');
    expect(cleanArrangementReply(reply, prompt, hasResultCards: true), '');
    expect(cleanArrangementReply('$reply\n习惯：喝水', prompt), '习惯：喝水');
    expect(cleanArrangementReply('今天没有日程读取权限。', prompt), '今天没有日程读取权限。');
  });
}
