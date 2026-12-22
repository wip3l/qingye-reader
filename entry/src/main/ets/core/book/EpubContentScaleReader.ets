import fs from '@ohos.file.fs';
import { EpubContentScale, EpubScaleChapter, EpubScaleFile } from './EpubContentScale';
import { EpubHtmlConverter } from './EpubHtmlConverter';
import { EpubPackageReader } from './EpubPackageReader';
import { LocalChapterContentLoader } from './LocalChapterContentLoader';

/**
 * 从解压好的书里算出各章的起点表（见 EpubContentScale）。全程同步读文件，供 TaskPool 在后台线程调用
 * （见 EpubContentScaleTask）。
 */
export class EpubContentScaleReader {
  /** chapters 是各章的来源片段，每段为 [文件路径, 起始锚点]。 */
  static read(rawExtractRoot: string, chapters: string[][][]): number[] {
    const extractRoot = EpubHtmlConverter.normalizePath(rawExtractRoot);
    if (!extractRoot || chapters.length === 0) return [];
    const files = EpubContentScaleReader.files(extractRoot, chapters);
    const starts: EpubScaleChapter[] = [];
    let bodyPath = '';
    let body = '';
    for (const segments of chapters) {
      const chapter = new EpubScaleChapter();
      const first = segments.length > 0 ? segments[0] : [];
      chapter.path = first.length > 0 ? EpubHtmlConverter.normalizePath(first[0]) : '';
      const anchor = first.length > 1 ? first[1] : '';
      if (chapter.path && anchor) {
        if (bodyPath !== chapter.path) {
          bodyPath = chapter.path;
          body = EpubContentScaleReader.body(chapter.path);
        }
        const offset = body.length > 0 ? EpubHtmlConverter.findAnchorOffset(body, anchor) : 0;
        chapter.ratio = offset > 0 ? offset / body.length : 0;
      }
      starts.push(chapter);
    }
    EpubHtmlConverter.clearAnchorIndex();
    return EpubContentScale.starts(files, starts);
  }

  /** EPUB 按 OPF 的阅读顺序；MOBI、FB2 拆出来的文件没有 OPF，按章节用到的先后。 */
  private static files(extractRoot: string, chapters: string[][][]): EpubScaleFile[] {
    const files: EpubScaleFile[] = [];
    if (fs.accessSync(`${extractRoot}/META-INF/container.xml`)) {
      for (const item of EpubPackageReader.read(extractRoot).files) {
        const file = new EpubScaleFile();
        file.path = item.path;
        file.size = item.nonLinear ? 0 : item.size;
        files.push(file);
      }
      return files;
    }
    const seen = new Set<string>();
    for (const segments of chapters) {
      for (const segment of segments) {
        const path = segment.length > 0 ? EpubHtmlConverter.normalizePath(segment[0]) : '';
        if (!path || seen.has(path)) continue;
        seen.add(path);
        const file = new EpubScaleFile();
        file.path = path;
        file.size = fs.accessSync(path) ? fs.statSync(path).size : 0;
        files.push(file);
      }
    }
    return files;
  }

  private static body(path: string): string {
    try {
      return EpubHtmlConverter.bodyOf(EpubHtmlConverter.dropInlineData(
        LocalChapterContentLoader.readHtmlFileSync(path)));
    } catch (error) {
      console.warn('[EpubContentScale] read file failed:', error);
      return '';
    }
  }
}
