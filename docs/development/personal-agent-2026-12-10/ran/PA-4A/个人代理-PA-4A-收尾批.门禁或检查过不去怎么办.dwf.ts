return {
  action: "retry",
  note: "主会话核实退出码 1 的原因是前一条修订运行 cwd 落在 cc_helper_app，导致仓库级 census.mjs 被解析到不存在的 cc_helper_app/docs/... 路径（MODULE_NOT_FOUND），不是源码计数或测试钉子失败。已将会话目录切回仓库根，并从仓库根 Amend 接续；本次仅重试同一条口径命令，不更改口径预期，也不将之前这次路径错误记成口径失败。",
};