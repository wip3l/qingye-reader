import { ThemeIds } from './ThemeModels';
import { InstalledThemePack, InstalledThemePackReader, ThemePackRegistry } from './ThemePackRegistry';
import {
  backdropFillFor,
  ThemeImageCrop,
  ThemePackageBackdropFill,
  ThemePackageShelfBackdropDisplay
} from './share/ThemePackageFormat';
import { AnimatedImagePolicy } from '../utils/AnimatedImagePolicy';
import { ThemeAccessPolicy } from '../account/ThemeAccessPolicy';

export class ThemeAssetRegistry {
  static readonly BACKGROUND_PAPER_LIGHT: string = 'paper-light';
  static readonly BACKGROUND_PAPER_DARK: string = 'paper-dark';
  static readonly BACKGROUND_FOREST_LIGHT: string = 'forest-light';
  static readonly BACKGROUND_FOREST_DARK: string = 'forest-dark';
  static readonly BACKGROUND_INK_LIGHT: string = 'ink-light';
  static readonly BACKGROUND_INK_DARK: string = 'ink-dark';
  static readonly BACKGROUND_NEON_LIGHT: string = 'neon-light';
  static readonly BACKGROUND_NEON_DARK: string = 'neon-dark';
  static readonly BACKGROUND_STRAWBERRY_LIGHT: string = 'strawberry-light';
  static readonly BACKGROUND_STRAWBERRY_DARK: string = 'strawberry-dark';
  static readonly BACKGROUND_CRIMSON_LIGHT: string = 'crimson-light';
  static readonly BACKGROUND_CRIMSON_DARK: string = 'crimson-dark';
  static readonly BACKGROUND_PLUM_TEA_LIGHT: string = 'plum-tea-light';
  static readonly BACKGROUND_PLUM_TEA_DARK: string = 'plum-tea-dark';
  static readonly BACKGROUND_ROSE_LETTER_LIGHT: string = 'rose-letter-light';
  static readonly BACKGROUND_ROSE_LETTER_DARK: string = 'rose-letter-dark';
  static readonly BACKGROUND_MOON_CRANE_LIGHT: string = 'moon-crane-light';
  static readonly BACKGROUND_MOON_CRANE_DARK: string = 'moon-crane-dark';
  static readonly BACKGROUND_SWORD_FROST_LIGHT: string = 'sword-frost-light';
  static readonly BACKGROUND_SWORD_FROST_DARK: string = 'sword-frost-dark';
  static readonly BACKGROUND_QINGLUAN_WATER_LIGHT: string = 'qingluan-water-light';
  static readonly BACKGROUND_QINGLUAN_WATER_DARK: string = 'qingluan-water-dark';
  static readonly BACKGROUND_CAT_PIPI_LIGHT: string = 'cat-pipi-light';
  static readonly BACKGROUND_CAT_PIPI_DARK: string = 'cat-pipi-dark';
  static readonly BACKGROUND_AZURE_MECHA_LIGHT: string = 'azure-mecha-light';
  static readonly BACKGROUND_AZURE_MECHA_DARK: string = 'azure-mecha-dark';
  static readonly BACKGROUND_STARWISH_MAGIC_LIGHT: string = 'starwish-magic-light';
  static readonly BACKGROUND_STARWISH_MAGIC_DARK: string = 'starwish-magic-dark';
  static readonly BACKGROUND_LETTERPRESS_PAGE_LIGHT: string = 'letterpress-page-light';
  static readonly BACKGROUND_OBSIDIAN_ARCHIVE_LIGHT: string = 'obsidian-archive-light';
  static readonly BACKGROUND_NEON_HARBOR_LIGHT: string = 'neon-harbor-light';
  static readonly BACKGROUND_LETTERPRESS_PAGE_DARK: string = 'letterpress-page-dark';
  static readonly BACKGROUND_OBSIDIAN_ARCHIVE_DARK: string = 'obsidian-archive-dark';
  static readonly BACKGROUND_NEON_HARBOR_DARK: string = 'neon-harbor-dark';
  static readonly BACKGROUND_CELESTIAL_VAULT_LIGHT: string = 'celestial-vault-light';
  static readonly BACKGROUND_CELESTIAL_VAULT_DARK: string = 'celestial-vault-dark';

  static readonly ICON_PACK_CLASSIC: string = 'classic';
  static readonly ICON_PACK_ROUNDED: string = 'rounded';
  /** 简约主题：图标同 classic，底栏不显示文字。 */
  static readonly ICON_PACK_MINIMAL: string = 'minimal';
  static readonly ICON_PACK_INK: string = 'ink';
  static readonly ICON_PACK_STRAWBERRY: string = 'strawberry';
  static readonly ICON_PACK_CRIMSON: string = 'crimson';
  static readonly ICON_PACK_PLUM: string = 'plum';
  static readonly ICON_PACK_ROSE: string = 'rose';
  static readonly ICON_PACK_CRANE: string = 'crane';
  static readonly ICON_PACK_SWORD_FROST: string = 'sword-frost';
  static readonly ICON_PACK_QINGLUAN_WATER: string = 'qingluan-water';
  static readonly ICON_PACK_CAT_PIPI: string = 'cat-pipi';
  static readonly ICON_PACK_AZURE_MECHA: string = 'azure-mecha';
  static readonly ICON_PACK_STARWISH_MAGIC: string = 'starwish-magic';
  static readonly ICON_PACK_LETTERPRESS_PAGE: string = 'letterpress-page';
  static readonly ICON_PACK_OBSIDIAN_ARCHIVE: string = 'obsidian-archive';
  static readonly ICON_PACK_NEON_HARBOR: string = 'neon-harbor';
  /** 位图图标、带选中态、底栏不显示文字（同主题包的 labels: hidden）。 */
  static readonly ICON_PACK_CELESTIAL_VAULT: string = 'celestial-vault';

  static readonly TAB_BOOKSHELF: string = 'bookshelf';
  static readonly TAB_EXPLORE: string = 'explore';
  static readonly TAB_MINE: string = 'mine';
  // 首页可选的第四个页签（外观 › 底栏）。
  static readonly TAB_LISTEN: string = 'listen';
  static readonly TAB_FOOTPRINT: string = 'footprint';

  /** 主题包阅读背景（pack:<id>:light / :dark）对应的已安装包；不是主题包素材或缺包时返回 null。 */
  private static packReader(assetId: string): InstalledThemePack | null {
    return ThemePackRegistry.isPackId(assetId) ? ThemePackRegistry.get(assetId) : null;
  }

  /** 角饰模式和整图模式都可以带角饰；整图模式下角饰叠在整图上面。 */
  private static packReaderHasOrnaments(reader: InstalledThemePackReader): boolean {
    return reader.mode === 'ornaments' || reader.mode === 'image';
  }

  private static packReaderDark(assetId: string): boolean {
    return (assetId || '').endsWith(':dark');
  }

  /** 主题包整图模式的背景图 URI；角饰模式、内置素材和缺包时为空串。 */
  static readerBackgroundImage(assetId: string): string {
    const pack = ThemeAssetRegistry.packReader(assetId);
    if (!pack) return '';
    const reader = pack.reader(ThemeAssetRegistry.packReaderDark(assetId));
    return reader.mode === 'image' ? reader.image : '';
  }

  static readerBackgroundImageFit(assetId: string): string {
    const pack = ThemeAssetRegistry.packReader(assetId);
    if (!pack) return 'cover';
    return pack.reader(ThemeAssetRegistry.packReaderDark(assetId)).imageFit || 'cover';
  }

  /** 整图阅读背景所属主题包的 themeId（读者改显示方式按它记）；不是主题包整图背景时为空串。 */
  static readerBackgroundPackThemeId(assetId: string): string {
    if (!ThemeAssetRegistry.readerBackgroundImage(assetId)) return '';
    const pack = ThemeAssetRegistry.packReader(assetId);
    return pack ? pack.themeId : '';
  }

