# 主题开发指南

本文面向为开源轻页新增或修改主题的开发者，说明主题模块的代码结构、`ThemePack` 字段、资源规范和新增主题的步骤。

主题由三层组成：

- **编译期主题包** `ThemePack`：一个主题的全部设计令牌，在 `BuiltinThemeRegistry` 中注册。
- **运行时** `ThemeRuntime`：把当前主题展开为扁平的 `AppStorage` 令牌，供组件读取。
- **持久化** `AppThemeSettingsStore`：保存 `themeId`、主题封面与主题边框两个开关和用户颜色覆盖值。

`Resource`、背景图片、封面和图标由 `ThemeAssetRegistry` 按 ID 解析，不写入 Preferences。

桌面图标由 `AppIconManager` 单独管理，使用 API 26 的 `bundleManager.getAlternateIcons()` /
`setAlternateIcon()`，资源位于 `AppScope/resources/base/media`，并在 `app.json5` 的
`alternateIcons` 中声明。新增主题时必须同时添加同名图标选项；现有图标 ID 保持稳定。
应用主题弹窗的“应用主题图标”默认选中（自定义方案使用“自定义主题”图标），关闭则保留当前桌面图标。
低于 API 26 的设备尝试切换时提示“该能力需要鸿蒙7及以上”，其余主题内容仍正常应用。
主题详情显示配套图标预览，当前使用卡片显示系统实际启用的桌面图标。
新增的 12 套主题桌面图标（含自定义主题）已使用即梦重绘为 1024×1024 PNG，直接注册到 `alternateIcons`，预览和桌面共用同一资源。
星愿魔法来自 `dreamina` CLI，其余 11 套来自画布 CLI；模型、提示词、任务与资源标识、裁切和校验摘要记录在 `scripts/assets/theme-icon-generation.json`。
`node scripts/generate-theme-desktop-icons.mjs` 仅生成缺少 PNG 的矢量回退资源；脚本会跳过已有 PNG 的主题，避免覆盖已重绘素材。
运行 `node scripts/app-icon-check.mjs` 检查图标注册、主题覆盖、版本门控和切换状态。

## 目录与职责

```text
entry/src/main/ets/theme/
├── ThemeModels.ets             # ThemeIds、ThemePack、浅深变体和各类令牌模型
├── BuiltinThemeRegistry.ets    # 内置主题定义与编译期注册入口
├── ThemeRuntime.ets            # 将主题发布为扁平 AppStorage 令牌
├── ThemeAssetRegistry.ets      # assetId / iconPackId / styleId 到 Resource 的映射
└── TtsPanelThemeStyles.ets     # 各主题朗读/有声书面板背景的插画与配色

├── ThemePackRegistry.ets       # 已安装主题包（pack:<packageId>）的进程内注册表与令牌拼装
└── share/                      # .qytheme 主题包的格式、校验、导入导出

entry/src/main/ets/utils/ThemePackStore.ets           # 主题包素材落盘与冷启动加载
entry/src/main/ets/utils/AppThemeSettingsStore.ets   # 主题选择与颜色覆盖的持久化
entry/src/main/ets/account/ThemeAccessPolicy.ets     # 主题与专属气泡样式的归属关系
entry/src/main/ets/components/ReaderThemeBackground.ets  # 阅读页主题背景组件
entry/src/main/ets/components/TtsPanelThemeBackground.ets  # 朗读/有声书面板主题背景组件

entry/src/main/resources/base/media/
├── reader_decor_*              # 阅读背景角落装饰 SVG（480 × 480）
├── reader_bg_*                 # 旧版 9:16 阅读背景 SVG（1080 × 1920，兼容资源）
├── tts_panel_*                 # 朗读/有声书面板背景插画 SVG（720 × 520）
├── theme_cover_*               # 主题书籍封面
├── theme_frame_*               # 书架封面装饰边框
├── theme_folder_art_*          # 平铺模式分组文件夹插画（450 × 660）
├── theme_logo_*                # 主题标识 SVG（64 × 64）
├── theme_startup_*             # 启动封面
├── ic_theme_<pack>_*           # 导航图标包，每包五个 24 × 24 SVG（星穹御藏是带选中态的位图）
└── regex_frame_* / regex_cap_* # 主题专属正则气泡的边框与端饰
```

## 内置主题

`neon-harbor`（霓港来信）为原创复古都市动画主题，含 11 张即梦位图、浅深阅读角饰、导航和桌面图标、`harbor-postcard` 正则及段评气泡。其听书背景使用 720 × 520 JPG，与现有 SVG 共用资源接口和渐隐组件。素材清单见 [生成记录](../scripts/assets/neon-harbor-generation.json)，校验使用 `scripts/neon-harbor-check.mjs`，主题目录迁移为 `server/migrations/024_neon_harbor_theme.sql`。

主题 ID 定义在 `ThemeIds`，是写入设置、云同步和服务端主题目录的稳定标识，发布后不能改名。

| ID | 说明 |
| --- | --- |
| `plain-default` | 默认主题“素笺”，`BuiltinThemeRegistry.DEFAULT_THEME_ID`，也是所有令牌的回退来源。暖白纸底、墨蓝强调，带封面、文件夹、书架边框、首页背景、听书面板位图和章首饰图 `theme_chapter_head_plain_default_*`；启动走系统启动页，没有启动封面。 |
| `morning-mist` | 晨雾：免费的内置主题，有封面、文件夹、书架边框、启动封面、首页背景和听书面板位图。默认主题与晨雾的听书面板都取自各自首页背景的上部，素材记录见 [生成记录](../scripts/assets/default-theme-refresh-generation.json)。 |
| `minimal` | 简约：免费的内置主题，只有黑白灰，卡片与页面同色、不描边不投影。没有首页背景、书架边框、文件夹插画、章首饰图和听书插画，启动走系统启动页，底栏只显示图标，对话用荧光底；只带四张封面 `theme_cover_minimal_*`，应用时默认不勾“应用主题封面”。 |
| `classic-blue`、`warm-paper`、`forest-mist`、`ink-wash`、`neon-night`、`strawberry-cream`、`crimson-archive`、`plum-tea`、`rose-letter`、`moon-crane` | 内置主题。 |
| `sword-frost`、`qingluan-water`、`cat-pipi`、`azure-mecha`、`starwish-magic`、`letterpress-page` | 带整套位图资源的主题，`theme-framework-check` 会逐个校验其资源文件和尺寸。 |
| `custom` | 自定义主题，不是独立的主题包：`BuiltinThemeRegistry.customTheme()` 以某个内置主题为基底克隆，再由 `ThemeComponentSourceIds` 按浅色、深色分别指定各部件来自哪个主题。 |

