/**
 * 开书、关书动画期间不做的事等在这里：读整个书架（云同步、桌面卡片）要占住主线程几十毫秒，正好落在书回到架上、
 * 挪位的动画里时画面会停住再跳一下。期限是 ReaderShelfCoverOpening 的 SHELF_BOOK_MOTION_UNTIL_KEY；这里不引用
 * 那个组件文件，免得桌面卡片进程跟着加载它。
 */
const MOTION_UNTIL_KEY: string = 'shelfBookMotionUntil';
/** 期限只管到书落地；随后的刷新、按新顺序挪位还要大约这么久。 */
const REFRESH_AND_REORDER_MS: number = 1000;

/** 动画途中期限会往后延（书柜里书要转回架上），到点再看一次；最近没有开书、关书时立即返回。 */
export async function waitShelfBookMotion(): Promise<void> {
  for (let turn = 0; turn < 5; turn++) {
    const left = (AppStorage.get<number>(MOTION_UNTIL_KEY) || 0) + REFRESH_AND_REORDER_MS - Date.now();
    if (left <= 0) return;
    await new Promise<void>((resolve: () => void): void => {
      setTimeout(resolve, Math.min(left, 2000));
    });
  }
}
