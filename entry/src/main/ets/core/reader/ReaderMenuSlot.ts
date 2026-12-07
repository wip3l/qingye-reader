/**
 * 阅读页底栏第四个按钮（原来固定是日夜切换）可以换成的功能。
 * 设置只存一个动作 id（ReaderSettingsStore.menuSlotAction），普通阅读与漫画共用；
 * 当前这本书用不了的动作（漫画里的朗读、本地书的缓存等）由阅读页临时显示为日夜切换。
 */
export interface ReaderMenuSlotItem {
  id: string;
  name: string;
  group: string;
  /** 点按做什么、长按做什么，选择面板里显示。长按为空表示没有长按动作。 */
  tap: string;
  hold: string;
  /** 什么时候用不了；空表示总能用。 */
  limit: string;
}

export class ReaderMenuSlot {
  static readonly DAY_NIGHT: string = 'daynight';
  static readonly EYE_CARE: string = 'eyecare';
  static readonly ORIENTATION: string = 'orientation';
  static readonly TTS: string = 'tts';
  static readonly AUTO_SCROLL: string = 'autoscroll';
  static readonly RULER: string = 'ruler';
  static readonly COMMENTS: string = 'comments';
  static readonly BOOKMARK: string = 'bookmark';
  static readonly SEARCH: string = 'search';
  static readonly NOTES: string = 'notes';
  static readonly TEXT_CONVERT: string = 'convert';
  static readonly REPLACE_RULES: string = 'replace';
  static readonly CACHE: string = 'cache';
  static readonly CHANGE_SOURCE: string = 'source';

  static readonly DEFAULT: string = ReaderMenuSlot.DAY_NIGHT;

  static readonly GROUPS: string[] = ['显示', '听读', '工具', '书源'];

  static readonly ITEMS: ReaderMenuSlotItem[] = [
    { id: ReaderMenuSlot.DAY_NIGHT, name: '日夜切换', group: '显示', tap: '浅色、深色互相切换', hold: '跟随系统', limit: '' },
    { id: ReaderMenuSlot.EYE_CARE, name: '护眼滤层', group: '显示', tap: '打开或关闭护眼滤层', hold: '显示侧边亮度条，在上面调强度',
      limit: '' },
    { id: ReaderMenuSlot.ORIENTATION, name: '屏幕方向', group: '显示', tap: '竖屏、横屏互相切换', hold: '恢复跟随系统',
      limit: '' },
    { id: ReaderMenuSlot.TTS, name: '朗读', group: '听读', tap: '开始或暂停朗读', hold: '打开朗读设置', limit: '漫画里用不了' },
    { id: ReaderMenuSlot.AUTO_SCROLL, name: '自动滚动', group: '听读', tap: '开始自动滚动；滚动中点按出调速条',
      hold: '开始并直接调速度', limit: '' },
    { id: ReaderMenuSlot.RULER, name: '阅读尺', group: '听读', tap: '显示或隐藏阅读尺', hold: '打开阅读尺设置',
      limit: '漫画里用不了' },
    { id: ReaderMenuSlot.COMMENTS, name: '段评', group: '听读', tap: '显示或隐藏段评气泡', hold: '打开段评气泡大小设置',
      limit: '漫画里用不了' },
    { id: ReaderMenuSlot.BOOKMARK, name: '书签', group: '工具', tap: '给当前页加书签，已加过就删掉', hold: '打开书签列表',
      limit: '漫画里用不了' },
    { id: ReaderMenuSlot.SEARCH, name: '正文查找', group: '工具', tap: '打开正文查找', hold: '',
      limit: '网络书只查已缓存的章节' },
    { id: ReaderMenuSlot.NOTES, name: '笔记', group: '工具', tap: '打开本书的划线与笔记', hold: '', limit: '漫画里用不了' },
    { id: ReaderMenuSlot.TEXT_CONVERT, name: '繁简转换', group: '工具', tap: '本书正文在原文与简体之间切换', hold: '',
      limit: '漫画里用不了' },
    { id: ReaderMenuSlot.REPLACE_RULES, name: '替换净化', group: '工具', tap: '本书开启或关闭替换净化，亮起表示开着',
      hold: '打开替换净化规则', limit: '漫画里用不了' },
    { id: ReaderMenuSlot.CACHE, name: '缓存', group: '书源', tap: '打开缓存选项', hold: '', limit: '本地书用不了' },
    { id: ReaderMenuSlot.CHANGE_SOURCE, name: '换源', group: '书源', tap: '打开换源', hold: '', limit: '本地书用不了' }
  ];

  static normalize(value: string | undefined | null): string {
    const id = String(value ?? '').trim();
    return ReaderMenuSlot.ITEMS.some((item: ReaderMenuSlotItem): boolean => item.id === id) ? id :
      ReaderMenuSlot.DEFAULT;
  }

  static item(id: string): ReaderMenuSlotItem {
    const normalized = ReaderMenuSlot.normalize(id);
    return ReaderMenuSlot.ITEMS.find((item: ReaderMenuSlotItem): boolean => item.id === normalized) ??
      ReaderMenuSlot.ITEMS[0];
  }

  static itemsOf(group: string): ReaderMenuSlotItem[] {
    return ReaderMenuSlot.ITEMS.filter((item: ReaderMenuSlotItem): boolean => item.group === group);
  }

  static label(id: string): string {
    return ReaderMenuSlot.item(id).name;
  }
}
