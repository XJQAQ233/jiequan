import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { util } from '@kit.ArkTS';
import { IClock, Precision } from '../api/CommonTypes';
import { ContextReading, ContextSnapshot, NetworkType } from '../api/ContextTypes';

const CLOCK_SKEW_TOLERANCE_MS = 60000;

function toHex(bytes: Uint8Array): string {
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    const hex = bytes[i].toString(16);
    out += hex.length === 1 ? '0' + hex : hex;
  }
  return out;
}

async function sha256Hex(text: string): Promise<string> {
  const md: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
  if (text.length > 0) {
    const encoder: util.TextEncoder = new util.TextEncoder();
    const bytes: Uint8Array = encoder.encodeInto(text);
    const blob: cryptoFramework.DataBlob = { data: bytes };
    await md.update(blob);
  }
  const digest: cryptoFramework.DataBlob = await md.digest();
  return toHex(digest.data);
}

// 原始读数的规范字符串（键按字母序），只用于计算 rawHash，不进入快照也不落库
function canonicalRaw(reading: ContextReading): string {
  const parts: string[] = [];
  if (reading.biometricAgeSec !== undefined) {
    parts.push('biometricAgeSec=' + reading.biometricAgeSec.toString());
  }
  if (reading.foreground !== undefined) {
    parts.push('foreground=' + reading.foreground.toString());
  }
  if (reading.geofenceId !== undefined) {
    parts.push('geofenceId=' + reading.geofenceId);
  }
  if (reading.latitude !== undefined) {
    parts.push('latitude=' + reading.latitude.toString());
  }
  if (reading.longitude !== undefined) {
    parts.push('longitude=' + reading.longitude.toString());
  }
  if (reading.network !== undefined) {
    parts.push('network=' + reading.network);
  }
  if (reading.now !== undefined) {
    parts.push('now=' + reading.now.toString());
  }
  if (reading.page !== undefined) {
    parts.push('page=' + reading.page);
  }
  if (reading.precision !== undefined) {
    parts.push('precision=' + reading.precision);
  }
  if (reading.screenLocked !== undefined) {
    parts.push('screenLocked=' + reading.screenLocked.toString());
  }
  return parts.join(';');
}

// 归一化器：把原始读数规范为 ContextSnapshot，缺失字段保持 undefined（求值时按保守值），
// 一致性检查给出 riskScore；只输出 locationDigest 与 rawHash，原始经纬度不进入快照
export class ContextNormalizer {
  private readonly clock: IClock;

  constructor(clock: IClock) {
    this.clock = clock;
  }

  async normalize(sessionId: string, sequence: number, reading: ContextReading): Promise<ContextSnapshot> {
    const createdAt = this.clock.now();
    let risk = 0;

    const foreground = reading.foreground;
    if (foreground === undefined) {
      risk += 20;
    }

    let page: string | undefined = undefined;
    if (reading.page !== undefined && reading.page.length > 0) {
      page = reading.page;
    }

    let snapshotNow: number | undefined = undefined;
    if (reading.now === undefined || !Number.isFinite(reading.now)) {
      risk += 10;
    } else {
      snapshotNow = reading.now;
      if (Math.abs(reading.now - createdAt) > CLOCK_SKEW_TOLERANCE_MS) {
        risk += 20;
      }
    }

    let geofenceId: string | undefined = undefined;
    if (reading.geofenceId !== undefined && reading.geofenceId.length > 0) {
      geofenceId = reading.geofenceId;
    }

    const networkType: NetworkType | undefined = reading.network;
    if (networkType === undefined) {
      risk += 15;
    }

    const screenLocked = reading.screenLocked;
    if (screenLocked === undefined) {
      risk += 10;
    }

    let biometricAgeSec: number | undefined = reading.biometricAgeSec;
    if (biometricAgeSec === undefined) {
      risk += 10;
    } else if (!Number.isFinite(biometricAgeSec) || biometricAgeSec < 0) {
      biometricAgeSec = undefined;
      risk += 10;
    }

    // 位置缺失或越界都按不可用处理，绝不把原始坐标写进快照
    let locationAvailable = false;
    if (reading.latitude === undefined || reading.longitude === undefined) {
      risk += 15;
    } else if (!Number.isFinite(reading.latitude) || !Number.isFinite(reading.longitude) ||
      reading.latitude < -90 || reading.latitude > 90 ||
      reading.longitude < -180 || reading.longitude > 180) {
      risk += 20;
    } else {
      locationAvailable = true;
    }

    let precision: Precision | undefined = undefined;
    if (reading.precision !== undefined) {
      if (locationAvailable) {
        precision = reading.precision;
      } else {
        precision = undefined;
        risk += 10;
      }
    } else if (locationAvailable) {
      risk += 5;
    }

    // 基础一致性检查：状态相互矛盾或与来源不符时抬高风险分
    if (foreground === true && screenLocked === true) {
      risk += 15;
    }
    if (foreground === false && page !== undefined) {
      risk += 10;
    }
    if (geofenceId !== undefined && !locationAvailable) {
      risk += 20;
    }
    if (geofenceId !== undefined && precision === 'coarse') {
      risk += 10;
    }
    if (risk > 100) {
      risk = 100;
    }

    let locationDigest: string | undefined = undefined;
    if (locationAvailable && reading.latitude !== undefined && reading.longitude !== undefined) {
      const geoText = 'geo:' + reading.latitude.toFixed(6) + ',' + reading.longitude.toFixed(6);
      locationDigest = await sha256Hex(geoText);
    }
    const rawHash = await sha256Hex('raw:' + canonicalRaw(reading));

    const snapshot: ContextSnapshot = {
      snapshotId: sessionId + '#' + sequence.toString(),
      sessionId: sessionId,
      foreground: foreground,
      page: page,
      now: snapshotNow,
      geofenceId: geofenceId,
      precision: precision,
      network: networkType,
      screenLocked: screenLocked,
      biometricAgeSec: biometricAgeSec,
      riskScore: risk,
      locationDigest: locationDigest,
      rawHash: rawHash,
      createdAt: createdAt
    };
    return snapshot;
  }
}
