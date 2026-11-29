import { LengthMetrics, router } from '@kit.ArkUI';
import { BookSource, HttpClient, VerificationSupport, NativeSourceService, NativeVarItem, NativeVarOptions, NativeActionEntry,
  NativeLoginFieldSpec } from '@legado/sourceengine';
import { AppDatabase } from '../model/data/AppDatabase';
import { syncSystemBars } from '../utils/SystemBars';
import { ThemeRuntime } from '../theme/ThemeRuntime';
import { ImmersiveBackButton } from '../components/ImmersiveBackButton';
import { ImmersiveHeaderAction } from '../components/ImmersiveHeaderAction';
import { ImmersiveMaterialRuntime } from '../utils/ImmersiveMaterialRuntime';
import { HdsFeedback } from '../utils/HdsFeedback';
import { ExploreResultCache } from '../utils/ExploreResultCache';
import { AppFontSize } from '../theme/AppFontSize';
import { WebBookFetchRuntimeHost } from '../components/WebBookFetchRuntimeHost';
import { AppSpacing } from '../theme/AppSpacing';

interface NativeSourceSettingsParams {
  bookSourceUrl?: string;
}

/** 原生书源的设置页：书源变量、账号登录和动作按钮。 */
@Entry
@Component
struct NativeSourceSettingsPage {
  @StorageProp('applicationFontFamily') applicationFontFamily: string = '';
  @StorageProp('immersiveLightLevel') immersiveLightLevel: string = 'adaptive';
  @StorageLink('appDarkMode') appDarkMode: boolean = false;
  @StorageLink('themeRevision') themeRevision: number = 0;
  @StorageProp('statusBarHeight') statusBarHeight: number = 0;
  @StorageProp('navBarHeight') navBarHeight: number = 0;
  @State sourceName: string = '';
  @State items: NativeVarItem[] = [];
  @State hasLogin: boolean = false;
  @State hasWebLogin: boolean = false;
  @State formFields: NativeLoginFieldSpec[] = [];
  @State hasSendCode: boolean = false;
  @State sendCodeLabel: string = '发送验证码';
  @State loggedIn: boolean = false;
  @State loginConfirmed: boolean = false;
  @State loginStatus: string = '';
  @State canCheckLogin: boolean = false;
  @State actions: NativeActionEntry[] = [];
  /** 动态选项加载失败的原因，按变量名。 */
  @State varNotes: Record<string, string> = {};
  @State runningAction: string = '';
  @State busy: boolean = false;
  @State dirty: boolean = false;
  private disposed: boolean = false;
  private cancelled: () => boolean = (): boolean => this.disposed;
  private bookSourceUrl: string = '';
  private source: BookSource | null = null;
  private http: HttpClient = new HttpClient(10000);
  // 表单里填写的值只留在本页内存里，不落库。
  private formValues: Record<string, string> = {};

  aboutToDisappear(): void {
    this.disposed = true;
    this.http.cancelAll();
  }

  aboutToAppear(): void {
    this.disposed = false;
    syncSystemBars(getContext(this), this.appDarkMode, ThemeRuntime.pageColor(this.appDarkMode));
    const params = router.getParams() as NativeSourceSettingsParams;
    this.bookSourceUrl = params && params.bookSourceUrl ? params.bookSourceUrl : '';
    this.loadSource();
  }

  onPageShow(): void {
    // 从登录页返回后刷新登录状态。
    if (this.source) this.refreshLoginState();
  }

  async loadSource(): Promise<void> {
    try {
      const db = AppDatabase.getInstance();
      await db.initWithContext(getContext(this));
      const source = await db.getBookSource(this.bookSourceUrl);
      if (!source || !NativeSourceService.isNative(source)) {
        HdsFeedback.showToast('未找到该原生书源');
        router.back();
        return;
      }
      if (this.disposed) return;
      this.source = source;
      this.sourceName = source.bookSourceName;
      this.items = NativeSourceService.varItems(source);
      const login = NativeSourceService.loginSpec(source);
      this.hasLogin = !!login;
      this.hasWebLogin = !!login && !!login.url;
      this.formFields = NativeSourceService.loginForm(source);
      this.hasSendCode = !!login && !!login.sendCode && this.formFields.length > 0;
      this.sendCodeLabel = login && login.sendCode && login.sendCode.label ? login.sendCode.label : '发送验证码';
      this.canCheckLogin = !!login && !!login.check;
      this.refreshLoginState();
      this.loadActions();
      this.loadVarOptions();
    } catch (e) {
      if (this.disposed) return;
      console.error('加载书源设置失败:', e);
      HdsFeedback.showToast('加载书源失败');
    }
  }

