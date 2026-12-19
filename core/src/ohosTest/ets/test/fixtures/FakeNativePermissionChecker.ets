import { NativePermissionChecker } from '../../../../main/ets/api/SdkTypes';

// 可控原生授权替身：按设定的授权状态返回查询结果并记录调用
export class FakeNativePermissionChecker implements NativePermissionChecker {
  private granted: boolean;
  private checks: number = 0;
  private lastChecked: string = '';

  constructor(granted: boolean = true) {
    this.granted = granted;
  }

  setGranted(granted: boolean): void {
    this.granted = granted;
  }

  checkCount(): number {
    return this.checks;
  }

  lastCheckedPermission(): string {
    return this.lastChecked;
  }

  async isGranted(permission: string): Promise<boolean> {
    this.checks += 1;
    this.lastChecked = permission;
    return this.granted;
  }
}
