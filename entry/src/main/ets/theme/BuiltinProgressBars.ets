import { ThemeIds } from './ThemeModels';
import { ThemePackageProgressBar } from './share/ThemePackageFormat';

/** 内置图的引用写成 media:<资源名>，和主题包的本机文件地址区分开。 */
const MEDIA_PREFIX: string = 'media:';

/**
 * 内置主题自带的进度条（目前是两套超级会员专属主题）。格式同主题包的 progressBar，图写成 media: 引用，
 * 由 ThemeProgressBar 换成 $r 资源；内置图的宽高比写在 ASPECTS 里（资源不能按文件读尺寸）。
 */
export class BuiltinProgressBars {
  private static cache: Map<string, ThemePackageProgressBar | null> = new Map<string, ThemePackageProgressBar | null>();

  /** 这个内置主题的进度条；没有时为 null。 */
  static of(themeId: string): ThemePackageProgressBar | null {
    if (BuiltinProgressBars.cache.has(themeId)) return BuiltinProgressBars.cache.get(themeId) as ThemePackageProgressBar | null;
    let bar: ThemePackageProgressBar | null = null;
    if (themeId === ThemeIds.OBSIDIAN_ARCHIVE) {
      // 曜黑漆面描金饰带、装饰艺术扇形徽章（深色换象牙漆面），起点金扇、终点八角金星。
      bar = BuiltinProgressBars.build('obsidian_archive', '#8A6A35', '#C9A961', '#E4DACA', '#C9AE74', '#EBD7A6', '#3A3731');
    } else if (themeId === ThemeIds.CELESTIAL_VAULT) {
      // 午夜蓝珐琅星轨饰带、浑天仪滑块（深色换象牙珍珠），起点新月、终点星轨四角星。
      bar = BuiltinProgressBars.build('celestial_vault', '#1E2A4F', '#8E6E33', '#E2D9C6', '#C9B27A', '#EAD9A8', '#2A3352');
    }
    BuiltinProgressBars.cache.set(themeId, bar);
    return bar;
  }

  static isMedia(ref: string): boolean {
    return ref.startsWith(MEDIA_PREFIX);
  }

  /** media: 引用对应的资源。 */
  static resource(ref: string): Resource | null {
    switch (ref.substring(MEDIA_PREFIX.length)) {
      case 'theme_progress_obsidian_archive_thumb_light': return $r('app.media.theme_progress_obsidian_archive_thumb_light');
      case 'theme_progress_obsidian_archive_thumb_dark': return $r('app.media.theme_progress_obsidian_archive_thumb_dark');
      case 'theme_progress_obsidian_archive_fill_light': return $r('app.media.theme_progress_obsidian_archive_fill_light');
      case 'theme_progress_obsidian_archive_fill_dark': return $r('app.media.theme_progress_obsidian_archive_fill_dark');
      case 'theme_progress_obsidian_archive_rest_light': return $r('app.media.theme_progress_obsidian_archive_rest_light');
      case 'theme_progress_obsidian_archive_rest_dark': return $r('app.media.theme_progress_obsidian_archive_rest_dark');
      case 'theme_progress_obsidian_archive_start': return $r('app.media.theme_progress_obsidian_archive_start');
      case 'theme_progress_obsidian_archive_end': return $r('app.media.theme_progress_obsidian_archive_end');
      case 'theme_progress_celestial_vault_thumb_light': return $r('app.media.theme_progress_celestial_vault_thumb_light');
      case 'theme_progress_celestial_vault_thumb_dark': return $r('app.media.theme_progress_celestial_vault_thumb_dark');
      case 'theme_progress_celestial_vault_fill_light': return $r('app.media.theme_progress_celestial_vault_fill_light');
      case 'theme_progress_celestial_vault_fill_dark': return $r('app.media.theme_progress_celestial_vault_fill_dark');
      case 'theme_progress_celestial_vault_rest_light': return $r('app.media.theme_progress_celestial_vault_rest_light');
      case 'theme_progress_celestial_vault_rest_dark': return $r('app.media.theme_progress_celestial_vault_rest_dark');
      case 'theme_progress_celestial_vault_start': return $r('app.media.theme_progress_celestial_vault_start');
      case 'theme_progress_celestial_vault_end': return $r('app.media.theme_progress_celestial_vault_end');
      default: return null;
    }
  }

  /** media: 引用的宽高比（宽 / 高）；不认识的按 1。 */
  static aspect(ref: string): number {
    const name = ref.substring(MEDIA_PREFIX.length);
    if (name.endsWith('_fill_light') || name.endsWith('_fill_dark') || name.endsWith('_rest_light') ||
      name.endsWith('_rest_dark')) {
      return name.startsWith('theme_progress_obsidian_archive') ? 27 / 56 : 43 / 56;
    }
    switch (name) {
      case 'theme_progress_celestial_vault_thumb_light':
      case 'theme_progress_celestial_vault_thumb_dark': return 143 / 144;
      case 'theme_progress_obsidian_archive_start': return 80 / 96;
      case 'theme_progress_obsidian_archive_end': return 94 / 96;
      case 'theme_progress_celestial_vault_start': return 93 / 96;
      case 'theme_progress_celestial_vault_end': return 137 / 96;
      default: return 1;
    }
  }

  private static build(name: string, fill: string, fillEnd: string, rest: string, fillDark: string,
    fillEndDark: string, restDark: string): ThemePackageProgressBar {
    const media = (slot: string): string => `${MEDIA_PREFIX}theme_progress_${name}_${slot}`;
    const bar = new ThemePackageProgressBar();
    // 不铺轨道图的位置（听书、朗读、视频、书架细条）用这组颜色：已读从古金渐变到亮金。
    bar.thickness = 4;
    bar.fill = fill;
    bar.fillEnd = fillEnd;
    bar.rest = rest;
    bar.fillDark = fillDark;
    bar.fillEndDark = fillEndDark;
    bar.restDark = restDark;
    bar.thumbImage = media('thumb_light');
    bar.thumbImageDark = media('thumb_dark');
    bar.thumbSize = 28;
    bar.thumbLift = true;
    bar.trackFill = media('fill_light');
    bar.trackFillDark = media('fill_dark');
    bar.trackRest = media('rest_light');
    bar.trackRestDark = media('rest_dark');
    bar.trackHeight = 14;
    bar.trackStart = media('start');
    bar.trackEnd = media('end');
    return bar;
  }
}