  /** 动作按钮可能依赖登录状态和变量，登录、保存之后都要重新取。 */
  async loadActions(): Promise<void> {
    if (!this.source || this.disposed) return;
    try {
      const actions = await NativeSourceService.actions(this.source, this.http, this.cancelled);
      if (!this.disposed) this.actions = actions;
    } catch (e) {
      if (this.disposed) return;
      console.warn('加载书源动作失败:', (e as Error).message);
      this.actions = [];
    }
  }

  /** 变量的选项可以由书源脚本给出（例如测速后列出可用线路）；失败时保留写死的选项并显示原因。 */
  async loadVarOptions(): Promise<void> {
    if (!this.source) return;
    let loaded: Record<string, NativeVarOptions> = {};
    try {
      loaded = await NativeSourceService.varOptions(this.source, this.http, '', this.cancelled);
    } catch (e) {
      if (this.disposed) return;
      console.warn('加载动态选项失败:', (e as Error).message);
      return;
    }
    if (this.disposed) return;
    const keys = Object.keys(loaded);
    if (keys.length === 0) return;
    const notes: Record<string, string> = {};
    this.items = this.items.map((item: NativeVarItem): NativeVarItem => {
      const result = loaded[item.key];
      if (!result) return item;
      if (result.error) {
        notes[item.key] = `选项获取失败：${result.error}`;
        return item;
      }
      const value = result.options.indexOf(item.value) >= 0 ? item.value : result.options[0];
      if (value !== item.value) this.dirty = true;
      return { key: item.key, label: item.label, options: result.options, value: value, secret: item.secret };
    });
    this.varNotes = notes;
  }

  refreshLoginState(): void {
    if (!this.source || !this.hasLogin) return;
    this.loggedIn = NativeSourceService.hasLoginCookies(this.source);
    const login = NativeSourceService.loginSpec(this.source);
    const credential = NativeSourceService.credential(this.source);
    this.loginConfirmed = this.loggedIn && (!!credential.token || !!login?.cookies?.length);
    if (this.loggedIn && !credential.token && !(login?.cookies?.length)) {
      this.loginStatus = '已保存网页会话（登录状态未确认）';
      return;
    }
    const user = credential.user;
    this.loginStatus = this.loggedIn ? (user ? `已登录：${user}` : '已登录') : '未登录';
  }

  setValue(index: number, value: string): void {
    const next = this.items.slice();
    const item = next[index];
    next[index] = { key: item.key, label: item.label, options: item.options, value: value, secret: item.secret };
    this.items = next;
    this.dirty = true;
  }

  async save(): Promise<void> {
    if (!this.source) return;
    try {
      const variable = NativeSourceService.variableWithValues(this.source, this.items);
      const db = AppDatabase.getInstance();
      if (this.items.some((item: NativeVarItem): boolean => item.secret === true)) {
        // 密钥变量和登录凭据存在一起，不随书源导出，也不进备份和云同步。
        const loginInfo = NativeSourceService.loginInfoWithValues(this.source, this.items);
        await db.updateBookSourceLoginRuntime(this.source.bookSourceUrl, variable, this.source.loginHeader, loginInfo);
        this.source.loginInfo = loginInfo;
      } else {
        await db.updateBookSourceVariable(this.source.bookSourceUrl, variable);
      }
      this.source.variable = variable;
      await ExploreResultCache.invalidateSources(getContext(this), [this.source.bookSourceUrl]);
      this.dirty = false;
      // 带显示条件的变量：保存后按新值重新列一次（例如换了模式，源站换成那一组）。
      this.items = NativeSourceService.varItems(this.source);
      HdsFeedback.showToast('已保存');
      this.loadActions();
    } catch (e) {
      if (this.disposed) return;
      console.error('保存书源设置失败:', e);
      HdsFeedback.showToast('保存失败');
    }
  }

