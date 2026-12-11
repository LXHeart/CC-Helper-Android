async function __NAME__(worker: Agent, prompt: string): Promise<__TYPE__> {
  const opened = await beginTask(worker, prompt, "__FALLBACK__");
  for (let attemptNo = 1; attemptNo <= 3; attemptNo += 1) {
    try {
      const result = await worker.ask<__TYPE__>(prompt);
      await finishTask(opened, "已完成", resultShown(result));
      return result;
    } catch (error) {
      if (attemptNo === 3 || !worthRetry(error)) {
        await finishTask(opened, "没做成", `没有给出有效结果：${clip(String(error), 150)}`);
        rethrowLast(error);
      }
      log(`${opened.role} 第 ${attemptNo} 次未给出有效结果，原样重试。`);
    }
  }
  throw new Error("不可达");
}