`plain-base`（`ThemeIds.PLAIN_BASE`）是默认主题改成素笺之前的原样，名称“原默认主题”，不在 `BuiltinThemeRegistry.all()` 里，只给改版前的自定义方案和主题包打底，数值不要再改。`DefaultBaseRevision` 标出 `plain-default` 的含义版本：方案设置的 `defaultBaseRevision`、主题包记录的 `baseRevision`、清单的 `baseRevision` 缺省或小于 2 时，读取时把其中的 `plain-default`（基底为空也算）换成 `plain-base`；主题页当前自定义设置在 `AppThemeSettingsStore.load()` 里只升级一次（`appCustomDefaultBaseRevision`）。方案编辑器只在方案正在用它时把它列进来源下拉。

`BuiltinThemeRegistry.isFree()` 对 `plain-default`、`morning-mist`、`minimal`、`plain-base` 返回 `true`；免费主题不进服务端 `theme_catalog`。

## ThemePack 字段

`ThemePack.schemaVersion` 当前为 `3`。每个主题包含浅色和深色两个 `ThemeVariant`，其余令牌浅深共用。

| 字段 | 类型 | 内容 |
| --- | --- | --- |
| `id` / `name` / `description` | 字符串 | 稳定 ID、显示名和说明。 |
| `light` / `dark` | `ThemeVariant` | 浅色、深色变体，见下表。 |
| `typography` | `ThemeTypographyTokens` | `appFontFamily`。用户选择的自定义字体优先级更高。 |
| `readerLayout` | `ThemeReaderLayoutTokens` | 阅读页推荐的 `fontSize`、`letterSpacing`、`lineHeight`、`paragraphSpacing` 和四边 `margin*`。 |
| `book` | `ThemeBookTokens` | `coverAssetId`、`shelfFrameAssetId`、`shelfFolderAssetId`。 |
| `navigation` | `ThemeNavigationTokens` | 悬浮底栏的 `iconPackId`。 |
| `startup` | `ThemeStartupTokens` | 启动封面的 `styleId`。 |
| `radius` | `ThemeRadiusTokens` | `small`、`medium`、`large`、`card`、`button`、`bubble` 圆角。 |
| `glass` | `ThemeGlassTokens` | 面板着色透明度、边框和阴影；内部令牌，不开放给自定义方案和主题包，自定义方案跟随完整配色的来源主题（`glassThemeId` 只为兼容旧数据保留）。 |

`ThemeVariant` 的三组令牌：

| 分组 | 字段 |
| --- | --- |
| `colors` | `pageColor`、`cardColor`、`inputColor`、`primaryTextColor`、`subTextColor`、`dividerColor`、`accentColor`、`buttonColor`、`dangerColor`。 |
| `reader` | `backgroundColor`、`backgroundAssetId`、`backgroundImageFit`、`textColor`、`subTextColor`、`contentTone`（`light` / `dark`）。 |
| `regexEmphasis` | `emphasisMode`、`bubbleStyle`、`emphasisColor`、`emphasisTextColor`，以及段评气泡外观 `commentBubble`（`ThemePackageCommentBubble`，字段为空时沿用气泡样式）和标题强调 `title`（`ThemeTitleEmphasisTokens`，`mode` 为空表示不设置；`ThemeRuntime.titleEmphasisTokens(dark)` 发布给阅读页，`ReaderTitleEmphasis.plan()` 把阅读设置的标题规则和它合成一次解析；`pack:<id>:title` 气泡样式取包里的 `titleBubble`），还有章首装饰 `chapterHead`（`ThemePackageChapterHead`：标题饰图的本机地址、位置、大小和序号行颜色；`ThemeRuntime.chapterHeadTokens(dark)` 发布给阅读页，`ReaderChapterHead.style()` 换成排版用的样式，饰图的尺寸与位置在 `ReaderV2ChapterHeadLayout`；首字装饰由 `ReaderV2Paginator` 把首段拆成绕排和整行两截、首字作为页面装饰单独画）。 |

有效值优先级：

```text
正则规则级设置 > 用户颜色/字体覆盖 > 当前主题浅深变体 > plain-default 回退
```

`ThemeRuntime.applyPack()` 发布令牌时，主题中缺失或非法的值会逐项回退到 `plain-default`，并递增 `KEY_THEME_REVISION` 通知组件刷新。组件应通过 `ThemeRuntime.pageColor(darkMode)`、`ThemeRuntime.glassPanelColor(darkMode)` 这类访问器读取令牌，不要直接读取 `ThemePack`。

阅读页保留原有的米黄、素白、青绿和自定义配色，“应用主题”对应稳定索引 `ReaderThemeHelper.APP_THEME_INDEX`。只有选中该项时，主题的阅读背景和阅读文字色才生效。

## 新增内置主题

1. 在 `ThemeModels.ets` 的 `ThemeIds` 中增加 ID 常量。
2. 在 `BuiltinThemeRegistry.ets` 中新增一个返回 `ThemePack` 的私有方法，并在 `createThemes()` 里 `themes.push(...)`。
3. 按下文的资源规范添加资源文件，并在 `ThemeAssetRegistry` 中补全映射；朗读/有声书面板背景见下文“朗读/有声书面板背景”。
4. 新增一个 `server/migrations/` 迁移，把主题 ID 写入 `theme_catalog`。
5. 更新 `scripts/theme-framework-check.mjs`：把主题 ID 加入 `redeemableThemeIds`，并把新迁移文件加入 `serverThemeCatalog` 读取的文件。脚本会检查列表中的每个主题都存在于服务端主题目录中，缺失会直接失败。
6. 运行 `node scripts/theme-framework-check.mjs`。

