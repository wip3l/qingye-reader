import { curves, router } from '@kit.ArkUI';
import { webview } from '@kit.ArkWeb';
import { fileUri } from '../platform/FileUri';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { PageScaffold } from '../components/common/PageScaffold';
import { SettingRow, SettingSwitchRow } from '../components/common/SettingRow';
import { ShelfCustomOrnament, ShelfOrnaments } from '../utils/ShelfOrnaments';
import { ShelfCustomOrnamentStore } from '../utils/ShelfCustomOrnamentStore';
import { PreparedOrnamentImage, ShelfOrnamentImage } from '../utils/ShelfOrnamentImage';
import { ThemedDialog } from '../utils/ThemedDialog';
import { HdsFeedback } from '../utils/HdsFeedback';

const DIM_FILTER: number[] = [0.9, 0, 0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 0.9, 0, 0, 0, 0, 0, 1, 0];
const PLAIN_FILTER: number[] = [1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 1, 0];
/** 预览里一层书柜的高度和板的位置，书和摆件都按书柜里的真实大小画。 */
const PREVIEW_HEIGHT: number = 186;
const PREVIEW_BOARD: number = 160;

/**
 * 添加或调整一件用户摆件。参数：
 * - uri + mode（image / svg / cutout）：新加一件，先把图收拾好（SVG 用隐藏的网页画成 PNG，照片走系统抠图）；
 * - id：调整已有的一件；同时给了 uri 就是给它换图。
 * 上面是一小段书柜，摆件按真实大小和旁边的书站在一起，点一下看点按效果；下面改名字、高度、效果和深色调暗。
 */
@Entry
@Component
struct ShelfCustomOrnamentEditPage {
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @State working: boolean = false;
  @State failure: string = '';
  @State imageUri: string = '';
  @State aspect: number = 1;
  @State opaque: boolean = false;
  @State name: string = '';
  @State pieceHeight: number = 72;
  @State effect: string = 'sway';
  @State dimInDark: boolean = true;
  @State saving: boolean = false;
  @State swing: number = 0;
  @State hopY: number = 0;
  @State press: number = 1;
  @State svgHtml: string = '';
  private editId: string = '';
  private sourceUri: string = '';
  private mode: string = 'image';
  private tempPath: string = '';
  private svgPolls: number = 0;
  private svgTimer: number = -1;
  private closed: boolean = false;
  private webController: webview.WebviewController = new webview.WebviewController();

  aboutToAppear(): void {
    const params = (router.getParams() ?? {}) as Record<string, string>;
    this.editId = typeof params.id === 'string' ? params.id : '';
    this.sourceUri = typeof params.uri === 'string' ? params.uri : '';
    this.mode = ['image', 'svg', 'cutout'].includes(params.mode) ? params.mode : 'image';
    const existing = this.editId ? ShelfOrnaments.custom(this.editId) : undefined;
    if (this.editId && !existing) {
      this.failure = '这件摆件已经删除了';
      return;
    }
    if (existing) {
      this.name = existing.name;
      this.pieceHeight = existing.height;
      this.effect = existing.effect;
      this.dimInDark = existing.dimInDark;
      this.aspect = existing.aspect;
      this.imageUri = existing.uri;
    } else {
      this.name = this.defaultName();
    }
    if (this.sourceUri) this.process();
    this.syncBars();
  }

  onPageShow(): void {
    this.syncBars();
  }

