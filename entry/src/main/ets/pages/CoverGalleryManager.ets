import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import picker from '@ohos.file.picker';
import fs from '@ohos.file.fs';
import { fileUri } from '../platform/FileUri';
import zlib from '@ohos.zlib';
import { syncSystemBars } from '../utils/SystemBars';
import { CoverAlbum, CoverGallerySettings } from '../utils/CoverGallerySettings';
import { ImmersiveBackButton } from '../components/ImmersiveBackButton';
import { CoverGalleryStore, CoverGallerySnapshot } from '../utils/CoverGalleryStore';
import { RecentReadCardUpdater } from '../utils/RecentReadCardUpdater';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ListDissolve } from '../utils/ListDissolve';
import { DeleteParticleBurst, DeleteParticleLayer } from '../components/common/DeleteParticles';
import { SystemDialogSession } from '../utils/SystemDialogSession';
import { AppFontSize } from '../theme/AppFontSize';
import { AppSpacing } from '../theme/AppSpacing';
import { CollapsingHeader } from '../utils/CollapsingHeader';
import { HeaderBackdrop } from '../components/common/HeaderBackdrop';
import { copyFile, saveDocuments, selectDocuments, selectImages } from '../platform/Files';
import { DialogButtonRole, DialogStyle } from '../theme/DialogStyle';

class CoverGalleryExportResult {
  zipPath: string = '';
  imageCount: number = 0;
}

@Entry
@Component
struct CoverGalleryManagerPage {
  @State headerCollapse: number = 0;
  private headerScroller: Scroller = new Scroller();
  @StorageLink('bookshelfCoverAlbums') bookshelfCoverAlbums: string = '';
  @StorageLink('bookshelfLightCoverAlbumId') bookshelfLightCoverAlbumId: string = '';
  @StorageLink('bookshelfDarkCoverAlbumId') bookshelfDarkCoverAlbumId: string = '';
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageLink('appLightAccentColor') appLightAccentColor: string = '#007DFF';
  @StorageLink('appDarkAccentColor') appDarkAccentColor: string = '#4E9BFF';
  @StorageLink('appLightButtonColor') appLightButtonColor: string = '#007DFF';
  @StorageLink('appDarkButtonColor') appDarkButtonColor: string = '#3F8CFF';
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;

  @State albums: CoverAlbum[] = [];
  @State selectedAlbumId: string = '';
  @State newAlbumName: string = '';
  @State renameAlbumName: string = '';
  private createAlbumDialogSession: SystemDialogSession = new SystemDialogSession();
  private deleteAlbumDialogSession: SystemDialogSession = new SystemDialogSession();
  private imageManagerDialogSession: SystemDialogSession = new SystemDialogSession();
  @State @Watch('onSystemDialogFlagChanged') showCreateAlbumDialog: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showDeleteAlbumConfirm: boolean = false;
  @State @Watch('onSystemDialogFlagChanged') showImageManager: boolean = false;
  @State selectedImages: string[] = [];
  /** 正在消散的图集 id 与图片路径，见 ListDissolve。 */
  @State dissolvingKeys: string[] = [];
  @State deleteParticleBursts: DeleteParticleBurst[] = [];
  @State albumCount: number = 0;
  @State totalCoverSize: number = 0;
  @State selectedAlbumCoverSize: number = 0;

  aboutToAppear(): void {
    this.reloadAlbums();
    this.syncBars();
  }

