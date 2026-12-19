import { IClock } from '../../../../main/ets/api/CommonTypes';

// 可控时钟：测试通过 advance/set 手动推进时间
export class FakeClock implements IClock {
  private current: number;

  constructor(start: number) {
    this.current = start;
  }

  now(): number {
    return this.current;
  }

  advance(ms: number): void {
    this.current += ms;
  }

  set(ms: number): void {
    this.current = ms;
  }
}
