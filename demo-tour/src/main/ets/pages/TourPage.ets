import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { DEMO_PERMISSION_LOCATION } from '@jiequan/core';
import { getSharedTourContainer, TourContainer, TourOutcome } from '../assembly/TourContainer';

const NO_VALUE = '无';
const INITIAL_HINT = '点击“请求定位”发起受控调用，位置由模拟定位提供者给出';
const SERVICE_UNAVAILABLE_TEXT = '结果：DENY\n会话编号：无\n原因码：SERVICE_UNAVAILABLE\n生效精度：无\n位置：无\n' +
  '说明：权限保护服务暂不可用';
const NATIVE_PERMISSIONS: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'];

@Entry
@Component
struct TourPage {
  @State resultText: string = INITIAL_HINT;
  @State requesting: boolean = false;
  private container: TourContainer = getSharedTourContainer();
  private uiContext: common.UIAbilityContext | undefined = undefined;

  aboutToAppear(): void {
    this.uiContext = getContext(this) as common.UIAbilityContext;
  }

  // 原生授权由系统对话框决定：未授权时向系统申请，结果仍交由代理 SDK 的原生检查判定
  private async ensureNativePermission(): Promise<void> {
    const granted = await this.container.nativeChecker.isGranted(DEMO_PERMISSION_LOCATION);
    if (granted) {
      return;
    }
    const context = this.uiContext;
    if (context === undefined) {
      return;
    }
    const atManager = abilityAccessCtrl.createAtManager();
    await atManager.requestPermissionsFromUser(context, NATIVE_PERMISSIONS);
  }

  private async onRequestLocation(): Promise<void> {
    if (this.requesting) {
      return;
    }
    this.requesting = true;
    try {
      await this.ensureNativePermission();
      const outcome: TourOutcome = await this.container.requestLocation();
      this.resultText = this.formatOutcome(outcome);
    } catch (e) {
      this.resultText = SERVICE_UNAVAILABLE_TEXT;
    }
    this.requesting = false;
  }

  private formatOutcome(outcome: TourOutcome): string {
    const sessionId = outcome.sessionId !== undefined ? outcome.sessionId : NO_VALUE;
    const reasonCode = outcome.reasonCode !== null ? outcome.reasonCode : NO_VALUE;
    const precision = outcome.effectivePrecision !== undefined ? outcome.effectivePrecision : NO_VALUE;
    let position = NO_VALUE;
    if (outcome.location !== null) {
      position = outcome.location.latitude.toString() + ', ' + outcome.location.longitude.toString() + '（模拟坐标）';
    }
    return '结果：' + outcome.result + '\n' +
      '会话编号：' + sessionId + '\n' +
      '原因码：' + reasonCode + '\n' +
      '生效精度：' + precision + '\n' +
      '位置：' + position + '\n' +
      '说明：' + outcome.message;
  }

  build() {
    Column({ space: 16 }) {
      Text('界权·校园导览')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
      Text('受控演示应用：通过代理 SDK 请求定位')
        .fontSize(14)
      Button('请求定位')
        .id('request_button')
        .enabled(!this.requesting)
        .onClick(() => {
          this.onRequestLocation();
        })
      Text(this.resultText)
        .id('tour_result')
        .fontSize(16)
        .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding(24)
    .justifyContent(FlexAlign.Start)
  }
}
