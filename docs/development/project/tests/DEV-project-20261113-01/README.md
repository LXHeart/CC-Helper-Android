# 证据目录导读：根目录 `*-final.txt` 是批中快照，不是周期终态（勘误加注）

- **加注性质**：勘误类机械加注，2026-11-16 ②主理人按 `docs/development/project/reviews/DEV-project-20261113-01/wf3-verdict.md` 裁决执行（testing SUGGEST-4：「`green-npm-test-final.txt` 命名与时点歧义由主理人加注或清理」）；③ `docs/testing/cycles/TEST-project-20261115-01/credit-audit-20261115.md` §三.1 采信时同指。**不改动本目录任何既有证据文件。**
- **事实**：根目录 `green-npm-test-final.txt`（575/575）与 `gate-*-final.txt` 共 8 件系 T-001 批次时点快照（2026-11-14 02:14–02:27 实跑；判定见 `reviews/DEV-project-20261113-01/wf3-testing.md` SUGGEST-4）。「final」指该批次收口，**非周期终态**——后续采信勿锚此处。

## 周期终态证据指路（8e2ab07 时点，采信请锚这里）

| 闸门 | 终态文件 |
|---|---|
| npm test **690/690** | `fix-wf3/gate-0-npm-test.txt` |
| selfcheck / minicheck（188）/ DoD / mutation-precheck（661）/ docnums / verify-optimize（28） | `fix-wf3/gate-1-selfcheck.txt` ~ `gate-6-verify-optimize.txt` |
| 终审条件全量变异 **661/661 抓到/漏网 0/失配 0** | `closeout/mutation-full-final.txt` |
| 末任务 T-006 全套闸门 | `t-project-006/`（gate-summary-final.txt、npm-test.log 等） |

- 其余无后缀 / `-run1` / `-T002` / `green-*` 根目录文件为各批次中间快照，按 mtime 与所属子目录（`t003/`、`t004/`、`fix-qa2/`、`fix-wf3/`、`qa-batch0~2/`、五模块 `t-*/`、`kit/`）区分时点；提交链对账见 `docs/development/project/handoff-dev.md` §五。
- 缺陷修复轮 DEV-fix-20261115-01（提交 f58189c，npm test 693/693）证据独立成目录 `../DEV-fix-20261115-01/`，与本目录无涉。