  async openLogin(verification: boolean = false): Promise<void> {
    if (!this.source) return;
    const login = NativeSourceService.loginSpec(this.source);
    const target = login?.url || this.source.bookSourceUrl;
    if (!/^https?:/i.test(target)) return;
    let ua = '';
    try { ua = await NativeSourceService.browserUserAgent(this.source, this.http); }
    catch (error) {
      if (!this.disposed) HdsFeedback.showToast('无法解析书源请求头：' + (error as Error).message);
      return;
    }
    if (this.disposed) return;
    const title = `${this.sourceName || '书源'} ${verification ? '网页验证' : '登录'}`;
    // 网页登录可能换了账号，登录站点的 Cookie 不参与缓存分区，所以在这里清掉旧的缓存值。
    NativeSourceService.clearCache(this.source.bookSourceUrl);
    VerificationSupport.requestVerification(target, title, this.source, ua);
    router.pushUrl({
      url: 'pages/VerifyWeb',
      params: {
        url: target,
        verificationContextToken: AppStorage.get<string>('pendingVerificationContextToken') || '',
        title: title,
        requireLoginCookie: verification ? 'false' : 'true',
        bookSourceBrowserAwaitToken: '',
        bookSourceBrowserPayloadToken: '',
        bookSourceVariable: this.source.variable || ''
      }
    });
  }

  /** 保存或清除表单登录换来的凭据。只存凭据，不存用户填的密码。 */
  async saveCredential(token: string, user: string): Promise<void> {
    if (!this.source) return;
    const loginInfo = NativeSourceService.loginInfoWith(this.source, token, user);
    await AppDatabase.getInstance().updateBookSourceLoginRuntime(this.source.bookSourceUrl,
      this.source.variable, this.source.loginHeader, loginInfo);
    this.source.loginInfo = loginInfo;
    await ExploreResultCache.invalidateSources(getContext(this), [this.source.bookSourceUrl]);
  }

  async submitForm(): Promise<void> {
    if (!this.source || this.disposed || this.busy) return;
    this.busy = true;
    this.loginStatus = '正在登录…';
    try {
      const result = await NativeSourceService.submitLogin(this.source, this.http, this.formValues, this.cancelled);
      if (this.disposed) return;
      if (result.ok) {
        // 没有单独声明凭据的接口（靠 Cookie 维持登录）也记一个标记，用来显示已登录。
        await this.saveCredential(result.token || 'ok', result.user);
        HdsFeedback.showToast(result.message || '登录成功');
      } else {
        HdsFeedback.showToast(result.message || '登录失败');
      }
    } catch (e) {
      if (this.disposed) return;
      HdsFeedback.showToast(`登录失败：${(e as Error).message || '未知错误'}`);
    } finally {
      if (this.disposed) return;
      this.busy = false;
      this.refreshLoginState();
      this.loadActions();
    }
  }

  async sendCode(): Promise<void> {
    if (!this.source || this.busy) return;
    this.busy = true;
    try {
      const message = await NativeSourceService.sendLoginCode(this.source, this.http, this.formValues, this.cancelled);
      if (this.disposed) return;
      HdsFeedback.showToast(message);
    } catch (e) {
      if (this.disposed) return;
      HdsFeedback.showToast(`操作失败：${(e as Error).message || '未知错误'}`);
    } finally {
      if (this.disposed) return;
      this.busy = false;
    }
  }

  async checkLogin(): Promise<void> {
    if (!this.source || this.busy) return;
    this.busy = true;
    this.loginStatus = '正在检查…';
    try {
      const state = await NativeSourceService.checkLogin(this.source, this.http, this.cancelled);
      if (this.disposed) return;
      this.loggedIn = state.ok;
      this.loginConfirmed = state.ok;
      this.loginStatus = state.ok ? (state.name ? `已登录：${state.name}` : '已登录') : (state.message || '未登录');
    } catch (e) {
      if (this.disposed) return;
      this.loginStatus = `检查失败：${(e as Error).message || '未知错误'}`;
    } finally {
      if (this.disposed) return;
      this.busy = false;
    }
  }

  async logout(): Promise<void> {
    if (!this.source || this.busy) return;
    this.busy = true;
    this.loginStatus = '正在退出…';
    try {
      await NativeSourceService.logout(this.source);
      await this.saveCredential('', '');
    } catch (e) {
      if (this.disposed) return;
      console.warn('退出登录未完全完成:', e);
    } finally {
      this.busy = false;
    }
    if (this.disposed) return;
    this.refreshLoginState();
    this.loadActions();
    HdsFeedback.showToast('已退出登录');
  }

