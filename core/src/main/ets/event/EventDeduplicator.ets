import { ContextEvent } from '../api/EventTypes';

// 事件去重：按 类型+应用 划分时间桶，同一窗口内的事件只接受首个，晚到的旧桶事件直接丢弃
export class EventDeduplicator {
  private readonly windowMs: number;
  private readonly lastBucket: Map<string, number> = new Map<string, number>();

  constructor(windowMs: number) {
    this.windowMs = windowMs;
  }

  accept(event: ContextEvent): boolean {
    const key = event.type + '|' + event.appId;
    const bucket = Math.floor(event.timestamp / this.windowMs);
    const last = this.lastBucket.get(key);
    if (last !== undefined && bucket <= last) {
      return false;
    }
    this.lastBucket.set(key, bucket);
    return true;
  }
}