`theme_catalog` 中已发布的记录不要删除，下架时设置 `enabled = FALSE`，以保留已有权益和历史账本。目录的字段和写入方式见 `server/README.md` 的“主题目录运营”。

### 在独立模块中注册

主题也可以在独立文件中创建，并在应用初始化前注册。ArkTS 严格模式下使用类实例赋值，不要依赖无类型对象字面量：

```ts
import { BuiltinThemeRegistry } from './BuiltinThemeRegistry';
import { ThemePack, ThemeVariant } from './ThemeModels';

const theme = new ThemePack();
theme.id = 'my-theme';
theme.name = '我的主题';
theme.description = '主题说明';
theme.typography.appFontFamily = 'sans-serif';
theme.navigation.iconPackId = 'rounded';
theme.readerLayout.fontSize = 20;
theme.readerLayout.lineHeight = 13;
theme.readerLayout.paragraphSpacing = 11;
theme.readerLayout.marginLeft = 22;
theme.readerLayout.marginRight = 22;
theme.readerLayout.marginTop = 22;
theme.readerLayout.marginBottom = 22;
theme.book.coverAssetId = 'my-theme';
theme.book.shelfFrameAssetId = 'my-theme';
theme.book.shelfFolderAssetId = 'my-theme';

const light = new ThemeVariant();
light.colors.pageColor = '#F5F5F5';
light.colors.cardColor = '#FFFFFF';
light.colors.inputColor = '#F0F2F5';
light.colors.primaryTextColor = '#1F1F1F';
light.colors.subTextColor = '#777777';
light.colors.dividerColor = '#E0E0E0';
light.colors.accentColor = '#4C7DFF';
light.colors.buttonColor = '#3D6FE8';
light.colors.dangerColor = '#D94C4C';
light.reader.backgroundColor = '#F8F3E8';
light.reader.textColor = '#302A22';
light.reader.subTextColor = '#756B5E';
light.reader.contentTone = 'light';
light.regexEmphasis.emphasisMode = 'bubble';
light.regexEmphasis.bubbleStyle = 'qq-soft';
light.regexEmphasis.emphasisColor = '#DCE7FF';
light.regexEmphasis.emphasisTextColor = '#243B6B';
theme.light = light;

// 深色变体必须单独配置；不要直接复用 light 引用。
const dark = new ThemeVariant();
// ...填写 dark.colors / dark.reader / dark.regexEmphasis
theme.dark = dark;

BuiltinThemeRegistry.register(theme);
```

`register()` 的行为：

- `id` 为空，或缺少 `light` / `dark` 时返回 `false`，不注册。
- 注册相同 ID 会替换已有定义。
- 注册表保存的是克隆副本，注册后再修改传入对象不会生效。`findById()` 和 `all()` 返回的同样是副本。

## 资源规范

所有 SVG 资源必须是自包含的本地文件：不得包含 `<script>`、`<image>`、`<use>`、`<filter>`、`href=` 或 `url(`。`theme-framework-check` 会按此规则扫描。

| 资源 | 命名 | 规格 | 映射方法 |
| --- | --- | --- | --- |
| 阅读背景装饰 | `reader_decor_<id>_light.svg` / `_dark.svg` | `viewBox="0 0 480 480"`，透明底 | `readerBackgroundDecoration()` |
| 阅读背景右下角装饰 | `reader_decor_<id>_trailing_light.svg` / `_dark.svg` | `viewBox="0 0 480 480"`，透明底，图案贴右下角 | `readerBackgroundTrailingDecoration()` |
| 朗读/有声书面板背景 | `tts_panel_<id>_light.svg` / `_dark.svg` | `viewBox="0 0 720 520"`，透明底 | `TtsPanelThemeStyles.resolve()` |
| 主题封面 | `theme_cover_<id>_NN`；浅深各一套的主题另有 `theme_cover_<id>_light_NN` | 450 × 660 JPG；内置主题封面均为即梦位图 | `themeBookCovers()` |
| 书架边框 | `theme_frame_<id>.svg` | 中心透明，只画外框和角花 | `themeShelfFrame()` |
| 分组文件夹插画 | `theme_folder_art_<id>.jpg`；浅深各一张的主题另有 `theme_folder_art_<id>_light.jpg` | 450 × 660 | `themeShelfFolder()` |
| 主题标识 | `theme_logo_<id>.svg` | `viewBox="0 0 64 64"` | `themeLogo()` |
| 启动封面 | `theme_startup_<id>` | 841 × 1870 JPG 竖屏插画；底部约 1/5 叠加文案，不放主体 | `startupBackground()` |
| 首页背景（可选） | `home_bg_<id>_light.jpg` / `_dark.jpg` | 1080 × 1350 JPG；画面集中在上部，下半部分接近纯底色 | `homeBackdrop()` |
| 导航图标包 | `ic_theme_<pack>_<tab>.svg` | `viewBox="0 0 24 24"`，单色纯黑填充 | `navigationIcon()` |
| 正则气泡边框 / 端饰 | `regex_frame_<style>.svg` / `regex_cap_<style>.svg` | — | `regexBubbleFrame()` / `regexBubbleCap()` |

### 阅读背景

内置主题使用“主题底色 + 自适应边框 + 角落装饰”的结构，由 `ReaderThemeBackground` 组件绘制。

1. 添加浅色、深色两个 `reader_decor_*` 左上角装饰资源，以及两个 `reader_decor_*_trailing_*` 右下角装饰资源。图案保持低对比，正文区域不要放置密集细节。右下角是单独绘制的另一幅图，与左上角构成同一场景，不要用左上角图案镜像；在 `scripts/generate-reader-trailing-ornaments.py` 中添加绘制函数和浅深配色后运行脚本生成。
2. 在 `ThemeAssetRegistry` 中增加背景 `assetId` 常量，并在 `normalizeBackgroundAssetId()`、`readerBackgroundDecoration()` 和 `readerBackgroundTrailingDecoration()` 中补上映射，同时把名称加入 `theme-framework-check.mjs` 的右下角装饰列表。
3. 分别填写 `theme.light.reader.backgroundAssetId` 和 `theme.dark.reader.backgroundAssetId`。
4. 必须提供 `backgroundColor`：它是实际铺满任意分辨率、横竖屏和分屏窗口的阅读底色。
5. 正确填写 `contentTone`，阅读页据此决定系统栏图标和辅助内容的明暗。

