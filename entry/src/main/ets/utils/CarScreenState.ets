import { common, Context } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import preferences from '@ohos.data.preferences';
import lazy { smartMobilityCommon } from '@kit.CarKit';

/**
 * 应用是否显示在车机屏上（鸿蒙智行超级桌面或 HiCar）。
 *
 * 应用始终在手机上运行；车机屏是手机上的一块虚拟屏，Car Kit 给出这块屏的编号（DISPLAY_ID），
 * 和窗口当前所在屏的编号一致就是在车机上。手机与车机之间来回迁移时窗口换屏，所以除了 Car Kit 的连接
 * 状态，还要听窗口的 displayIdChange。只有被华为加进白名单的应用才拿到车机尺寸的全屏窗口，没在名单里时
 * 车机上仍是手机比例的竖窗，首页按窗口宽高决定用不用车机布局（Index.carLayoutActive），这里只报告“在车机上”。
 *
 * 实验室 › 车机布局预览：手机横屏、平板上也用车机布局，方便没有车时看效果。只存本机，不参与云同步。
 */
export class CarScreenState {
  /** 窗口在车机屏上。 */
  static readonly KEY_ON_CAR: string = 'carScreenOnCar';
  /** 实验室开关：不在车机上也用车机布局。 */
  static readonly KEY_PREVIEW: string = 'labCarLayoutPreview';
  private static readonly STORE: string = 'display_lab_settings';
  private static readonly SYSCAP: string = 'SystemCapability.CarService.DistributedEngine';
  private static context: common.UIAbilityContext | null = null;
  private static mainWindow: window.Window | null = null;
  private static listening: boolean = false;
  private static displayId: number = -1;
  private static statusCallback: (info: smartMobilityCommon.SmartMobilityInfo) => void =
    (_info: smartMobilityCommon.SmartMobilityInfo): void => CarScreenState.refresh();
  private static displayCallback: (displayId: number) => void = (displayId: number): void => {
    CarScreenState.displayId = displayId;
    CarScreenState.refresh();
  };

  /**
   * 该不该用车机布局：在车机屏上或实验室预览打开，并且窗口是够宽的横屏（vp）。
   * 没进超级桌面全屏白名单时车机给的是手机比例竖窗，这里就是 false，仍走手机界面。
   */
  static layoutFits(width: number, height: number): boolean {
    const wanted = AppStorage.get<boolean>(CarScreenState.KEY_ON_CAR) === true ||
      AppStorage.get<boolean>(CarScreenState.KEY_PREVIEW) === true;
    return wanted && width >= 900 && width > height * 1.2;
  }

  static async loadPreview(context: Context): Promise<void> {
    const store = await preferences.getPreferences(context, CarScreenState.STORE);
    const value = await store.get(CarScreenState.KEY_PREVIEW, false);
    AppStorage.setOrCreate(CarScreenState.KEY_PREVIEW, value === true);
  }

  static async savePreview(context: Context, value: boolean): Promise<void> {
    AppStorage.setOrCreate(CarScreenState.KEY_PREVIEW, value);
    const store = await preferences.getPreferences(context, CarScreenState.STORE);
    await store.put(CarScreenState.KEY_PREVIEW, value);
    await store.flush();
  }

  /** 主窗口加载页面之前就要知道是不是在车机屏上时用；还没 attach，只按系统配置里的屏幕编号判断。 */
  static startsOnCar(context: common.UIAbilityContext): boolean {
    CarScreenState.context = context;
    return CarScreenState.onCarDisplay();
  }

  /** 主窗口加载页面之后调用。 */
  static attach(context: common.UIAbilityContext, mainWindow: window.Window): void {
    CarScreenState.context = context;
    CarScreenState.detachWindow();
    CarScreenState.mainWindow = mainWindow;
    try {
      CarScreenState.displayId = mainWindow.getWindowProperties().displayId ?? -1;
      mainWindow.on('displayIdChange', CarScreenState.displayCallback);
    } catch (error) {
      console.warn('[CarScreen] 监听窗口换屏失败:', error);
    }
    if (!CarScreenState.listening && CarScreenState.supported()) {
      try {
        smartMobilityCommon.getSmartMobilityAwareness().on('smartMobilityStatus',
          [smartMobilityCommon.SmartMobilityType.SUPER_LAUNCHER, smartMobilityCommon.SmartMobilityType.HICAR],
          CarScreenState.statusCallback);
        CarScreenState.listening = true;
      } catch (error) {
        console.warn('[CarScreen] 监听车机连接失败:', error);
      }
    }
    CarScreenState.refresh();
  }

  static detach(): void {
    CarScreenState.detachWindow();
    if (CarScreenState.listening) {
      CarScreenState.listening = false;
      try {
        smartMobilityCommon.getSmartMobilityAwareness().off('smartMobilityStatus',
          [smartMobilityCommon.SmartMobilityType.SUPER_LAUNCHER, smartMobilityCommon.SmartMobilityType.HICAR],
          CarScreenState.statusCallback);
      } catch (error) {
        console.warn('[CarScreen] 取消车机连接监听失败:', error);
      }
    }
    AppStorage.setOrCreate(CarScreenState.KEY_ON_CAR, false);
  }

  /** 配置变化（窗口迁到别的屏时 displayId 跟着变）、回到前台时重新判断。 */
  static refresh(): void {
    const onCar = CarScreenState.onCarDisplay();
    if (AppStorage.get<boolean>(CarScreenState.KEY_ON_CAR) !== onCar) {
      AppStorage.setOrCreate(CarScreenState.KEY_ON_CAR, onCar);
    }
  }

  private static detachWindow(): void {
    if (!CarScreenState.mainWindow) return;
    try {
      CarScreenState.mainWindow.off('displayIdChange', CarScreenState.displayCallback);
    } catch (_) {
    }
    CarScreenState.mainWindow = null;
  }

  private static supported(): boolean {
    try {
      return canIUse(CarScreenState.SYSCAP);
    } catch (_) {
      return false;
    }
  }

  private static currentDisplayId(): number {
    if (CarScreenState.displayId >= 0) return CarScreenState.displayId;
    const fromConfig = CarScreenState.context?.config?.displayId;
    return typeof fromConfig === 'number' ? fromConfig : -1;
  }

  private static onCarDisplay(): boolean {
    if (!CarScreenState.supported()) return false;
    const current = CarScreenState.currentDisplayId();
    if (current < 0) return false;
    try {
      const awareness = smartMobilityCommon.getSmartMobilityAwareness();
      const types = [smartMobilityCommon.SmartMobilityType.SUPER_LAUNCHER, smartMobilityCommon.SmartMobilityType.HICAR];
      for (const type of types) {
        const info = awareness.getSmartMobilityStatus(type);
        if (info.status !== smartMobilityCommon.SmartMobilityStatus.RUNNING) continue;
        const carDisplay = Number(info.data?.['DISPLAY_ID']);
        if (Number.isFinite(carDisplay) && carDisplay === current) return true;
      }
    } catch (error) {
      console.warn('[CarScreen] 查询车机连接失败:', error);
    }
    return false;
  }
}
