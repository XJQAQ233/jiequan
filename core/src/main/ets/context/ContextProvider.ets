import { ContextReading } from '../api/ContextTypes';

// 上下文提供者端口：每个提供者只采集自己那一组字段的原始读数。
// 带 Simulated 前缀的提供者给出的是模拟数据，仅用于演示与审计标记，不代表真实系统能力
export interface ContextProvider {
  readonly name: string;
  read(): Promise<ContextReading>;
}
