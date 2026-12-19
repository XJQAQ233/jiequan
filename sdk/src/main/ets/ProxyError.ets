import { ReasonCode } from '@jiequan/core';

// 代理 SDK 对外错误对象：携带稳定的原因码，受控动作被拒绝时抛出
export class ProxyError extends Error {
  readonly reasonCode: ReasonCode;

  constructor(reasonCode: ReasonCode, message: string) {
    super(message);
    this.name = 'ProxyError';
    this.reasonCode = reasonCode;
  }
}
