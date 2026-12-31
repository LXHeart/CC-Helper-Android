# CC 对话回环实验与复测记录

2026-12-31 · 对应[业务、代码和设计评审](../development/plans/2026-12-31-cc-chat-intelligence.md)。基线为 c93c9103 加当前 10 个文件的未提交改动。结果不能外推到已发布安装包。

## 方法与边界

复用 [cross_model_test.dart](../../cc_helper_app/test/chat/cross_model_test.dart) 的控制器、存储会话、生产队列、HTTP 序列化与回环服务。内存数据库每个场景独立，数据全部虚构。未启用本地 VL 模型，未分配独立意图模型。分开配置用两个模拟接收方，合用配置把文字与工具都分配给同一目标。未操作设备或请求外部模型。

- 两种分配各 10 组、17 条文字。除指定返回工具的两组，回包均为固定文本，观察请求目标和工具声明。无法推断模型会怎样解题。
- 6 组时序对照包含 3 种追问各早晚一次。独立重复三轮，六条结果逐条一致。另有 2 组模拟遗漏业务条件的工具返回，读回测试仓库。下方脚本单次共 28 组。脚本通过只说明完成了观测，判断依据是日志中的字段。
- 每个模拟 HTTP 回复人为等待 160 ms。从控制器发送开始，首卡取状态监听首次看到卡片的时刻，结束取测试轮询到消息不再排队或生成并等待微任务后的时刻。含轮询误差、调试运行和预热开销，不能代表手机首帧、网络、模型推理或队列精确释放时间。字节按解码后紧凑 JSON 的 UTF-8 计算，不能换算成实际流量、令牌数和费用。

## 1. 同一句话在不同分配下的请求

| 输入 | 文字、工具分开 | 文字、工具合用 |
| --- | --- | --- |
| 明天下午三点提醒我开会 → 提前十分钟 → 用闹钟，别用通知 → 算了，改成五点 | 4 次输入全程 0 HTTP，最后仅 1 条待确认 | 相同 |
| 怎么设置待办提醒 | 文字，2,568 字节，无工具 | 61,004 字节，73 个工具 |
| 今天有哪些待办 | 本机出卡，0 HTTP | 61,001 字节，73 个工具 |
| 帮我把昨晚吃火锅的钱记一下，花了268 | 文字，2,595 字节，无工具 | 61,031 字节，73 个工具 |
| 帮我看看这个月餐饮花了多少钱 → 比上个月多了多少？ → 那下个月预算就按上个月的来 → 再少两百 → 快超支的时候提醒我 | 第一句给工具模型，余下 4 句均给文字模型 | 5 句均带 73 个工具 |
| 挪组会、每周运动三次、设置下月餐饮预算，分别独立输入 | 每句均带 73 个工具 | 相同 |

五句例子的首个模拟回复没有产生查询结果，只能说明在这种历史下后续问题的路由。两种分配下全量工具定义各占 54,193 字节。特定语音预览和偏好分配可能改变工具数。

## 2. 工具出卡和本轮结束之间的等待

下表为附录脚本一次运行的观察值。使用固定工具返回，让第二轮模型只返回文字。

| 配置与场景 | 第一张卡 | 观察到结束 | 首轮 / 续轮字节 | 每次请求的工具数 |
| --- | ---: | ---: | --- | ---: |
| 分开，找一下充电器，返回 notes.query | 181 ms | 361 ms | 60,998 / 61,362 | 73 |
| 分开，领取物品待办，返回 todo.add | 183 ms | 375 ms | 61,043 / 61,794 | 73 |
| 合用，找一下充电器 | 173 ms | 366 ms | 60,998 / 61,362 | 73 |
| 合用，领取物品待办 | 177 ms | 368 ms | 61,043 / 61,794 | 73 |

首卡已经可见，消除冗余续轮主要影响卡后等待和后续请求排队。首卡提速要另看分流、输入大小、首次响应和工具执行。

## 3. 看到卡就改口与等回复结束再改口

文字与工具分配不同。发送「麻烦你把明天下午四点领取物品加到待办里面去」。模拟工具模型给出单个 todo.add，标题领取物品，明天 16:00，到点提醒。确认卡出现且第二个请求到达后扣住响应。早组先发送追问再过 80 ms 放行，晚组放行并等本轮完成后再追问。每行使用新的会话，均未点击保存。