  static readerBackground(assetId: string): ResourceStr {
    const packImage = ThemeAssetRegistry.readerBackgroundImage(assetId);
    if (packImage) return packImage;
    switch (ThemeAssetRegistry.normalizeBackgroundAssetId(assetId)) {
      case ThemeAssetRegistry.BACKGROUND_PAPER_LIGHT:
        return $r('app.media.reader_bg_paper_light');
      case ThemeAssetRegistry.BACKGROUND_PAPER_DARK:
        return $r('app.media.reader_bg_paper_dark');
      case ThemeAssetRegistry.BACKGROUND_FOREST_LIGHT:
        return $r('app.media.reader_bg_forest_light');
      case ThemeAssetRegistry.BACKGROUND_FOREST_DARK:
        return $r('app.media.reader_bg_forest_dark');
      case ThemeAssetRegistry.BACKGROUND_INK_LIGHT:
        return $r('app.media.reader_bg_ink_light');
      case ThemeAssetRegistry.BACKGROUND_INK_DARK:
        return $r('app.media.reader_bg_ink_dark');
      case ThemeAssetRegistry.BACKGROUND_NEON_LIGHT:
        return $r('app.media.reader_bg_neon_light');
      case ThemeAssetRegistry.BACKGROUND_NEON_DARK:
        return $r('app.media.reader_bg_neon_dark');
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_LIGHT:
        return $r('app.media.reader_bg_strawberry_light');
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_DARK:
        return $r('app.media.reader_bg_strawberry_dark');
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_LIGHT:
        return $r('app.media.reader_bg_crimson_light');
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_DARK:
        return $r('app.media.reader_bg_crimson_dark');
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_LIGHT:
        return $r('app.media.reader_bg_plum_tea_light');
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_DARK:
        return $r('app.media.reader_bg_plum_tea_dark');
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_LIGHT:
        return $r('app.media.reader_bg_rose_letter_light');
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_DARK:
        return $r('app.media.reader_bg_rose_letter_dark');
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_LIGHT:
        return $r('app.media.reader_bg_moon_crane_light');
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_DARK:
        return $r('app.media.reader_bg_moon_crane_dark');
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_LIGHT:
        return $r('app.media.reader_bg_sword_frost_light');
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_DARK:
        return $r('app.media.reader_bg_sword_frost_dark');
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_LIGHT:
        return $r('app.media.reader_bg_qingluan_water_light');
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_DARK:
        return $r('app.media.reader_bg_qingluan_water_dark');
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_LIGHT:
        return $r('app.media.reader_bg_cat_pipi_light');
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_DARK:
        return $r('app.media.reader_bg_cat_pipi_dark');
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_LIGHT:
        return $r('app.media.reader_bg_azure_mecha_light');
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_DARK:
        return $r('app.media.reader_bg_azure_mecha_dark');
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_LIGHT:
        return $r('app.media.reader_bg_starwish_magic_light');
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_DARK:
        return $r('app.media.reader_bg_starwish_magic_dark');
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_LIGHT:
        return $r('app.media.reader_bg_letterpress_page_light');
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_LIGHT:
        return $r('app.media.reader_bg_obsidian_archive_light');
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_LIGHT:
        return $r('app.media.reader_bg_neon_harbor_light');
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_DARK:
        return $r('app.media.reader_bg_letterpress_page_dark');
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_DARK:
        return $r('app.media.reader_bg_obsidian_archive_dark');
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_DARK:
        return $r('app.media.reader_bg_neon_harbor_dark');
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_LIGHT:
        return $r('app.media.reader_bg_celestial_vault_light');
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_DARK:
        return $r('app.media.reader_bg_celestial_vault_dark');
      default:
        return '';
    }
  }

  static readerBackgroundDecoration(assetId: string): ResourceStr {
    const pack = ThemeAssetRegistry.packReader(assetId);
    if (pack) {
      const reader = pack.reader(ThemeAssetRegistry.packReaderDark(assetId));
      return ThemeAssetRegistry.packReaderHasOrnaments(reader) ? reader.leading : '';
    }
    switch (ThemeAssetRegistry.normalizeBackgroundAssetId(assetId)) {
      case ThemeAssetRegistry.BACKGROUND_PAPER_LIGHT:
        return $r('app.media.reader_decor_paper_light');
      case ThemeAssetRegistry.BACKGROUND_PAPER_DARK:
        return $r('app.media.reader_decor_paper_dark');
      case ThemeAssetRegistry.BACKGROUND_FOREST_LIGHT:
        return $r('app.media.reader_decor_forest_light');
      case ThemeAssetRegistry.BACKGROUND_FOREST_DARK:
        return $r('app.media.reader_decor_forest_dark');
      case ThemeAssetRegistry.BACKGROUND_INK_LIGHT:
        return $r('app.media.reader_decor_ink_light');
      case ThemeAssetRegistry.BACKGROUND_INK_DARK:
        return $r('app.media.reader_decor_ink_dark');
      case ThemeAssetRegistry.BACKGROUND_NEON_LIGHT:
        return $r('app.media.reader_decor_neon_light');
      case ThemeAssetRegistry.BACKGROUND_NEON_DARK:
        return $r('app.media.reader_decor_neon_dark');
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_LIGHT:
        return $r('app.media.reader_decor_strawberry_light');
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_DARK:
        return $r('app.media.reader_decor_strawberry_dark');
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_LIGHT:
        return $r('app.media.reader_decor_crimson_light');
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_DARK:
        return $r('app.media.reader_decor_crimson_dark');
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_LIGHT:
        return $r('app.media.reader_decor_plum_tea_light');
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_DARK:
        return $r('app.media.reader_decor_plum_tea_dark');
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_LIGHT:
        return $r('app.media.reader_decor_rose_letter_light');
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_DARK:
        return $r('app.media.reader_decor_rose_letter_dark');
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_LIGHT:
        return $r('app.media.reader_decor_moon_crane_light');
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_DARK:
        return $r('app.media.reader_decor_moon_crane_dark');
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_LIGHT:
        return $r('app.media.reader_decor_sword_frost_light');
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_DARK:
        return $r('app.media.reader_decor_sword_frost_dark');
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_LIGHT:
        return $r('app.media.reader_decor_qingluan_water_light');
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_DARK:
        return $r('app.media.reader_decor_qingluan_water_dark');
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_LIGHT:
        return $r('app.media.reader_decor_cat_pipi_light_v2');
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_DARK:
        return $r('app.media.reader_decor_cat_pipi_dark_v2');
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_LIGHT:
        return $r('app.media.reader_decor_azure_mecha_light');
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_DARK:
        return $r('app.media.reader_decor_azure_mecha_dark');
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_LIGHT:
        return $r('app.media.reader_decor_starwish_magic_light');
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_DARK:
        return $r('app.media.reader_decor_starwish_magic_dark');
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_LIGHT:
        return $r('app.media.reader_decor_letterpress_page_light');
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_LIGHT:
        return $r('app.media.reader_decor_obsidian_archive_light');
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_LIGHT:
        return $r('app.media.reader_decor_neon_harbor_light');
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_DARK:
        return $r('app.media.reader_decor_letterpress_page_dark');
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_DARK:
        return $r('app.media.reader_decor_obsidian_archive_dark');
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_DARK:
        return $r('app.media.reader_decor_neon_harbor_dark');
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_LIGHT:
        return $r('app.media.reader_decor_celestial_vault_light');
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_DARK:
        return $r('app.media.reader_decor_celestial_vault_dark');
      default:
        return '';
    }
  }

