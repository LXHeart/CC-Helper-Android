#!/bin/sh
# 空跑用的假 pgrep：只认 `pgrep -fl <模式>`。剧本状态 busyMode 是 idle 就退出 1（没找到别的构建），
# 否则打印一行占用并退出 0。
if [ "$#" -ne 2 ] || [ "$1" != "-fl" ] || [ -z "$DRYRUN_STATE" ]; then
  echo "dryrun pgrep: 未预期的调用 $*" >&2
  exit 99
fi
if grep -q '"busyMode":"idle"' "$DRYRUN_STATE"; then
  exit 1
fi
echo "12345 flutter_tools.snapshot test"
exit 0
