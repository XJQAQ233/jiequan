import { Precision } from '../../api/CommonTypes';
import { ContextReading } from '../../api/ContextTypes';
import { ContextProvider } from '../ContextProvider';

// 模拟定位：坐标来自演示数据，仅用于计算摘要与哈希，不依赖真实 GPS
export class SimulatedLocationProvider implements ContextProvider {
  readonly name: string = 'simulated_location';
  private available: boolean = true;
  private latitude: number;
  private longitude: number;
  private precision: Precision;

  constructor(latitude: number = 31.937, longitude: number = 118.793, precision: Precision = 'fine') {
    this.latitude = latitude;
    this.longitude = longitude;
    this.precision = precision;
  }

  setPosition(latitude: number, longitude: number, precision: Precision = 'fine'): void {
    this.latitude = latitude;
    this.longitude = longitude;
    this.precision = precision;
    this.available = true;
  }

  setPrecision(precision: Precision): void {
    this.precision = precision;
  }

  setUnavailable(): void {
    this.available = false;
  }

  async read(): Promise<ContextReading> {
    if (!this.available) {
      return {};
    }
    const reading: ContextReading = {
      latitude: this.latitude,
      longitude: this.longitude,
      precision: this.precision
    };
    return reading;
  }
}
