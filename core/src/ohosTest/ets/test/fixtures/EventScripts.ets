import { ContextEvent, EventType, SessionChangedEvent } from '../../../../main/ets/api/EventTypes';
import { EventBus } from '../../../../main/ets/event/EventBus';
import { EventDeduplicator } from '../../../../main/ets/event/EventDeduplicator';
import { EventQueue } from '../../../../main/ets/event/EventQueue';
import { EventRules } from '../../../../main/ets/event/EventRules';
import { FakeClock } from './FakeClock';
import { newFixture, SessionManagerFixture, T0, TestConfig } from './SessionFixtures';

export function contextEvent(type: EventType, appId: string, timestamp: number, geofenceId?: string): ContextEvent {
  const event: ContextEvent = {
    type: type,
    appId: appId,
    timestamp: timestamp
  };
  if (geofenceId !== undefined) {
    event.geofenceId = geofenceId;
  }
  return event;
}

// 校园导览验收脚本：切后台→宽限到期暂停→回前台恢复→离开围栏→迟滞到期回收→回到围栏
export function campusTourScript(appId: string, start: number): ContextEvent[] {
  const events: ContextEvent[] = [];
  events.push(contextEvent(EventType.APP_BACKGROUND, appId, start));
  events.push(contextEvent(EventType.TIMEOUT, appId, start + 30000));
  events.push(contextEvent(EventType.APP_FOREGROUND, appId, start + 60000));
  events.push(contextEvent(EventType.GEOFENCE_EXIT, appId, start + 90000, 'nuaa_campus'));
  events.push(contextEvent(EventType.TIMEOUT, appId, start + 150000));
  events.push(contextEvent(EventType.GEOFENCE_ENTER, appId, start + 180000, 'nuaa_campus'));
  return events;
}

// 按脚本注入事件：先把假时钟推进到事件时间点，再发布并等待处理完成
export async function runScript(bus: EventBus, clock: FakeClock, events: ContextEvent[]): Promise<void> {
  for (const event of events) {
    if (event.timestamp > clock.now()) {
      clock.advance(event.timestamp - clock.now());
    }
    await bus.publish(event);
  }
}

// 事件模块测试夹具：会话管理器 + 事件总线 + 会话变化监听记录
export class EventFixture {
  sessions: SessionManagerFixture;
  clock: FakeClock;
  config: TestConfig;
  queue: EventQueue;
  deduplicator: EventDeduplicator;
  rules: EventRules;
  bus: EventBus;
  changes: SessionChangedEvent[] = [];

  constructor(start: number = T0) {
    this.sessions = newFixture(start);
    this.clock = this.sessions.clock;
    this.config = new TestConfig();
    this.queue = new EventQueue();
    this.deduplicator = new EventDeduplicator(this.config.eventDedupWindowMs());
    this.rules = new EventRules(this.sessions.manager, this.clock, this.config);
    this.bus = new EventBus(this.queue, this.deduplicator, this.rules, this.clock);
    this.bus.subscribeSessionChanged((change: SessionChangedEvent): void => {
      this.changes.push(change);
    });
  }
}