可选的调整点：

- `readerBackgroundTrailingRotation()`：有独立右下角图案时返回 0；只有未登记右下角图案的资源才回退为左上角装饰旋转 180°。
- 主题包的角饰可以只有一角（空着的那角不画，用 `readerBackgroundHasOrnaments()` 判断有没有角饰），左上、右下各自的大小由 `readerBackgroundOrnamentScale(assetId, trailing)` 给出的倍数乘在 `ReaderThemeDecorationLayout.size()` 上，离屏幕边缘的边距由 `readerBackgroundOrnamentInset(assetId, trailing)` 给出的倍数乘在 `ReaderThemeDecorationLayout.inset()` 上（0 是贴边）；内置背景两个倍数恒为 1。

装饰锚定在左上和右下的正方形区域，使用 `ImageFit.Contain`。不要把内置主题改回 `Cover` 全屏壁纸，`theme-framework-check` 会检查这一点。旧版 `reader_bg_*` 仅作为兼容资源保留。

### 朗读/有声书面板背景

朗读面板和有声书面板共用 `ReaderTtsPlayerPanel`，背景由 `TtsPanelThemeBackground` 绘制，与阅读页背景相互独立。结构是“顶部插画 + 天空渐变 + 面板底色 + 播放区柔光”：插画贴顶、按宽度等比缩放，下半部分渐隐到面板底色，控件始终落在干净的底色上。

1. 在 `scripts/generate-tts-panel-backgrounds.py` 中为主题写一个绘制函数，并在 `THEMES` 里登记浅色、深色两套配色，然后运行脚本生成 `tts_panel_<id>_light.svg` 和 `_dark.svg`。同一主题的浅深两张图共用一份图形，只换配色。
2. 在 `TtsPanelThemeStyles.resolve()` 中增加分支，填写插画资源、`skyColor`（插画背后的天空色）、`surfaceColor`（不透明的面板底色，取接近主题 `pageColor` 的颜色以保证文字对比度）和 `glowColor`（带透明度的强调色）。不要插画时资源填空串，整块面板就是 `surfaceColor`。
3. 把主题名加入 `theme-framework-check.mjs` 的 `ttsPanelThemeNames`。

生效范围：

- 首页朗读浮层和听书页始终使用当前应用主题的面板背景。
- 阅读页的朗读面板沿用阅读配色的文字色，只有阅读配色选中“应用主题”时才使用主题面板背景，其余配色保持玻璃面板。
- 自定义主题通过部件来源 `ThemeComponentSourceIds.ttsPanelThemeId` 选择面板背景来自哪个主题（`ThemeRuntime.ttsPanelThemeId()`）。该字段是后加的，旧方案里为空，读取时回退到 `readerThemeId`。

### 首页背景

书架、发现和我的三个页签顶部可以铺一张主题背景图，由 `components/home/HomeThemeBackdrop.ets` 绘制：图片贴顶、按宽度铺满（宽高比 `ThemeAssetRegistry.HOME_BACKDROP_ASPECT`，即 4:5），不随列表滚动，叠一层按页面底色计算的渐变向下淡出。书架整张显示，发现（包括其中的搜索层）只衬在标题区，我的衬在资料卡后面，强度依次减弱。

1. 添加浅色、深色两张 `home_bg_<id>_*.jpg`。画面放在上部约四成，下面要能自然过渡到 `pageColor`；不要放文字。深色图的亮部要克制，渐变在深色下压得更重。
2. 在 `ThemeAssetRegistry.homeBackdrop()` 中增加分支。没有分支的主题保持纯底色。

页面里铺满整页的层（列表、网格、下拉刷新、滚动区）用 `ThemeRuntime.homeSurfaceColor()` 作底色：有背景图时透明，否则是 `pageColor`。顶栏毛玻璃 `HeaderBackdrop` 的 `reveal` 按列表实际滚动距离（`CollapsingHeader.backdropReveal()`）显现，列表在顶部时背景一直透到状态栏。用户可以在“其他设置 › 外观 › 主题背景图”关掉（`HomeBackdropSettingsStore`）。

自定义主题通过部件来源 `ThemeComponentSourceIds.homeBackdropThemeId` 选择背景来自哪个主题（`ThemeRuntime.homeBackdropThemeId()`），选没有背景图的主题即不显示。该字段是后加的，旧方案里为空，读取时回退到 `startupThemeId`。主题包的 `parts.homeBackdrop` 只取对应模式的那一张，浅深色不互相借用。

主题包还可以按书架布局分别配图（`parts.shelfBackdrop.<布局>`，布局取值同 `bookshelfLayoutMode`）。书架页的 `HomeThemeBackdrop` 带着 `shelfLayout` 取图，`ThemeRuntime.homeBackdrop(darkMode, shelfLayout)` → `ThemeAssetRegistry.homeBackdrop()` 先找这种布局的专属图，再找书架背景 `shelfBackdrop.all`（`shelfBackdropFor()`），都没有再用通用那张；书架上判断“有没有背景”（`shelfSurfaceColor()`、顶栏磨砂的显隐）也要带上布局。冷启动骨架 `FastBookshelfShell`、分组页和分组开合时垫的背景层用同一张。其他页签不传布局，始终用通用那张。内置主题四种布局共用一张。应用内编辑器书架页签分“书架背景”（`all` 那张、显示方式，以及折叠的四个布局格子）和“页签顶部背景”（通用那张）两组，两组共用“首页背景”这一个来源（`homeBackdropThemeId`）；`SchemeAssetService.setHomeBackdrop` / `clearHomeBackdrop` 的 `shelfLayout` 参数传 `all` 或布局，`copyShelfBackdropToOtherLayouts()`、`copyShelfBackdropToOtherMode()` 复制到其他布局、另一模式。书架设成全屏时书架背景和布局背景上传不取景，整张收进素材包；顶部淡出仍按 4:5 取景。上传时“首页背景”来源还是内置主题的话记在 `ThemePackRecord.homeBackdropFallbackLight / Dark`（只在本机），包里没有通用那张时通用背景接着用它，移除全部背景后来源也退回它。

