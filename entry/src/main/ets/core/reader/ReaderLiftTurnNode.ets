import { UIContext } from '@ohos.arkui.UIContext';
import { DrawContext, FrameNode, NodeController, RenderNode } from '@ohos.arkui.node';
import image from '@ohos.multimedia.image';
import { ReaderLiftSoftPage, ReaderLiftTurnFrame, ReaderLiftTurnPainter } from './ReaderLiftTurnPainter';
import { ReaderPageRasterizer } from './ReaderPageRasterizer';

class ReaderLiftTurnRenderNode extends RenderNode {
  painter: ReaderLiftTurnPainter | null = null;
  turn: ReaderLiftTurnFrame | null = null;
  density: number = 1;

  draw(context: DrawContext): void {
    if (!this.painter || !this.turn) return;
    // 这里抛出的异常没有别处能接，会直接带走整个应用。
    try {
      this.painter.paint(context.canvas, this.turn, context.sizeInPixel.width, context.sizeInPixel.height,
        this.density);
    } catch (error) {
      console.warn('[LiftTurn] paint failed:', error);
    }
  }
}

/**
 * 「升起」翻页的画布：放进 NodeContainer 常驻，翻页时每帧 show 一次，平时不画任何东西。
 * 每一帧的形状都不是进度的线性函数，所以由翻页动画逐帧驱动，不能用属性动画。
 */
export class ReaderLiftTurnController extends NodeController {
  readonly painter: ReaderLiftTurnPainter = new ReaderLiftTurnPainter();
  private sheet: ReaderLiftTurnRenderNode | null = null;
  private width: number = 0;
  private height: number = 0;

  makeNode(uiContext: UIContext): FrameNode | null {
    const root = new FrameNode(uiContext);
    // 外面 NodeContainer 的 HitTestMode.None 管不到这个子节点：它常驻全屏，自己也要放行，否则压在下面的网页和 PDF
    // 收不到点按和拖动。
    root.commonAttribute.width('100%').height('100%').hitTestBehavior(HitTestMode.None);
    const sheet = new ReaderLiftTurnRenderNode();
    sheet.painter = this.painter;
    sheet.density = uiContext.vp2px(1);
    sheet.clipToFrame = true;
    sheet.frame = { x: 0, y: 0, width: this.width, height: this.height };
    root.getRenderNode()?.appendChild(sheet);
    this.sheet = sheet;
    return root;
  }

  /** 画布大小（vp），必须与翻页的页面一样大。 */
  resize(width: number, height: number): void {
    if (this.width === width && this.height === height) return;
    this.width = width;
    this.height = height;
    if (this.sheet) this.sheet.frame = { x: 0, y: 0, width: width, height: height };
  }

  mounted(): boolean {
    return this.sheet !== null;
  }

  /** 画一帧；传空清掉画面并放开位图。 */
  show(frame: ReaderLiftTurnFrame | null): void {
    const sheet = this.sheet;
    if (!sheet || (!frame && !sheet.turn)) return;
    sheet.turn = frame;
    sheet.invalidate();
  }

  aboutToDisappear(): void {
    this.show(null);
    this.sheet = null;
  }
}

/** 一次「升起」翻页要用的东西。位图归调用方，close 之后再放。 */
export class ReaderLiftTurnSetup {
  /** 正在看的页和目标页的整页贴图；往后翻时 back 可以为空，露出来的由界面上的真页面呈现。 */
  front: image.PixelMap | null = null;
  back: image.PixelMap | null = null;
  /** 事先备好的模糊；没有就在 open 里现做。 */
  frontSoft: ReaderLiftSoftPage | null = null;
  backSoft: ReaderLiftSoftPage | null = null;
  /** 1 往后翻：正在看的那页升起飘走；-1 往回翻：上一页飘回来盖上。 */
  direction: number = 1;
  /** 页面大小（vp）与每 vp 多少像素。 */
  width: number = 0;
  height: number = 0;
  density: number = 1;
  vertical: boolean = false;
  mirrored: boolean = false;
  paper: string = '#FFFFFF';
  dark: boolean = false;
}

/** 正文、漫画、文件排版与 PDF 共用：管一次翻页里两张贴图、它们的模糊和画布。 */
export class ReaderLiftTurnStage {
  readonly controller: ReaderLiftTurnController = new ReaderLiftTurnController();
  private frame: ReaderLiftTurnFrame | null = null;
  private direction: number = 0;

