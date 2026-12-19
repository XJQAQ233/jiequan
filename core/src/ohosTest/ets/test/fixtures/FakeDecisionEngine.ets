import { Precision, ReasonCode } from '../../../../main/ets/api/CommonTypes';
import { Decision, DecisionRequest, IDecisionEngine } from '../../../../main/ets/api/SdkTypes';

// 脚本化裁决引擎替身：按预置顺序返回裁决，并记录收到的请求
export class FakeDecisionEngine implements IDecisionEngine {
  private readonly script: Decision[] = [];
  private readonly recorded: DecisionRequest[] = [];

  scriptNext(decision: Decision): void {
    this.script.push(decision);
  }

  callCount(): number {
    return this.recorded.length;
  }

  requests(): DecisionRequest[] {
    return this.recorded.slice();
  }

  lastRequest(): DecisionRequest | null {
    if (this.recorded.length === 0) {
      return null;
    }
    return this.recorded[this.recorded.length - 1];
  }

  async decide(request: DecisionRequest): Promise<Decision> {
    this.recorded.push(request);
    const next = this.script.shift();
    if (next === undefined) {
      throw new Error('fake decision engine script exhausted');
    }
    return next;
  }
}

export function allowDecision(message: string = '允许访问'): Decision {
  const decision: Decision = {
    result: 'ALLOW',
    reasonCode: null,
    message: message
  };
  return decision;
}

export function degradeDecision(precision: Precision = 'coarse',
  message: string = '已降级为粗略定位'): Decision {
  const decision: Decision = {
    result: 'DEGRADE',
    reasonCode: ReasonCode.DEGRADE_APPLIED,
    message: message,
    effectivePrecision: precision
  };
  return decision;
}

export function denyDecision(reasonCode: ReasonCode, message: string = '拒绝'): Decision {
  const decision: Decision = {
    result: 'DENY',
    reasonCode: reasonCode,
    message: message
  };
  return decision;
}
