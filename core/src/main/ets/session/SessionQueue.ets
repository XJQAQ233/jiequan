// 排队信号：任务抛出它表示放弃本次写入，由队列把同一任务重新排到队尾
export class RequeueSignal extends Error {
  constructor(message: string = 'requeue') {
    super(message);
    this.name = 'RequeueSignal';
  }
}

type QueueStep = () => Promise<void>;

// 单写者队列：任务按到达顺序串行执行，同一时刻只有一个任务在推进状态
export class SessionQueue {
  private steps: QueueStep[] = [];
  private running: boolean = false;
  private pending: number = 0;

  enqueue<T>(task: () => Promise<T>): Promise<T> {
    return new Promise<T>((resolve, reject) => {
      this.pending += 1;
      const step: QueueStep = async (): Promise<void> => {
        try {
          const value: T = await task();
          this.pending -= 1;
          resolve(value);
        } catch (e) {
          if (e instanceof RequeueSignal) {
            this.steps.push(step);
          } else {
            this.pending -= 1;
            reject(e as Error);
          }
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