书架页的背景还可以铺满整屏，有两个来源，都由 `ShelfBackdropStore.resolve(darkMode, shelfLayout)` 汇总成 `ShelfBackdropLook`，交给 `components/home/ShelfCustomBackdrop` 画（全屏时用 `ReaderThemeBackground` 按阅读背景的四种整图显示方式铺图，再盖淡化层和顶部渐变）：

- 书架设置 › 书架背景（`pages/ShelfBackdropSettings`）里用户自己上传的图：设置存 Preferences `shelf_backdrop`，图片复制到 `filesDir/shelf_backdrops/`，只在本机，不跟主题走，优先于主题。浅色、深色各一张，深色没传时用浅色那张；淡化、模糊按模式分开记。
- 主题包的 `parts.shelfBackdropDisplay`（见主题包格式）：跟随主题时主题设了全屏，书架用主题的书架图（按布局）加主题的显示设置。`ThemeAssetRegistry.shelfBackdropDisplay(themeId)` 读安装后的 `InstalledThemePack.shelfBackdropDisplay`；应用内编辑器在“书架背景”分组的“显示方式”里设（`SchemeAssetService.setShelfBackdropDisplay`），方案有自己的素材包时就出现。书架设置里选了自定义图时分组里有“放进方案”（`SchemeAssetService.importShelfSettingsBackdrop()`）：图片拷成 `shelfBackdrop.all`（深色没传时深色也用浅色那张），显示方式拷进 `shelfBackdropDisplay`（取景、模糊取浅色的），之后可选把书架设置改回跟随主题。

`HomeThemeBackdrop` 的 `forShelf`（书架与冷启动骨架传 true）、书架的 `shelfSurfaceColor()` / `shelfHasThemeBackdrop()` 和主题详情实景 `ThemeDetailScene`（`customBackdrop` 参数与主题全屏）都走这条路径。全屏时平铺、陪伴布局的书名加底色光晕（`shelfTextHalo()`），紧凑、宽松布局的卡片略透（`shelfListCardColor()`）。

### 主题封面与书架边框

1. 添加封面、边框和文件夹插画资源。封面底图是完整插画，不叠加书名或作者。
2. 在 `themeBookCovers()`、`themeShelfFrame()` 和 `themeShelfFolder()` 中增加映射。同一个 `coverAssetId` 可以映射多张封面，书架会按书籍稳定打乱并轮播；`themeBookCover()` 返回其中第一张。
   封面默认浅深色共用一套。要让深色模式换一套，在 `builtinDarkBookCovers()` 里给这个主题返回深色那套（曜金藏书、星穹御藏是这样：`theme_cover_<id>_light_NN` 用于浅色，`theme_cover_<id>_NN` 用于深色），`themeBookCovers(assetId, darkMode)` 在深色模式优先取它。两套张数相同、按序号一一对应，起始序号只由书决定，所以同一本书切换模式后还是同一幅画。主题包对应的字段是 `parts.book.coversDark`，没有时深色沿用 `covers`（`InstalledThemePack.coversFor()`）。
   文件夹插画同理：`themeShelfFolder(assetId, darkMode)` 里给这个主题按模式返回两张（两套专属主题 `_light` 那张用于浅色），主题包字段是 `parts.book.shelfFolderDark`（`InstalledThemePack.shelfFolderFor()`）。
3. 配置 `theme.book.coverAssetId`、`shelfFrameAssetId` 和 `shelfFolderAssetId`。

是否启用主题封面由 `appThemeBookCoverEnabled` 持久化；书架封面是否套主题边框由 `appThemeBookFrameEnabled` 单独持久化，开着时不论封面来源（主题封面、书籍自带、图集、单独设置、首字占位）都套，取边框统一走 `ThemeBookCoverSettings.frameIf()`。旧数据没有边框这一项时沿用主题封面开关的值（`AppThemeSettingsStore.clone()`）。应用主题弹窗里“应用主题封面”“应用主题边框”分别设置这两项（主题有封面、有边框时才各自出现）。是否套用主题排版由 `appThemeApplyLayoutEnabled` 持久化。

### 导航图标包

图标包包含 `bookshelf`、`explore`、`mine` 三个固定页签和可选第四个页签 `listen`、`footprint`（外观 › 底栏）共五个底栏图标，路径使用纯黑填充，由 ArkUI 的 `fillColor` 注入主题色。`fillColor` 只对填充轮廓可靠，线条要先描成轮廓：“听”“足迹”两枚图标由 `scripts/generate-extra-tab-icons.mjs`（pathkit 描边）生成，星穹御藏的位图由 `scripts/generate-celestial-extra-tab-icons.py` 生成。主题包没带 `listen` / `footprint` 时，`navigationIcon()` 回退到包的 `navFallbackIconPackId`（基底主题的图标包）。

新增图标包时：

1. 在 `ThemeAssetRegistry` 中增加 `ICON_PACK_*` 常量。
2. 在 `normalizeIconPackId()` 中放行该 ID，否则会回退到 `classic`。
3. 在 `navigationIcon()` 的分支中增加映射，五个页签都要有（`theme-framework-check` 会检查 `listen`、`footprint` 是否齐全）。
4. 把 `ThemePack.navigation.iconPackId` 指向新 ID。

当前可用的图标包 ID：`classic`、`rounded`、`ink`、`strawberry`、`crimson`、`plum`、`rose`、`crane`、`sword-frost`、`qingluan-water`、`cat-pipi`、`azure-mecha`、`starwish-magic`、`letterpress-page`。

桌面应用图标由 `AppIconManager` 独立管理，不随主题切换。

## 方案级覆盖