  aboutToDisappear(): void {
    this.closed = true;
    if (this.svgTimer >= 0) clearTimeout(this.svgTimer);
    ShelfOrnamentImage.removeTemp(this.tempPath);
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      PageScaffold({ title: this.editId && !this.sourceUri ? '调整摆件' : (this.editId ? '换一张图' : '添加摆件'),
        content: () => {
          this.pageContent()
        } })
      if (this.svgHtml) {
        // 只拿来把 SVG 画成 PNG，不显示。
        Web({ src: '', controller: this.webController })
          .width(4)
          .height(4)
          .opacity(0)
          .hitTestBehavior(HitTestMode.None)
          .javaScriptAccess(true)
          .fileAccess(false)
          .domStorageAccess(false)
          .onlineImageAccess(false)
          .onControllerAttached((): void => {
            this.webController.loadData(this.svgHtml, 'text/html', 'UTF-8');
          })
          .onPageEnd((): void => this.pollSvg())
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pageColor())
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  pageContent() {
    this.preview()
    if (this.opaque && !this.working && !this.failure) {
      Text('这张图没有透明的地方，摆出来会带着整块底色。想只留下主体，可以换成透明底的图，或者用照片抠图。')
        .fontSize(AppFontSize.CAPTION)
        .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD })
    }
    Column() {
      SettingRow({ title: '名字' }) {
        TextInput({ text: this.name, placeholder: '给它起个名字' })
          .maxLength(12)
          .width(170)
          .height(36)
          .fontSize(AppFontSize.BODY)
          .textAlign(TextAlign.End)
          .backgroundColor(Color.Transparent)
          .fontColor(this.primaryTextColor())
          .placeholderColor(this.subTextColor())
          .onChange((value: string): void => {
            this.name = value;
          })
      }
      SettingRow({ title: '高度', description: '书柜里的书大约高 120～138' }) {
        Text(`${Math.round(this.pieceHeight)}`)
          .fontSize(AppFontSize.BODY)
          .fontColor(this.primaryTextColor())
          .margin({ left: AppSpacing.MD })
      }
      Row({ space: AppSpacing.MD }) {
        Text('小')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
        Slider({ value: this.pieceHeight, min: ShelfOrnaments.CUSTOM_MIN_HEIGHT, max: ShelfOrnaments.CUSTOM_MAX_HEIGHT,
          step: 1 })
          .layoutWeight(1)
          .height(36)
          .selectedColor(ThemeRuntime.accentColor(this.appDarkMode))
          .blockColor(ThemeRuntime.accentColor(this.appDarkMode))
          .trackColor(this.appDarkMode ? '#33FFFFFF' : '#1F000000')
          .accessibilityText('摆件高度')
          .onChange((value: number): void => {
            this.pieceHeight = Math.round(value);
          })
        Text('大')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: AppSpacing.SM })
      SettingRow({ title: '点一下', description: '书架设置里关了“点按动效”时都只轻轻按一下' }) {
        Row({ space: AppSpacing.SM }) {
          this.effectChoice('none', '不动')
          this.effectChoice('sway', '轻轻晃')
          this.effectChoice('hop', '弹一下')
        }
        .margin({ left: AppSpacing.MD })
      }
      SettingSwitchRow({
        title: '深色模式下调暗',
        description: '和自带的摆件一样压暗一成；本身就是暗色的图可以关掉',
        isOn: this.dimInDark,
        showDivider: false,
        onChange: (value: boolean) => {
          this.dimInDark = value;
        }
      })
    }
    .width('calc(100% - 24vp)')
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.LG })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.cardColor())

    Text(this.saving ? '正在保存…' : '保存')
      .fontSize(AppFontSize.BODY)
      .fontWeight(FontWeight.Medium)
      .fontColor(ThemeRuntime.onFillColor(ThemeRuntime.accentColor(this.appDarkMode)))
      .textAlign(TextAlign.Center)
      .width('calc(100% - 24vp)')
      .height(46)
      .margin({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.XXL })
      .borderRadius(23)
      .backgroundColor(ThemeRuntime.accentColor(this.appDarkMode))
      .opacity(this.canSave() ? 1 : 0.4)
      .enabled(this.canSave())
      .onClick(() => this.save())
    if (this.editId) {
      Text('删除这件摆件')
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
        .textAlign(TextAlign.Center)
        .width('100%')
        .height(44)
        .margin({ top: AppSpacing.MD })
        .onClick(() => this.confirmRemove())
    }
  }

  @Builder
  preview() {
    Stack({ alignContent: Alignment.TopStart }) {
      // 背板和一块搁板。
      Row()
        .width('100%')
        .height(10)
        .backgroundColor(this.appDarkMode ? '#3A3631' : '#E7DFD2')
        .position({ x: 0, y: PREVIEW_BOARD })
      Row() {
        this.sampleBook(26, 128, this.appDarkMode ? '#4B5B6B' : '#8FA7BA')
        this.sampleBook(20, 118, this.appDarkMode ? '#6B5444' : '#C9A27E')
        Stack({ alignContent: Alignment.Bottom }) {
          if (this.working) {
            Column({ space: AppSpacing.SM }) {
              LoadingProgress()
                .width(28)
                .height(28)
                .color(this.subTextColor())
              Text(this.mode === 'cutout' ? '正在抠图…' : '正在处理…')
                .fontSize(AppFontSize.CAPTION)
                .fontColor(this.subTextColor())
            }
            .width(110)
            .height(120)
            .justifyContent(FlexAlign.Center)
          } else if (this.failure) {
            Text(this.failure)
              .fontSize(AppFontSize.CAPTION)
              .fontColor(ThemeRuntime.dangerColor(this.appDarkMode))
              .width(140)
              .height(120)
              .textAlign(TextAlign.Center)
          } else if (this.imageUri) {
            // 落在板上的一小团影子，和书柜里一样。
            Row()
              .width(this.previewWidth() * 0.86)
              .height(6)
              .borderRadius(3)
              .radialGradient({ center: [this.previewWidth() * 0.43, 3], radius: this.previewWidth() * 0.43,
                colors: [[this.appDarkMode ? '#73000000' : '#42302418', 0], ['#00302418', 1]] })
              .translate({ y: 3 })
            Image(this.imageUri)
              .width(this.previewWidth())
              .height(this.previewHeight())
              .objectFit(ImageFit.Contain)
              .draggable(false)
              .colorFilter(this.appDarkMode && this.dimInDark ? DIM_FILTER : PLAIN_FILTER)
              .rotate({ angle: this.swing, centerX: '50%', centerY: '100%' })
              .translate({ y: this.hopY })
              .scale({ x: this.press, y: this.press, centerX: '50%', centerY: '100%' })
              .accessibilityText('摆件预览，点一下看效果')
              .onClick(() => this.playEffect())
          }
        }
        .margin({ left: 14, right: 14 })
        this.sampleBook(22, 132, this.appDarkMode ? '#5A4A63' : '#B49AC4')
      }
      .alignItems(VerticalAlign.Bottom)
      .height(PREVIEW_BOARD)
      .padding({ left: AppSpacing.XL })
    }
    .width('calc(100% - 24vp)')
    .height(PREVIEW_HEIGHT)
    .margin({ left: AppSpacing.LG, right: AppSpacing.LG, top: AppSpacing.MD })
    .borderRadius(ThemeRuntime.cardRadius())
    .clip(true)
    .backgroundColor(this.appDarkMode ? '#26231F' : '#F6F1E8')
  }

  @Builder
  sampleBook(width: number, height: number, color: string) {
    Column()
      .width(width)
      .height(height)
      .borderRadius({ topLeft: 2, topRight: 2 })
      .backgroundColor(color)
  }

  @Builder
  effectChoice(value: string, label: string) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.effect === value ? ThemeRuntime.selectedChipTextColor(this.appDarkMode) : this.primaryTextColor())
      .height(32)
      .padding({ left: 12, right: 12 })
      .borderRadius(16)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.effect === value ? ThemeRuntime.selectedChipColor(this.appDarkMode) : Color.Transparent)
      .border({ width: this.effect === value ? 0 : 1, color: ThemeRuntime.hairlineColor(this.appDarkMode) })
      .accessibilityText(`点一下${label}${this.effect === value ? '，已选' : ''}`)
      .onClick(() => {
        this.effect = value;
        this.playEffect();
      })
  }

  previewWidth(): number {
    return ShelfOrnaments.customWidthOf(this.aspect, this.pieceHeight);
  }

  previewHeight(): number {
    return ShelfOrnaments.customHeightOf(this.aspect, this.pieceHeight);
  }

  canSave(): boolean {
    return !this.working && !this.saving && !this.failure && !!this.imageUri;
  }

  defaultName(): string {
    if (this.mode === 'cutout') return '照片摆件';
    let text = this.sourceUri;
    try {
      text = decodeURIComponent(text);
    } catch (_) {
      // 用原样的。
    }
    const last = text.split('?')[0].split('/').pop() ?? '';
    const stem = last.replace(/\.[A-Za-z0-9]{2,5}$/, '').trim();
    // 图库给的常是 IMG_20261210_… 这种，没什么意思，就不拿来当名字。
    if (!stem || /^(IMG|VID|Screenshot|mmexport|wx_camera)[_\-\d]/i.test(stem) || /^\d+$/.test(stem)) {
      return `摆件 ${ShelfOrnaments.customs().length + 1}`;
    }
    return stem.substring(0, 12);
  }

  async process(): Promise<void> {
    this.working = true;
    this.failure = '';
    try {
      if (this.mode === 'svg') {
        // 交给隐藏的网页去画，画好由 pollSvg 接着处理。
        this.svgHtml = ShelfOrnamentImage.svgHtml(ShelfOrnamentImage.readBytes(this.sourceUri));
        return;
      }
      const prepared = this.mode === 'cutout' ?
        await ShelfOrnamentImage.cutoutUri(getContext(this), this.sourceUri) :
        await ShelfOrnamentImage.prepareUri(getContext(this), this.sourceUri);
      this.accept(prepared);
    } catch (e) {
      this.fail(e, this.mode === 'cutout' ? '没能抠出来，换一张主体清楚的照片试试' : '读不了这张图');
    }
  }

  pollSvg(): void {
    if (this.closed || !this.svgHtml) return;
    if (this.svgTimer >= 0) clearTimeout(this.svgTimer);
    this.svgTimer = setTimeout(async (): Promise<void> => {
      this.svgTimer = -1;
      if (this.closed) return;
      let value = '';
      try {
        const raw = await this.webController.runJavaScript('window.__ornament || ""');
        value = String(JSON.parse(raw) ?? '');
      } catch (_) {
        value = '';
      }
      if (value.startsWith('data:')) {
        this.svgHtml = '';
        try {
          const map = await ShelfOrnamentImage.decodeBuffer(ShelfOrnamentImage.dataUrlBytes(value));
          this.accept(await ShelfOrnamentImage.prepare(getContext(this), map));
        } catch (e) {
          this.fail(e, '这个 SVG 画不出来');
        }
      } else if (value.startsWith('error:') || ++this.svgPolls > 50) {
        this.svgHtml = '';
        this.fallbackSvg(value.startsWith('error:') ? value.substring(6) : '这个 SVG 画不出来');
      } else {
        this.pollSvg();
      }
    }, 150);
  }

  /** 网页没画出来时让系统直接解码 SVG（渐变可能只剩单色），还不行才报错。 */
  async fallbackSvg(message: string): Promise<void> {
    try {
      this.accept(await ShelfOrnamentImage.prepareUri(getContext(this), this.sourceUri));
    } catch (e) {
      this.fail(e, message);
    }
  }

  accept(prepared: PreparedOrnamentImage): void {
    if (this.closed) {
      ShelfOrnamentImage.removeTemp(prepared.path);
      return;
    }
    ShelfOrnamentImage.removeTemp(this.tempPath);
    this.tempPath = prepared.path;
    this.aspect = prepared.aspect;
    this.opaque = prepared.opaque && this.mode !== 'cutout';
    this.imageUri = fileUri.getUriFromPath(prepared.path);
    if (!this.editId) {
      // 新加的按形状给个顺眼的高度：高瘦的高一点，扁宽的矮一点。
      this.pieceHeight = prepared.aspect < 0.6 ? 96 : (prepared.aspect > 1.4 ? 56 : 72);
    }
    this.working = false;
  }

  fail(e: Object | null | undefined, message: string): void {
    console.warn('处理摆件图片失败:', e);
    const text = e instanceof Error && /主体|全透明|空的/.test(e.message) ? e.message : message;
    this.failure = text;
    this.working = false;
  }

  playEffect(): void {
    const ui = this.getUIContext();
    if (this.effect === 'sway') {
      const steps: number[] = [7, -5.5, 3.6, -2.2, 1, 0];
      const times: number[] = [220, 320, 300, 280, 240, 200];
      ui.keyframeAnimateTo({ iterations: 1 }, steps.map((angle: number, index: number): KeyframeState => {
        const state: KeyframeState = { duration: times[index], curve: Curve.EaseInOut,
          event: (): void => { this.swing = angle; } };
        return state;
      }));
    } else if (this.effect === 'hop') {
      ui.keyframeAnimateTo({ iterations: 1 }, [
        { duration: 90, curve: Curve.EaseOut, event: (): void => { this.press = 0.92; } },
        { duration: 200, curve: Curve.EaseOut, event: (): void => {
          this.press = 1.03;
          this.hopY = -Math.min(18, this.previewHeight() * 0.22);
        } },
        { duration: 180, curve: Curve.EaseIn, event: (): void => {
          this.press = 1;
          this.hopY = 0;
        } },
        { duration: 70, curve: Curve.EaseOut, event: (): void => { this.press = 0.95; } },
        { duration: 260, curve: curves.springMotion(0.3, 0.55), event: (): void => { this.press = 1; } }
      ]);
    }
  }

  async save(): Promise<void> {
    if (!this.canSave()) return;
    this.saving = true;
    const context = getContext(this);
    try {
      const draft = new ShelfCustomOrnament();
      draft.id = this.editId;
      draft.name = this.name.trim() || `摆件 ${ShelfOrnaments.customs().length + (this.editId ? 0 : 1)}`;
      draft.aspect = this.aspect;
      draft.height = this.pieceHeight;
      draft.effect = this.effect;
      draft.dimInDark = this.dimInDark;
      if (this.editId) {
        const existing = ShelfOrnaments.custom(this.editId);
        draft.source = this.sourceUri ? this.mode : (existing?.source ?? 'image');
        await ShelfCustomOrnamentStore.update(context, draft, this.sourceUri ? this.tempPath : '');
        HdsFeedback.showToast('已保存');
      } else {
        draft.source = this.mode;
        const added = await ShelfCustomOrnamentStore.add(context, this.tempPath, draft);
        await ShelfCustomOrnamentStore.setShown(context, added.id, true);
        HdsFeedback.showToast('已摆上书柜，长按可以拖到别的地方');
      }
      router.back();
    } catch (e) {
      console.warn('保存摆件失败:', e);
      HdsFeedback.showToast(e instanceof Error && e.message.startsWith('最多') ?
        `自己的摆件最多 ${ShelfOrnaments.CUSTOM_MAX} 件` : '保存失败');
      this.saving = false;
    }
  }

  async confirmRemove(): Promise<void> {
    try {
      const result = await ThemedDialog.showDialog(this.getUIContext(), {
        title: `删除“${this.name || '摆件'}”？`,
        message: '书柜上会收起这件，图片也一起删掉。',
        buttons: [{ text: '取消', color: this.subTextColor() },
          { text: '删除', color: ThemeRuntime.dangerColor(this.appDarkMode) }]
      }, this.appDarkMode);
      if (result.index !== 1) return;
    } catch (_) {
      return;
    }
    await ShelfCustomOrnamentStore.removeAndForget(getContext(this), this.editId);
    router.back();
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  primaryTextColor(): string {
    return ThemeRuntime.primaryTextColor(this.appDarkMode);
  }

  subTextColor(): string {
    return ThemeRuntime.subTextColor(this.appDarkMode);
  }

  syncBars(): void {
    syncSystemBars(getContext(this), this.appDarkMode, this.pageColor());
  }
}
