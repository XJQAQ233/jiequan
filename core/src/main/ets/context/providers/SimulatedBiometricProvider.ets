import { ContextReading } from '../../api/ContextTypes';
import { ContextProvider } from '../ContextProvider';

// 模拟生物认证：给出演示设定的最近一次通过距今秒数，不调用真实生物识别
export class SimulatedBiometricProvider implements ContextProvider {
  readonly name: string = 'simulated_biometric';
  private available: boolean = true;
  private ageSec: number;

  constructor(ageSec: number = 60) {
    this.ageSec = ageSec;
  }

  setAgeSec(ageSec: number): void {
    this.ageSec = ageSec;
    this.available = true;
  }

  setUnavailable(): void {
    this.available = false;
  }

  async read(): Promise<ContextReading> {
    if (!this.available) {
      return {};
    }
    const reading: ContextReading = { biometricAgeSec: this.ageSec };
    return reading;
  }
}