自定义方案除了按部件选来源主题，还能逐项覆盖两组令牌，字段在 `AppThemeSettings` 里：`customLightPalette` / `customDarkPalette`（`ThemeColorOverrides`，页面、卡片、输入框、正副文字、分割线、危险色七项）和 `customLightEmphasis` / `customDarkEmphasis`（`ThemeEmphasisOverrides`，强调方式、气泡样式、强调底色与文字色，以及 `comment` 段评气泡的逐项覆盖；`title` 标题强调的逐项覆盖（`mode` 为 `off` 时强制不设置，方案自己的标题气泡样式写 `pack:<id>:title`）；`comment.image` / `comment.ornamentImage` 只会是 `none` 或 `pack:<packageId>`，表示取方案素材包同一模式的气泡图与拉伸设置、角标图，素材本身存在包的 `light/dark.commentBubble` 里，导出时与 `bubbleStyle` 一样换成 `pack:self`）。空值表示跟随来源主题；`AppThemeSettingsStore.customTheme()` 在取完来源令牌后由 `applyOverrides()` 盖上去，强调色与按钮色仍是独立字段。同一套机制还有：`customAppFontFamily`（界面字体，取字体库里某款字体的 family，`applyOverrides()` 写进 `ThemePack.fontFamily`，`ReaderFontBootstrap.registerThemeFont()` 在应用方案时把它注册进字体表）、`customRadius`（`ThemeRadiusOverrides`，六档圆角逐项覆盖，-1 表示跟随）、`customLightStartupText` / `customDarkStartupText`（`ThemeStartupTextStyle`，启动封面主副标题的颜色与字号，空值与 0 表示默认）和 `customPreviewImagePath`（方案卡片预览图，本机文件，与启动封面图一样不同步、随包导出，存在 `files/theme_previews/`）。这些字段以 JSON 字符串持久化，随方案同步；导出时若有任何覆盖，清单 `requires` 加 `scheme-overrides-v1`，老版本应用会提示更新而不是丢掉颜色。导入时方案覆盖里用不了的气泡样式改回跟随，并列入预览提示。

## 方案自有素材包

编辑器里上传的封面、书架边框、文件夹插画、导航图标、朗读面板插画、首页背景、气泡端饰与边框、阅读角饰或整图背景由 `utils/SchemeAssetService.ets` 收进方案自己的素材包：`theme_packs/custom-<随机>/`，与导入的主题包同一套存储（`ThemePackStore.importAsset()` 负责嗅探类型、限大小、SVG 自包含检查并按内容哈希命名），同样注册为 `pack:<packageId>`，方案的 `packageId` 指向它。上传后编辑器把对应部件来源（封面与图标两种模式一起，面板插画和首页背景按当前模式）指向这个包；包内气泡通过方案的强调覆盖 `bubbleStyle` 生效；阅读背景素材写进 `parts.light/dark.reader`，方案只把 `customLight/DarkReaderBackgroundAssetId` 指向 `pack:<id>:light/dark`，阅读来源主题与文字色不变。阅读背景的整图、左上角饰、右下角饰可以各自选“不用”：这个模式还在跟随“取自”主题时，先把那套里其余几项拷进方案包（内置角饰是资源，用 `getMediaContent` 写成临时文件再走 `importAsset`），哪几个文件拷自哪个素材键记在包记录的 `readerInheritedLight/Dark`（`ReaderInheritedCopies`，编辑器据此仍显示为“跟随”），再去掉这一格；一格不剩时素材键置空，阅读页只画底色。内置主题资源里的整图阅读页不画，编辑器格子和拷贝都只按 `readerBackgroundImage()` 认整图。导出时拷自非免费内置主题的文件由 `ThemePackageService.dropLockedReaderCopies()` 剔掉。第一次上传时该部件原来所选的主题记为包的 `baseTheme`，没上传的那部分素材继续取自它；移除后来源退回 `baseTheme`，所有部件都移掉时整个包卸载、方案解绑。方案本身由主题包安装而来时直接写进那个包。导出时按格式 2 随包打出去（`packageId` 就是这个包的 ID，不算混搭），删除方案时由 `cleanupImportedFiles()` 一并清理。

编辑器按素材槽逐个管理：封面可单张替换、删除和调整顺序（`replaceCover` / `removeCover` / `moveCover`），封面区跟着编辑器的浅色 / 深色切换，深色下加的封面进 `coversDark`（这几个方法的 `dark` 参数），`clearDarkCovers()` 去掉深色那套、回到沿用浅色封面，文件夹插画和书架边框的格子同样跟着模式（`setShelfFolder` / `clearShelfFolder`、`setShelfFrame` / `clearShelfFrame` 的 `dark` 参数，深色那张进 `shelfFolderDark` / `shelfFrameDark`），气泡端饰与边框也跟着模式（`setBubbleCap` / `setBubbleFrame` / `setBubbleFrameSettings` / `clearBubbleCap` / `clearBubbleFrame` 的 `dark` 参数，深色那套进 `parts.bubbleDark`，没传的那一项沿用浅色），书架边框、文件夹、气泡边框、主题标识（`parts.logo`）各自可移除，浅深色分开的阅读背景素材、朗读面板和首页背景可以 `copyToOtherMode()` 复制到另一种模式。朗读面板三色只在这个模式已有自传插画时可改（直接改 `parts.ttsPanelLight/Dark`）；整图铺放改 `parts.light/dark.reader.imageFit`。阅读底色、正文、页眉页脚与内容明暗是方案设置里的 `customLight/DarkReader*`，换阅读来源时整组重置为来源主题的值。

导航图标可以逐个上传，`parts.navigation` 在本机允许只有几张：`InstalledThemePack.hasAnyNavigation()` 为真时底栏就用包里的图标，缺的页签取 `ThemePackRecord.navFallbackIconPackId`（第一次上传时导航来源主题的内置图标包，只存在本机 `pack.json`，不进包格式）。“听”“足迹”“轻应用”几个页签的图标可以不传，同样回退到它（内置图标包的轻应用都是 `ic_tab_plugin`）。主题包格式要求书架、发现、我的三个普通图标要么都给、要么都不给，所以 `ThemePackageService.packParts()` 导出时丢掉没传齐的这三个（连同选中态），其余图标照常导出；只剩轻应用、插件页签或“听”“足迹”的图标时清单加 `navigation-partial-v1`。

插件底栏页签的图标存在 `navigation.plugins` / `navigationDark.plugins`，键是插件 ID 或 `插件 ID:页签 ID`；安装后放进 `InstalledThemePack.navPlugins` / `navPluginsDark`（键是 `navigationPluginSlot()` 的格子名）。编辑器里插件页签的格子名是 `plugin:<键>`，选中态加 `#selected`，`SchemeAssetService.setNavigationIcon()` / `clearNavigationIcon()` 同时认这两种格子。

