/**
 * “我的”页设置搜索的索引与匹配。
 *
 * 每条记录对应设置页里的一行：标题须与页面里的标题字面一致（跳转后靠它找到那一行并高亮），
 * 说明用于展示，别名收用户自己的叫法。新增设置行时要在这里登记，
 * scripts/settings-search-index-check.mjs 会扫描登记过的页面，漏登记或标题对不上都会报错。
 * 纯 TS、不依赖 ArkUI，Node 回归脚本可以直接加载。
 */

export interface SettingsSearchPage {
  /** 页面键，回归脚本按它找源码文件。 */
  key: string;
  /** 显示在结果里的位置，如“阅读与收听 › 小说”。 */
  path: string;
  url: string;
  params?: Record<string, string>;
  /** 只有开启在线阅读（网页解析）后才能进入。 */
  requiresWebParse?: boolean;
}

export interface SettingsSearchEntry {
  id: number;
  page: SettingsSearchPage;
  section: string;
  title: string;
  description: string;
  aliases: string[];
  /** 跳转后要高亮的设置行标题；空串表示只打开页面（入口行、面板里的滑杆）。 */
  focus: string;
  requiresWebParse: boolean;
}

const MINE: SettingsSearchPage = { key: 'Mine', path: '我的', url: '' };
const READ: SettingsSearchPage = { key: 'Settings', path: '阅读与收听', url: 'pages/Settings' };
const NOVEL: SettingsSearchPage = { key: 'Settings', path: '阅读与收听 › 小说', url: 'pages/Settings',
  params: { section: 'novel' } };
const NOVEL_TYPO: SettingsSearchPage = { key: 'Settings', path: '阅读与收听 › 小说 › 排版', url: 'pages/Settings',
  params: { section: 'novel', group: '0' } };
const NOVEL_INFO: SettingsSearchPage = { key: 'Settings', path: '阅读与收听 › 小说 › 页眉页脚', url: 'pages/Settings',
  params: { section: 'novel', group: '1' } };
const NOVEL_BG: SettingsSearchPage = { key: 'Settings', path: '阅读与收听 › 小说 › 阅读背景', url: 'pages/Settings',
  params: { section: 'novel', group: '3' } };
const COMIC: SettingsSearchPage = { key: 'ComicSettings', path: '阅读与收听 › 漫画', url: 'pages/ComicSettings' };
const PDF: SettingsSearchPage = { key: 'PdfSettings', path: '阅读与收听 › PDF', url: 'pages/PdfSettings' };
const AUDIO: SettingsSearchPage = { key: 'AudioBookSettings', path: '阅读与收听 › 有声书', url: 'pages/AudioBookSettings' };
const TTS: SettingsSearchPage = { key: 'TtsSettings', path: '阅读与收听 › 朗读', url: 'pages/TtsSettings' };
const SHELF: SettingsSearchPage = { key: 'BookshelfSettings', path: '书架设置', url: 'pages/BookshelfSettings' };
const SHELF_ORNAMENTS: SettingsSearchPage = { key: 'ShelfOrnamentSettings', path: '书架设置 › 摆件设置',
  url: 'pages/ShelfOrnamentSettings' };
const COVER: SettingsSearchPage = { key: 'CoverSettings', path: '书架设置 › 封面设置', url: 'pages/CoverSettings' };
const LOOK: SettingsSearchPage = { key: 'AppearanceSettings', path: '外观', url: 'pages/AppearanceSettings' };
const LAB: SettingsSearchPage = { key: 'LabSettings', path: '实验室', url: 'pages/LabSettings' };
const WEB: SettingsSearchPage = { key: 'WebParseSettings', path: '在线阅读', url: 'pages/WebParseSettings' };
const SEARCH: SettingsSearchPage = { key: 'SearchExploreSettings', path: '在线阅读 › 搜索与发现',
  url: 'pages/SearchExploreSettings', requiresWebParse: true };
const SYNC: SettingsSearchPage = { key: 'DataSync', path: '数据与存储', url: 'pages/DataSync' };

/** 小说排版面板里滑杆的标题，与 ReaderTypographyField.LABELS 一致；滑杆不是设置行，只打开面板。 */
const TYPOGRAPHY_SLIDERS: string[][] = [
  ['字号', '正文文字大小', '字体大小 文字大小 字太小 字太大'],
  ['字体粗细', '正文笔画粗细', '字重 加粗'],
  ['字距', '字与字之间的距离', '字间距'],
  ['行距', '行与行之间的距离', '行高 行间距'],
  ['段落间距', '段落之间的距离', '段距 段间距'],
  ['左边距', '正文离屏幕左边的距离', '页边距 边距'],
  ['右边距', '正文离屏幕右边的距离', '页边距 边距'],
  ['上边距', '正文离页眉的距离', '页边距 边距'],
  ['下边距', '正文离页脚的距离', '页边距 边距'],
  ['气泡大小', '段落末尾段评气泡的大小', '段评气泡大小']
];

type Row = [SettingsSearchPage, string, string, string, string, boolean?];