  async runAction(action: NativeActionEntry): Promise<void> {
    if (!this.source || this.disposed || this.busy) return;
    if (action.open) {
      let ua = '';
      try { ua = await NativeSourceService.browserUserAgent(this.source, this.http); }
      catch (error) {
        if (!this.disposed) HdsFeedback.showToast('无法解析书源请求头：' + (error as Error).message);
        return;
      }
      if (this.disposed) return;
      VerificationSupport.requestVerification(action.open, action.label, this.source, ua);
      router.pushUrl({
        url: 'pages/VerifyWeb',
        params: { url: action.open, title: action.label, requireLoginCookie: 'false', readerCommentMode: 'false',
          verificationContextToken: AppStorage.get<string>('pendingVerificationContextToken') || '' }
      });
      return;
    }
    this.busy = true;
    this.runningAction = action.label;
    try {
      const message = await NativeSourceService.runAction(this.source, this.http, action.index, this.cancelled);
      if (this.disposed) return;
      HdsFeedback.showToast(message);
      // 脚本按钮可能改了书源变量或登录状态，重新读一遍。
      if (!this.dirty) this.items = NativeSourceService.varItems(this.source);
      this.refreshLoginState();
      this.loadActions();
    } catch (e) {
      if (this.disposed) return;
      HdsFeedback.showToast(`操作失败：${(e as Error).message || '未知错误'}`);
    } finally {
      if (this.disposed) return;
      this.busy = false;
      this.runningAction = '';
    }
  }

  /** 卡片标题；verify 为真时右侧带“网页验证”入口（每个原生书源都有，但很少用，不单独占一行）。 */
  @Builder
  cardHeader(title: string, verify: boolean) {
    Row() {
      Text(title)
        .fontSize(AppFontSize.BODY)
        .fontWeight(FontWeight.Medium)
        .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
        .layoutWeight(1)
      if (verify) {
        Text('网页验证')
          .fontSize(AppFontSize.BODY)
          .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
          .padding({ left: AppSpacing.MD, top: AppSpacing.XS, bottom: AppSpacing.XS })
          .opacity(this.busy ? 0.5 : 1)
          .onClick(() => { if (!this.busy) this.openLogin(true); })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ bottom: AppSpacing.SM })
  }

  /** “网页验证”跟着第一张能放它的卡片：有账号放账号卡片，否则放操作卡片，都没有时单独一张。 */
  private verifyInAccount(): boolean {
    return this.hasLogin;
  }

  private verifyInActions(): boolean {
    return !this.hasLogin && this.actions.length > 0;
  }

  @Builder
  actionButton(label: string, color: string, action: () => void) {
    Text(label)
      .fontSize(AppFontSize.BODY)
      .fontColor(color)
      .padding({ left: AppSpacing.XL, right: AppSpacing.XL, top: AppSpacing.MD, bottom: AppSpacing.MD })
      .borderRadius(ThemeRuntime.smallRadius())
      .backgroundColor(ThemeRuntime.inputColor(this.appDarkMode))
      .opacity(this.busy ? 0.5 : 1)
      .onClick(() => { if (!this.busy) action(); })
  }