开源轻页没有“轻应用”页签和插件页签：`hub`、`hubSelected` 与 `plugins` 只随主题包原样保留（导入、编辑其它部分、再导出都不丢），在万象轻页里才显示。

位图素材上传前经过 `components/theme/ThemeImageCropper.ets` 取景：在解码后的工作图上按槽位比例裁剪，输出到缓存目录再交给 `importAsset()`（沙箱路径直接按路径复制）。复制方案由 `SchemeAssetService.duplicateScheme()` 完成：自有素材包用 `ThemePackStore.copyPack()` 复制成新 `custom-<随机>` 包，设置里的 `pack:<旧 ID>` 引用全部换成新 ID，启动封面、预览图和阅读排版档案（含绑定标记）各复制一份。方案的作者与说明（`CustomThemeScheme.author` / `description`）由编辑器“方案信息”写入，导出时进清单。

## 导入的主题包

用户导入带素材的 `.qytheme`（格式 2，作者按 [主题包开发指南](theme-package-format.md) 制作）时，包里的部件在本机注册为一个主题，ID 为 `pack:<packageId>`；导入得到的自定义方案各部件来源都指向它，与内置主题一样参与 `ThemeComponentSourceIds` 的混搭。

- `ThemePackStore.loadInstalled()` 在 `EntryAbility` 读取主题设置之前把 `files/theme_packs/<packageId>/pack.json` 全部读入并注册到 `ThemePackRegistry`。记录里只存 parts 和素材的相对路径，每次启动按当前 `baseTheme` 重新拼出 `ThemePack`，基底主题改了也能跟上。基底主题的资源会整套随包生效，所以导入时 `restrictBaseTheme()` 与部件来源同一规则检查权益：导入方用不了的基底换成 `plain-default` 并列入预览的“已替换”。
- `BuiltinThemeRegistry.findById()` 对 `pack:` ID 到注册表取主题；`normalizeBuiltinId()` 对 `pack:` ID 原样保留，缺包时只回退显示、不改写方案里的来源（同步到没装包的设备时方案不会被破坏）。`all()` 只返回内置主题，主题商店列表不会出现包。
- `ThemeAssetRegistry` 的各个解析函数遇到 `pack:` ID 返回包目录里文件的 `file://` URI；阅读背景用 `pack:<packageId>:light` / `:dark` 作素材键，角饰模式与内置主题走同一条装饰路径，整图模式由 `ReaderThemeHelper` 转成用户图片的那条路径，同时保留素材键，整图模式带的角饰由 `ReaderThemeBackground` 和自绘纹理叠在整图上。`navigationIcon()`、`themeLogo()` 和 `TtsPanelThemeStyle.artwork` 因此是 `ResourceStr`。自绘翻页纹理的 `ReaderRasterAssets.media()` 对字符串来源改从文件解码。
- 包内气泡的样式 ID 就是 `pack:<packageId>`：`ReaderRegexFontCodec.normalizeBubbleStyleId()` 原样保留，`ReaderRegexBubbleStyleResolver` 用统一的圆角预设配端饰，`ThemeAccessPolicy` 以“包已安装”为可用条件。
- 包内气泡分浅深：`bubbleFor(parts, dark)` 按项补齐（深色没有的端饰或边框用浅色的，反之亦然），安装时拼成 `InstalledThemePack.bubbleLight` / `bubbleDark`，取图走 `pack.bubble(dark)`。`ThemeAssetRegistry.regexBubbleCap()` / `regexBubbleFrame()` 与 `ThemePackRegistry.bubbleFrame()` 都带 `darkMode` 参数；正文的端饰由 `ReaderV2SpanStyleRange.decorationDark` → `ReaderV2RegexBubbleSegment.capDark` 带到绘制处。书架边框（`shelfFrameFor()`）、导航图标（`navDark`，`navigationIcon()` 的 `darkMode` 参数，首页只在包带深色图标时读深浅色）同理。
- 段评气泡：`ReaderCommentBubbleStyles.resolveThemed()` 先按气泡样式查表，包内气泡改用强调底色、文字色、强调色推导，再盖上主题的 `commentBubble`（`ThemeRuntime.commentBubbleTokens(dark)`）；书源的段评颜色仍在最后覆盖。带气泡图时 `styleId` 为 `image`，`ReaderCommentBubblePainter.paint()` 按文字区缩放、左右拉伸线拉伸绘制，解码失败退回形状；排版在气泡前的空格和最后一个内边距上加字距，留出图片左右超出文字区的部分（`ReaderV2Paginator.commentImageReserve`）。
- 包内气泡可以只有端饰、只有边框或两样都有（`InstalledThemePack.hasBubble()`）。边框只对包内气泡逐行画：`ThemePackRegistry.bubbleFrame()` 给出素材地址和补齐缺省的拉伸设置，三处强调样式构建（`ReadBook`、阅读设置预览、字体设置页）都经 `ReaderV2BubbleFrame.decorate()` 填进 `ReaderV2SpanStyleRange`。分页按 `ReaderV2BubbleFrame` 的固定文字带（字号 × 1.36）算端头宽度：整段首尾的端头和端饰一起由前一个字、末字的字距留位，换行处的端头画进页边距或平切；`ReaderV2PagePainter` 在原来画圆角底色的位置按行画边框，常驻页节点和自绘翻页纹理因此一致。内置样式的 `regex_frame_*` 是给整段设计的横幅，不逐行画。编辑器的拉伸区域页（`ThemeBubbleFrameStretcher`）与卡片小样共用 `BubbleFramePreviewPainter`，规则与正文相同。
- 访问策略：已安装的包随方案走，不另设权益，会员过期后已导入的方案照常使用；导出和导入主题包本身仍要求有效会员。
- `CustomThemeScheme.packageId` 记录方案来自哪个包：同一个 `packageId` 再次导入时原位更新（可以更新正在使用的方案，导入后重新应用），删除或替换方案后 `ThemePackageService.cleanupImportedFiles()` 清掉没有方案再引用的包目录。
- 导出：方案由包安装而来、或部件里选了某个已安装的包时按格式 2 导出，包内素材复制进包，方案里指向它的来源写成 `pack:self`；混搭别人的包时换新 `packageId` 并把原包记进 `credits`。不带包内素材的方案仍按格式 1 导出，老版本应用可以导入。基底或任一部件来源用了 `SuperExclusiveThemes` 里的终身超级会员专属主题时不允许导出（`ThemePackageService.exclusiveThemeBlockingExport()`，入口弹窗说明，`planExport()` / `buildPackage()` 再兜底拒绝）。

