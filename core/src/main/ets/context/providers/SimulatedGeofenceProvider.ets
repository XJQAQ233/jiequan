import { ContextReading } from '../../api/ContextTypes';
import { ContextProvider } from '../ContextProvider';

// 模拟地理围栏：给出演示设定的所在围栏标识，未在围栏内时不返回该字段
export class SimulatedGeofenceProvider implements ContextProvider {
  readonly name: string = 'simulated_geofence';
  private geofenceId: string | undefined;

  constructor(geofenceId: string | undefined = 'nuaa_campus') {
    this.geofenceId = geofenceId;
  }

  setGeofence(geofenceId: string | undefined): void {
    this.geofenceId = geofenceId;
  }

  async read(): Promise<ContextReading> {
    const reading: ContextReading = {};
    if (this.geofenceId !== undefined && this.geofenceId.length > 0) {
      reading.geofenceId = this.geofenceId;
    }
    return reading;
  }
}
