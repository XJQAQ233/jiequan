// 事件单写者队列：事件按到达顺序串行处理，单个事件失败只影响自身，后续事件继续执行
export class EventQueue {
  private steps: Array<() => Promise<void>> = [];
  private running: boolean = false;
  private pending: number = 0;

  enqueue(task: () => Promise<void>): Promise<void> {
    return new Promise<void>((resolve: () => void, reject: (reason: Error) => void) => {
      this.pending += 1;
      const step: () => Promise<void> = async (): Promise<void> => {
        try {
          await task();
          this.pending -= 1;
          resolve();
        } catch (e) {
          this.pending -= 1;
          reject(e as Error);
        }
      };
      this.steps.push(step);
      this.pump();
    });
  }

  pendingCount(): number {
    return this.pending;
  }

  private async pump(): Promise<void> {
    if (this.running) {
      return;
    }
    this.running = true;
    while (this.steps.length > 0) {
      const step = this.steps.shift();
      if (step === undefined) {
        break;
      }
      await step();
    }
    this.running = false;
  }
}
