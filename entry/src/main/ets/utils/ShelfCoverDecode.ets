/**
 * 书架封面要不要同步解码。同步解码是为了书架可见时新建的封面第一帧就带图（关书落地、分组开合不闪空书）；
 * 首页被阅读页、设置页等盖住时没人看得见，一律后台解码。深浅色切换、换主题时 ArkUI 会清掉图片缓存，
 * 按图片节点上已有的 syncLoad 重新加载，再整树重建：被盖住的书架每本书的每张主题封面都在主线程同步重新解码
 * （几十张、近一秒），切换就卡在这里。
 *
 * syncLoad 必须在切换之前就已经改到节点上，所以是可观察的 AppStorage 状态（书架用 @StorageProp 读）。
 * 盖住时等开书、进页面的转场做完再改，免得书架这次刷新挤进转场的帧里；露出时立即改回，关书落地前卡片重建照旧同步。
 */
export class ShelfCoverDecode {
  static readonly KEY: string = 'shelfCoverAsyncDecode';
  private static readonly COVER_DELAY_MS: number = 800;
  private static timerId: number = -1;

  static setCovered(covered: boolean): void {
    if (ShelfCoverDecode.timerId >= 0) clearTimeout(ShelfCoverDecode.timerId);
    ShelfCoverDecode.timerId = -1;
    if (!covered) {
      if (AppStorage.get<boolean>(ShelfCoverDecode.KEY) === true) AppStorage.setOrCreate(ShelfCoverDecode.KEY, false);
      return;
    }
    ShelfCoverDecode.timerId = setTimeout((): void => {
      ShelfCoverDecode.timerId = -1;
      AppStorage.setOrCreate(ShelfCoverDecode.KEY, true);
    }, ShelfCoverDecode.COVER_DELAY_MS);
  }
}
