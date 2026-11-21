# B1 原生夹具请求500后的副作用核对与恢复

主理人保存，当前PARTIAL/BLOCKED，无作者IS_PASS/QA结论。原mini服务429 request `b21c444b-427e-42c7-ac4b-ad131b5aa418`；错误类型细分/余额/重置时间未知，停止派发。

- 10:19恢复原mini后，通过官方CLI读取overview与SDK3.18.0运行状态；导航到pages/kit/img成功，读取到真实“选择一张图片”按钮绑定。不是完整选图/压缩业务通过。
- 本地生成合成测试源图mini-b1-source-run2.jpg（699845字节）；这是输入夹具，不是生产压缩成品。mini-b1-source-args-run2.json为base64输入参数，保留但不全文输出。
- mini-b1-native-fixture-run2.js通过automation_evaluate写合成图到USER_DATA_PATH并设置__miniB1/3个wx替身，工具返回MCP protocol status500。**错误回执不代表无副作用**：root10:43只读核发现测试文件/探针/三个wrapper实际已建立，exports=0、saves=0，仍位于空压缩页。
- root检查唯一fixture路径、计数为0后机械恢复记录中的chooseMedia/saveImageToPhotosAlbum/canvasToTempFilePath原引用，删除本轮合成图与__miniB1。10:44回执functionsRestored/fixtureRemoved/probeRemoved均true，storageTouched=false、export/save0；未操作用户业务数据或相册。证据root-b1-resume-1043-gui-check.json/recovery.json。
- 当前页保留pages/kit/img，GUI操作权由root收回并释放，IDE不关闭；无在途项目CLI/tests进程。下次操作先核实际状态，不能沿旧overview记录或原样重放大载荷请求。
- 434文件源码/正式测试仍de0c26aa，初始index一致。33作者专项/116kit既有日志继续有效；全量907=891/16仍待QA归因；无新增代码/测试结论，不重复未受影响命令。

下一恢复原mini应消费本记录：可有据诊断500响应/大载荷边界，继续最小原生验证；不要把环境取证无限延后作者回执。若无法在当前环境取得必需成品，应明确BLOCKED并完成有限作者交付供QA执行已就绪Node/16红分类。B2、最终门禁、独立三审/裁定仍待完成，N=2及周期/计数不变。

## 2026-11-17 10:48:43 Asia/Shanghai 主理人勘误

详见root-b1-native-timeline-correction.md：补读10:26小载荷setup成功及10:27选图/解码成功日志，故此前将10:43探针归因到10:24的500证据不足，撤回该因果判断。10:44安全恢复与成品仍缺失的结论不变。
