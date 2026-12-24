import { bundleManager } from '@kit.AbilityKit';

export class InstallState {
  /** 从未更新过的安装：安装时间等于更新时间。覆盖安装升级后两者不同。 */
  static neverUpdated(): boolean {
    try {
      const info = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
      return info.installTime > 0 && Math.abs(info.updateTime - info.installTime) < 60 * 1000;
    } catch (e) {
      return false;
    }
  }
}