/** [页面, 分组, 标题, 说明, 别名（空格分隔）, 需在线阅读]。只打开页面的入口登记在 NAVS。 */
const ROWS: Row[] = [
  [READ, '收听', '与其他应用同时播放', '和其他声音互不打断，来电时仍暂停', '混音 后台播放 游戏'],
  [READ, '阅读通用', '滚动阅读时点击翻屏', '按点击区域动作上下翻一屏；关闭时点击正文只呼出菜单', ''],
  [READ, '阅读通用', '屏幕方向', '阅读时的屏幕方向', '横屏 竖屏 旋转 自动旋转'],
  [READ, '阅读通用', '亮屏时间设置', '无操作达到所选分钟数后恢复系统息屏，0 为常亮', '息屏 熄屏 常亮 屏幕超时 锁屏'],
  [READ, '阅读通用', '双翻页', '横屏、折叠屏展开等宽屏下并排显示两页', '双页 折叠屏 横屏 平板'],
  [READ, '阅读通用', '音量键翻页', '音量上/下键翻到上一页/下一页，条漫为翻一屏', '音量 按键'],
  [READ, '阅读通用', '智控键翻页', '智控键上滑/下滑翻到上一页/下一页，条漫为翻一屏', '指纹键 侧键'],
  [READ, '阅读通用', '隔空滑动翻页', '看小说、漫画时不碰屏幕也能翻页，要先在系统里打开“隔空滑动屏幕”；设备支持时才有', '隔空手势 悬浮手势 挥手 手势 免手'],
  [READ, '阅读通用', '手表翻页', '在手表上点屏幕或转表冠翻页', '手表 智能手表 遥控 表冠 WATCH'],
  [READ, '阅读通用', '翻页震感', '点击、滑动或按键翻页时轻震一下，翻到新章节时稍重', '震动 振动 触感 马达'],
  [READ, '阅读通用', '翻页音效', '翻页时放一声翻书声，翻到新章节换成连翻声；可选纸页、慢翻、厚书、轻柔', '声音 音效 翻书声 纸 沙沙 提示音 静音'],
  [READ, '阅读通用', '隐藏底部小白条', '阅读时收起，呼出菜单时恢复', '导航条 手势条 横条'],
  [READ, '阅读通用', '点击区域动作', '点击正文不同区域时做什么', '点击翻页 九宫格 左手 右手'],
  [READ, '提示', 'AI处理标识', '显示 EPUB 插图、漫画和 PDF 的 AI 处理及超分提示', ''],

  [NOVEL, '替换净化', '替换净化', '正文与章节标题的替换规则', '净化 广告 屏蔽词 水印 替换'],
  [NOVEL, '替换净化', 'TXT 目录规则', '本地 TXT 怎样识别章节标题', '章节 分章 目录'],
  [NOVEL, '操作', '长按选中文字', '关闭后长按正文不选中文字，也不弹出操作选项', '复制 选择 划线'],
  [NOVEL, '段评', '段评样式', '段落评论的入口用条数气泡、在文字下画线，或不显示', '评论 段评 段评气泡 段评画线 点线 下划线 热门句子', true],
  [NOVEL, '段评', '画哪些段', '段评样式选画线后出现；热门、较多或全部', '段评 画线 热门 评论', true],
  [NOVEL, '段评', '热评卡片', '段评热评显示在段落下方', '热评 评论', true],
  [NOVEL, '段评', '卡片字体', '热评卡片里评论文字的字体：系统字体、跟随正文或已上传的字体', '热评 字体 卡片字体', true],
  [NOVEL, '段评', '卡片字号', '热评卡片里评论文字相对正文的大小', '热评 字号 字体大小 卡片字号', true],
  [NOVEL, '段评', '本章说', '章末的本章评论入口', '章评 评论', true],
  [NOVEL, '段评', '评论打开方式', '点开评论时用整屏卡片还是从底部升起的半屏面板', '段评 评论 整屏 全屏 半屏 弹窗 卡片 面板', true],
  [NOVEL, '段评', '面板高度', '“评论打开方式”选半屏面板时出现；评论面板有多高，可选铺满', '评论面板 段评面板 弹窗高度 半屏', true],
  [NOVEL, '翻页', '翻页方式', '上下滑动、横向滑动或滚动阅读', '滚动阅读 上下翻页 左右翻页'],
  [NOVEL, '翻页', '翻页动画', '翻页时的切换效果', '仿真 覆盖 平移 卷页 推页'],
  [NOVEL, '翻页', '横竖屏分开设置', '打开后横屏和折叠屏展开时单独选翻页动画，翻页方式仍然共用', '横屏翻页动画 竖屏 双页 仿真 折叠屏 展开'],
  [NOVEL, '翻页', '横屏/展开翻页动画', '打开“横竖屏分开设置”后出现；横屏或折叠屏展开时的切换效果', '横屏 双页 仿真 折叠屏 展开'],
  [NOVEL, '翻页', '书封扉页', '第一章前加一页封面、书名和简介', '扉页 封面页 书名页 简介'],
  [NOVEL, '翻页', '章末卡片', '章末留白处显示本章字数、今日已读和下一章', '章末 读完 小结 本章字数 今天已读 下一章'],
  [NOVEL, '翻页', '阅读尺', '突出正在读的几行，点翻页先挪尺、到底再翻页', '阅读尺 聚焦 遮罩 串行 注意力 ADHD 专注'],
  [NOVEL, '翻页', '快速添加书签', '下拉正文添加或删除当前页书签', '书签 下拉'],
  [NOVEL, '翻页', '眼动翻页（beta）', '向上看即翻页；摄像头图像仅在本机处理', '眼控 抬眼 摄像头 免手'],
  [NOVEL, '翻页', '新版识别模型（beta）', '开启眼动翻页后出现；识别更稳，不怕暗光和眼镜', '眼动'],
  [NOVEL, '排版与主题', '排版跟随主题', '切换主题时一起换成主题的排版', ''],
  [NOVEL, '排版与主题', '各设备排版', '看其他设备的排版，拿来用在本机', '同步排版 其他设备 平板 页边距 页眉页脚 字号 云端'],
  [NOVEL, '排版与主题', 'EPUB 使用文件排版', '本地 EPUB 按书里自带的样式排版', 'epub 文件排版 原版排版 应用排版 样式 本地书'],

  [NOVEL_TYPO, '排版', '段首缩进', '正文每段首行的缩进字符数', '缩进 空两格'],
  [NOVEL_TYPO, '排版', '正文对齐方式', '正文段落的水平对齐', '对齐 两端对齐'],
  [NOVEL_TYPO, '排版', '正文扩展至状态栏', '隐藏状态栏，正文延伸到屏幕顶部', '全屏 刘海 隐藏状态栏'],

  [COMIC, '阅读方式', '默认阅读方式', '没单独设置过的漫画使用这里的方式', '条漫 翻页 日漫 从右往左'],
  [COMIC, '阅读方式', '横屏/展开默认阅读方式', '打开“横竖屏分开设置”后出现；横屏或折叠屏展开时用的方式', '横屏 折叠屏 展开 双页 同竖屏'],
  [COMIC, '阅读方式', '横竖屏分开设置', '横屏或折叠屏展开时单独选阅读方式和翻页动画', '横屏 竖屏 折叠屏 展开 双页 仿真 翻页动画'],
  [COMIC, '阅读方式', '点击翻页', '点击屏幕两侧翻页（条漫为翻一屏），中间呼出菜单', ''],
  [COMIC, '画面', '背景', '图片四周和页间距的颜色', '背景色 黑色 白色'],
  [COMIC, '画面', '页间距', '条漫图片之间的间隔', '间隔 缝隙'],
  [COMIC, '画面', '图片缩放', '条漫按宽度铺满，或整张放进一屏', '适应宽度 适应屏幕'],
  [COMIC, '画面', '去白边', '裁掉图片四周的白边或黑边，画面更大', '裁边 黑边 白边'],
  [COMIC, '画面', '双击缩放', '双击放大到 2 倍，再双击还原', '放大'],
  [COMIC, '画面', '信息条', '在右下角显示话名、页码、时间与电量', '页码 电量'],
  [COMIC, 'AI 功能', 'AI超分', '借助AI把低清图片放大变清晰', '高清 清晰 模糊 超分'],
  [COMIC, 'AI 功能', 'AI着色', '为黑白漫画着色', '上色 彩色 黑白 着色'],
  [COMIC, 'AI 功能', 'AI翻译', '借助AI识别并转换漫画对白', '翻译 日文 繁体 生肉'],

  [PDF, '阅读方式', '连续滚动', '上下滑动，连续阅读文档', ''],
  [PDF, '阅读方式', '适配整页', '关闭后按页面宽度显示', '宽度 缩放'],
  [PDF, '画面', '夜间页面', '应用夜间模式时 PDF 页面的显示', '反色 深色 夜间'],
  [PDF, '画面', '页码角标', '阅读时右下角显示目录标题、页码、时间与电量', '页码'],
  [PDF, 'AI超分', 'AI超分', '增强符合条件的低清扫描页，文字页保持原生显示', '高清 扫描 超分'],

  [AUDIO, '播放', '打开时自动播放', '关闭后打开有声书只停在上次听到的位置，点播放才开始', '自动播放'],
  [AUDIO, '离线下载', '边听边下', '提前下载正在听的书后面几章；听完自动删除', '缓存 预下载'],
  [AUDIO, '离线下载', '手动下载仅用 Wi-Fi', '手动下载在移动网络下等待 Wi-Fi', '流量 wifi 移动网络'],
  [AUDIO, 'AI 字幕', '识别模型', '听书字幕的本地识别模型，下载或删除', '字幕 语音识别 模型'],
  [AUDIO, 'AI 字幕', '提前识别下一章', '当前章识别完后接着处理已下载的下一章开头', '字幕 预识别'],
  [AUDIO, 'AI 字幕', '导入模型文件', '网络不好时选择下载好的字幕模型文件', '字幕 导入'],

  [TTS, '', '朗读音色', '当前朗读使用的声音', '声音 发音人 语音'],
  [TTS, '', '音色管理', '离线音色 / 系统音色 / 云端音色 / 自定义音色', '离线朗读 声音'],
  [TTS, '', '多角色朗读', '识别人物与旁白，用离线音色和自定义音色分别朗读', '多音色 角色配音 旁白 对白 音色方案 人物'],
  [TTS, '', 'MiMo 朗读', '在线大模型朗读', '小米 在线朗读 大模型'],
  [TTS, '', '手动翻页后，朗读', '立即跟随 / 停留 3 秒后 / 不跟随', '翻页跟随 从本页听 回到朗读处 朗读不跟随'],

  [SHELF, '布局与分类', '书架布局', '列表疏密、封面平铺，或带问候与阅读小记的陪伴首页', '列表 平铺 宫格 陪伴'],
  [SHELF, '布局与分类', '书架背景', '默认跟随主题，也可自选图片或纯色纹理', '背景图 壁纸 全屏背景 自定义背景 淡化 模糊 纯色 纹理 底色'],
  [SHELF, '布局与分类', '上次阅读置顶', '最近阅读的书排在最前的样式', '最近阅读 置顶'],
  [SHELF, '布局与分类', '置顶数量', '按最近阅读排序，最多展示所选数量', ''],
  [SHELF, '布局与分类', '顶部继续阅读', '书柜上面摆一本立体的大书，写着书名和进度，点一下接着读', '书柜 大书 继续阅读 最近阅读 横幅'],
  [SHELF, '布局与分类', '展示数量', '书柜顶部的大书最多展示几本，左右滑动切换', '书柜 大书 继续阅读 数量'],
  [SHELF, '布局与分类', '常驻分类栏', '书柜的分类一直显示在书的上面并标出本数，往上滑停在标题下面', '书柜 分类 在读 未读 已读完 本数'],
  [SHELF, '布局与分类', '分类方式', '书柜常驻分类栏按阅读状态分，或按书籍类型分', '书柜 分类 阅读状态 类型'],
  [SHELF, '布局与分类', '问候语', '书架左上角的两行文案，陪伴布局和书柜共用，也可在书架上长按修改', '问候 文案 书柜 十二时辰 时辰'],
  [SHELF, '布局与分类', '上次阅读扉页设置', '最近阅读书籍封面右侧的展示内容', '扉页'],
  [SHELF, '布局与分类', '全部页分组', '平铺书架的分组混在书里、收成置顶书籍下面的一排或不显示', '文件夹 分组 混排 一排'],
  [SHELF, '布局与分类', '显示书籍边框', '封面的描边、投影与底色', '描边'],
  [SHELF, '布局与分类', '错落摆放', '书本高矮不一、偶有斜靠', '整齐'],
  [SHELF, '布局与分类', '封面阴影', '书本落在书架上的投影', '投影'],
  [SHELF, '布局与分类', '书脊显示书名', '书柜书脊上印出书名：题签、素印、烫金、皮标', '书名签 书脊 题签 素印 烫金 皮标 书柜'],
  [SHELF, '布局与分类', '有声书书名', '书柜里唱片封套上的书名：封套底条、侧标题签、顶部标签', '书柜 有声书 听书 唱片 封套 书名 底条 题签 标签'],
  [SHELF, '布局与分类', '羊皮纸书封', '书柜里的书脊和封面换成纯色纸面，书名印在纸上', '羊皮纸 纸面 纯色封面 书柜'],
  [SHELF, '布局与分类', '纸色', '羊皮纸跟随原封面主色，或用素雅色板', '羊皮纸 颜色 色板'],
  [SHELF, '布局与分类', '摆件', '书柜上摆闹钟、干花、收音机等小摆件', '书柜 装饰 闹钟 干花'],
  [SHELF, '布局与分类', '文件夹样式', '书柜里文件夹的样子：书盒、函套、杂志盒、束带', '书柜 分组 文件夹 书盒 函套 杂志盒 束带 主题色'],
  [SHELF, '布局与分类', '文件夹使用主题图片', '书柜文件夹的盒面铺主题的文件夹图片，关闭后按主题色', '书柜 分组 文件夹 主题图片 主题色 取色'],
  [SHELF, '布局与分类', '书的摆放', '书柜里的书错落（有竖有斜、偶尔平放）或整齐（都竖放）', '书柜 摆放 竖放 斜靠 平放 横放 整齐 错落'],
  [SHELF, '布局与分类', '每层留白', '书柜每层不放满，留出一截空：铺满、少量、宽松', '书柜 留白 不铺满 空隙 每行'],
  [SHELF, '布局与分类', '每层空位', '书柜每层的空位散开随意摆，或都挤在左边', '书柜 空位 散开 随意 靠左 对齐 错落 摆放'],
  [SHELF, '布局与分类', '没放满的层放书挡', '书柜没放满的层末尾立一个书挡', '书柜 书挡 书立'],
  [SHELF, '布局与分类', '书挡样式', '书柜书挡：同材板挡、拉丝金属、磨砂亚克力', '书柜 书挡 书立 金属 亚克力 样式'],
  [SHELF, '布局与分类', '恢复默认摆放', '清掉手动排的顺序和每本书的单独摆放', '书柜 手动排序 拖动 重置 摆放 恢复默认'],
  [SHELF, '布局与分类', '预先抽出最近阅读', '打开书柜时最近读的书已经抽出一半，点一下就打开', '书柜 抽出 最近阅读 预先 继续阅读'],
  [SHELF, '布局与分类', '操作提示', '书柜里抽出一本书、点收音机时旁边的小气泡提示', '书柜 提示 气泡 再点一下打开 背景声'],
  [SHELF, '布局与分类', '摆件设置', '书柜摆哪几件、自己上传的摆件、闹钟走时、点按动效、收音机背景声', '书架摆件 书柜 摆件 装饰 收音机 背景声 自定义 上传'],
  [SHELF_ORNAMENTS, '我的摆件', '添加摆件', '上传透明底的 PNG、WebP、SVG，或从照片抠出主体当书柜摆件', '书柜 摆件 自定义 上传 图片 SVG 抠图 照片 自己的'],
  [SHELF_ORNAMENTS, '互动', '长按拖动摆放', '按住摆件拿起来，拖到任意一层放下', '书柜 摆件 拖动 位置'],
  [SHELF_ORNAMENTS, '互动', '恢复默认摆放', '书柜上的摆件回到最初的位置', '书柜 摆件 重置 位置'],
  [SHELF_ORNAMENTS, '互动', '闹钟显示当前时间', '书柜上的闹钟指针跟着系统时间走', '书柜 摆件 时钟 时间'],
  [SHELF_ORNAMENTS, '互动', '点按动效', '点摆件有小动作，点相框换成最近在读的封面', '书柜 摆件 花瓶 蜡烛 地球仪 相框 动画'],
  [SHELF_ORNAMENTS, '收音机背景声', '点收音机播放背景声', '雨声、海浪、篝火等自然声，看书时也继续', '书柜 摆件 白噪音 环境音 雨声 海浪 篝火 助眠'],
  [SHELF_ORNAMENTS, '收音机背景声', '正在播放', '开关背景声，选雨声、海浪、篝火、林风、溪流、夏夜', '白噪音 环境音 背景声 自然声 开关'],
  [SHELF_ORNAMENTS, '收音机背景声', '朗读、听书时', '背景声调低音量继续，或暂停', '白噪音 环境音 背景声 朗读'],
  [SHELF, '布局与分类', '分组插画', '带分组插画的主题，分组在书架上的样子', '文件夹 叠书 精装书'],
  [SHELF, '布局与分类', '有声书展示', '有声书在书架上画成唱片封套，或和其他书一样画成书', '唱片 黑胶 封套 听书 陪伴'],
  [SHELF, '布局与分类', '阅读小记', '在继续阅读下方显示今日时长、近 7 天和连续阅读天数', '时长 连续阅读'],
  [SHELF, '布局与分类', '书籍分类', '书架顶部按小说、漫画、有声书等类型分页', '分类 类型'],
  [SHELF, '布局与分类', '显示全部分类', '分类栏第一项为“全部”', ''],
  [SHELF, '布局与分类', '书籍打开动画', '点击书籍时播放封面展开动画', '动画 翻开'],
  [SHELF, '进入书架', '沉浸书架', '进入书架时隐藏顶部按钮和底栏，向下滑动时出现', '隐藏底栏 全屏'],
  [SHELF, '进入书架', '顶部按钮', '沉浸书架时顶部按钮下拉显示，或只留菜单按钮', '菜单按钮'],
  [SHELF, '进入书架', '记住打开分组', '重新打开应用时回到上次所在的文件夹和分类', '文件夹 分组'],
  [SHELF, '进入书架', '继续阅读', '打开应用时直接进入上次阅读的书', '启动 上次阅读 自动打开'],
  [SHELF, '加入书架', '新书默认分组', '在搜索、发现和书籍详情页加入书架时放进哪个分组', '分组 文件夹 加入书架 默认'],
  [SHELF, '卡片信息', '书籍标签', '在书架卡片上显示标签', ''],
  [SHELF, '卡片信息', '书籍简介', '在书架卡片上显示简介', ''],
  [SHELF, '卡片信息', '显示全部简介', '简介不截断，完整显示', ''],
  [SHELF, '卡片信息', '使用阅读进度条', '在卡片底部显示阅读百分比和阅读信息', '进度'],
  [SHELF, '卡片信息', '显示最后阅读时间', '在进度条旁显示上次阅读时间', ''],
  [SHELF, '卡片信息', '显示最后阅读章节', '在进度条旁显示上次阅读章节', ''],
  [SHELF, '封面', '封面设置', '封面来源与先后顺序、图集、多张封面的显示方式、封面标识', '封面图集 主题封面 换封面'],
  [COVER, '封面来源', '单独设置的封面', '长按书籍设置，始终最优先；可在这里逐本恢复默认', '自定义封面 恢复默认封面 网络封面'],
  [COVER, '封面来源', '统一封面', '用主题封面或图集替换书籍自带的封面', '主题封面 封面图集 忽略原始封面 替换封面'],
  [COVER, '封面来源', '应用到', '统一封面用图集时，作用于全部书籍或指定书籍', '图集应用范围 指定书籍'],
  [COVER, '封面来源', '和自带封面一起轮播', '统一封面用图集时，书籍自带的封面也参与轮播', '轮播 混合'],
  [COVER, '封面来源', '没有封面时', '只给没有封面的书用主题封面或图集兜底', '空封面 无封面 兜底 仅忽略空封面 默认封面'],
  [COVER, '图集', '图集管理', '新建、导入图片、重命名、预览', '封面图集 导入封面'],
  [COVER, '图集', '浅色模式图集', '浅色模式下使用的封面图集', '浅色配色图集'],
  [COVER, '图集', '深色模式图集', '深色模式下使用的封面图集', '深色配色图集'],
  [COVER, '显示', '有多张封面时', '轮流显示、每小时随机换一张，或每本书固定一张', '封面模式 轮流 随机 固定封面'],
  [COVER, '显示', '深色模式调暗封面', '深色模式下降低封面亮度，夜里看书架不刺眼', '夜间 刺眼 暗'],
  [COVER, '显示', '调暗程度', '开启深色模式调暗封面后出现', '亮度'],
  [COVER, '显示', '封面标识', '配置四个角的类型、来源、更新、置顶和未读数，未读可显示数字或红点', '角标 未读数 置顶 未读样式 红点'],
  [COVER, '应用范围', '搜索与发现也用这套封面', '搜索、发现和书籍详情沿用书架的封面来源', '搜索封面 使用书架封面'],
  [SHELF, '书籍更新', '自动获取更新', '打开应用时在后台检查连载书籍的新章节', '追更 连载 新章节 检查更新'],
  [SHELF, '隐私书架', '隐私书架', '双击书架顶部空白处进入，在隐私书架里双击返回', '隐藏 私密 加密 密码'],
  [SHELF, '隐私书架', '指纹或人脸解锁', '进入隐私书架时先用系统指纹或人脸验证', '指纹 人脸 密码'],

  [LOOK, '显示', '显示模式', '浅色、深色，或跟随系统自动切换', '夜间 暗黑 深色 黑暗模式 浅色 日间'],
  [LOOK, '显示', '字体设置', '全局字体、自定义字体', '应用字体 全局字体'],
  [LOOK, '显示', '图标设置', '更换桌面图标', '桌面图标 图标'],
  [LOOK, '显示', '显示设置项搜索框', '在“我的”页顶部显示搜索框', '搜索栏 搜索框 隐藏搜索'],
  [LOOK, '显示', '在“我的”页显示 ID 与相遇天数', '“我的”页和“会员与账号”页显示用户编号', '用户编号 用户ID 编号 注册时间 注册日期 相遇 天数'],
  [LOOK, '材质与背景', '沉浸光感', '菜单、弹窗和面板的半透明材质', '毛玻璃 透明 光感'],
  [LOOK, '材质与背景', '沉浸光感跟随主题色', '半透明底色带上一点主题强调色', '主题色'],
  [LOOK, '材质与背景', '主题背景图', '主题自带背景图时，铺在书架、发现、搜索和我的页顶部', '背景图'],
  [LOOK, '材质与背景', '顶部磨砂', '页面顶栏背后的内容先模糊再透出', '模糊 磨砂'],
  [LOOK, '材质与背景', '播放动图', '书架封面、主题封面和背景图是动图时播放动画', 'gif 动图'],
  [LOOK, '底栏', '底栏样式', '悬浮或平铺', '悬浮 平铺 导航栏'],
  [LOOK, '底栏', '自适应宽度', '悬浮底栏的宽度随项目数变化', ''],
  [LOOK, '底栏', '底栏磨砂', '透出底栏的内容先模糊', '模糊'],
  [LOOK, '底栏', '滑动收起', '列表上滑时底栏自动收起，回到上方再出现', '隐藏底栏'],
  [LOOK, '底栏', '更多底栏项目', '第四个页签：听或足迹', '第四页签 听 足迹'],
  [LOOK, '底栏', '足迹页内容', '选择足迹页显示哪些内容、顺序和数量', '足迹'],
  [LOOK, '底栏', '智感握姿', '根据左右手握持，自动调整导航栏和部分操作按钮的位置', '单手 左手 右手 握持'],

  [LAB, '显示', '墨水屏灰阶', '整个应用（含图片和弹窗）转为灰阶，日间与夜间都生效', '灰阶 黑白 灰度 墨水屏 电纸书 护眼'],
  [LAB, '显示', '车机布局预览', '横屏且窗口够宽时（平板、手机横屏）首页换成车机大屏的样子；在车机上全屏时会自动使用',
    '车机 汽车 超级桌面 HiCar 鸿蒙智行 大屏 横屏'],
  [LAB, '原生加速', '快速正则', '书源替换规则、阅读净化和正则字体改用更快的匹配方式', '净化慢 替换规则 正则 正则字体 强调 卡顿 翻页卡'],
  [LAB, '原生加速', '原生排版', '正文改用更快的排版方式', '分页慢 排版 翻页卡 跳章慢 滚动卡 卡顿'],
  [LAB, '书源解析', '列表快速解析', '书源的网页目录、搜索和发现列表改用更快的解析方式', '目录加载慢 书源慢 解析慢', true],
  [LAB, '兼容与诊断', '图片下载并发', '默认 4 张；图片站限流或加载不稳时调回 4 张', '并发 图片加载慢', true],
  [LAB, '兼容与诊断', 'HTTP/1.1 兼容模式', '网页连接反复出现传输错误时可尝试开启', '网络错误', true],
  [LAB, '浏览器看书', '浏览器看书', '同一局域网内的设备可用浏览器访问本机书架', '电脑 网页 局域网 传书'],

  [WEB, '', '网页解析', '用你自己添加的书源打开网页，并排成适合阅读的版式', '在线阅读 书源 联网'],

  [SEARCH, '结果展示', '显示结果封面', '在搜索和发现结果中显示封面', ''],
  [SEARCH, '结果展示', '使用书架封面', '搜索、发现及书籍详情沿用书架的封面来源，在封面设置里开关', ''],
  [SEARCH, '结果展示', '封面模糊背景', '在搜索和发现结果列表中显示封面模糊背景', ''],
  [SEARCH, '结果展示', '显示结果标签', '在搜索和发现结果中显示标签', ''],
  [SEARCH, '书架提示', '返回提示加入书架', '从搜索或发现试读后，返回时询问是否加入书架', ''],
  [SEARCH, '搜索设置', '精准搜索', '只保留书名与关键词完全一致的结果', '完全匹配'],
  [SEARCH, '搜索设置', '匹配作者', '精准搜索时，关键词也可匹配作者', ''],
  [SEARCH, '搜索设置', '简繁同搜', '按书源的简繁用字自动转换关键词', '繁体'],
  [SEARCH, '搜索设置', '显示搜索进度', '搜索时显示已搜书源数和结果数', ''],
  [SEARCH, '搜索设置', '聚合同名结果', '同名书合并为一条，点开查看各书源结果', '合并 去重'],
  [SEARCH, '搜索设置', '搜索并发数', '同时请求的书源数，搜书、换源、找封面和搜索校验共用', '并发 搜索慢'],

  [SYNC, '同步设置', '云同步', '登录后在多台设备间同步', '多设备 云端 备份'],
  [SYNC, '同步设置', '自动同步', '数据变更后自动同步，失败后稍后重试', ''],
  [SYNC, '同步设置', '仅 Wi-Fi 自动同步', '移动网络下仍可手动同步', '流量 wifi'],
  [SYNC, '同步设置', '回到前台时同步', '打开或切回应用时检查云端变更', ''],
  [SYNC, '同步内容', '阅读数据', '书架、分组、进度、书签和阅读统计', '进度同步'],
  [SYNC, '同步内容', '阅读偏好', '字体规则、替换规则、主题；排版每台设备各存一份', '排版同步'],
  [SYNC, '同步内容', '应用偏好', '显示模式、书架布局、搜索显示', ''],
  [SYNC, '备份与迁移', '数据导出', '将书架、进度、本地图书和设置导出为备份', '备份 迁移 换手机'],
  [SYNC, '备份与迁移', '数据导入', '从备份文件导入书架、进度、本地图书和设置', '恢复 备份 迁移 换手机'],
  [SYNC, '备份与迁移', '导入安卓阅读备份', '导入安卓版阅读导出的 ZIP 备份', '安卓 迁移 legado', true],
  [SYNC, '存储空间', '阅读时提前缓存', '提前缓存后面的章节，包含漫画图片；小说、漫画共用', '预缓存 预加载 缓存 下载章节 下一章节数', true],
  [SYNC, '存储空间', '小说自动缓存', '阅读时自动缓存的小说章节', '预加载 清理', true],
  [SYNC, '存储空间', '漫画自动缓存', '阅读时自动缓存的漫画图片', '预加载 清理', true],
  [SYNC, '存储空间', '离线内容', '查看并清理已缓存的章节和图片', '清理 清除缓存 存储 空间 占用', true],
  [SYNC, '存储空间', '有声书离线音频', '查看并清理已下载的音频', '清理 存储 空间', true],
  [SYNC, '存储空间', '离线音频上限', '超出后先删最早的边听边下章节', '空间 存储', true]
];