## 正则气泡

正则字体规则的数据结构是 `ReaderRegexFontRulesData`，`schemaVersion` 为 `3`，编解码统一走 `ReaderRegexFontCodec`。

强调模式分两层，取值不同：

| 层级 | 字段 | 取值 |
| --- | --- | --- |
| 主题 | `ThemeRegexEmphasisTokens.emphasisMode` | `none`、`text`、`highlight`、`bubble` |
| 规则 | `ReaderRegexFontRule.emphasisMode` | `inherit`、`none`、`custom` |

- 规则为 `inherit` 时，使用当前主题的强调模式、气泡形状、端饰和颜色，忽略规则中残留的样式字段。
- 规则为 `custom` 时，规则自己的 `customTextColorEnabled`、`customHighlightEnabled`、`customBubbleEnabled` 及对应颜色、`bubbleStyleId` 才生效。三种颜色各有一个深色模式的值（`customTextColorDark`、`customHighlightColorDark`、`customBubbleColorDark`），留空时深色模式沿用浅色那份。
- 旧数据里规则级的 `text`、`highlight`、`bubble`、`accent` 会被归一化为 `custom`。
- `highlightColorEnabled` 和 `shadowColor` 是为 schema v2 保留的兼容字段，仍会读取和输出。

气泡样式 ID 定义在 `ThemeBubbleStyles`：

- 通用样式：`qq-soft`、`qq-solid`、`capsule`、`paper`、`neon`。
- 主题专属样式：`classic-glass`、`warm-scroll`、`forest-dew`、`ink-brush`、`neon-pulse`、`strawberry-ribbon`、`crimson-stamp`、`celadon-slip`、`rose-frame`、`moon-halo`、`sword-talisman`、`qingluan-jade`、`pipi-soft-paw`、`mecha-comm`、`starwish-ribbon`、`pencil-mark`。

新增主题专属气泡样式时：

1. 在 `ThemeBubbleStyles` 中增加常量。
2. 在 `ReaderRegexFontRule.ets` 的编解码与样式解析中支持该 ID，并在 `ReaderFontSettings.ets` 中提供选择项。把新 ID 加入 `theme-framework-check.mjs` 的 `bubbleStyles` 列表后，脚本会检查这三处都包含它。
3. 添加 `regex_frame_*` / `regex_cap_*` 资源，并在 `regexBubbleFrame()` / `regexBubbleCap()` 中映射。
4. 在 `ThemeAccessPolicy` 中声明该样式归属于哪个主题。

渲染约束：

- 气泡命中统一使用行内 `ContainerSpan`，命中文字、背景、阴影和左右端饰属于同一个行内单元。
- 强调效果不改变正文源文本和 TTS 索引；TTS 当前朗读高亮的显示优先级最高。
- 匹配循环必须处理零长度匹配，避免死循环。

## 验证

### 终身超级会员领取型主题

`obsidian-archive`（曜金藏书）和 `celestial-vault`（星穹御藏）是终身超级会员手动领取的专属主题，名单集中在 `SuperExclusiveThemes.IDS`（客户端）与 `SUPER_CLAIM_THEME_IDS`（服务端 `themeCatalog.ts`），目录行为 `acquisition = 'SUPER_CLAIM'`。它们不能套用普通主题的点数购买、会员主题库自动授权或试用逻辑；授权同时要求终身超级会员身份和这套主题的领取记录，每套单独领取一次，长期有效、跟随终身超级会员身份（服务端把领取记录的到期日写成 9999 年，见 `SUPER_THEME_PERMANENT_EXPIRES_AT`；`SuperExclusiveThemes.isPermanentGrant()` 据此显示“长期有效”）。自定义方案的底子或任一部件用到某套专属主题而没有它的领取记录时，会退回默认主题，配套桌面图标也会复原。

曜金藏书使用 `gilded-orbit` 气泡、矢量阅读角饰和即梦位图。星穹御藏使用 `celestial-orbit` 气泡，阅读角饰、朗读面板插画和底栏图标都是位图；它的图标包 `celestial-vault` 是唯一带选中态的内置图标包，底栏只显示图标、不显示文字（与主题包的 `labels: hidden` 相同）。新增专属主题时：加进上述两份名单，服务端补一条 `SUPER_CLAIM` 目录迁移，再在 `AppScope/app.json5` 登记配套桌面图标。

修改相关入口时，保持 `ThemeAccessPolicy`、自定义部件选择、`ThemeTrialManager`、`AppIconManager` 和 `MembershipThemeGuard` 的一致性。领取接口与数据库迁移以 `server/src` 和 `server/migrations` 中的实现为准；素材生成与校验记录位于 `scripts/assets/`。

运行主题回归脚本：

```powershell
node scripts/theme-framework-check.mjs
```

它检查主题 ID 与注册、服务端主题目录、资源映射是否指向存在的文件、SVG 的 `viewBox` 与安全限制、位图尺寸、气泡样式在模型和设置页中的覆盖，以及阅读背景组件的接入方式。

脚本不能覆盖的部分需要真机检查：

- 浅色、深色、跟随系统三种模式各检查一次。
- 冷启动后主题 ID、颜色覆盖和自定义字体保持不变。
- 图片背景下检查当前页、进入页和横向翻页动画。
- 用旧正则 JSON、schema v2、非法正则和零长度正则检查阅读页。
- 同时开启正则气泡与 TTS，确认 TTS 高亮覆盖气泡。
- 悬浮 `HdsTabs` 与兼容 `Tabs` 两种底栏都检查四个图标。

构建调试 HAP 的命令见 [README 的命令行构建](../README.md#命令行构建)。
