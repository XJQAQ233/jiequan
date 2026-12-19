import { DecisionResult, Precision, ReasonCode } from './CommonTypes';
import { SessionView } from './SessionTypes';

export interface PermissionRequestOptions {
  precision?: Precision;
  maxDuration?: number;
}

export interface PermissionRequest {
  permission: string;
  purpose: string;
  options?: PermissionRequestOptions;
}

export interface Decision {
  result: DecisionResult;
  sessionId?: string;
  reasonCode: ReasonCode;
  message: string;
  effectivePrecision?: Precision;
}

export interface IProxyClient {
  requestPermission(req: PermissionRequest): Promise<Decision>;
  execute<T>(permission: string, action: () => Promise<T>): Promise<T>;
  getSession(sessionId: string): Promise<SessionView>;
}
