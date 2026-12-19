import { abilityAccessCtrl, Permissions } from '@kit.AbilityKit';

export interface NativePermissionChecker {
  isGranted(permission: string): Promise<boolean>;
}

// 系统原生授权检查：只读取当前授权状态，不修改权限数据库，也不提供绕过入口
export class SystemNativePermissionChecker implements NativePermissionChecker {
  private readonly atManager: abilityAccessCtrl.AtManager;
  private readonly tokenId: number;

  constructor(tokenId: number) {
    this.tokenId = tokenId;
    this.atManager = abilityAccessCtrl.createAtManager();
  }

  async isGranted(permission: string): Promise<boolean> {
    try {
      const status: abilityAccessCtrl.GrantStatus =
        this.atManager.checkAccessTokenSync(this.tokenId, permission as Permissions);
      return status === abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED;
    } catch (e) {
      // 权限名无法识别或查询失败时按未授权处理（失败关闭）
      return false;
    }
  }
}
