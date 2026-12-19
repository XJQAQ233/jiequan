import { describe, it, expect } from '@ohos/hypium';
import { bundleManager, UIAbility, Want } from '@kit.AbilityKit';
import { abilityDelegatorRegistry, Component, Driver, ON } from '@kit.TestKit';
import { SystemNativePermissionChecker } from '@jiequan/sdk';

const BUNDLE_NAME = 'com.nuaa.jiequan';
const ABILITY_NAME = 'TourAbility';
const RESULT_ID = 'tour_result';
const BUTTON_ID = 'request_button';
const DIALOG_DENY_ID = 'permission_dialog_deny_button';
const DIALOG_ALLOW_ONCE_ID = 'permission_dialog_allow_this_time_only_button';
const POLL_INTERVAL_MS = 300;
const POLL_ATTEMPTS = 25;
const WAIT_COMPONENT_MS = 8000;

function countOf(list: Component[] | null | undefined): number {
  if (list === undefined || list === null) {
    return 0;
  }
  return list.length;
}

async function waitForText(driver: Driver, expected: string): Promise<string> {
  let last: string = '';
  for (let i = 0; i < POLL_ATTEMPTS; i++) {
    const component: Component | null | undefined = await driver.findComponent(ON.id(RESULT_ID));
    if (component !== undefined && component !== null) {
      last = await component.getText();
      if (last.indexOf(expected) >= 0) {
        return last;
      }
    }
    await driver.delayMs(POLL_INTERVAL_MS);
  }
  return last;
}

export default function tourPageUiTest() {
  describe('TourPageUiTest', () => {
    it('request_shows_allow_after_one_time_grant_then_deny_without_bypass_entry', 0, async () => {
      const delegator = abilityDelegatorRegistry.getAbilityDelegator();
      const want: Want = {
        bundleName: BUNDLE_NAME,
        abilityName: ABILITY_NAME
      };
      await delegator.startAbility(want);
      const driver = Driver.create();
      let button: Component | null | undefined = await driver.waitForComponent(ON.id(BUTTON_ID), WAIT_COMPONENT_MS);
      expect(button !== undefined && button !== null).assertTrue();

      // 首次请求：系统原生对话框选择“本次使用允许”（一次性授权），代理放行
      if (button !== undefined && button !== null) {
        await button.click();
      }
      const allowButton: Component | null | undefined =
        await driver.waitForComponent(ON.id(DIALOG_ALLOW_ONCE_ID), WAIT_COMPONENT_MS);
      expect(allowButton !== undefined && allowButton !== null).assertTrue();
      if (allowButton !== undefined && allowButton !== null) {
        await allowButton.click();
      }
      const allowedText: string = await waitForText(driver, '结果：ALLOW');
      expect(allowedText.indexOf('结果：ALLOW') >= 0).assertTrue();
      expect(allowedText.indexOf('原因码：无') >= 0).assertTrue();
      expect(allowedText.indexOf('生效精度：fine') >= 0).assertTrue();
      expect(allowedText.indexOf('会话编号：无') < 0).assertTrue();
      expect(allowedText.indexOf('（模拟坐标）') >= 0).assertTrue();

      // 按 Home 键切到真实后台，等待系统回收一次性定位授权（KEYCODE_HOME = 1）
      const selfInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_WITH_APPLICATION);
      const nativeChecker = new SystemNativePermissionChecker(selfInfo.appInfo.accessTokenId);
      const topAbility: UIAbility = await delegator.getCurrentTopAbility();
      await driver.triggerKey(1);
      let revoked = false;
      for (let i = 0; i < 40; i++) {
        await driver.delayMs(500);
        const stillGranted: boolean = await nativeChecker.isGranted('ohos.permission.LOCATION');
        if (!stillGranted) {
          revoked = true;
          break;
        }
      }
      expect(revoked).assertTrue();
      await delegator.doAbilityForeground(topAbility);
      await driver.delayMs(1000);

      // 第二次请求：系统原生对话框选择“不允许”，代理返回 NATIVE_DENIED 且界面无绕过入口
      button = await driver.waitForComponent(ON.id(BUTTON_ID), WAIT_COMPONENT_MS);
      expect(button !== undefined && button !== null).assertTrue();
      if (button !== undefined && button !== null) {
        await button.click();
      }
      const denyButton: Component | null | undefined =
        await driver.waitForComponent(ON.id(DIALOG_DENY_ID), WAIT_COMPONENT_MS);
      expect(denyButton !== undefined && denyButton !== null).assertTrue();
      if (denyButton !== undefined && denyButton !== null) {
        await denyButton.click();
      }
      const deniedText: string = await waitForText(driver, '结果：DENY');
      expect(deniedText.indexOf('结果：DENY') >= 0).assertTrue();
      expect(deniedText.indexOf('原因码：NATIVE_DENIED') >= 0).assertTrue();
      expect(deniedText.indexOf('会话编号：无') >= 0).assertTrue();
      expect(deniedText.indexOf('位置：无') >= 0).assertTrue();
      expect(deniedText.indexOf('系统尚未授权该能力') >= 0).assertTrue();
      const buttons: Component[] | null | undefined = await driver.findComponents(ON.type('Button'));
      expect(countOf(buttons)).assertEqual(1);
      const bypassComponents: Component[] | null | undefined = await driver.findComponents(ON.text('绕过'));
      expect(countOf(bypassComponents)).assertEqual(0);
    });
  });
}