  build() {
    Stack() {
    Column() {
      Row() {
        ImmersiveBackButton({ iconColor: ThemeRuntime.primaryTextColor(this.appDarkMode), darkMode: this.appDarkMode,
          buttonSize: 40, containerWidth: 56, materialScale: 0.83, compactLayout: true,
          onBack: () => router.back() })

        Text('书源设置')
          .fontSize(AppFontSize.TITLE)
          .fontWeight(FontWeight.Bold)
          .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
          .layoutWeight(1)

        if (this.items.length > 0) {
          ImmersiveHeaderAction({
            label: '保存',
            tint: this.dirty ? ThemeRuntime.accentColor(this.appDarkMode) : ThemeRuntime.subTextColor(this.appDarkMode),
            onTap: () => {
              this.save();
            }
          })
            .margin({ right: AppSpacing.XL })
        }
      }
      .width('100%')
      .height(56 + this.statusBarHeight)
      .padding({ top: this.statusBarHeight })
      .backgroundColor(ThemeRuntime.topBarColor(this.appDarkMode))
      .alignItems(VerticalAlign.Center)

      Scroll() {
        Column({ space: AppSpacing.LG }) {
          Text(this.sourceName)
            .fontSize(AppFontSize.BODY_LARGE)
            .fontWeight(FontWeight.Medium)
            .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
            .width('100%')
            .padding({ top: AppSpacing.XL })

          if (this.items.length > 0) {
            Column() {
              this.cardHeader('设置', false)
              ForEach(this.items, (item: NativeVarItem, index: number) => {
                Row() {
                  Text(item.label)
                    .fontSize(AppFontSize.BODY)
                    .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                    .width(96)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })

                  if (item.options.length > 0) {
                    Select(item.options.map((option: string): SelectOption => ({ value: option })))
                      .selected(Math.max(0, item.options.indexOf(item.value)))
                      .value(item.value)
                      .font({ size: AppFontSize.BODY, family: this.applicationFontFamily })
                      .optionFont({ family: this.applicationFontFamily })
                      .selectedOptionFont({ family: this.applicationFontFamily })
                      .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                      .divider(null)
                      .optionBgColor(Color.Transparent)
                      .optionFontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                      .selectedOptionFontColor(ThemeRuntime.accentColor(this.appDarkMode))
                      .selectedOptionBgColor(ThemeRuntime.accentSurfaceColor(this.appDarkMode))
                      .menuBackgroundColor(ThemeRuntime.dropdownPanelColor(this.appDarkMode))
                      .menuBackgroundBlurStyle(BlurStyle.NONE)
                      .attributeModifier(ImmersiveMaterialRuntime.selectMenuModifier(this.immersiveLightLevel))
                      .layoutWeight(1)
                      .onSelect((_selected: number, text: string) => {
                        this.setValue(index, text);
                      })
                  } else {
                    TextInput({ text: item.value, placeholder: '未填写' })
                      .type(item.secret === true ? InputType.Password : InputType.Normal)
                      .fontSize(AppFontSize.BODY)
                      .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                      .backgroundColor(ThemeRuntime.inputColor(this.appDarkMode))
                      .borderRadius(ThemeRuntime.smallRadius())
                      .layoutWeight(1)
                      .onChange((value: string) => {
                        if (value !== this.items[index].value) this.setValue(index, value);
                      })
                  }
                }
                .width('100%')
                .padding({ top: AppSpacing.SM, bottom: AppSpacing.SM })
                .alignItems(VerticalAlign.Center)

                if (item.secret === true) {
                  Text('仅保存在本机，不随书源导出、备份或同步')
                    .fontSize(AppFontSize.CAPTION)
                    .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
                    .width('100%')
                    .padding({ left: 96 })
                }
                if (this.varNotes[item.key]) {
                  Text(this.varNotes[item.key])
                    .fontSize(AppFontSize.CAPTION)
                    .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
                    .width('100%')
                    .padding({ left: 96 })
                }
              }, (item: NativeVarItem) => `${item.key}_${item.options.join('|')}_${item.options.length > 0 ? item.value : ''}`)
            }
            .width('100%')
            .padding(AppSpacing.XL)
            .borderRadius(ThemeRuntime.cardRadius())
            .backgroundColor(ThemeRuntime.cardColor(this.appDarkMode))
          }

          if (this.hasLogin) {
            Column() {
              this.cardHeader('账号', this.verifyInAccount())
              Text(this.loginStatus)
                .fontSize(AppFontSize.BODY)
                .fontColor(this.loginConfirmed ? ThemeRuntime.successColor(this.appDarkMode) :
                  ThemeRuntime.subTextColor(this.appDarkMode))
                .width('100%')
                .padding({ bottom: AppSpacing.SM })

              ForEach(this.formFields, (field: NativeLoginFieldSpec) => {
                Row() {
                  Text(field.label || field.key)
                    .fontSize(AppFontSize.BODY)
                    .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                    .width(96)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  TextInput({ placeholder: '请输入' })
                    .type(field.secret === true ? InputType.Password : InputType.Normal)
                    .fontSize(AppFontSize.BODY)
                    .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                    .backgroundColor(ThemeRuntime.inputColor(this.appDarkMode))
                    .borderRadius(ThemeRuntime.smallRadius())
                    .layoutWeight(1)
                    .onChange((value: string) => {
                      this.formValues[field.key] = value;
                    })
                }
                .width('100%')
                .padding({ top: AppSpacing.SM, bottom: AppSpacing.SM })
                .alignItems(VerticalAlign.Center)
              }, (field: NativeLoginFieldSpec) => field.key)

              Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(AppSpacing.MD),
                cross: LengthMetrics.vp(AppSpacing.MD) } }) {
                if (this.formFields.length > 0) {
                  this.actionButton('登录', ThemeRuntime.accentColor(this.appDarkMode), () => {
                    this.submitForm();
                  })
                  if (this.hasSendCode) {
                    this.actionButton(this.sendCodeLabel, ThemeRuntime.primaryTextColor(this.appDarkMode), () => {
                      this.sendCode();
                    })
                  }
                }
                if (this.hasWebLogin) {
                  this.actionButton(this.formFields.length > 0 ? '网页登录' : (this.loginConfirmed ? '重新登录' : '登录'),
                    ThemeRuntime.accentColor(this.appDarkMode), () => this.openLogin())
                }
                if (this.canCheckLogin) {
                  this.actionButton('检查登录', ThemeRuntime.primaryTextColor(this.appDarkMode), () => {
                    this.checkLogin();
                  })
                }
                if (this.loggedIn) {
                  this.actionButton(this.loginConfirmed ? '退出登录' : '清除网页会话', ThemeRuntime.dangerColor(this.appDarkMode), () => {
                    this.logout();
                  })
                }
              }
              .width('100%')
              .padding({ top: AppSpacing.SM })
            }
            .width('100%')
            .padding(AppSpacing.XL)
            .borderRadius(ThemeRuntime.cardRadius())
            .backgroundColor(ThemeRuntime.cardColor(this.appDarkMode))
          }