| 第二句 | 早组最终待确认状态 | 晚组最终待确认状态 |
| --- | --- | --- |
| 算了，改成五点 | 16:00 保留，另发 1 次文字请求 | 17:00，未追加请求 |
| 提前十分钟用闹钟提醒 | 仍到点提醒，另发 1 次文字请求 | 16:00 截止，提前 10 分钟闹钟，未追加请求 |
| 算了 | 仍有一张卡，提示去卡片取消 | 待确认清空 |

这验证的是控制器接受连续输入的时序。额外文字请求返回固定文本，没有真实模型参与。旧卡未写入。

## 4. 模型丢掉限定词时的写入后果

| 用户要求 | 人工指定的模型调用 | 核验结果 |
| --- | --- | --- |
| 给我设置一个每周运动三次的习惯 | habit.add 只传名称运动 | 读回一条运动记录，卡片目标为每天 |
| 帮我设置2027年1月的餐饮预算800元 | ledger.budget.set 只传月份 2027-01 和金额 800 | 先设该月总预算 300,000 分，再读回同月总预算 80,000 分 |

刻意构造的两次工具调用符合现有字段规则，但没有满足用户条件。证明应用端需保护关键限制，无法估算真实模型犯错概率。未发生真实用户数据变动。

## 5. 仓库回归

在 cc_helper_app 运行下列命令，共 383 项通过。已有回归未覆盖以上全部观察条件。

~~~bash
flutter test --no-pub --concurrency=1 --reporter expanded \
  test/chat/{cross_model,device_chat,latest_ledger_query_flow,model_turn_guard,voice_destination,voice_submission,voice_destination_cross,reminder_request}_test.dart \
  test/agent/{agent_loop,serial_send_queue,tool_registry,tool_policy,tool_executor,ledger_budget_tools,confirm_gate_bypass}_test.dart \
  test/local_agent/special_inference_test.dart
~~~

## 附录 · 复现实验

在 cc_helper_app 目录执行。脚本依赖本次 cross_model_test.dart 的夹具结构，在临时目录拼接测试，结束后自动清理。TIMING false 表示提前追问，true 表示等结算。SCOPE 是读回值，PROBE 是路由和负载。后续若已取消第二轮，时序探针的等待条件应改成直接观察首卡，并将上表的晚组结果作为两组共同断言。

<details>
<summary>展开本地复测脚本</summary>

~~~bash
python3 - <<'PY'
from pathlib import Path
from tempfile import TemporaryDirectory
from subprocess import run

# 复用当前仓库测试中的依赖注入、假服务与消息发送方法。
chat = Path('test/chat').resolve()
source = (chat / 'cross_model_test.dart').read_text()
source, marker, _ = source.partition('  for (final words in [')
assert marker and '处理未结束' in source and 'InternetAddress.loopbackIPv4' in source
source = "import 'dart:async';\n" + source.replace(
    "import '../support/", "import '" + (chat.parent / 'support').as_uri() + '/'
).replace("import 'notes_sentinel_test.dart'", "import '" + (chat / 'notes_sentinel_test.dart').as_uri() + "'")
source = source.replace('  final http =', '  Completer<void>? hold;\n  final http =')
source = source.replace('      r.response.headers.contentType', '''
      if (hold != null && requests.length == 2) await hold!.future;
      await Future<void>.delayed(const Duration(milliseconds: 160));
      r.response.headers.contentType''')