  onPageShow(): void {
    this.reloadAlbums();
    this.syncBars();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Scroll(this.headerScroller) {
        Column() {
          Row()
            .height(56 + this.statusBarHeight)

          this.summaryPanel()

          this.albumSectionTitle()
          this.albumListPanel()

          if (this.getSelectedAlbum()) {
            this.sectionTitle('编辑')
            this.selectedAlbumPanel()
          }
        }
        .width('100%')
        .padding({ bottom: 32 + this.navBarHeight })
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
      .width('100%')
      .height('100%')
      .backgroundColor(this.pageColor())
      .onDidScroll((_xOffset: number, yOffset: number) => {
        this.headerCollapse = CollapsingHeader.next(this.headerCollapse, yOffset,
          this.headerScroller.currentOffset().yOffset);
      })
      .onScrollStop(() => {
        const target = CollapsingHeader.settle(this.headerCollapse, this.headerScroller.currentOffset().yOffset);
        if (target !== this.headerCollapse) {
          animateTo({ duration: 200, curve: Curve.FastOutSlowIn }, () => {
            this.headerCollapse = target;
          });
        }
      })

      HeaderBackdrop({ backdropHeight: this.statusBarHeight + 56 - this.headerCollapse,
        statusBarHeight: this.statusBarHeight,
        backdropColor: ThemeRuntime.topBarColor(this.appDarkMode) })
        .width('100%')

      // 顶栏随列表上滑跟手收起、下滑展开，与其他二级页面一致。
      Column() {
        this.titleBar()
      }
      .width('100%')
      .height(56 + this.statusBarHeight - this.headerCollapse)
      .clip(true)
      .opacity(CollapsingHeader.contentOpacity(this.headerCollapse))
      .hitTestBehavior(CollapsingHeader.acceptsTouch(this.headerCollapse) ? HitTestMode.Default : HitTestMode.None)




      if (this.deleteParticleBursts.length > 0 && !this.showImageManager) {
        DeleteParticleLayer({ bursts: this.deleteParticleBursts })
      }
    }
    .id('cover_gallery_root')
    .width('100%')
    .height('100%')
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  async reloadAlbums(): Promise<void> {
    try {
      const snapshot = await CoverGalleryStore.load(getContext(this));
      const localAlbumsRaw = this.bookshelfCoverAlbums;
      const albumsRaw = this.hasAlbumPayload(snapshot.albumsRaw) || !this.hasAlbumPayload(localAlbumsRaw) ?
        snapshot.albumsRaw : localAlbumsRaw;
      this.bookshelfCoverAlbums = albumsRaw;
      this.loadAlbums(albumsRaw);
      if (!this.hasAlbumPayload(snapshot.albumsRaw) && this.hasAlbumPayload(albumsRaw)) {
        this.persistCoverSettings(albumsRaw);
      }
    } catch (e) {
      console.warn('重新加载封面图集失败:', e);
      this.loadAlbums(this.bookshelfCoverAlbums);
    }
  }

  loadAlbums(raw: string, preferredAlbumId?: string): void {
    const albums = CoverGallerySettings.parseAlbums(raw);
    this.albums = albums;
    if (preferredAlbumId && CoverGallerySettings.getAlbum(albums, preferredAlbumId)) {
      this.selectedAlbumId = preferredAlbumId;
    }
    if (this.selectedAlbumId && !CoverGallerySettings.getAlbum(albums, this.selectedAlbumId)) {
      this.selectedAlbumId = '';
      this.renameAlbumName = '';
    }
    if (!this.selectedAlbumId && albums.length > 0) {
      this.selectedAlbumId = albums[0].id;
      this.renameAlbumName = albums[0].name;
      this.selectedImages = [];
    }
    const selectedAlbum = CoverGallerySettings.getAlbum(albums, this.selectedAlbumId);
    if (selectedAlbum) {
      this.renameAlbumName = selectedAlbum.name;
    }
    this.refreshAlbumStats(albums, this.selectedAlbumId);
  }

  saveAlbums(albums: CoverAlbum[], preferredAlbumId?: string): void {
    const selectedId = preferredAlbumId ?? this.selectedAlbumId;
    const albumsRaw = CoverGallerySettings.encodeAlbums(albums);
    this.bookshelfCoverAlbums = albumsRaw;
    this.loadAlbums(albumsRaw, selectedId);
    AppStorage.setOrCreate('shelfUpdateTime', Date.now());
    AppStorage.setOrCreate('coverGalleryUpdateTime', Date.now());
    this.persistCoverSettings(albumsRaw);
  }

  async persistCoverSettings(albumsRaw?: string): Promise<void> {
    const context = getContext(this);
    let snapshot = new CoverGallerySnapshot();
    try {
      snapshot = await CoverGalleryStore.load(context);
    } catch (e) {
      console.warn('加载现有封面图集配置失败:', e);
    }
    snapshot.albumsRaw = albumsRaw ?? this.bookshelfCoverAlbums;
    snapshot.lightAlbumId = this.bookshelfLightCoverAlbumId;
    snapshot.darkAlbumId = this.bookshelfDarkCoverAlbumId;
    CoverGalleryStore.applyToStorage(snapshot);
    CoverGalleryStore.save(context, snapshot).then(() => {
      RecentReadCardUpdater.reload(getContext(this) as common.UIAbilityContext);
    }).catch((e: Error) => {
      console.warn('保存封面图集配置失败:', e);
    });
  }

  selectAlbum(album: CoverAlbum): void {
    this.selectedAlbumId = album.id;
    this.renameAlbumName = album.name;
    this.selectedImages = [];
    this.refreshAlbumStats(this.albums, this.selectedAlbumId);
  }

  getSelectedAlbum(): CoverAlbum | null {
    return CoverGallerySettings.getAlbum(this.albums, this.selectedAlbumId);
  }

  createAlbum(): void {
    const name = this.newAlbumName.trim();
    if (!name) {
      HdsFeedback.showToast('图集名称不能为空');
      return;
    }
    const album = CoverGallerySettings.createAlbum(name);
    const next = [...this.albums, album];
    this.saveAlbums(next, album.id);
    this.newAlbumName = '';
    this.showCreateAlbumDialog = false;
    this.hideKeyboard();
    HdsFeedback.showToast('已新建图集');
  }

  renameSelectedAlbum(): void {
    const name = this.renameAlbumName.trim();
    if (!name) {
      HdsFeedback.showToast('请输入图集名称');
      return;
    }
    const next = this.albums.map((album: CoverAlbum) => {
      if (album.id === this.selectedAlbumId) {
        const item = new CoverAlbum();
        item.id = album.id;
        item.name = name;
        item.covers = [...album.covers];
        return item;
      }
      return album;
    });
    this.saveAlbums(next, this.selectedAlbumId);
    this.hideKeyboard();
    HdsFeedback.showToast('已重命名图集');
  }

  requestDeleteSelectedAlbum(): void {
    if (!this.selectedAlbumId) {
      return;
    }
    this.openDeleteAlbumConfirm();
  }

  async deleteSelectedAlbum(): Promise<void> {
    if (!this.selectedAlbumId || this.isKeyDissolving(this.selectedAlbumId)) {
      return;
    }
    // 先关确认框，等它退场后图集消散，播完再在补位动画里删掉。
    this.showDeleteAlbumConfirm = false;
    const albumId = this.selectedAlbumId;
    const keys = [albumId];
    await ListDissolve.fadeOut(this.getUIContext(), keys, (key: string) => {
      this.dissolvingKeys = [...this.dissolvingKeys, key];
    }, ListDissolve.particles('cover_gallery_root', [this.buttonColor(), this.primaryTextColor(), this.subTextColor()],
      (key: string): string => this.galleryElementId(key), (): DeleteParticleBurst[] => this.deleteParticleBursts,
      (bursts: DeleteParticleBurst[]): void => { this.deleteParticleBursts = bursts; }), ListDissolve.AFTER_DIALOG_MS);
    ListDissolve.commit(this.getUIContext(), () => this.removeAlbum(albumId), () => {
      this.dissolvingKeys = ListDissolve.without(this.dissolvingKeys, keys);
    });
  }

  removeAlbum(albumId: string): void {
    this.selectedAlbumId = albumId;
    const next = this.albums.filter((album: CoverAlbum) => album.id !== this.selectedAlbumId);
    if (this.bookshelfLightCoverAlbumId === this.selectedAlbumId) {
      this.bookshelfLightCoverAlbumId = '';
    }
    if (this.bookshelfDarkCoverAlbumId === this.selectedAlbumId) {
      this.bookshelfDarkCoverAlbumId = '';
    }
    this.saveAlbums(next, next.length > 0 ? next[0].id : '');
    this.selectedAlbumId = '';
    this.renameAlbumName = '';
    this.selectedImages = [];
    this.showDeleteAlbumConfirm = false;
    if (next.length > 0) {
      this.selectAlbum(next[0]);
    } else {
      this.refreshAlbumStats(this.albums, this.selectedAlbumId);
    }
    HdsFeedback.showToast('已删除图集');
  }

  openImageManager(): void {
    if (!this.getSelectedAlbum()) {
      return;
    }
    this.selectedImages = [];
    this.openImageManagerDialog();
  }

  closeImageManager(): void {
    this.showImageManager = false;
    this.selectedImages = [];
  }

  isImageSelected(cover: string): boolean {
    return this.selectedImages.includes(cover);
  }

  toggleImageSelection(cover: string): void {
    if (this.isImageSelected(cover)) {
      this.selectedImages = this.selectedImages.filter((item: string) => item !== cover);
    } else {
      this.selectedImages = [...this.selectedImages, cover];
    }
  }

  selectAllImages(): void {
    const album = this.getSelectedAlbum();
    this.selectedImages = album ? [...album.covers] : [];
  }

  clearImageSelection(): void {
    this.selectedImages = [];
  }

  async deleteSelectedImages(): Promise<void> {
    const album = this.getSelectedAlbum();
    if (!album) {
      return;
    }
    if (this.selectedImages.length === 0) {
      HdsFeedback.showToast('请先选择图片');
      return;
    }
    const deleteSet = new Set<string>(this.selectedImages);
    const next = this.albums.map((item: CoverAlbum) => {
      if (item.id === album.id) {
        const updated = new CoverAlbum();
        updated.id = item.id;
        updated.name = item.name;
        updated.covers = item.covers.filter((cover: string) => !deleteSet.has(cover));
        return updated;
      }
      return item;
    });
    const count = this.selectedImages.length;
    const keys = [...this.selectedImages];
    await ListDissolve.fadeOut(this.getUIContext(), keys, (key: string) => {
      this.dissolvingKeys = [...this.dissolvingKeys, key];
    }, ListDissolve.particles('cover_image_manager_root', [this.buttonColor(), this.primaryTextColor(), this.subTextColor()],
      (key: string): string => this.galleryElementId(key), (): DeleteParticleBurst[] => this.deleteParticleBursts,
      (bursts: DeleteParticleBurst[]): void => { this.deleteParticleBursts = bursts; }));
    ListDissolve.commit(this.getUIContext(), () => {
      this.saveAlbums(next, album.id);
      this.selectedImages = [];
    }, () => {
      this.dissolvingKeys = ListDissolve.without(this.dissolvingKeys, keys);
    });
    HdsFeedback.showToast(`已删除 ${count} 张图片`);
  }

  async pickAlbumImages(): Promise<void> {
    const album = this.getSelectedAlbum();
    if (!album) {
      HdsFeedback.showToast('请先选择或新建图集');
      return;
    }
    try {
      const photoUris = await selectImages(getContext(this), 50);
      if (photoUris.length === 0) {
        return;
      }
      await this.addCoversToAlbum(album.id, photoUris);
      HdsFeedback.showToast(`已导入 ${photoUris.length} 张图片`);
    } catch (e) {
      console.error('导入图集图片失败:', e);
      HdsFeedback.showToast('导入图片失败');
    }
  }

  async pickAlbumZip(): Promise<void> {
    const album = this.getSelectedAlbum();
    if (!album) {
      HdsFeedback.showToast('请先选择或新建图集');
      return;
    }
    try {
      const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
      options.fileSuffixFilters = ['ZIP 压缩包|.zip'];
      options.maxSelectNumber = 1;
      const result = await selectDocuments(getContext(this), options);
      if (!result || result.length === 0) {
        return;
      }
      const imagePaths = await this.extractImagesFromZip(result[0]);
      if (imagePaths.length === 0) {
        HdsFeedback.showToast('压缩包中未找到图片');
        return;
      }
      await this.addCoversToAlbum(album.id, imagePaths);
      HdsFeedback.showToast(`已从压缩包导入 ${imagePaths.length} 张图片`);
    } catch (e) {
      console.error('导入图集压缩包失败:', e);
      HdsFeedback.showToast('读取压缩包失败');
    }
  }

  async exportSelectedAlbumZip(): Promise<void> {
    const album = this.getSelectedAlbum();
    if (!album) {
      HdsFeedback.showToast('请先选择或新建图集');
      return;
    }
    if (album.covers.length === 0) {
      HdsFeedback.showToast('当前图集还没有图片');
      return;
    }
    try {
      const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
      options.newFileNames = [`${this.safeFileName(album.name)}.zip`];
      options.fileSuffixChoices = ['ZIP 压缩包|.zip'];
      const result = await saveDocuments(getContext(this), options);
      if (!result || result.length === 0) {
        return;
      }
      HdsFeedback.showToast('正在导出图集...');
      const exportResult = await this.createAlbumZip(album);
      await copyFile(fileUri.getUriFromPath(exportResult.zipPath), result[0]);
      HdsFeedback.showToast(`已导出 ${exportResult.imageCount} 张图片`);
    } catch (e) {
      console.error('导出图集压缩包失败:', e);
      HdsFeedback.showToast('导出 ZIP 失败');
    }
  }

  async addCoversToAlbum(albumId: string, sourceUris: string[]): Promise<void> {
    const context = getContext(this);
    const dir = `${context.filesDir}/cover_albums/${albumId}`;
    await this.ensureDir(dir);
    const savedUris: string[] = [];
    for (let i = 0; i < sourceUris.length; i++) {
      const source = sourceUris[i];
      if (!source) {
        continue;
      }
      const destPath = `${dir}/${Date.now()}_${i}${this.coverExt(source)}`;
      const destUri = fileUri.getUriFromPath(destPath);
      try {
        const copySource = source.startsWith('/') ? fileUri.getUriFromPath(source) : source;
        await copyFile(copySource, destUri);
        savedUris.push(destUri);
      } catch (e) {
        console.warn('复制图集图片失败，使用原始路径:', e);
        savedUris.push(source.startsWith('/') ? fileUri.getUriFromPath(source) : source);
      }
    }
    if (savedUris.length === 0) {
      return;
    }
    const next = this.albums.map((album: CoverAlbum) => {
      if (album.id === albumId) {
        const item = new CoverAlbum();
        item.id = album.id;
        item.name = album.name;
        item.covers = [...album.covers, ...savedUris];
        return item;
      }
      return album;
    });
    this.saveAlbums(next, albumId);
  }

  async createAlbumZip(album: CoverAlbum): Promise<CoverGalleryExportResult> {
    const context = getContext(this);
    const safeName = this.safeFileName(album.name);
    const exportRoot = `${context.tempDir}/album_export_${Date.now()}`;
    const imageDir = `${exportRoot}/${safeName}`;
    const zipPath = `${exportRoot}/${safeName}.zip`;
    await this.ensureDir(exportRoot);
    await this.ensureDir(imageDir);

    let copiedCount = 0;
    for (let i = 0; i < album.covers.length; i++) {
      const source = album.covers[i];
      if (!source) {
        continue;
      }
      const fileName = `${this.padIndex(i + 1, album.covers.length)}${this.coverExt(source)}`;
      const destPath = `${imageDir}/${fileName}`;
      try {
        const copySource = source.startsWith('/') ? fileUri.getUriFromPath(source) : source;
        await copyFile(copySource, fileUri.getUriFromPath(destPath));
        copiedCount++;
      } catch (e) {
        console.warn('复制待导出的图集图片失败:', e);
      }
    }
    if (copiedCount === 0) {
      throw new Error('no images copied');
    }

    await zlib.compressFile(imageDir, zipPath, {});
    const result = new CoverGalleryExportResult();
    result.zipPath = zipPath;
    result.imageCount = copiedCount;
    return result;
  }

  async extractImagesFromZip(zipUri: string): Promise<string[]> {
    const context = getContext(this);
    const zipDir = `${context.tempDir}/album_zip_${Date.now()}`;
    const zipPath = `${zipDir}/source.zip`;
    const outDir = `${zipDir}/out`;
    await this.ensureDir(zipDir);
    await this.ensureDir(outDir);
    await copyFile(zipUri, fileUri.getUriFromPath(zipPath));
    await zlib.decompressFile(zipPath, outDir);
    return await this.findImages(outDir);
  }

  async findImages(dir: string): Promise<string[]> {
    const images: string[] = [];
    let names: string[] = [];
    try {
      names = await fs.listFile(dir);
    } catch (e) {
      return images;
    }
    names.sort();
    for (const name of names) {
      const path = `${dir}/${name}`;
      const stat = await fs.stat(path);
      if (stat.isDirectory()) {
        images.push(...await this.findImages(path));
      } else if (this.isImageFile(name)) {
        images.push(path);
      }
    }
    return images;
  }

  async ensureDir(path: string): Promise<void> {
    try {
      await fs.mkdir(path, true);
    } catch (e) {
    }
  }

  coverExt(value: string): string {
    const lower = value.toLowerCase();
    if (lower.includes('.png')) return '.png';
    if (lower.includes('.webp')) return '.webp';
    if (lower.includes('.bmp')) return '.bmp';
    if (lower.includes('.gif')) return '.gif';
    return '.jpg';
  }

  safeFileName(value: string): string {
    const name = value.trim().replace(/[\\/:*?"<>|]/g, '_');
    return name.length > 0 ? name : 'cover_album';
  }

  padIndex(index: number, total: number): string {
    const width = `${total}`.length;
    let value = `${index}`;
    while (value.length < width) {
      value = `0${value}`;
    }
    return value;
  }

  isImageFile(name: string): boolean {
    const lower = name.toLowerCase();
    return lower.endsWith('.jpg') || lower.endsWith('.jpeg') || lower.endsWith('.png') ||
      lower.endsWith('.webp') || lower.endsWith('.bmp') || lower.endsWith('.gif');
  }

  hideKeyboard(): void {
    try {
      this.getUIContext().getFocusController().clearFocus();
    } catch (e) {
    }
  }

  getSelectedAlbumCovers(): string[] {
    const album = this.getSelectedAlbum();
    return album ? [...album.covers] : [];
  }

  selectedAlbumName(): string {
    const album = this.getSelectedAlbum();
    return album ? album.name : '未选择';
  }

  refreshAlbumStats(albums: CoverAlbum[] = this.albums, selectedAlbumId: string = this.selectedAlbumId): void {
    let count = 0;
    for (const album of albums) {
      count += album.covers.length;
    }
    this.albumCount = albums.length;
    this.totalCoverSize = count;
    const album = CoverGallerySettings.getAlbum(albums, selectedAlbumId);
    this.selectedAlbumCoverSize = album ? album.covers.length : 0;
  }

  hasAlbumPayload(raw: string): boolean {
    return (raw || '').trim().length > 0;
  }

  pageColor(): string {
    return ThemeRuntime.pageColor(this.appDarkMode);
  }

  cardColor(): string {
    return ThemeRuntime.cardColor(this.appDarkMode);
  }

  inputColor(): string {
    return ThemeRuntime.inputColor(this.appDarkMode);
  }

  selectedColor(): string {
    return this.appDarkMode ? '#12304D' : '#E8F2FF';
  }

  accentColor(): string {
    return ThemeRuntime.accentColor(this.appDarkMode);
  }

  buttonColor(): string {
    return ThemeRuntime.buttonColor(this.appDarkMode);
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

  @Builder
  titleBar() {
    Row() {
      ImmersiveBackButton({ iconColor: this.primaryTextColor(), darkMode: this.appDarkMode,
        buttonSize: 40, containerWidth: 56, materialScale: 0.83, compactLayout: true,
        onBack: () => {
          AppStorage.setOrCreate('coverGalleryUpdateTime', Date.now());
          router.back();
        } })
      Text('封面图集')
        .fontSize(AppFontSize.TITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())

      Text(`${this.albumCount} 个图集`)
        .fontSize(AppFontSize.BODY)
        .fontColor(ThemeRuntime.onFillColor(this.accentColor()))
        .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
        .borderRadius(ThemeRuntime.smallRadius())
        .backgroundColor(this.accentColor())
        .margin({ left: AppSpacing.MD })

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.statusBarHeight)
    .padding({ top: this.statusBarHeight })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  sectionTitle(title: string) {
    Text(title)
      .fontSize(AppFontSize.BODY)
      .fontColor(this.subTextColor())
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
  }

  @Builder
  summaryPanel() {
    Column({ space: AppSpacing.LG }) {
      Text(`当前：${this.selectedAlbumName()}`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .width('100%')

      Row({ space: AppSpacing.MD }) {
        Column() {
          Text(`${this.totalCoverSize}`)
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Text('图片总数')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .margin({ top: AppSpacing.XXS })
        }
        .layoutWeight(1)
        .padding({ top: AppSpacing.LG, bottom: AppSpacing.LG })
        .borderRadius(ThemeRuntime.mediumRadius())
        .backgroundColor(this.inputColor())

        Column() {
          Text(`${this.selectedAlbumCoverSize}`)
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Text('当前图集')
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .margin({ top: AppSpacing.XXS })
        }
        .layoutWeight(1)
        .padding({ top: AppSpacing.LG, bottom: AppSpacing.LG })
        .borderRadius(ThemeRuntime.mediumRadius())
        .backgroundColor(this.inputColor())
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XL, bottom: AppSpacing.XL })
    .backgroundColor(this.cardColor())
  }

  @Builder
  albumSectionTitle() {
    Row({ space: AppSpacing.MD }) {
      Text('图集')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())

      Button('新建')
        .height(28)
        .width(64)
        .fontSize(AppFontSize.BODY)
        .backgroundColor(this.buttonColor())
        .fontColor(ThemeRuntime.onAccentColor())
        .onClick(() => {
          this.newAlbumName = '';
          this.openCreateAlbumDialog();
        })

      Blank()
        .layoutWeight(1)
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXL, bottom: AppSpacing.MD })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  albumListPanel() {
    if (this.albums.length > 0) {
      Column({ space: AppSpacing.MD }) {
        ForEach(this.albums, (album: CoverAlbum) => {
          this.albumRow(album)
        }, (album: CoverAlbum): string => `${album.id}_${album.name}_${album.covers.length}`)
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.LG, bottom: AppSpacing.LG })
      .backgroundColor(this.cardColor())
    } else {
      Column() {
        Text('暂无图集')
          .fontSize(AppFontSize.BODY_LARGE)
          .fontColor(this.primaryTextColor())
        Text('新建图集后，可上传图片或 ZIP 压缩包。')
          .fontSize(AppFontSize.BODY)
          .fontColor(this.subTextColor())
          .margin({ top: AppSpacing.SM })
      }
      .width('100%')
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XXXL, bottom: AppSpacing.XXXL })
      .backgroundColor(this.cardColor())
    }
  }

  @Builder
  albumRow(album: CoverAlbum) {
    Row({ space: AppSpacing.LG }) {
      this.albumThumb(album)

      Column() {
        Text(album.name)
          .fontSize(AppFontSize.BODY_LARGE)
          .fontWeight(FontWeight.Medium)
          .fontColor(this.primaryTextColor())
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(`${album.covers.length} 张图片`)
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
          .margin({ top: AppSpacing.XS })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (this.selectedAlbumId === album.id) {
        Text('已选')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.accentColor())
          .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
          .borderRadius(ThemeRuntime.smallRadius())
          .backgroundColor(this.selectedColor())
      } else {
        Text('选择')
          .fontSize(AppFontSize.CAPTION)
          .fontColor(this.subTextColor())
      }
    }
    .width('100%')
    .height(78)
    .padding({ left: AppSpacing.LG, right: AppSpacing.LG })
    .borderRadius(ThemeRuntime.mediumRadius())
    .backgroundColor(this.selectedAlbumId === album.id ? this.selectedColor() : this.inputColor())
    .opacity(ListDissolve.opacity(this.isKeyDissolving(album.id)))
    .scale(ListDissolve.scale(this.isKeyDissolving(album.id)))
    .blur(ListDissolve.blur(this.isKeyDissolving(album.id)))
    .hitTestBehavior(this.isKeyDissolving(album.id) ? HitTestMode.None : HitTestMode.Default)
    .id(this.galleryElementId(album.id))
    .onClick(() => {
      this.selectAlbum(album);
    })
  }

  galleryElementId(key: string): string {
    return `cover_gallery_item_${encodeURIComponent(key)}`;
  }

  isKeyDissolving(key: string): boolean {
    return this.dissolvingKeys.length > 0 && this.dissolvingKeys.indexOf(key) >= 0;
  }

  @Builder
  albumThumb(album: CoverAlbum) {
    Stack() {
      Column()
        .width(42)
        .height(56)
        .borderRadius(6)
        .backgroundColor(this.appDarkMode ? '#30343C' : '#E6EAF0')

      if (album.covers.length > 0) {
        Image(album.covers[0])
          .width(42)
          .height(56)
          .objectFit(ImageFit.Cover)
          .borderRadius(6)
      } else {
        Text('封')
          .fontSize(AppFontSize.SUBTITLE)
          .fontColor(this.subTextColor())
      }
    }
    .width(42)
    .height(56)
  }

  @Builder
  selectedAlbumPanel() {
    Column({ space: AppSpacing.LG }) {
      Column() {
        TextInput({ placeholder: '重命名图集', text: this.renameAlbumName })
          .height(42)
          .fontColor(this.primaryTextColor())
          .placeholderColor(this.subTextColor())
          .backgroundColor(this.inputColor())
          .borderRadius(ThemeRuntime.mediumRadius())
          .onChange((value: string) => {
            this.renameAlbumName = value;
          })
      }
      .width('100%')

      Row({ space: AppSpacing.MD }) {
        this.actionButton('重命名', this.buttonColor(), () => this.renameSelectedAlbum())
        this.actionButton('上传图片', this.buttonColor(), () => this.pickAlbumImages())
        this.actionButton('上传 ZIP', this.buttonColor(), () => this.pickAlbumZip())
      }

      Row({ space: AppSpacing.MD }) {
        this.actionButton('导出 ZIP', this.buttonColor(), () => this.exportSelectedAlbumZip())
        this.actionButton('管理图片', this.buttonColor(), () => this.openImageManager())
        this.actionButton('删除图集', ThemeRuntime.dangerColor(this.appDarkMode), () => this.requestDeleteSelectedAlbum())
      }

      this.albumPreview()
    }
    .width('100%')
    .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.XL, bottom: AppSpacing.XL })
    .backgroundColor(this.cardColor())
  }