/** 只打开页面的入口：[位置, 标题, 说明, 别名, 路由, 路由参数, 需在线阅读]。 */
type Nav = [string, string, string, string, string, Record<string, string> | undefined, boolean];

const NAVS: Nav[] = [
  ['我的', '数据与存储', '云同步、备份与迁移、缓存占用与清理', '数据同步 云端 备份 多设备 存储 缓存 清理', 'pages/DataSync', undefined, false],
  ['我的', '阅读统计', '按日、周、月查看阅读时长和书籍排行', '时长 统计 排行', 'pages/ReadingStats', undefined, false],
  ['我的', '我的标记', '打分、状态、标签与短评', '评分 短评 想读 弃读', 'pages/BookMarkList', undefined, false],
  ['我的', '票夹', '读过、在读、弃读的书各一张票，可存图分享', '票根 藏书卡 电影票 读完 出票', 'pages/TicketAlbum', undefined, false],
  ['我的', '书籍导入', '本地文件、ZIP 压缩包、WebDAV、OPDS、BookOrbit', '导入 本地 txt epub 书库 进度同步', 'pages/BookImport', undefined, false],
  ['我的', '在线阅读', '网页解析开关', '网页解析 书源 联网', 'pages/WebParseSettings', undefined, false],
  ['我的', '书源管理', '导入、分组、校验书源', '书源 源', 'pages/BookSource', undefined, true],
  ['我的', '阅读与收听', '小说、漫画、PDF、有声书、朗读', '', 'pages/Settings', undefined, false],
  ['我的', '书架设置', '布局、卡片信息、封面、隐私书架', '', 'pages/BookshelfSettings', undefined, false],
  ['我的', '主题', '主题库与自定义主题', '皮肤 配色 主题包 主题封面 主题边框 书框', 'pages/ThemeSettings', undefined, false],
  ['我的', '外观', '显示模式、材质、底栏、智感握姿', '', 'pages/AppearanceSettings', undefined, false],
  ['我的', '实验室', '墨水屏灰阶、车机布局预览、兼容与诊断、浏览器看书', '', 'pages/LabSettings', undefined, false],
  ['我的', '帮助与反馈', '使用说明、常见问题与交流群', '帮助 说明 教程 交流群 反馈 QQ群', 'pages/Help', undefined, false],
  ['我的', '关于', '版本与开源许可', '版本 检查更新', 'pages/About', undefined, false],
  ['阅读与收听', '小说', '排版、背景、翻页', '', 'pages/Settings', { section: 'novel' }, false],
  ['阅读与收听', '漫画', '阅读方式、画面、AI 超分/着色/翻译', '', 'pages/ComicSettings', undefined, false],
  ['阅读与收听', 'PDF', '连续滚动、单双页、页面适配、AI 超分', '', 'pages/PdfSettings', undefined, false],
  ['阅读与收听', '有声书', '自动播放、边听边下、离线下载、AI 字幕', '听书', 'pages/AudioBookSettings', undefined, false],
  ['阅读与收听', '朗读', '音色、倍速、MiMo 朗读、在线朗读字数', '听书 tts 语速 倍速', 'pages/TtsSettings', undefined, false],
  ['阅读与收听 › 小说', '排版', '字号、间距、边距、气泡大小', '版式 间距 边距', 'pages/Settings',
    { section: 'novel', group: '0' }, false],
  ['阅读与收听 › 小说', '页眉页脚', '内容、颜色、位置与进度条', '页码 时间 电量 标题栏', 'pages/Settings',
    { section: 'novel', group: '1' }, false],
  ['阅读与收听 › 小说', '阅读字体', '正文、标题、正则样式', '字体 楷体 宋体 自定义字体', 'pages/Settings',
    { section: 'novel', group: '2' }, false],
  ['阅读与收听 › 小说', '阅读背景', '主题、背景图片、文字颜色', '护眼 背景色 壁纸 文字颜色', 'pages/Settings',
    { section: 'novel', group: '3' }, false],
  ['在线阅读', '搜索与发现', '结果展示、搜索设置', '', 'pages/SearchExploreSettings', undefined, true]
];

