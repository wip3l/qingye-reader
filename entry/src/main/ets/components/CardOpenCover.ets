import { ComponentContent, UIContext } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import image from '@ohos.multimedia.image';
import { ReaderRenderFrame } from '../core/reader/ReaderRenderFrame';

class CardOpenCoverView {
  pixelMap: image.PixelMap | null = null;
  color: string = '';

  constructor(pixelMap: image.PixelMap | null, color: string) {
    this.pixelMap = pixelMap;
    this.color = color;
  }
}

@Builder
function cardOpenCoverBuilder(view: CardOpenCoverView) {
  Stack() {
    if (view.pixelMap) {
      Image(view.pixelMap)
        .width('100%')
        .height('100%')
        .objectFit(ImageFit.Fill)
        .syncLoad(true)
        .draggable(false)
    }
  }
  .width('100%')
  .height('100%')
  .backgroundColor(view.color)
  // 盖着的这一小会儿不让点按落到下面的书架上。
  .hitTestBehavior(HitTestMode.Block)
}

/**
 * 从后台被卡片唤起时盖在所有页面上面的一层：要打开的书上次那一页的图，没有图就是一块底色。
 *
 * 唤起时系统先放退后台那一刻的截图（多半是书架），等应用交出第一帧才撤。目标页建起来要几十毫秒，第一帧若等它，
 * 书架就会露出来一下；所以第一帧只画这一层，画完再去建目标页，目标页画好后撤掉。
 * 窗口一显示，框架就把应用当时的画面交给渲染服务当第一帧，不等布局；所以这一层要在窗口显示之前就交过去。
 */
export class CardOpenCover {
  /** 目标页迟迟没画出来也到点撤掉，不会一直挡着。 */
  private static readonly MAX_MS: number = 1500;
  private static uiContext: UIContext | null = null;
  private static content: ComponentContent<CardOpenCoverView> | null = null;
  private static withImage: boolean = false;
  private static timer: number = -1;
  private static shownAt: number = 0;

  /** 在收到点击的同一段同步代码里调用，才赶得上第一帧。盖不上返回 false，照常跳转。 */
  static show(uiContext: UIContext, pixelMap: image.PixelMap | null, color: string): boolean {
    CardOpenCover.hide();
    try {
      const content = new ComponentContent<CardOpenCoverView>(uiContext,
        wrapBuilder<[CardOpenCoverView]>(cardOpenCoverBuilder), new CardOpenCoverView(pixelMap, color));
      uiContext.getOverlayManager().addComponentContent(content);
      CardOpenCover.uiContext = uiContext;
      CardOpenCover.content = content;
    } catch (error) {
      console.warn('盖住打开过程失败:', error);
      return false;
    }
    try {
      // 当场布局并交给渲染服务。等下一次刷新的话，窗口已经显示，第一帧画的还是书架。
      uiContext.animateToImmediately({ duration: 0 }, (): void => {});
    } catch (error) {
      console.warn('提前交出盖图失败:', error);
    }
    CardOpenCover.withImage = !!pixelMap;
    CardOpenCover.shownAt = Date.now();
    CardOpenCover.timer = setTimeout((): void => {
      CardOpenCover.timer = -1;
      CardOpenCover.hide();
    }, CardOpenCover.MAX_MS);
    return true;
  }

  static hasImage(): boolean {
    return CardOpenCover.content !== null && CardOpenCover.withImage;
  }

  /** 查过书库后才知道该盖什么（图晚一步解码好、进度已变所以图不能用、视频是黑底）时换掉内容。 */
  static update(pixelMap: image.PixelMap | null, color: string): void {
    if (!CardOpenCover.content) return;
    CardOpenCover.withImage = !!pixelMap;
    CardOpenCover.content.update(new CardOpenCoverView(pixelMap, color));
  }

  /** 等窗口显示出来并画完一帧。 */
  static async painted(): Promise<void> {
    if (CardOpenCover.uiContext) await ReaderRenderFrame.wait(CardOpenCover.uiContext, 48);
  }

  /** 已经跳到目标页：等它画出来再撤。 */
  static async leave(): Promise<void> {
    const content = CardOpenCover.content;
    const uiContext = CardOpenCover.uiContext;
    if (!content || !uiContext) return;
    // 跳转完成时目标页还没排版，第一帧排版、第二帧才算画出来。
    await ReaderRenderFrame.wait(uiContext, 400);
    await ReaderRenderFrame.wait(uiContext, 400);
    if (CardOpenCover.content === content) CardOpenCover.hide();
  }

  static hide(): void {
    if (CardOpenCover.timer >= 0) clearTimeout(CardOpenCover.timer);
    CardOpenCover.timer = -1;
    const content = CardOpenCover.content;
    const uiContext = CardOpenCover.uiContext;
    CardOpenCover.content = null;
    CardOpenCover.uiContext = null;
    if (!content || !uiContext) return;
    try {
      uiContext.getOverlayManager().removeComponentContent(content);
      content.dispose();
    } catch (error) {
      console.warn('撤掉打开过程的盖图失败:', error);
    }
    hilog.info(0x0000, 'recentCard', 'Open cover image=%{public}s shown=%{public}dms',
      String(CardOpenCover.withImage), Date.now() - CardOpenCover.shownAt);
  }
}