  @Builder
  actionButton(title: string, color: string, action: () => void) {
    Button(title)
      .fontSize(AppFontSize.BODY)
      .fontColor('#FFFFFF')
      .height(38)
      .layoutWeight(1)
      .borderRadius(ThemeRuntime.buttonRadius())
      .backgroundColor(color)
      .onClick(action)
  }

  @Builder
  albumPreview() {
    if (this.getSelectedAlbumCovers().length > 0) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.getSelectedAlbumCovers(), (cover: string) => {
          Image(cover)
            .width(58)
            .height(78)
            .objectFit(ImageFit.Cover)
            .borderRadius(6)
            .margin({ right: AppSpacing.MD, bottom: AppSpacing.MD })
        })
      }
      .width('100%')
    } else {
      Text('当前图集还没有图片。')
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .width('100%')
      .padding({ top: AppSpacing.MD, bottom: AppSpacing.XS })
    }
  }


  onSystemDialogFlagChanged(): void {
    if (!this.showCreateAlbumDialog) this.createAlbumDialogSession.close(this.getUIContext());
    if (!this.showDeleteAlbumConfirm) this.deleteAlbumDialogSession.close(this.getUIContext());
    if (!this.showImageManager) this.imageManagerDialogSession.close(this.getUIContext());
  }

  openCreateAlbumDialog(): void {
    this.showCreateAlbumDialog = true;
    this.createAlbumDialogSession.open(this.getUIContext(), (): void => {
      this.createAlbumDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示新建图集弹窗失败:'
    });
  }

  openDeleteAlbumConfirm(): void {
    this.showDeleteAlbumConfirm = true;
    this.deleteAlbumDialogSession.open(this.getUIContext(), (): void => {
      this.deleteAlbumConfirmDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示删除图集弹窗失败:'
    });
  }

  openImageManagerDialog(): void {
    this.showImageManager = true;
    this.imageManagerDialogSession.open(this.getUIContext(), (): void => {
      this.imageManagerDialogContent();
    }, {
      autoCancel: true,
      maskColor: ThemeRuntime.scrimColor(this.appDarkMode),
      warnTag: '显示图片管理弹窗失败:'
    });
  }

  @Builder
  createAlbumDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Text('新建图集')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)

      TextInput({ placeholder: '输入图集名称', text: this.newAlbumName })
        .height(44)
        .fontColor(this.primaryTextColor())
        .placeholderColor(this.subTextColor())
        .backgroundColor(DialogStyle.rowFill(this.appDarkMode))
        .borderRadius(ThemeRuntime.mediumRadius())
        .onChange((value: string) => {
          this.newAlbumName = value;
        })

      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .height(42)
          .layoutWeight(1)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.newAlbumName = '';
            this.showCreateAlbumDialog = false;
            this.hideKeyboard();
          })
        Button('新建')
          .height(42)
          .layoutWeight(1)
          .backgroundColor(DialogStyle.fill('primary', this.appDarkMode))
          .fontColor(DialogStyle.text('primary', this.appDarkMode))
          .onClick(() => {
            this.createAlbum();
          })
      }
      .width('100%')
    }    .padding(AppSpacing.XXL)
  }


  @Builder
  deleteAlbumConfirmDialogContent() {
    Column({ space: AppSpacing.LG }) {
      Text('删除图集')
        .fontSize(AppFontSize.SUBTITLE)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.primaryTextColor())
        .width('100%')
        .textAlign(TextAlign.Center)

      Text(`确定删除《${this.selectedAlbumName()}》吗？`)
        .fontSize(AppFontSize.BODY)
        .fontColor(this.subTextColor())
        .lineHeight(22)
        .width('100%')
        .textAlign(TextAlign.Center)

      Row({ space: AppSpacing.MD }) {
        Button('取消')
          .height(42)
          .layoutWeight(1)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.showDeleteAlbumConfirm = false;
          })
        Button('删除')
          .height(42)
          .layoutWeight(1)
          .backgroundColor(DialogStyle.fill('danger', this.appDarkMode))
          .fontColor(DialogStyle.text('danger', this.appDarkMode))
          .onClick(() => {
            this.deleteSelectedAlbum();
          })
      }
      .width('100%')
    }    .padding(AppSpacing.XXL)
  }


  @Builder
  imageManagerDialogContent() {
    // 图片管理在弹窗里，粒子层也放在弹窗内容里。
    Stack() {
    Column({ space: AppSpacing.LG }) {
      Row() {
        Column() {
          Text('管理图片')
            .fontSize(AppFontSize.SUBTITLE)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.primaryTextColor())
          Text(`${this.selectedAlbumCoverSize} 张图片，已选 ${this.selectedImages.length} 张`)
            .fontSize(AppFontSize.CAPTION)
            .fontColor(this.subTextColor())
            .margin({ top: AppSpacing.XS })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)

        Button('关闭')
          .height(34)
          .fontSize(AppFontSize.BODY)
          .backgroundColor(DialogStyle.fill('cancel', this.appDarkMode))
          .fontColor(this.primaryTextColor())
          .onClick(() => {
            this.closeImageManager();
          })
      }
      .width('100%')

      Row({ space: AppSpacing.MD }) {
        this.imageManageButton('全选', 'primary', () => this.selectAllImages())
        this.imageManageButton('取消选择', 'cancel', () => this.clearImageSelection())
        this.imageManageButton('删除所选', 'danger', () => this.deleteSelectedImages())
      }
      .width('100%')

      if (this.getSelectedAlbumCovers().length > 0) {
        Scroll() {
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.getSelectedAlbumCovers(), (cover: string) => {
              this.imageEditItem(cover)
            }, (cover: string) => cover)
          }
          .width('100%')
        }
        .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
        .layoutWeight(1)
        .scrollable(ScrollDirection.Vertical)
        .scrollBar(BarState.Off)
      } else {
        Column() {
          Text('当前图集还没有图片。')
            .fontSize(AppFontSize.BODY)
            .fontColor(this.subTextColor())
        }
        .width('100%')
        .height(180)
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')

    if (this.deleteParticleBursts.length > 0 && this.showImageManager) {
      DeleteParticleLayer({ bursts: this.deleteParticleBursts })
    }
    }
    .id('cover_image_manager_root')
    .width('100%')
    .constraintSize({ maxWidth: 520 })
    .height(520)
    .padding(AppSpacing.XL)
  }


  @Builder
  imageManageButton(title: string, role: DialogButtonRole, action: () => void) {
    Button(title)
      .height(36)
      .fontSize(AppFontSize.CAPTION)
      .layoutWeight(1)
      .fontColor(DialogStyle.text(role, this.appDarkMode))
      .backgroundColor(DialogStyle.fill(role, this.appDarkMode))
      .borderRadius(ThemeRuntime.buttonRadius())
      .onClick(action)
  }

  @Builder
  imageEditItem(cover: string) {
    Stack() {
      Image(cover)
        .width(66)
        .height(88)
        .objectFit(ImageFit.Cover)
        .borderRadius(6)

      if (this.isImageSelected(cover)) {
        Column() {
          Text('✓')
            .fontSize(AppFontSize.HEADLINE)
            .fontColor('#FFFFFF')
        }
        .width(66)
        .height(88)
        .borderRadius(6)
        .backgroundColor('#66007DFF')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width(66)
    .height(88)
    .margin({ right: AppSpacing.MD, bottom: AppSpacing.MD })
    .opacity(ListDissolve.opacity(this.isKeyDissolving(cover)))
    .scale(ListDissolve.scale(this.isKeyDissolving(cover)))
    .blur(ListDissolve.blur(this.isKeyDissolving(cover)))
    .hitTestBehavior(this.isKeyDissolving(cover) ? HitTestMode.None : HitTestMode.Default)
    .id(this.galleryElementId(cover))
    .onClick(() => {
      this.toggleImageSelection(cover);
    })
  }
}
