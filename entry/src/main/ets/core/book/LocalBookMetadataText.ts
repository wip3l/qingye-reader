import { EpubHtmlConverter } from './EpubHtmlConverter';

/** 本地书的书名、作者文字整理：来自文件名或书内元数据，主线程和后台解析共用。 */
export class LocalBookMetadataText {
  static cleanBookTitle(value: string): string {
    let text = LocalBookMetadataText.normalizeMetadataText(value)
      .replace(/^书\s*名\s*[：:]\s*/, '')
      .trim();
    const wrapped = text.match(/^《\s*([^《》]+?)\s*》$/);
    if (wrapped) {
      text = wrapped[1].trim();
    }
    return text;
  }

  static cleanBookAuthor(value: string): string {
    return LocalBookMetadataText.normalizeMetadataText(value)
      .replace(/^(?:作\s*者|作者名)\s*[：:]\s*/, '')
      .replace(/^[\s【\[（(]+/, '')
      .replace(/[\s】\]）)]+$/, '')
      .replace(/^[\s_—·|｜]+|[\s_—·|｜]+$/g, '')
      .trim();
  }

  private static normalizeMetadataText(value: string): string {
    return EpubHtmlConverter.decodeEntities(value || '')
      .replace(/[\u0000\u200B-\u200D\u2060\uFEFF]/g, '')
      .replace(/\s+/g, ' ')
      .trim();
  }
}