          if (this.actions.length > 0) {
            Column() {
              this.cardHeader('操作', this.verifyInActions())
              // 等宽两列：名字长短不一的按钮也对得齐，放不下的折成两行。
              GridRow({ columns: 2, gutter: { x: AppSpacing.MD, y: AppSpacing.MD } }) {
                ForEach(this.actions, (action: NativeActionEntry) => {
                  GridCol({ span: 1 }) {
                    Text(action.label)
                      .fontSize(AppFontSize.BODY)
                      .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                      .textAlign(TextAlign.Center)
                      .maxLines(2)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .width('100%')
                      .constraintSize({ minHeight: 44 })
                      .padding({ left: AppSpacing.MD, right: AppSpacing.MD, top: AppSpacing.MD, bottom: AppSpacing.MD })
                      .borderRadius(ThemeRuntime.smallRadius())
                      .backgroundColor(ThemeRuntime.inputColor(this.appDarkMode))
                      .opacity(this.busy ? 0.5 : 1)
                      .onClick(() => { if (!this.busy) this.runAction(action); })
                  }
                }, (action: NativeActionEntry) => `${action.index}_${action.label}`)
              }
              .width('100%')

              if (this.runningAction) {
                Text(`正在执行：${this.runningAction}`)
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
                  .width('100%')
                  .padding({ top: AppSpacing.MD })
              }
            }
            .width('100%')
            .padding(AppSpacing.XL)
            .borderRadius(ThemeRuntime.cardRadius())
            .backgroundColor(ThemeRuntime.cardColor(this.appDarkMode))
          }

          if (!this.hasLogin && this.actions.length === 0) {
            // 没有账号也没有操作的书源：“网页验证”自己占一张卡片，不再孤零零贴在页面底部。
            Row() {
              Column() {
                Text('网页验证')
                  .fontSize(AppFontSize.BODY)
                  .fontColor(ThemeRuntime.primaryTextColor(this.appDarkMode))
                Text('站点要求过验证时，在这里打开网页完成')
                  .fontSize(AppFontSize.CAPTION)
                  .fontColor(ThemeRuntime.subTextColor(this.appDarkMode))
                  .margin({ top: 2 })
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
              Text('打开')
                .fontSize(AppFontSize.BODY)
                .fontColor(ThemeRuntime.accentColor(this.appDarkMode))
            }
            .width('100%')
            .padding(AppSpacing.XL)
            .borderRadius(ThemeRuntime.cardRadius())
            .backgroundColor(ThemeRuntime.cardColor(this.appDarkMode))
            .onClick(() => { if (!this.busy) this.openLogin(true); })
          }
        }
        .width('100%')
        .padding({ left: AppSpacing.XL, right: AppSpacing.XL, bottom: this.navBarHeight + AppSpacing.XL })
      }
      .layoutWeight(1)
      .align(Alignment.Top)
      .scrollBar(BarState.Off)
    }
    .width('100%')
    .height('100%')
    WebBookFetchRuntimeHost()
    }
    .width('100%')
    .height('100%')
    .backgroundColor(ThemeRuntime.pageColor(this.appDarkMode))
  }
}