  // Every builtin background has its own bottom-right drawing (see
  // scripts/generate-reader-trailing-ornaments.py); the mirrored fallback is
  // only for assets registered without one.
  static readerBackgroundTrailingDecoration(assetId: string): ResourceStr {
    const pack = ThemeAssetRegistry.packReader(assetId);
    if (pack) {
      const reader = pack.reader(ThemeAssetRegistry.packReaderDark(assetId));
      // 主题包可以只有左上或只有右下一张角饰；空着的那角不画。
      return ThemeAssetRegistry.packReaderHasOrnaments(reader) ? reader.trailing : '';
    }
    switch (ThemeAssetRegistry.normalizeBackgroundAssetId(assetId)) {
      case ThemeAssetRegistry.BACKGROUND_PAPER_LIGHT:
        return $r('app.media.reader_decor_paper_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_PAPER_DARK:
        return $r('app.media.reader_decor_paper_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_FOREST_LIGHT:
        return $r('app.media.reader_decor_forest_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_FOREST_DARK:
        return $r('app.media.reader_decor_forest_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_INK_LIGHT:
        return $r('app.media.reader_decor_ink_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_INK_DARK:
        return $r('app.media.reader_decor_ink_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_NEON_LIGHT:
        return $r('app.media.reader_decor_neon_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_NEON_DARK:
        return $r('app.media.reader_decor_neon_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_LIGHT:
        return $r('app.media.reader_decor_strawberry_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_DARK:
        return $r('app.media.reader_decor_strawberry_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_LIGHT:
        return $r('app.media.reader_decor_crimson_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_DARK:
        return $r('app.media.reader_decor_crimson_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_LIGHT:
        return $r('app.media.reader_decor_plum_tea_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_DARK:
        return $r('app.media.reader_decor_plum_tea_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_LIGHT:
        return $r('app.media.reader_decor_rose_letter_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_DARK:
        return $r('app.media.reader_decor_rose_letter_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_LIGHT:
        return $r('app.media.reader_decor_moon_crane_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_DARK:
        return $r('app.media.reader_decor_moon_crane_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_LIGHT:
        return $r('app.media.reader_decor_sword_frost_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_DARK:
        return $r('app.media.reader_decor_sword_frost_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_LIGHT:
        return $r('app.media.reader_decor_qingluan_water_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_DARK:
        return $r('app.media.reader_decor_qingluan_water_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_LIGHT:
        return $r('app.media.reader_decor_cat_pipi_trailing_light_v2');
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_DARK:
        return $r('app.media.reader_decor_cat_pipi_trailing_dark_v2');
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_LIGHT:
        return $r('app.media.reader_decor_azure_mecha_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_DARK:
        return $r('app.media.reader_decor_azure_mecha_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_LIGHT:
        return $r('app.media.reader_decor_starwish_magic_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_DARK:
        return $r('app.media.reader_decor_starwish_magic_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_LIGHT:
        return $r('app.media.reader_decor_letterpress_page_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_LIGHT:
        return $r('app.media.reader_decor_obsidian_archive_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_LIGHT:
        return $r('app.media.reader_decor_neon_harbor_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_DARK:
        return $r('app.media.reader_decor_letterpress_page_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_DARK:
        return $r('app.media.reader_decor_obsidian_archive_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_DARK:
        return $r('app.media.reader_decor_neon_harbor_trailing_dark');
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_LIGHT:
        return $r('app.media.reader_decor_celestial_vault_trailing_light');
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_DARK:
        return $r('app.media.reader_decor_celestial_vault_trailing_dark');
      default:
        return ThemeAssetRegistry.readerBackgroundDecoration(assetId);
    }
  }

  /**
   * 章首装饰的图片（标题饰图、首字印章）给界面上的 Image 用：内置主题的 media:<资源名> 换成资源，
   * 主题包的本机地址原样返回。新增内置图时这里和 BuiltinThemeRegistry.chapterHead 一起加。
   */
  static chapterArtwork(source: string): ResourceStr {
    switch (source) {
      case 'media:theme_chapter_head_obsidian_archive_light': return $r('app.media.theme_chapter_head_obsidian_archive_light');
      case 'media:theme_chapter_head_obsidian_archive_dark': return $r('app.media.theme_chapter_head_obsidian_archive_dark');
      case 'media:theme_drop_cap_obsidian_archive_light': return $r('app.media.theme_drop_cap_obsidian_archive_light');
      case 'media:theme_drop_cap_obsidian_archive_dark': return $r('app.media.theme_drop_cap_obsidian_archive_dark');
      case 'media:theme_chapter_head_celestial_vault_light': return $r('app.media.theme_chapter_head_celestial_vault_light');
      case 'media:theme_chapter_head_celestial_vault_dark': return $r('app.media.theme_chapter_head_celestial_vault_dark');
      case 'media:theme_drop_cap_celestial_vault_light': return $r('app.media.theme_drop_cap_celestial_vault_light');
      case 'media:theme_drop_cap_celestial_vault_dark': return $r('app.media.theme_drop_cap_celestial_vault_dark');
      case 'media:theme_chapter_head_plain_default_light': return $r('app.media.theme_chapter_head_plain_default_light');
      case 'media:theme_chapter_head_plain_default_dark': return $r('app.media.theme_chapter_head_plain_default_dark');
      default: return source;
    }
  }

  static readerBackgroundTrailingRotation(assetId: string): number {
    const trailing = ThemeAssetRegistry.readerBackgroundTrailingDecoration(assetId);
    return trailing && trailing === ThemeAssetRegistry.readerBackgroundDecoration(assetId) ? 180 : 0;
  }

  /** 左上、右下至少有一张角饰。 */
  static readerBackgroundHasOrnaments(assetId: string): boolean {
    return !!ThemeAssetRegistry.readerBackgroundDecoration(assetId) ||
      !!ThemeAssetRegistry.readerBackgroundTrailingDecoration(assetId);
  }

  /**
   * 角饰的当前内容（左上|右下|大小|边距）。主题包素材改了但背景 ID 没变时，预览靠它判断要不要重画：
   * ReaderThemeBackground 的属性都没变就不会重新取图和尺寸。
   */
  static readerDecorationSignature(assetId: string): string {
    if (!ThemeAssetRegistry.packReader(assetId)) return '';
    return `${ThemeAssetRegistry.readerBackgroundDecoration(assetId)}|` +
      `${ThemeAssetRegistry.readerBackgroundTrailingDecoration(assetId)}|` +
      `${ThemeAssetRegistry.readerBackgroundOrnamentScale(assetId, false)}|` +
      `${ThemeAssetRegistry.readerBackgroundOrnamentScale(assetId, true)}|` +
      `${ThemeAssetRegistry.readerBackgroundOrnamentInset(assetId, false)}|` +
      `${ThemeAssetRegistry.readerBackgroundOrnamentInset(assetId, true)}`;
  }

  /** 左上（trailing 为 false）或右下角饰的显示大小倍数：主题包自己设的，内置背景一律 1。 */
  static readerBackgroundOrnamentScale(assetId: string, trailing: boolean): number {
    const pack = ThemeAssetRegistry.packReader(assetId);
    if (!pack) return 1;
    const reader = pack.reader(ThemeAssetRegistry.packReaderDark(assetId));
    if (!ThemeAssetRegistry.packReaderHasOrnaments(reader)) return 1;
    return trailing ? reader.trailingScale : reader.leadingScale;
  }

  /** 左上（trailing 为 false）或右下角饰离屏幕边缘的边距倍数（0 是贴边）：主题包自己设的，内置背景一律 1。 */
  static readerBackgroundOrnamentInset(assetId: string, trailing: boolean): number {
    const pack = ThemeAssetRegistry.packReader(assetId);
    if (!pack) return 1;
    const reader = pack.reader(ThemeAssetRegistry.packReaderDark(assetId));
    if (!ThemeAssetRegistry.packReaderHasOrnaments(reader)) return 1;
    return trailing ? reader.trailingInset : reader.leadingInset;
  }

  /** selected 为 true 时优先取选中态图标：主题包和星穹御藏有选中态，其余内置图标包没有。 */
  static navigationIcon(iconPackId: string, tabId: string, selected: boolean = false,
    darkMode: boolean = false): ResourceStr {
    const normalizedPackId = ThemeAssetRegistry.normalizeIconPackId(iconPackId);
    const normalizedTabId = ThemeAssetRegistry.normalizeTabId(tabId);
    if (ThemePackRegistry.isPackId(normalizedPackId)) {
      const pack = ThemePackRegistry.get(normalizedPackId);
      if (pack && pack.hasAnyNavigation()) {
        let key = 'bookshelf';
        let normal = pack.navBookshelf;
        let active = pack.navBookshelfSelected;
        if (normalizedTabId === ThemeAssetRegistry.TAB_EXPLORE) {
          key = 'explore';
          normal = pack.navExplore;
          active = pack.navExploreSelected;
        } else if (normalizedTabId === ThemeAssetRegistry.TAB_MINE) {
          key = 'mine';
          normal = pack.navMine;
          active = pack.navMineSelected;
        } else if (normalizedTabId === ThemeAssetRegistry.TAB_LISTEN) {
          key = 'listen';
          normal = pack.navListen;
          active = pack.navListenSelected;
        } else if (normalizedTabId === ThemeAssetRegistry.TAB_FOOTPRINT) {
          key = 'footprint';
          normal = pack.navFootprint;
          active = pack.navFootprintSelected;
        }
        if (darkMode && pack.navDark.size > 0) {
          // 深色那套的图标优先；给了深色普通图标却没给深色选中态时，选中也用深色普通图标，不借浅色的选中态。
          const darkNormal = pack.navDark.get(key) || '';
          const darkActive = pack.navDark.get(`${key}Selected`) || '';
          if (darkNormal) {
            normal = darkNormal;
            active = darkActive;
          } else if (darkActive) {
            active = darkActive;
          }
        }
        if (selected && active) return active;
        if (normal) return normal;
        // 只上传了几个图标的方案、没带“听”“足迹”图标的包：缺的页签用基底主题的图标（基底一定是内置主题，
        // 不会再递归回包）。
        return ThemePackRegistry.isPackId(pack.navFallbackIconPackId) ?
          ThemeAssetRegistry.classicNavigationIcon(normalizedTabId) :
          ThemeAssetRegistry.navigationIcon(pack.navFallbackIconPackId, normalizedTabId, selected);
      }
      return ThemeAssetRegistry.classicNavigationIcon(normalizedTabId);
    }
    if (normalizedPackId === ThemeAssetRegistry.ICON_PACK_ROUNDED) {
      return ThemeAssetRegistry.roundedNavigationIcon(normalizedTabId);
    }
    if (normalizedPackId === ThemeAssetRegistry.ICON_PACK_CELESTIAL_VAULT) {
      return ThemeAssetRegistry.celestialNavigationIcon(normalizedTabId, selected);
    }
    if (normalizedPackId === ThemeAssetRegistry.ICON_PACK_INK) {
      return ThemeAssetRegistry.inkNavigationIcon(normalizedTabId);
    }
    if (normalizedPackId === ThemeAssetRegistry.ICON_PACK_STRAWBERRY ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_CRIMSON ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_PLUM ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_ROSE ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_CRANE ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_SWORD_FROST ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_QINGLUAN_WATER ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_CAT_PIPI ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_AZURE_MECHA ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_STARWISH_MAGIC ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_LETTERPRESS_PAGE ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_OBSIDIAN_ARCHIVE ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_NEON_HARBOR) {
      return ThemeAssetRegistry.themedNavigationIcon(normalizedPackId, normalizedTabId);
    }
    return ThemeAssetRegistry.classicNavigationIcon(normalizedTabId);
  }

  static themeLogo(themeId: string): ResourceStr {
    if (ThemePackRegistry.isPackId(themeId)) {
      const pack = ThemePackRegistry.get(themeId);
      if (pack && pack.logo) return pack.logo;
      return $r('app.media.theme_logo_classic_blue');
    }
    switch ((themeId || '').trim().toLowerCase()) {
      case ThemeIds.CUSTOM:
        return $r('app.media.theme_logo_custom');
      case ThemeIds.PLAIN_DEFAULT:
        return $r('app.media.theme_logo_plain_default');
      case ThemeIds.PLAIN_BASE:
        return $r('app.media.theme_logo_plain_base');
      case ThemeIds.MORNING_MIST:
        return $r('app.media.theme_logo_morning_mist');
      case ThemeIds.MINIMAL:
        return $r('app.media.theme_logo_minimal');
      case ThemeIds.WARM_PAPER:
        return $r('app.media.theme_logo_warm_paper');
      case ThemeIds.FOREST_MIST:
        return $r('app.media.theme_logo_forest_mist');
      case ThemeIds.INK_WASH:
        return $r('app.media.theme_logo_ink_wash');
      case ThemeIds.NEON_NIGHT:
        return $r('app.media.theme_logo_neon_night');
      case ThemeIds.STRAWBERRY_CREAM:
        return $r('app.media.theme_logo_strawberry_cream');
      case ThemeIds.CRIMSON_ARCHIVE:
        return $r('app.media.theme_logo_crimson_archive');
      case ThemeIds.PLUM_TEA:
        return $r('app.media.theme_logo_plum_tea');
      case ThemeIds.ROSE_LETTER:
        return $r('app.media.theme_logo_rose_letter');
      case ThemeIds.MOON_CRANE:
        return $r('app.media.theme_logo_moon_crane');
      case ThemeIds.SWORD_FROST:
        return $r('app.media.theme_logo_sword_frost');
      case ThemeIds.QINGLUAN_WATER:
        return $r('app.media.theme_logo_qingluan_water');
      case ThemeIds.CAT_PIPI:
        return $r('app.media.theme_logo_cat_pipi');
      case ThemeIds.AZURE_MECHA:
        return $r('app.media.theme_logo_azure_mecha');
      case ThemeIds.STARWISH_MAGIC:
        return $r('app.media.theme_logo_starwish_magic');
      case ThemeIds.LETTERPRESS_PAGE:
        return $r('app.media.theme_logo_letterpress_page');
      case ThemeIds.OBSIDIAN_ARCHIVE:
        return $r('app.media.theme_logo_obsidian_archive');
      case ThemeIds.NEON_HARBOR:
        return $r('app.media.theme_logo_neon_harbor');
      case ThemeIds.CELESTIAL_VAULT:
        return $r('app.media.theme_logo_celestial_vault');
      default:
        return $r('app.media.theme_logo_classic_blue');
    }
  }

  static startupBackground(themeId: string, darkMode: boolean = false): ResourceStr {
    if (ThemePackRegistry.isPackId(themeId)) {
      const pack = ThemePackRegistry.get(themeId);
      const startup = pack ? pack.startup(darkMode) : null;
      if (startup && startup.image) return startup.image;
      return $r('app.media.theme_startup_classic_blue');
    }
    switch ((themeId || '').trim().toLowerCase()) {
      case ThemeIds.MORNING_MIST: return $r('app.media.theme_startup_morning_mist');
      case ThemeIds.WARM_PAPER: return $r('app.media.theme_startup_warm_paper');
      case ThemeIds.FOREST_MIST: return $r('app.media.theme_startup_forest_mist');
      case ThemeIds.INK_WASH: return $r('app.media.theme_startup_ink_wash');
      case ThemeIds.NEON_NIGHT: return $r('app.media.theme_startup_neon_night');
      case ThemeIds.STRAWBERRY_CREAM: return $r('app.media.theme_startup_strawberry_cream');
      case ThemeIds.CRIMSON_ARCHIVE: return $r('app.media.theme_startup_crimson_archive');
      case ThemeIds.PLUM_TEA: return $r('app.media.theme_startup_plum_tea');
      case ThemeIds.ROSE_LETTER: return $r('app.media.theme_startup_rose_letter');
      case ThemeIds.MOON_CRANE: return $r('app.media.theme_startup_moon_crane');
      case ThemeIds.SWORD_FROST: return $r('app.media.theme_startup_sword_frost');
      case ThemeIds.QINGLUAN_WATER: return $r('app.media.theme_startup_qingluan_water');
      case ThemeIds.CAT_PIPI: return $r('app.media.theme_startup_cat_pipi_v2');
      case ThemeIds.AZURE_MECHA: return $r('app.media.theme_startup_azure_mecha');
      case ThemeIds.STARWISH_MAGIC: return $r('app.media.theme_startup_starwish_magic');
      case ThemeIds.LETTERPRESS_PAGE: return $r('app.media.theme_startup_letterpress_page');
      case ThemeIds.OBSIDIAN_ARCHIVE: return $r('app.media.theme_startup_obsidian_archive');
      case ThemeIds.NEON_HARBOR: return $r('app.media.theme_startup_neon_harbor');
      case ThemeIds.CELESTIAL_VAULT: return $r('app.media.theme_startup_celestial_vault');
      default: return $r('app.media.theme_startup_classic_blue');
    }
  }

  /**
   * 首页三个页签顶部的主题背景图（宽高比 HOME_BACKDROP_ASPECT，画面集中在上部、向下淡成纯底色）；没有的主题返回 null。
   * 主题包只取对应模式那一张，深浅色不互相借用：浅色图放进深色模式会是一大块亮斑。
   * 主题包还可以按书架布局分别给图（parts.shelfBackdrop）；内置主题所有布局共用一张。
   */
  /** 主题包设的书架背景全屏显示方式；内置主题、没设或设成顶部淡出时为 null。 */
  static shelfBackdropDisplay(themeId: string): ThemePackageShelfBackdropDisplay | null {
    if (!ThemePackRegistry.isPackId(themeId)) return null;
    const pack = ThemePackRegistry.get(themeId);
    return pack ? pack.shelfBackdropDisplay : null;
  }

  /** 主题包设的书架纯色背景（只认主题包）；没设时为 null。 */
  static shelfBackdropFill(themeId: string, darkMode: boolean): ThemePackageBackdropFill | null {
    if (!ThemePackRegistry.isPackId(themeId)) return null;
    const pack = ThemePackRegistry.get(themeId);
    return pack ? backdropFillFor(pack.shelfBackdropFill, darkMode) : null;
  }

  /**
   * 主题包设的页签顶部纯色背景。shelfLayout 只有书架页会传：这种布局（或所有布局通用）有专属的书架图时
   * 书架照样用图，返回 null。
   */
  static homeBackdropFill(themeId: string, darkMode: boolean, shelfLayout: string = ''): ThemePackageBackdropFill | null {
    if (!ThemePackRegistry.isPackId(themeId)) return null;
    const pack = ThemePackRegistry.get(themeId);
    if (!pack) return null;
    const fill = backdropFillFor(pack.homeBackdropFill, darkMode);
    if (!fill) return null;
    return shelfLayout && pack.shelfBackdrop(shelfLayout, darkMode) ? null : fill;
  }

  static homeBackdrop(themeId: string, darkMode: boolean = false, shelfLayout: string = ''): ResourceStr | null {
    if (ThemePackRegistry.isPackId(themeId)) {
      const pack = ThemePackRegistry.get(themeId);
      if (!pack) return null;
      // shelfLayout 只有书架页会传：这种布局有专属图就用它，没有再用通用那张。
      const image = (shelfLayout ? pack.shelfBackdrop(shelfLayout, darkMode) : '') || pack.homeBackdrop(darkMode);
      if (image) return image;
      // 编辑器里只传了某种布局的图：通用那张接着用原来所选内置主题的（权益过期后不再借用）。
      const fallback = pack.homeBackdropFallback(darkMode);
      return fallback && !ThemePackRegistry.isPackId(fallback) && ThemeAccessPolicy.hasThemeAccess(fallback) ?
        ThemeAssetRegistry.homeBackdrop(fallback, darkMode) : null;
    }
    // 两套超级会员专属主题的背景带一段循环动图（*_anim.webp，首尾帧相同的 6 秒视频转成）；
    // “播放动图”关闭时退回同一画面的静图。
    const animated = AnimatedImagePolicy.enabled();
    switch ((themeId || '').trim().toLowerCase()) {
      case ThemeIds.OBSIDIAN_ARCHIVE:
        if (animated) {
          return darkMode ? $r('app.media.home_bg_obsidian_archive_dark_anim') :
            $r('app.media.home_bg_obsidian_archive_light_anim');
        }
        return darkMode ? $r('app.media.home_bg_obsidian_archive_dark') : $r('app.media.home_bg_obsidian_archive_light');
      case ThemeIds.CELESTIAL_VAULT:
        if (animated) {
          return darkMode ? $r('app.media.home_bg_celestial_vault_dark_anim') :
            $r('app.media.home_bg_celestial_vault_light_anim');
        }
        return darkMode ? $r('app.media.home_bg_celestial_vault_dark') : $r('app.media.home_bg_celestial_vault_light');
      case ThemeIds.PLAIN_DEFAULT:
        return darkMode ? $r('app.media.home_bg_plain_default_dark') : $r('app.media.home_bg_plain_default_light');
      case ThemeIds.MORNING_MIST:
        return darkMode ? $r('app.media.home_bg_morning_mist_dark') : $r('app.media.home_bg_morning_mist_light');
      default: return null;
    }
  }

  static readonly HOME_BACKDROP_ASPECT: number = 1080 / 1350;

  /**
   * 主题包素材的显示区域（动图取景）。src 可以是 AnimatedImagePolicy 换出来的第一帧静图，按原图查。
   * 内置主题和没有区域的素材返回 null，照常整张显示。
   */
  static imageCrop(slot: string, src: ResourceStr | null | undefined, darkMode: boolean = false,
    shelfLayout: string = ''): ThemeImageCrop | null {
    if (typeof src !== 'string' || !src) return null;
    return ThemePackRegistry.imageCrop(slot, src, darkMode, shelfLayout) ||
      ThemePackRegistry.imageCrop(slot, AnimatedImagePolicy.originalOf(src), darkMode, shelfLayout);
  }

  static themeBookCover(assetId: string, darkMode: boolean = false): ResourceStr {
    const covers = ThemeAssetRegistry.themeBookCovers(assetId, darkMode);
    return covers.length > 0 ? covers[0] : '';
  }

  /**
   * 主题封面。大多数主题只有一套，深浅色通用；有深色那套的主题（主题包的 coversDark、内置的两套专属主题）
   * 在深色模式换成它。两套按相同序号一一对应时，同一本书切换模式后还是同一幅画。
   */
  static themeBookCovers(assetId: string, darkMode: boolean = false): ResourceStr[] {
    if (ThemePackRegistry.isPackId(assetId)) {
      const pack = ThemePackRegistry.get(assetId);
      const covers: ResourceStr[] = [];
      if (pack) {
        for (const cover of pack.coversFor(darkMode)) covers.push(cover);
      }
      return covers;
    }
    if (darkMode) {
      const dark = ThemeAssetRegistry.builtinDarkBookCovers(assetId);
      if (dark.length > 0) return dark;
    }
    switch ((assetId || '').trim().toLowerCase()) {
      case '': return [];
      case ThemeIds.PLAIN_DEFAULT: return [
        $r('app.media.theme_cover_plain_default_01'), $r('app.media.theme_cover_plain_default_02'),
        $r('app.media.theme_cover_plain_default_03'), $r('app.media.theme_cover_plain_default_04')
      ];
      case ThemeIds.MORNING_MIST: return [
        $r('app.media.theme_cover_morning_mist_01'), $r('app.media.theme_cover_morning_mist_02'),
        $r('app.media.theme_cover_morning_mist_03'), $r('app.media.theme_cover_morning_mist_04')
      ];
      case ThemeIds.MINIMAL: return [
        $r('app.media.theme_cover_minimal_01'), $r('app.media.theme_cover_minimal_02'),
        $r('app.media.theme_cover_minimal_03'), $r('app.media.theme_cover_minimal_04')
      ];
      case ThemeIds.WARM_PAPER: return [
        $r('app.media.theme_cover_warm_paper_01'), $r('app.media.theme_cover_warm_paper_02'),
        $r('app.media.theme_cover_warm_paper_03'), $r('app.media.theme_cover_warm_paper_04')
      ];
      case ThemeIds.FOREST_MIST: return [
        $r('app.media.theme_cover_forest_mist_01'), $r('app.media.theme_cover_forest_mist_02'),
        $r('app.media.theme_cover_forest_mist_03'), $r('app.media.theme_cover_forest_mist_04')
      ];
      case ThemeIds.INK_WASH: return [
        $r('app.media.theme_cover_ink_wash_01'), $r('app.media.theme_cover_ink_wash_02'),
        $r('app.media.theme_cover_ink_wash_03'), $r('app.media.theme_cover_ink_wash_04')
      ];
      case ThemeIds.NEON_NIGHT: return [
        $r('app.media.theme_cover_neon_night_01'), $r('app.media.theme_cover_neon_night_02'),
        $r('app.media.theme_cover_neon_night_03'), $r('app.media.theme_cover_neon_night_04')
      ];
      case ThemeIds.STRAWBERRY_CREAM: return [
        $r('app.media.theme_cover_strawberry_cream_01'), $r('app.media.theme_cover_strawberry_cream_02'),
        $r('app.media.theme_cover_strawberry_cream_03'), $r('app.media.theme_cover_strawberry_cream_04'),
        $r('app.media.theme_cover_strawberry_cream_05'), $r('app.media.theme_cover_strawberry_cream_06')
      ];
      case ThemeIds.CRIMSON_ARCHIVE: return [
        $r('app.media.theme_cover_crimson_archive_01'), $r('app.media.theme_cover_crimson_archive_02'),
        $r('app.media.theme_cover_crimson_archive_03'), $r('app.media.theme_cover_crimson_archive_04'),
        $r('app.media.theme_cover_crimson_archive_05'), $r('app.media.theme_cover_crimson_archive_06')
      ];
      case ThemeIds.PLUM_TEA: return [
        $r('app.media.theme_cover_plum_tea_01'), $r('app.media.theme_cover_plum_tea_02'),
        $r('app.media.theme_cover_plum_tea_03'), $r('app.media.theme_cover_plum_tea_04'),
        $r('app.media.theme_cover_plum_tea_05'), $r('app.media.theme_cover_plum_tea_06')
      ];
      case ThemeIds.ROSE_LETTER: return [
        $r('app.media.theme_cover_rose_letter_01'), $r('app.media.theme_cover_rose_letter_02'),
        $r('app.media.theme_cover_rose_letter_03'), $r('app.media.theme_cover_rose_letter_04'),
        $r('app.media.theme_cover_rose_letter_05'), $r('app.media.theme_cover_rose_letter_06')
      ];
      case ThemeIds.MOON_CRANE: return [
        $r('app.media.theme_cover_moon_crane_01'), $r('app.media.theme_cover_moon_crane_02'),
        $r('app.media.theme_cover_moon_crane_03'), $r('app.media.theme_cover_moon_crane_04'),
        $r('app.media.theme_cover_moon_crane_05'), $r('app.media.theme_cover_moon_crane_06')
      ];
      case ThemeIds.SWORD_FROST: return [
        $r('app.media.theme_cover_sword_frost_01'), $r('app.media.theme_cover_sword_frost_02'),
        $r('app.media.theme_cover_sword_frost_03'), $r('app.media.theme_cover_sword_frost_04'),
        $r('app.media.theme_cover_sword_frost_05'), $r('app.media.theme_cover_sword_frost_06')
      ];
      case ThemeIds.QINGLUAN_WATER: return [
        $r('app.media.theme_cover_qingluan_water_01'), $r('app.media.theme_cover_qingluan_water_02'),
        $r('app.media.theme_cover_qingluan_water_03'), $r('app.media.theme_cover_qingluan_water_04'),
        $r('app.media.theme_cover_qingluan_water_05'), $r('app.media.theme_cover_qingluan_water_06')
      ];
      case ThemeIds.CAT_PIPI: return [
        $r('app.media.theme_cover_cat_pipi_v2_01'), $r('app.media.theme_cover_cat_pipi_v2_02'),
        $r('app.media.theme_cover_cat_pipi_v2_03'), $r('app.media.theme_cover_cat_pipi_v2_04'),
        $r('app.media.theme_cover_cat_pipi_v2_05'), $r('app.media.theme_cover_cat_pipi_v2_06')
      ];
      case ThemeIds.AZURE_MECHA: return [
        $r('app.media.theme_cover_azure_mecha_01'), $r('app.media.theme_cover_azure_mecha_02'),
        $r('app.media.theme_cover_azure_mecha_03'), $r('app.media.theme_cover_azure_mecha_04'),
        $r('app.media.theme_cover_azure_mecha_05'), $r('app.media.theme_cover_azure_mecha_06')
      ];
      case ThemeIds.STARWISH_MAGIC: return [
        $r('app.media.theme_cover_starwish_magic_01'), $r('app.media.theme_cover_starwish_magic_02'),
        $r('app.media.theme_cover_starwish_magic_03'), $r('app.media.theme_cover_starwish_magic_04'),
        $r('app.media.theme_cover_starwish_magic_05'), $r('app.media.theme_cover_starwish_magic_06')
      ];
      case ThemeIds.LETTERPRESS_PAGE: return [
        $r('app.media.theme_cover_letterpress_page_01'), $r('app.media.theme_cover_letterpress_page_02'),
        $r('app.media.theme_cover_letterpress_page_03'), $r('app.media.theme_cover_letterpress_page_04'),
        $r('app.media.theme_cover_letterpress_page_05'), $r('app.media.theme_cover_letterpress_page_06')
      ];
      case ThemeIds.OBSIDIAN_ARCHIVE: return [
        $r('app.media.theme_cover_obsidian_archive_light_01'), $r('app.media.theme_cover_obsidian_archive_light_02'),
        $r('app.media.theme_cover_obsidian_archive_light_03'), $r('app.media.theme_cover_obsidian_archive_light_04'),
        $r('app.media.theme_cover_obsidian_archive_light_05'), $r('app.media.theme_cover_obsidian_archive_light_06')
      ];
      case ThemeIds.NEON_HARBOR: return [
        $r('app.media.theme_cover_neon_harbor_01'), $r('app.media.theme_cover_neon_harbor_02'),
        $r('app.media.theme_cover_neon_harbor_03'), $r('app.media.theme_cover_neon_harbor_04'),
        $r('app.media.theme_cover_neon_harbor_05'), $r('app.media.theme_cover_neon_harbor_06')
      ];
      case ThemeIds.CELESTIAL_VAULT: return [
        $r('app.media.theme_cover_celestial_vault_light_01'), $r('app.media.theme_cover_celestial_vault_light_02'),
        $r('app.media.theme_cover_celestial_vault_light_03'), $r('app.media.theme_cover_celestial_vault_light_04'),
        $r('app.media.theme_cover_celestial_vault_light_05'), $r('app.media.theme_cover_celestial_vault_light_06')
      ];
      default: return [
        $r('app.media.theme_cover_classic_blue_01'), $r('app.media.theme_cover_classic_blue_02'),
        $r('app.media.theme_cover_classic_blue_03'), $r('app.media.theme_cover_classic_blue_04')
      ];
    }
  }

  /**
   * 内置主题深色模式单独的那套封面；没有的主题返回空数组，深色沿用浅色那套。
   * 与浅色那套按序号一一对应：同一幅画的夜色版。
   */
  private static builtinDarkBookCovers(assetId: string): ResourceStr[] {
    switch ((assetId || '').trim().toLowerCase()) {
      case ThemeIds.OBSIDIAN_ARCHIVE: return [
        $r('app.media.theme_cover_obsidian_archive_01'), $r('app.media.theme_cover_obsidian_archive_02'),
        $r('app.media.theme_cover_obsidian_archive_03'), $r('app.media.theme_cover_obsidian_archive_04'),
        $r('app.media.theme_cover_obsidian_archive_05'), $r('app.media.theme_cover_obsidian_archive_06')
      ];
      case ThemeIds.CELESTIAL_VAULT: return [
        $r('app.media.theme_cover_celestial_vault_01'), $r('app.media.theme_cover_celestial_vault_02'),
        $r('app.media.theme_cover_celestial_vault_03'), $r('app.media.theme_cover_celestial_vault_04'),
        $r('app.media.theme_cover_celestial_vault_05'), $r('app.media.theme_cover_celestial_vault_06')
      ];
      default: return [];
    }
  }

  /** 默认浅深色共用一张；主题包的 shelfFrameDark 和两套超级会员专属主题在深色模式换另一张。 */
  static themeShelfFrame(assetId: string, darkMode: boolean = false, depth: number = 0): ResourceStr {
    if (ThemePackRegistry.isPackId(assetId)) {
      const pack = ThemePackRegistry.get(assetId);
      if (!pack) return '';
      // 这个模式没有自己的图、也没选“不用”：退回基底主题的那张。
      const own = pack.shelfFrameFor(darkMode);
      if (own || pack.shelfFrameOff(darkMode) || !pack.shelfFrameFallbackId || depth > 2) return own;
      return ThemeAssetRegistry.themeShelfFrame(pack.shelfFrameFallbackId, darkMode, depth + 1);
    }
    switch ((assetId || '').trim().toLowerCase()) {
      case '': return '';
      case ThemeIds.PLAIN_DEFAULT: return $r('app.media.theme_frame_plain_default');
      case ThemeIds.MORNING_MIST: return $r('app.media.theme_frame_morning_mist');
      case ThemeIds.WARM_PAPER: return $r('app.media.theme_frame_warm_paper');
      case ThemeIds.FOREST_MIST: return $r('app.media.theme_frame_forest_mist');
      case ThemeIds.INK_WASH: return $r('app.media.theme_frame_ink_wash');
      case ThemeIds.NEON_NIGHT: return $r('app.media.theme_frame_neon_night');
      case ThemeIds.STRAWBERRY_CREAM: return $r('app.media.theme_frame_strawberry_cream');
      case ThemeIds.CRIMSON_ARCHIVE: return $r('app.media.theme_frame_crimson_archive');
      case ThemeIds.PLUM_TEA: return $r('app.media.theme_frame_plum_tea');
      case ThemeIds.ROSE_LETTER: return $r('app.media.theme_frame_rose_letter');
      case ThemeIds.MOON_CRANE: return $r('app.media.theme_frame_moon_crane');
      case ThemeIds.SWORD_FROST: return $r('app.media.theme_frame_sword_frost');
      case ThemeIds.QINGLUAN_WATER: return $r('app.media.theme_frame_qingluan_water');
      case ThemeIds.CAT_PIPI: return $r('app.media.theme_frame_cat_pipi');
      case ThemeIds.AZURE_MECHA: return $r('app.media.theme_frame_azure_mecha');
      case ThemeIds.STARWISH_MAGIC: return $r('app.media.theme_frame_starwish_magic');
      case ThemeIds.LETTERPRESS_PAGE: return $r('app.media.theme_frame_letterpress_page');
      // 两套超级会员专属主题的边框是透明 WebP 位图（金属质感），其余内置主题是 SVG。
      // 浅金细线在象牙底上发虚、午夜蓝珐琅在深底上看不见，所以各有一张给另一种模式的配色。
      case ThemeIds.OBSIDIAN_ARCHIVE: return darkMode ? $r('app.media.theme_frame_obsidian_archive') :
        $r('app.media.theme_frame_obsidian_archive_light');
      case ThemeIds.NEON_HARBOR: return $r('app.media.theme_frame_neon_harbor');
      case ThemeIds.CELESTIAL_VAULT: return darkMode ? $r('app.media.theme_frame_celestial_vault_dark') :
        $r('app.media.theme_frame_celestial_vault');
      default: return $r('app.media.theme_frame_classic_blue');
    }
  }

  /** 分组文件夹插画。和封面一样默认浅深色共用；有深色那张的主题（主题包的 shelfFolderDark、两套专属主题）深色模式换成它。 */
  static themeShelfFolder(assetId: string, darkMode: boolean = false, depth: number = 0): ResourceStr {
    if (ThemePackRegistry.isPackId(assetId)) {
      const pack = ThemePackRegistry.get(assetId);
      if (!pack) return '';
      const own = pack.shelfFolderFor(darkMode);
      if (own || pack.shelfFolderOff(darkMode) || !pack.shelfFolderFallbackId || depth > 2) return own;
      return ThemeAssetRegistry.themeShelfFolder(pack.shelfFolderFallbackId, darkMode, depth + 1);
    }
    switch ((assetId || '').trim().toLowerCase()) {
      case '': return '';
      case ThemeIds.PLAIN_DEFAULT: return $r('app.media.theme_folder_art_plain_default');
      case ThemeIds.MORNING_MIST: return $r('app.media.theme_folder_art_morning_mist');
      case ThemeIds.WARM_PAPER: return $r('app.media.theme_folder_art_warm_paper');
      case ThemeIds.FOREST_MIST: return $r('app.media.theme_folder_art_forest_mist');
      case ThemeIds.INK_WASH: return $r('app.media.theme_folder_art_ink_wash');
      case ThemeIds.NEON_NIGHT: return $r('app.media.theme_folder_art_neon_night');
      case ThemeIds.STRAWBERRY_CREAM: return $r('app.media.theme_folder_art_strawberry_cream');
      case ThemeIds.CRIMSON_ARCHIVE: return $r('app.media.theme_folder_art_crimson_archive');
      case ThemeIds.PLUM_TEA: return $r('app.media.theme_folder_art_plum_tea');
      case ThemeIds.ROSE_LETTER: return $r('app.media.theme_folder_art_rose_letter');
      case ThemeIds.MOON_CRANE: return $r('app.media.theme_folder_art_moon_crane');
      case ThemeIds.SWORD_FROST: return $r('app.media.theme_folder_art_sword_frost');
      case ThemeIds.QINGLUAN_WATER: return $r('app.media.theme_folder_art_qingluan_water');
      case ThemeIds.CAT_PIPI: return $r('app.media.theme_folder_art_cat_pipi');
      case ThemeIds.AZURE_MECHA: return $r('app.media.theme_folder_art_azure_mecha');
      case ThemeIds.STARWISH_MAGIC: return $r('app.media.theme_folder_art_starwish_magic');
      case ThemeIds.LETTERPRESS_PAGE: return $r('app.media.theme_folder_art_letterpress_page');
      case ThemeIds.OBSIDIAN_ARCHIVE: return darkMode ? $r('app.media.theme_folder_art_obsidian_archive') :
        $r('app.media.theme_folder_art_obsidian_archive_light');
      case ThemeIds.NEON_HARBOR: return $r('app.media.theme_folder_art_neon_harbor');
      case ThemeIds.CELESTIAL_VAULT: return darkMode ? $r('app.media.theme_folder_art_celestial_vault') :
        $r('app.media.theme_folder_art_celestial_vault_light');
      default: return $r('app.media.theme_folder_art_classic_blue');
    }
  }

  /** 默认浅深色共用；主题包的 bubbleDark 和两套超级会员专属主题的气泡在深色模式换另一套端饰和边框。 */
  static regexBubbleFrame(styleId: string, darkMode: boolean = false): ResourceStr {
    if (ThemePackRegistry.isPackId(styleId)) {
      const pack = ThemePackRegistry.get(styleId);
      return pack ? pack.bubbleForStyle(styleId, darkMode).frame : '';
    }
    switch ((styleId || '').trim().toLowerCase()) {
      case 'classic-glass': return $r('app.media.regex_frame_classic_glass');
      case 'warm-scroll': return $r('app.media.regex_frame_warm_scroll');
      case 'forest-dew': return $r('app.media.regex_frame_forest_dew');
      case 'ink-brush': return $r('app.media.regex_frame_ink_brush');
      case 'neon-pulse': return $r('app.media.regex_frame_neon_pulse');
      case 'strawberry-ribbon': return $r('app.media.regex_frame_strawberry_ribbon');
      case 'crimson-stamp': return $r('app.media.regex_frame_crimson_stamp');
      case 'celadon-slip': return $r('app.media.regex_frame_celadon_slip');
      case 'rose-frame': return $r('app.media.regex_frame_rose_letter');
      case 'moon-halo': return $r('app.media.regex_frame_moon_halo');
      case 'sword-talisman': return $r('app.media.regex_frame_sword_talisman');
      case 'qingluan-jade': return $r('app.media.regex_frame_qingluan_jade');
      case 'pipi-soft-paw': return $r('app.media.regex_frame_pipi_soft_paw');
      case 'mecha-comm': return $r('app.media.regex_frame_mecha_comm');
      case 'starwish-ribbon': return $r('app.media.regex_frame_starwish_ribbon');
      case 'pencil-mark': return $r('app.media.regex_frame_pencil_mark');
      case 'gilded-orbit': return darkMode ? $r('app.media.regex_frame_gilded_orbit_dark') :
        $r('app.media.regex_frame_gilded_orbit');
      case 'harbor-postcard': return $r('app.media.regex_frame_harbor_postcard');
      case 'celestial-orbit': return darkMode ? $r('app.media.regex_frame_celestial_orbit_dark') :
        $r('app.media.regex_frame_celestial_orbit');
      default: return '';
    }
  }

  static hasRegexBubbleFrame(styleId: string, darkMode: boolean = false): boolean {
    return !!ThemeAssetRegistry.regexBubbleFrame(styleId, darkMode);
  }

  static regexBubbleCap(styleId: string, darkMode: boolean = false): ResourceStr {
    if (ThemePackRegistry.isPackId(styleId)) {
      const pack = ThemePackRegistry.get(styleId);
      return pack ? pack.bubbleForStyle(styleId, darkMode).cap : '';
    }
    switch ((styleId || '').trim().toLowerCase()) {
      case 'classic-glass': return $r('app.media.regex_cap_classic_glass');
      case 'warm-scroll': return $r('app.media.regex_cap_warm_scroll');
      case 'forest-dew': return $r('app.media.regex_cap_forest_dew');
      case 'ink-brush': return $r('app.media.regex_cap_ink_brush');
      case 'neon-pulse': return $r('app.media.regex_cap_neon_pulse');
      case 'strawberry-ribbon': return $r('app.media.regex_cap_strawberry_ribbon');
      case 'crimson-stamp': return $r('app.media.regex_cap_crimson_stamp');
      case 'celadon-slip': return $r('app.media.regex_cap_celadon_slip');
      case 'rose-frame': return $r('app.media.regex_cap_rose_letter');
      case 'moon-halo': return $r('app.media.regex_cap_moon_halo');
      case 'sword-talisman': return $r('app.media.regex_cap_sword_talisman');
      case 'qingluan-jade': return $r('app.media.regex_cap_qingluan_jade');
      case 'pipi-soft-paw': return $r('app.media.regex_cap_pipi_soft_paw');
      case 'mecha-comm': return $r('app.media.regex_cap_mecha_comm');
      case 'starwish-ribbon': return $r('app.media.regex_cap_starwish_ribbon');
      case 'pencil-mark': return $r('app.media.regex_cap_pencil_mark');
      case 'gilded-orbit': return darkMode ? $r('app.media.regex_cap_gilded_orbit_dark') :
        $r('app.media.regex_cap_gilded_orbit');
      case 'harbor-postcard': return $r('app.media.regex_cap_harbor_postcard');
      case 'celestial-orbit': return darkMode ? $r('app.media.regex_cap_celestial_orbit_dark') :
        $r('app.media.regex_cap_celestial_orbit');
      default: return '';
    }
  }

  static hasRegexBubbleCap(styleId: string, darkMode: boolean = false): boolean {
    return !!ThemeAssetRegistry.regexBubbleCap(styleId, darkMode);
  }

  static normalizeBackgroundAssetId(assetId: string): string {
    if (ThemePackRegistry.isPackId(assetId)) {
      return ThemePackRegistry.has(assetId) ? assetId.trim() : '';
    }
    const normalized = (assetId || '').trim().toLowerCase();
    switch (normalized) {
      case ThemeAssetRegistry.BACKGROUND_PAPER_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_PAPER_DARK:
      case ThemeAssetRegistry.BACKGROUND_FOREST_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_FOREST_DARK:
      case ThemeAssetRegistry.BACKGROUND_INK_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_INK_DARK:
      case ThemeAssetRegistry.BACKGROUND_NEON_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_NEON_DARK:
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_STRAWBERRY_DARK:
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_CRIMSON_DARK:
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_PLUM_TEA_DARK:
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_ROSE_LETTER_DARK:
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_MOON_CRANE_DARK:
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_SWORD_FROST_DARK:
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_QINGLUAN_WATER_DARK:
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_CAT_PIPI_DARK:
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_AZURE_MECHA_DARK:
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_STARWISH_MAGIC_DARK:
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_LETTERPRESS_PAGE_DARK:
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_OBSIDIAN_ARCHIVE_DARK:
      case ThemeAssetRegistry.BACKGROUND_NEON_HARBOR_DARK:
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_LIGHT:
      case ThemeAssetRegistry.BACKGROUND_CELESTIAL_VAULT_DARK:
        return normalized;
      default:
        return '';
    }
  }

  static normalizeIconPackId(iconPackId: string): string {
    if (ThemePackRegistry.isPackId(iconPackId)) {
      return ThemePackRegistry.has(iconPackId) ? iconPackId.trim() : ThemeAssetRegistry.ICON_PACK_CLASSIC;
    }
    const normalized = (iconPackId || '').trim().toLowerCase();
    if (normalized === ThemeAssetRegistry.ICON_PACK_ROUNDED ||
      normalized === ThemeAssetRegistry.ICON_PACK_MINIMAL ||
      normalized === ThemeAssetRegistry.ICON_PACK_INK ||
      normalized === ThemeAssetRegistry.ICON_PACK_STRAWBERRY ||
      normalized === ThemeAssetRegistry.ICON_PACK_CRIMSON ||
      normalized === ThemeAssetRegistry.ICON_PACK_PLUM ||
      normalized === ThemeAssetRegistry.ICON_PACK_ROSE ||
      normalized === ThemeAssetRegistry.ICON_PACK_CRANE ||
      normalized === ThemeAssetRegistry.ICON_PACK_SWORD_FROST ||
      normalized === ThemeAssetRegistry.ICON_PACK_QINGLUAN_WATER ||
      normalized === ThemeAssetRegistry.ICON_PACK_CAT_PIPI ||
      normalized === ThemeAssetRegistry.ICON_PACK_AZURE_MECHA ||
      normalized === ThemeAssetRegistry.ICON_PACK_STARWISH_MAGIC ||
      normalized === ThemeAssetRegistry.ICON_PACK_LETTERPRESS_PAGE ||
      normalized === ThemeAssetRegistry.ICON_PACK_OBSIDIAN_ARCHIVE ||
      normalized === ThemeAssetRegistry.ICON_PACK_NEON_HARBOR ||
      normalized === ThemeAssetRegistry.ICON_PACK_CELESTIAL_VAULT) {
      return normalized;
    }
    return ThemeAssetRegistry.ICON_PACK_CLASSIC;
  }

  /** 主题包带了选中态图标；没有时底栏不必在切换页签时重设图标。 */
  static navigationHasSelectedIcons(iconPackId: string): boolean {
    const normalizedPackId = ThemeAssetRegistry.normalizeIconPackId(iconPackId);
    if (normalizedPackId === ThemeAssetRegistry.ICON_PACK_CELESTIAL_VAULT) return true;
    if (!ThemePackRegistry.isPackId(normalizedPackId)) return false;
    const pack = ThemePackRegistry.get(normalizedPackId);
    return !!pack && pack.hasAnyNavigation() && (!!(pack.navBookshelfSelected || pack.navExploreSelected ||
      pack.navMineSelected || pack.navListenSelected || pack.navFootprintSelected) ||
      ['bookshelfSelected', 'exploreSelected', 'mineSelected', 'listenSelected', 'footprintSelected']
        .some((key: string): boolean => pack.navDark.has(key)));
  }

  /** 主题包带了深色模式单独的图标。 */
  static navigationHasDarkIcons(iconPackId: string): boolean {
    const normalizedPackId = ThemeAssetRegistry.normalizeIconPackId(iconPackId);
    if (!ThemePackRegistry.isPackId(normalizedPackId)) return false;
    const pack = ThemePackRegistry.get(normalizedPackId);
    return !!pack && pack.hasAnyNavigation() && pack.navDark.size > 0;
  }

  /** 底栏只显示图标：简约、星穹御藏，和要求这么显示的主题包。 */
  static navigationHidesLabels(iconPackId: string): boolean {
    const normalizedPackId = ThemeAssetRegistry.normalizeIconPackId(iconPackId);
    if (normalizedPackId === ThemeAssetRegistry.ICON_PACK_CELESTIAL_VAULT ||
      normalizedPackId === ThemeAssetRegistry.ICON_PACK_MINIMAL) return true;
    if (!ThemePackRegistry.isPackId(normalizedPackId)) return false;
    const pack = ThemePackRegistry.get(normalizedPackId);
    return !!pack && pack.hasAnyNavigation() && pack.navHideLabels;
  }

  static normalizeTabId(tabId: string): string {
    const normalized = (tabId || '').trim().toLowerCase();
    if (normalized === ThemeAssetRegistry.TAB_EXPLORE || normalized === ThemeAssetRegistry.TAB_MINE ||
      normalized === ThemeAssetRegistry.TAB_LISTEN || normalized === ThemeAssetRegistry.TAB_FOOTPRINT) {
      return normalized;
    }
    return ThemeAssetRegistry.TAB_BOOKSHELF;
  }

  private static classicNavigationIcon(tabId: string): Resource {
    switch (tabId) {
      case ThemeAssetRegistry.TAB_EXPLORE:
        return $r('app.media.ic_tab_explore');
      case ThemeAssetRegistry.TAB_LISTEN:
        return $r('app.media.ic_tab_listen');
      case ThemeAssetRegistry.TAB_FOOTPRINT:
        return $r('app.media.ic_tab_footprint');
      case ThemeAssetRegistry.TAB_MINE:
        return $r('app.media.ic_tab_mine');
      default:
        return $r('app.media.ic_tab_bookshelf');
    }
  }

  private static roundedNavigationIcon(tabId: string): Resource {
    switch (tabId) {
      case ThemeAssetRegistry.TAB_EXPLORE:
        return $r('app.media.ic_theme_rounded_explore');
      case ThemeAssetRegistry.TAB_LISTEN:
        return $r('app.media.ic_theme_rounded_listen');
      case ThemeAssetRegistry.TAB_FOOTPRINT:
        return $r('app.media.ic_theme_rounded_footprint');
      case ThemeAssetRegistry.TAB_MINE:
        return $r('app.media.ic_theme_rounded_mine');
      default:
        return $r('app.media.ic_theme_rounded_bookshelf');
    }
  }

  private static inkNavigationIcon(tabId: string): Resource {
    switch (tabId) {
      case ThemeAssetRegistry.TAB_EXPLORE:
        return $r('app.media.ic_theme_ink_explore');
      case ThemeAssetRegistry.TAB_LISTEN:
        return $r('app.media.ic_theme_ink_listen');
      case ThemeAssetRegistry.TAB_FOOTPRINT:
        return $r('app.media.ic_theme_ink_footprint');
      case ThemeAssetRegistry.TAB_MINE:
        return $r('app.media.ic_theme_ink_mine');
      default:
        return $r('app.media.ic_theme_ink_bookshelf');
    }
  }

  private static celestialNavigationIcon(tabId: string, selected: boolean): Resource {
    switch (tabId) {
      case ThemeAssetRegistry.TAB_EXPLORE: return selected ?
        $r('app.media.ic_theme_celestial_vault_explore_selected') : $r('app.media.ic_theme_celestial_vault_explore');
      case ThemeAssetRegistry.TAB_LISTEN: return selected ?
        $r('app.media.ic_theme_celestial_vault_listen_selected') : $r('app.media.ic_theme_celestial_vault_listen');
      case ThemeAssetRegistry.TAB_FOOTPRINT: return selected ?
        $r('app.media.ic_theme_celestial_vault_footprint_selected') : $r('app.media.ic_theme_celestial_vault_footprint');
      case ThemeAssetRegistry.TAB_MINE: return selected ?
        $r('app.media.ic_theme_celestial_vault_mine_selected') : $r('app.media.ic_theme_celestial_vault_mine');
      default: return selected ?
        $r('app.media.ic_theme_celestial_vault_bookshelf_selected') : $r('app.media.ic_theme_celestial_vault_bookshelf');
    }
  }

  private static themedNavigationIcon(iconPackId: string, tabId: string): Resource {
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_STRAWBERRY) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_strawberry_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_strawberry_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_strawberry_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_strawberry_mine');
        default: return $r('app.media.ic_theme_strawberry_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_CRIMSON) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_crimson_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_crimson_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_crimson_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_crimson_mine');
        default: return $r('app.media.ic_theme_crimson_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_PLUM) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_plum_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_plum_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_plum_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_plum_mine');
        default: return $r('app.media.ic_theme_plum_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_ROSE) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_rose_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_rose_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_rose_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_rose_mine');
        default: return $r('app.media.ic_theme_rose_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_SWORD_FROST) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_sword_frost_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_sword_frost_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_sword_frost_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_sword_frost_mine');
        default: return $r('app.media.ic_theme_sword_frost_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_QINGLUAN_WATER) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_qingluan_water_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_qingluan_water_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_qingluan_water_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_qingluan_water_mine');
        default: return $r('app.media.ic_theme_qingluan_water_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_CAT_PIPI) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_cat_pipi_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_cat_pipi_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_cat_pipi_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_cat_pipi_mine');
        default: return $r('app.media.ic_theme_cat_pipi_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_AZURE_MECHA) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_azure_mecha_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_azure_mecha_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_azure_mecha_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_azure_mecha_mine');
        default: return $r('app.media.ic_theme_azure_mecha_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_STARWISH_MAGIC) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_starwish_magic_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_starwish_magic_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_starwish_magic_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_starwish_magic_mine');
        default: return $r('app.media.ic_theme_starwish_magic_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_LETTERPRESS_PAGE) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_letterpress_page_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_letterpress_page_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_letterpress_page_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_letterpress_page_mine');
        default: return $r('app.media.ic_theme_letterpress_page_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_OBSIDIAN_ARCHIVE) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_obsidian_archive_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_obsidian_archive_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_obsidian_archive_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_obsidian_archive_mine');
        default: return $r('app.media.ic_theme_obsidian_archive_bookshelf');
      }
    }
    if (iconPackId === ThemeAssetRegistry.ICON_PACK_NEON_HARBOR) {
      switch (tabId) {
        case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_neon_harbor_explore');
        case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_neon_harbor_listen');
        case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_neon_harbor_footprint');
        case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_neon_harbor_mine');
        default: return $r('app.media.ic_theme_neon_harbor_bookshelf');
      }
    }
    switch (tabId) {
      case ThemeAssetRegistry.TAB_EXPLORE: return $r('app.media.ic_theme_crane_explore');
      case ThemeAssetRegistry.TAB_LISTEN: return $r('app.media.ic_theme_crane_listen');
      case ThemeAssetRegistry.TAB_FOOTPRINT: return $r('app.media.ic_theme_crane_footprint');
      case ThemeAssetRegistry.TAB_MINE: return $r('app.media.ic_theme_crane_mine');
      default: return $r('app.media.ic_theme_crane_bookshelf');
    }
  }
}
