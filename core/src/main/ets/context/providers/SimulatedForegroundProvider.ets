import { ContextReading } from '../../api/ContextTypes';
import { ContextProvider } from '../ContextProvider';

// 模拟前后台与页面：读取演示设定的固定值，不接入真实系统生命周期
export class SimulatedForegroundProvider implements ContextProvider {
  readonly name: string = 'simulated_foreground';
  private foreground: boolean;
  private page: string;

  constructor(foreground: boolean = true, page: string = 'TourPage') {
    this.foreground = foreground;
    this.page = page;
  }

  setForeground(foreground: boolean, page?: string): void {
    this.foreground = foreground;
    if (page !== undefined) {
      this.page = page;
    }
  }

  async read(): Promise<ContextReading> {
    const reading: ContextReading = { foreground: this.foreground };
    if (this.foreground) {
      reading.page = this.page;
    }
    return reading;
  }
}
