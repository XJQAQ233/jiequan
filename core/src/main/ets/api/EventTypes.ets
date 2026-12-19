import { ReasonCode } from './CommonTypes';
import { SessionState } from './SessionTypes';

export enum EventType {
  APP_BACKGROUND = 'APP_BACKGROUND',
  APP_FOREGROUND = 'APP_FOREGROUND',
  GEOFENCE_ENTER = 'GEOFENCE_ENTER',
  GEOFENCE_EXIT = 'GEOFENCE_EXIT',
  TIMEOUT = 'TIMEOUT'
}

export interface ContextEvent {
  type: EventType;
  appId: string;
  sessionId?: string;
  geofenceId?: string;
  timestamp: number;
}

// 会话状态变化通知：DecisionCache 据此按键失效
export interface SessionChangedEvent {
  sessionId: string;
  appId: string;
  state: SessionState;
  reason: ReasonCode | null;
  timestamp: number;
}

export type ContextEventHandler = (event: ContextEvent) => void;

export type SessionChangedHandler = (event: SessionChangedEvent) => void;

export interface EventSubscription {
  unsubscribe(): void;
}