function splitAliases(text: string): string[] {
  return text ? text.split(' ').filter((item: string) => item.length > 0) : [];
}

function buildEntries(): SettingsSearchEntry[] {
  const entries: SettingsSearchEntry[] = [];
  const push = (page: SettingsSearchPage, section: string, title: string, description: string, aliases: string,
    focus: string, requiresWebParse: boolean): void => {
    entries.push({ id: entries.length, page: page, section: section, title: title, description: description,
      aliases: splitAliases(aliases), focus: focus, requiresWebParse: requiresWebParse });
  };
  NAVS.forEach((nav: Nav) => {
    const page: SettingsSearchPage = { key: 'Mine', path: nav[0], url: nav[4], params: nav[5],
      requiresWebParse: nav[6] };
    push(page, '', nav[1], nav[2], nav[3], '', nav[6]);
  });
  TYPOGRAPHY_SLIDERS.forEach((item: string[]) => {
    push(NOVEL_TYPO, '排版', item[0], item[1], item[2], '', false);
  });
  ROWS.forEach((row: Row) => {
    push(row[0], row[1], row[2], row[3], row[4], row[2], row[0].requiresWebParse === true || row[5] === true);
  });
  // 页眉页脚、阅读背景面板里的项目不是设置行，搜到后打开对应面板。
  push(NOVEL_INFO, '页眉页脚', '页眉内容', '书名、章节名、时间等', '标题栏', '', false);
  push(NOVEL_INFO, '页眉页脚', '页脚内容', '页码、进度、时间、电量', '页码 时间 电量 进度', '', false);
  push(NOVEL_BG, '阅读背景', '背景图片', '用图片作为纸张背景', '壁纸 底图', '', false);
  push(NOVEL_BG, '阅读背景', '文字颜色', '正文文字颜色', '字体颜色', '', false);
  push(NOVEL_BG, '阅读背景', '图片显示', '背景图裁切铺满、完整显示、拉伸或平铺', '裁切 裁剪 取景 平铺 拉伸 完整显示 填充',
    '', false);
  return entries;
}

