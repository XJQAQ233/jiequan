import { ContextReading } from '../../api/ContextTypes';
import { ContextProvider } from '../ContextProvider';

// 模拟锁屏状态：读取演示设定的固定值，不接入真实系统广播
export class SimulatedScreenLockProvider implements ContextProvider {
  readonly name: string = 'simulated_screen_lock';
  private locked: boolean;

  constructor(locked: boolean = false) {
    this.locked = locked;
  }

  setLocked(locked: boolean): void {
    this.locked = locked;
  }

  async read(): Promise<ContextReading> {
    const reading: ContextReading = { screenLocked: this.locked };
    return reading;
  }
}
