import { DemoScenarioData, Precision } from '@jiequan/core';

const COARSE_FACTOR = 100;

export interface TourLocation {
  latitude: number;
  longitude: number;
  precision: Precision;
  simulated: boolean;
}

function roundCoarse(value: number): number {
  return Math.round(value * COARSE_FACTOR) / COARSE_FACTOR;
}

// 位置能力适配器：演示模式不访问真实 GPS，坐标由模拟定位场景数据给出；
// 精细定位返回原始模拟坐标，粗略定位按两位小数取整，返回值均标记 simulated
export class LocationCapabilityAdapter {
  private readonly scenario: DemoScenarioData;

  constructor(scenario: DemoScenarioData) {
    this.scenario = scenario;
  }

  async locate(precision: Precision): Promise<TourLocation> {
    if (precision === 'coarse') {
      const coarse: TourLocation = {
        latitude: roundCoarse(this.scenario.latitude),
        longitude: roundCoarse(this.scenario.longitude),
        precision: 'coarse',
        simulated: true
      };
      return coarse;
    }
    const fine: TourLocation = {
      latitude: this.scenario.latitude,
      longitude: this.scenario.longitude,
      precision: 'fine',
      simulated: true
    };
    return fine;
  }
}