export const SETTINGS_SEARCH_ENTRIES: SettingsSearchEntry[] = buildEntries();
export const SETTINGS_SEARCH_MINE_PAGE: SettingsSearchPage = MINE;
/** 搜索层空白时的推荐词。 */
export const SETTINGS_SEARCH_HINTS: string[] = ['字号', '息屏', '音量键', '夜间', '缓存', '隐私书架', '翻页动画', '备份'];

/** 忽略大小写、全角字符和空白。 */
export function normalizeSettingsQuery(text: string): string {
  let out = '';
  for (const ch of text.toLowerCase()) {
    const code = ch.charCodeAt(0);
    if (code === 0x3000 || /\s/.test(ch)) continue;
    out += code >= 0xff01 && code <= 0xff5e ? String.fromCharCode(code - 0xfee0) : ch;
  }
  return out;
}

export function settingsQueryTokens(query: string): string[] {
  return query.trim().split(/\s+/).map((item: string) => normalizeSettingsQuery(item))
    .filter((item: string) => item.length > 0);
}

function tokenScore(entry: SettingsSearchEntry, token: string): number {
  const title = normalizeSettingsQuery(entry.title);
  if (title === token) return 100;
  if (title.startsWith(token)) return 80;
  if (title.includes(token)) return 62;
  for (const alias of entry.aliases) {
    const name = normalizeSettingsQuery(alias);
    if (name === token) return 56;
    if (name.includes(token) || (name.length >= 2 && token.includes(name))) return 46;
  }
  // 词正好是所在位置的一级（“漫画 超分”里的“漫画”）时算强命中，排在只有说明命中的入口之前；
  // 单搜“漫画”时标题完全一致的入口仍排第一。
  const places = entry.page.path.split(' › ').concat(entry.section ? [entry.section] : [])
    .map((item: string) => normalizeSettingsQuery(item));
  if (places.includes(token)) return 70;
  if (normalizeSettingsQuery(entry.description).includes(token)) return 22;
  if (places.some((item: string) => item.includes(token))) return 12;
  return 0;
}

