import { IClock } from '../../api/CommonTypes';
import { ContextReading } from '../../api/ContextTypes';
import { ContextProvider } from '../ContextProvider';

// 时钟来源：统一走 IClock，测试与演示用可控时钟，不直接读系统时间
export class ClockContextProvider implements ContextProvider {
  readonly name: string = 'clock';
  private readonly clock: IClock;

  constructor(clock: IClock) {
    this.clock = clock;
  }

  async read(): Promise<ContextReading> {
    const reading: ContextReading = { now: this.clock.now() };
    return reading;
  }
}