  ready(): boolean {
    return this.frame !== null;
  }

  /**
   * 备好两页，随后逐帧调 draw。升起的那张会被修成圆角纸片（改的是传入的位图）。翻到一半目标页才截好时可以再调一次，
   * 没换的那张沿用已经做好的模糊。
   */
  open(setup: ReaderLiftTurnSetup): void {
    const forward = setup.direction > 0;
    const sheet = forward ? setup.front : setup.back;
    const last = this.frame;
    const kept = last && last.sheet === sheet && last.sheetSoft ? last.sheetSoft.retain() : null;
    this.close();
    if (!sheet) return;
    const width = setup.width * setup.density;
    const height = setup.height * setup.density;
    const frame = new ReaderLiftTurnFrame();
    frame.sheet = sheet;
    frame.under = forward ? setup.back : setup.front;
    const sheetSoft = forward ? setup.frontSoft : setup.backSoft;
    const underSoft = forward ? setup.backSoft : setup.frontSoft;
    if (kept) {
      frame.sheetSoft = kept;
    } else if (sheetSoft) {
      frame.sheetSoft = sheetSoft.retain();
    } else {
      // 目标页还没截好时用的纸色占位只有几十像素，拉伸着用，不能照整页去切角。
      if (sheet.getImageInfoSync().size.width > width / 2) ReaderLiftTurnPainter.trimSheet(sheet, setup.density);
      frame.sheetSoft = ReaderLiftTurnPainter.soften(sheet, width, height, setup.density);
    }
    if (underSoft) {
      frame.underSoft = underSoft.retain();
    } else if (frame.under) {
      frame.underSoft = ReaderLiftTurnPainter.soften(frame.under, width, height, setup.density, true);
    }
    frame.vertical = setup.vertical;
    frame.mirrored = setup.mirrored;
    frame.dark = setup.dark;
    frame.paper = ReaderPageRasterizer.parseColor(setup.paper);
    this.frame = frame;
    this.direction = forward ? 1 : -1;
    this.controller.resize(setup.width, setup.height);
  }

  /** travelled：这次翻页走了多少（0 起点，1 翻完）。 */
  draw(travelled: number): void {
    const frame = this.frame;
    if (!frame) return;
    frame.progress = Math.max(0, Math.min(1, this.direction > 0 ? travelled : 1 - travelled));
    this.controller.show(frame);
  }

  close(): void {
    const frame = this.frame;
    this.frame = null;
    this.direction = 0;
    this.controller.show(null);
    if (!frame) return;
    if (frame.sheetSoft) frame.sheetSoft.release();
    if (frame.underSoft) frame.underSoft.release();
  }
}

class ReaderLiftSoftEntry {
  key: string;
  soft: ReaderLiftSoftPage;

  constructor(key: string, soft: ReaderLiftSoftPage) {
    this.key = key;
    this.soft = soft;
  }
}

/** 趁空闲备好的模糊：正在看的页、上一页、下一页各一份，再留一份给刚翻过去的；放不下时先丢最久没用过的。 */
export class ReaderLiftSoftCache {
  private static readonly CAPACITY: number = 4;
  private entries: ReaderLiftSoftEntry[] = [];

  get(key: string): ReaderLiftSoftPage | null {
    const index = this.entries.findIndex((item: ReaderLiftSoftEntry): boolean => item.key === key);
    if (index < 0) return null;
    const entry = this.entries.splice(index, 1)[0];
    this.entries.push(entry);
    return entry.soft;
  }

  /** 接管 soft 建好时的那份引用。 */
  put(key: string, soft: ReaderLiftSoftPage): void {
    const kept: ReaderLiftSoftEntry[] = [];
    for (const entry of this.entries) {
      if (entry.key === key) entry.soft.release(); else kept.push(entry);
    }
    kept.push(new ReaderLiftSoftEntry(key, soft));
    while (kept.length > ReaderLiftSoftCache.CAPACITY) kept.shift()?.soft.release();
    this.entries = kept;
  }

  clear(): void {
    for (const entry of this.entries) entry.soft.release();
    this.entries = [];
  }
}