/** 空格分开的词须全部命中；标题命中排在别名、说明之前，同分按登记顺序。 */
export function searchSettings(query: string, entries: SettingsSearchEntry[] = SETTINGS_SEARCH_ENTRIES,
  limit: number = 50): SettingsSearchEntry[] {
  const tokens = settingsQueryTokens(query);
  if (tokens.length === 0) return [];
  const scored: Array<[number, SettingsSearchEntry]> = [];
  for (const entry of entries) {
    let total = 0;
    let matched = true;
    for (const token of tokens) {
      const score = tokenScore(entry, token);
      if (score <= 0) {
        matched = false;
        break;
      }
      total += score;
    }
    if (matched) scored.push([total, entry]);
  }
  scored.sort((a: [number, SettingsSearchEntry], b: [number, SettingsSearchEntry]) => b[0] - a[0] || a[1].id - b[1].id);
  return scored.slice(0, limit).map((item: [number, SettingsSearchEntry]) => item[1]);
}

/** 把文本拆成命中前、命中词、命中后三段，用第一个能在原文里找到的词；找不到时整段放在前面。 */
export function settingsHighlightParts(text: string, query: string): string[] {
  const lower = text.toLowerCase();
  for (const raw of query.trim().split(/\s+/)) {
    const key = raw.trim().toLowerCase();
    if (!key) continue;
    const at = lower.indexOf(key);
    if (at >= 0) return [text.substring(0, at), text.substring(at, at + key.length), text.substring(at + key.length)];
  }
  return [text, '', ''];
}