source += r'''
  test('scope habit', () async {
    await prepare(replies:[fixture.sseToolCall('h1','habit.add',{'name':'运动'}),fixture.sseText('模拟回复')]);
    final state=await send('给我设置一个每周运动三次的习惯');
    final habits=(await c.read(toolServicesProvider).habitsCommands!.store.loadState()).habits;
    print('SCOPE habit '+jsonEncode({'saved':habits.map((h)=>h.name).toList(),'card':[for(final row in state)if(row.card!=null) row.card!.fields.map((f)=>f.value).toList()]}));
  });
  test('scope budget', () async {
    await prepare(replies:[fixture.sseToolCall('b1','ledger.budget.set',{'amount':800,'month':'2027-01'}),fixture.sseText('模拟回复')]);
    final budget=c.read(toolServicesProvider).ledgerBudgetCommands!;
    expect((await budget.setBudget(monthKey:'2027-01',amountCents:300000)).ok,isTrue);
    print('SCOPE before '+jsonEncode((await budget.read()).data));
    final state=await send('帮我设置2027年1月的餐饮预算800元');
    print('SCOPE after '+jsonEncode((await budget.read()).data));
    print('SCOPE budget '+jsonEncode([for(final row in state)if(row.card!=null) row.card!.summary]));
  });
  for (final late in [false, true]) {
    for(final correction in ['算了，改成五点','提前十分钟用闹钟提醒','算了']) {
      test('timing $late $correction',() async {
        hold=Completer<void>();
        await prepare(replies:[fixture.sseToolCall('t1','todo.add',{'title':'领取物品','dueDate':'明天','dueTime':'16:00','reminderMode':'atDeadline'}),fixture.sseText('请核对'),fixture.sseText('模拟回复')]);
        String snapshot()=>jsonEncode({'requests':requests.map((r)=>r.body['model']).toList(),'pending':c.read(confirmationRegistryProvider).pending.map((p)=>p.args).toList(),'replies':c.read(chatControllerProvider).entries.where((e)=>e.role==ChatRole.agent).map((e)=>e.text).toList()});
        Future<void> until(bool Function() done) async {
          for(int i=0;i<400;i++) {if(done())return; await Future<void>.delayed(const Duration(milliseconds:5));}fail('timeout');
        }
        bool done()=>!c.read(chatControllerProvider).processing && c.read(chatControllerProvider).entries.every((e)=>e.status!=ChatStatus.queued && e.status!=ChatStatus.streaming);
        chat.send('麻烦你把明天下午四点领取物品加到待办里面去');
        await until(()=>requests.length==2 && c.read(chatControllerProvider).entries.any((e)=>e.card?.confirm!=null));
        expect(c.read(confirmationRegistryProvider).pending.length,1);
        if(late){hold!.complete(); await until(done);}
        chat.send(correction);
        await Future<void>.delayed(const Duration(milliseconds:80));
        if(!late){hold!.complete();}
        await until(done);
        await fixture.settle();
        print('TIMING $late $correction '+snapshot());
        hold=null;
      });
    }
  }
  int size(Object? value)=>utf8.encode(jsonEncode(value)).length;
  for (final joint in [false,true]) {
    for (final (key, words) in <(String,List<String>)>[
      ('simple',['明天下午三点提醒我开会','提前十分钟','用闹钟，别用通知','算了，改成五点']),
      ('talk',['怎么设置待办提醒']),
      ('query',['今天有哪些待办']),
      ('month',['帮我看看这个月餐饮花了多少钱','比上个月多了多少？','那下个月预算就按上个月的来','再少两百','快超支的时候提醒我']),
      ('notes',['找一下充电器']),
      ('pending',['麻烦你把明天下午四点领取物品加到待办里面去']),
      ('ledger',['帮我把昨晚吃火锅的钱记一下，花了268']),
      ('change',['帮我把下周日程里的组会挪到周四']),
      ('habit',['给我设置一个每周运动三次的习惯']),
      ('budget',['设置下个月的餐饮预算']),
    ]) {
      test('probe $joint $key',() async {
        await prepare(routes:{if(joint) AiCapability.text:'b::tools'}, replies:[
          if(key=='notes') fixture.sseToolCall('n1','notes.query',{'keyword':'充电器'}),
          if(key=='pending') fixture.sseToolCall('t1','todo.add',{'title':'领取物品','dueDate':'明天','dueTime':'16:00','reminderMode':'atDeadline'}),
          for(var i=0;i<8;i++)fixture.sseText('模拟回复'),
        ]);
        for (final w in words){
          final start=requests.length;
          final count=c.read(chatControllerProvider).entries.length;
          final timer=Stopwatch()..start();
          int? card;
          final watch=c.listen(chatControllerProvider,(_,s){
            if(s.entries.skip(count).any((e)=>e.card!=null))card??=timer.elapsedMilliseconds;
          });
          final entries=await send(w);
          final ms=timer.elapsedMilliseconds;
          watch.close();
          final result={'mode':joint?'joint':'split','key':key,'q':w,'card':card,'end':ms,'pending':c.read(confirmationRegistryProvider).pending.length,'result':entries.last.text.substring(0,entries.last.text.length.clamp(0,48)), 'req':[for(final req in requests.skip(start)){'model':req.body['model'],'bytes':size(req.body),'toolN':(req.body['tools'] as List?)?.length??0,'toolBytes':req.body['tools']==null?0:size(req.body['tools'])}]};
          print('PROBE '+jsonEncode(result));
        }
      });
    }
  }
}
'''
with TemporaryDirectory() as folder:
    path = Path(folder) / 'probe_test.dart'
    path.write_text(source)
    run(['flutter','test','--no-pub','--concurrency=1','--reporter=expanded',str(path)],check=True)
PY
~~~

</details>
