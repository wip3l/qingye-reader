import { NodeContent } from '@ohos.arkui.node';
import image from '@ohos.multimedia.image';
import readerNative from 'libreader_native.so';
import { ReaderRippleOrigin, ReaderRippleTurnGeometry } from './ReaderRippleTurnGeometry';

/** 一次「水波」翻页要用的东西。位图归调用方，close 之后再放。 */
export class ReaderRippleTurnSetup {
  /** 正在看的页和目标页的整页贴图。 */
  oldPage: image.PixelMap | null = null;
  newPage: image.PixelMap | null = null;
  /** 页面大小（vp）与每 vp 多少像素。 */
  width: number = 0;
  height: number = 0;
  density: number = 1;
  /** 水波从哪里荡开（vp）。 */
  origin: ReaderRippleOrigin = new ReaderRippleOrigin(0, 0);
  dark: boolean = false;
}

/**
 * 「水波」翻页的画布，正文、漫画、文件排版与 PDF 共用。用 ContentSlot(stage.content) 常驻在页面上面，平时什么也不画；
 * 每一帧的形状都不是进度的线性函数，所以由翻页动画逐帧调 draw。
 */
export class ReaderRippleTurnStage {
  readonly content: NodeContent = new NodeContent();
  private id: number = 0;
  private opened: boolean = false;
  private reach: number = 1;
  private density: number = 1;
  private origin: ReaderRippleOrigin = new ReaderRippleOrigin(0, 0);

  ready(): boolean {
    return this.opened;
  }

  /** 备好两页，随后逐帧调 draw。返回 false 表示画布或贴图用不了，调用方改用别的过渡。 */
  open(setup: ReaderRippleTurnSetup): boolean {
    this.close();
    if (!setup.oldPage || !setup.newPage || !this.mounted()) return false;
    this.density = setup.density;
    this.origin = setup.origin;
    this.reach = ReaderRippleTurnGeometry.reach(setup.width, setup.height, setup.origin.x, setup.origin.y);
    this.opened = readerNative.rippleSetPages(this.id, setup.oldPage, setup.newPage, setup.width * setup.density,
      setup.height * setup.density, setup.density, setup.dark);
    return this.opened;
  }

  /** travelled：这次翻页走了多少（0 起点，1 翻完）。 */
  draw(travelled: number): void {
    if (!this.opened) return;
    const progress = Math.max(0, Math.min(1, travelled));
    readerNative.rippleShow(this.id, this.origin.x * this.density, this.origin.y * this.density,
      ReaderRippleTurnGeometry.radius(progress, this.reach) * this.density,
      ReaderRippleTurnGeometry.strength(progress, this.reach));
  }

  close(): void {
    if (!this.opened) return;
    this.opened = false;
    readerNative.rippleClear(this.id);
  }

  /** 页面销毁时调用，之后不能再用。 */
  dispose(): void {
    this.close();
    if (this.id > 0) readerNative.rippleDispose(this.id);
    this.id = 0;
  }

  private mounted(): boolean {
    if (this.id > 0) return true;
    try {
      const id = readerNative.rippleCreate();
      if (readerNative.rippleMount(id, this.content)) this.id = id; else readerNative.rippleDispose(id);
    } catch (error) {
      console.warn('[RippleTurn] mount failed:', error);
    }
    return this.id > 0;
  }
}
