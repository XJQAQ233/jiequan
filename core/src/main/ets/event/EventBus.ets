import { IClock } from '../api/CommonTypes';
import {
  ContextEvent,
  ContextEventHandler,
  EventSubscription,
  EventType,
  SessionChangedEvent,
  SessionChangedHandler
} from '../api/EventTypes';
import { EventDeduplicator } from './EventDeduplicator';
import { EventQueue } from './EventQueue';
import { EventRules } from './EventRules';

// 订阅句柄：把取消动作包装成显式类，满足 ArkTS 禁止用对象字面量实现接口方法
class BusSubscription implements EventSubscription {
  private readonly onUnsubscribe: () => void;

  constructor(onUnsubscribe: () => void) {
    this.onUnsubscribe = onUnsubscribe;
  }

  unsubscribe(): void {
    this.onUnsubscribe();
  }
}

// 事件总线：发布入队串行处理 → 去重 → 分发给上下文订阅者 → 规则推进会话 → 通知会话变化
export class EventBus {
  private readonly queue: EventQueue;
  private readonly deduplicator: EventDeduplicator;
  private readonly rules: EventRules;
  private readonly clock: IClock;
  private readonly handlers: ContextEventHandler[] = [];
  private readonly typedHandlers: Map<EventType, ContextEventHandler[]> =
    new Map<EventType, ContextEventHandler[]>();
  private readonly sessionChangedHandlers: SessionChangedHandler[] = [];

  constructor(queue: EventQueue, deduplicator: EventDeduplicator, rules: EventRules, clock: IClock) {
    this.queue = queue;
    this.deduplicator = deduplicator;
    this.rules = rules;
    this.clock = clock;
  }

  publish(event: ContextEvent): Promise<void> {
    return this.queue.enqueue(async (): Promise<void> => {
      if (!this.deduplicator.accept(event)) {
        return;
      }
      this.dispatchContext(event);
      const changes: SessionChangedEvent[] = await this.rules.evaluate(event);
      for (const change of changes) {
        const listeners = this.sessionChangedHandlers.slice();
        for (const handler of listeners) {
          handler(change);
        }
      }
    });
  }

  subscribe(handler: ContextEventHandler): EventSubscription {
    this.handlers.push(handler);
    return new BusSubscription((): void => {
      const index = this.handlers.indexOf(handler);
      if (index >= 0) {
        this.handlers.splice(index, 1);
      }
    });
  }

  subscribeType(type: EventType, handler: ContextEventHandler): EventSubscription {
    let list = this.typedHandlers.get(type);
    if (list === undefined) {
      list = [];
      this.typedHandlers.set(type, list);
    }
    list.push(handler);
    return new BusSubscription((): void => {
      const current = this.typedHandlers.get(type);
      if (current === undefined) {
        return;
      }
      const index = current.indexOf(handler);
      if (index >= 0) {
        current.splice(index, 1);
      }
      if (current.length === 0) {
        this.typedHandlers.delete(type);
      }
    });
  }

  subscribeSessionChanged(handler: SessionChangedHandler): EventSubscription {
    this.sessionChangedHandlers.push(handler);
    return new BusSubscription((): void => {
      const index = this.sessionChangedHandlers.indexOf(handler);
      if (index >= 0) {
        this.sessionChangedHandlers.splice(index, 1);
      }
    });
  }

  private dispatchContext(event: ContextEvent): void {
    const general = this.handlers.slice();
    for (const handler of general) {
      handler(event);
    }
    const typed = this.typedHandlers.get(event.type);
    if (typed !== undefined) {
      const list = typed.slice();
      for (const handler of list) {
        handler(event);
      }
    }
  }
}
