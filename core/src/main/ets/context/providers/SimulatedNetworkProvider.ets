import { ContextReading, NetworkType } from '../../api/ContextTypes';
import { ContextProvider } from '../ContextProvider';

// 模拟网络类型：读取演示设定的固定值，不依赖真实网络服务
export class SimulatedNetworkProvider implements ContextProvider {
  readonly name: string = 'simulated_network';
  private available: boolean = true;
  private network: NetworkType;

  constructor(network: NetworkType = 'wifi') {
    this.network = network;
  }

  setNetwork(network: NetworkType): void {
    this.network = network;
    this.available = true;
  }

  setUnavailable(): void {
    this.available = false;
  }

  async read(): Promise<ContextReading> {
    if (!this.available) {
      return {};
    }
    const reading: ContextReading = { network: this.network };
    return reading;
  }
}
