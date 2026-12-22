import fs from '@ohos.file.fs';
import util from '@ohos.util';
import xml from '@ohos.xml';
import { EpubChapterPlanner, EpubTocEntry } from './EpubChapterPlanner';
import { EpubHtmlConverter } from './EpubHtmlConverter';
import { EpubSpineFile } from './EpubSpinePlanner';
import { LocalBookMetadataText } from './LocalBookMetadataText';

/** EPUB 包信息：书名作者、封面、目录条目和 spine 文件，还没有分章。 */
export class EpubPackageInfo {
  title: string = '';
  author: string = '';
  coverPath: string = '';
  toc: EpubTocEntry[] = [];
  files: EpubSpineFile[] = [];
}

class XmlNodeData {
  name: string = '';
  text: string = '';
  attributes: Record<string, string> = {};
  children: XmlNodeData[] = [];
}

class EpubManifestItem {
  id: string = '';
  href: string = '';
  mediaType: string = '';
  properties: string = '';
}

class EpubMetadata {
  title: string = '';
  author: string = '';
}

/**
 * 读解压好的 EPUB 的 container.xml、OPF 和目录（nav / NCX）。
 * 全程同步，供 TaskPool 在后台线程调用（见 EpubPackageTask）：上千章的书光解析 OPF 就要一两百毫秒。
 */
export class EpubPackageReader {
  static read(extractRoot: string): EpubPackageInfo {
    const containerPath = `${extractRoot}/META-INF/container.xml`;
    const containerText = EpubPackageReader.readText(containerPath);
    const container = EpubPackageReader.parseXml(containerText);
    const rootfile = EpubPackageReader.findFirstNode(container, 'rootfile');
    const opfRelative = rootfile?.attributes['full-path'] || '';
    if (!opfRelative) {
      throw new Error('EPUB container.xml 缺少 OPF 路径');
    }
    const opfPath = EpubHtmlConverter.normalizePath(`${extractRoot}/${opfRelative}`);
    const opfDir = EpubHtmlConverter.parentPath(opfPath);
    const opfText = EpubPackageReader.readText(opfPath);
    const opf = EpubPackageReader.parseXml(opfText);
    const result = new EpubPackageInfo();
    const metadata = EpubPackageReader.extractEpubMetadata(opf);
    result.title = metadata.title;
    result.author = metadata.author;

    const manifestNodes = EpubPackageReader.findNodes(opf, 'item');
    const manifest: Record<string, EpubManifestItem> = {};
    const manifestItems: EpubManifestItem[] = [];
    let navItem: EpubManifestItem | null = null;
    let ncxItem: EpubManifestItem | null = null;
    for (const node of manifestNodes) {
      const item = new EpubManifestItem();
      item.id = node.attributes['id'] || '';
      item.href = node.attributes['href'] || '';
      item.mediaType = node.attributes['media-type'] || '';
      item.properties = node.attributes['properties'] || '';
      if (item.id) {
        manifest[item.id] = item;
        manifestItems.push(item);
      }
      if (item.properties.split(/\s+/).includes('nav')) navItem = item;
      if (item.mediaType === 'application/x-dtbncx+xml') ncxItem = item;
    }

    const metadataNodes = EpubPackageReader.findNodes(opf, 'meta');
    let coverId = '';
    for (const node of metadataNodes) {
      if ((node.attributes['name'] || '').toLowerCase() === 'cover') {
        coverId = node.attributes['content'] || '';
      }
    }
    let coverItem = coverId ? manifest[coverId] : null;
    if (!coverItem) {
      for (const item of manifestItems) {
        if (item.properties.split(/\s+/).includes('cover-image')) {
          coverItem = item;
          break;
        }
      }
    }
    if (coverItem?.href) {
      result.coverPath = EpubPackageReader.resolveBookPath(opfDir, coverItem.href);
    }

    let tocEntries: EpubTocEntry[] = [];
    if (navItem?.href) {
      const navPath = EpubPackageReader.resolveBookPath(opfDir, navItem.href);
      const navText = EpubPackageReader.readText(navPath);
      tocEntries = EpubChapterPlanner.parseNavToc(navText, EpubHtmlConverter.parentPath(navPath), extractRoot);
    }
    if (tocEntries.length === 0 && ncxItem?.href) {
      const ncxPath = EpubPackageReader.resolveBookPath(opfDir, ncxItem.href);
      const ncxText = EpubPackageReader.readText(ncxPath);
      tocEntries = EpubChapterPlanner.parseNcxToc(ncxText, EpubHtmlConverter.parentPath(ncxPath), extractRoot);
    }
    const spineNodes = EpubPackageReader.findNodes(opf, 'itemref');
    const files: EpubSpineFile[] = [];
    for (const spine of spineNodes) {
      const idref = spine.attributes['idref'] || '';
      const item = manifest[idref];
      if (!item || !item.href) continue;
      const chapterPath = EpubHtmlConverter.resolvePath(opfDir, item.href, extractRoot);
      const size = chapterPath ? EpubPackageReader.fileSize(chapterPath) : -1;
      if (size < 0) continue;
      const file = new EpubSpineFile();
      file.path = chapterPath;
      file.size = size;
      file.isImage = item.mediaType.toLowerCase().startsWith('image/');
      file.nonLinear = (spine.attributes['linear'] || '').toLowerCase() === 'no';
      files.push(file);
    }
    result.toc = tocEntries;
    result.files = files;
    return result;
  }

  private static readText(path: string): string {
    const size = fs.statSync(path).size;
    const file = fs.openSync(path, fs.OpenMode.READ_ONLY);
    try {
      const buffer = new ArrayBuffer(size);
      fs.readSync(file.fd, buffer, { offset: 0, length: size });
      return util.TextDecoder.create('utf-8').decodeWithStream(new Uint8Array(buffer), { stream: false });
    } finally {
      fs.closeSync(file);
    }
  }

  /** 文件大小；文件不存在时为 -1。 */
  private static fileSize(path: string): number {
    try {
      return fs.accessSync(path) ? fs.statSync(path).size : -1;
    } catch (_) {
      return -1;
    }
  }

  private static extractEpubMetadata(opf: XmlNodeData): EpubMetadata {
    const result = new EpubMetadata();
    const metadataRoot = EpubPackageReader.findFirstNode(opf, 'metadata') || opf;
    const metaNodes = EpubPackageReader.findNodes(metadataRoot, 'meta');
    const mainTitleIds: string[] = [];
    const authorCreatorIds: string[] = [];

    for (const meta of metaNodes) {
      const property = (meta.attributes['property'] || meta.attributes['name'] || '').toLowerCase();
      const refines = (meta.attributes['refines'] || '').replace(/^#/, '');
      const value = EpubPackageReader.nodeText(meta) || meta.attributes['content'] || '';
      if (refines && EpubPackageReader.epubPropertyIs(property, 'title-type') &&
        value.trim().toLowerCase() === 'main') {
        mainTitleIds.push(refines);
      }
      if (refines && EpubPackageReader.epubPropertyIs(property, 'role') &&
        EpubPackageReader.isEpubAuthorRole(value)) {
        authorCreatorIds.push(refines);
      }
    }

    const titleNodes = EpubPackageReader.findNodes(metadataRoot, 'title');
    let titleNode: XmlNodeData | null = null;
    for (const node of titleNodes) {
      if (mainTitleIds.includes(node.attributes['id'] || '')) {
        titleNode = node;
        break;
      }
    }
    if (!titleNode && titleNodes.length > 0) {
      titleNode = titleNodes[0];
    }
    result.title = LocalBookMetadataText.cleanBookTitle(EpubPackageReader.nodeText(titleNode));
    if (!result.title) {
      result.title = LocalBookMetadataText.cleanBookTitle(
        EpubPackageReader.findEpubMetaValue(metaNodes, ['title']));
    }

    const creatorNodes = EpubPackageReader.findNodes(metadataRoot, 'creator');
    const authors: string[] = [];
    let hasExplicitAuthorRole = false;
    for (const node of creatorNodes) {
      const id = node.attributes['id'] || '';
      const role = node.attributes['role'] || '';
      if (authorCreatorIds.includes(id) || EpubPackageReader.isEpubAuthorRole(role)) {
        EpubPackageReader.appendUniqueMetadataValue(authors,
          LocalBookMetadataText.cleanBookAuthor(EpubPackageReader.nodeText(node)));
        hasExplicitAuthorRole = true;
      }
    }
    if (!hasExplicitAuthorRole) {
      for (const node of creatorNodes) {
        EpubPackageReader.appendUniqueMetadataValue(authors,
          LocalBookMetadataText.cleanBookAuthor(EpubPackageReader.nodeText(node)));
      }
    }
    if (authors.length === 0) {
      EpubPackageReader.appendUniqueMetadataValue(authors, LocalBookMetadataText.cleanBookAuthor(
        EpubPackageReader.findEpubMetaValue(metaNodes, ['creator', 'author'])));
    }
    result.author = authors.join('、');
    return result;
  }

  private static findEpubMetaValue(nodes: XmlNodeData[], propertyNames: string[]): string {
    for (const node of nodes) {
      const property = (node.attributes['property'] || node.attributes['name'] || '').toLowerCase();
      for (const name of propertyNames) {
        if (EpubPackageReader.epubPropertyIs(property, name)) {
          return EpubPackageReader.nodeText(node) || node.attributes['content'] || '';
        }
      }
    }
    return '';
  }

  private static epubPropertyIs(property: string, expected: string): boolean {
    const value = property.trim().toLowerCase();
    const suffix = expected.toLowerCase();
    return value === suffix || value.endsWith(`:${suffix}`) || value.endsWith(`/${suffix}`);
  }

  private static isEpubAuthorRole(role: string): boolean {
    const value = role.trim().toLowerCase();
    return value === 'aut' || value.endsWith(':aut') || value.endsWith('/aut');
  }

  private static appendUniqueMetadataValue(target: string[], value: string): void {
    if (value && !target.includes(value)) {
      target.push(value);
    }
  }

  private static parseXml(text: string): XmlNodeData {
    const root = new XmlNodeData();
    root.name = '#document';
    const stack: XmlNodeData[] = [root];
    // TextDecoder may preserve a UTF-8 BOM as U+FEFF; XmlPullParser then treats
    // the XML declaration as a processing instruction outside the document start.
    const encoded = new util.TextEncoder().encodeInto(text.replace(/^\uFEFF/, ''));
    const bytes = new ArrayBuffer(encoded.length);
    new Uint8Array(bytes).set(encoded);
    const parser = new xml.XmlPullParser(bytes, 'utf-8');
    parser.parse({
      supportDoctype: false,
      ignoreNameSpace: true,
      tokenValueCallbackFunction: (eventType: xml.EventType, info: xml.ParseInfo): boolean => {
        if (eventType === xml.EventType.START_TAG) {
          const node = new XmlNodeData();
          node.name = EpubPackageReader.localName(info.getName());
          stack[stack.length - 1].children.push(node);
          stack.push(node);
        } else if (eventType === xml.EventType.TEXT || eventType === xml.EventType.CDSECT) {
          stack[stack.length - 1].text += info.getText();
        } else if (eventType === xml.EventType.END_TAG && stack.length > 1) {
          stack.pop();
        }
        return true;
      },
      attributeValueCallbackFunction: (name: string, value: string): boolean => {
        if (stack.length > 1) {
          stack[stack.length - 1].attributes[EpubPackageReader.localName(name)] = value;
        }
        return true;
      }
    });
    return root;
  }

  private static findFirstNode(root: XmlNodeData, name: string): XmlNodeData | null {
    if (root.name === name) return root;
    for (const child of root.children) {
      const found = EpubPackageReader.findFirstNode(child, name);
      if (found) return found;
    }
    return null;
  }

  private static findNodes(root: XmlNodeData, name: string): XmlNodeData[] {
    const result: XmlNodeData[] = [];
    EpubPackageReader.appendNodes(root, name, result);
    return result;
  }

  private static appendNodes(root: XmlNodeData, name: string, target: XmlNodeData[]): void {
    if (root.name === name) target.push(root);
    for (const child of root.children) {
      EpubPackageReader.appendNodes(child, name, target);
    }
  }

  private static nodeText(node: XmlNodeData | null): string {
    if (!node) return '';
    let text = node.text;
    for (const child of node.children) text += ` ${EpubPackageReader.nodeText(child)}`;
    return EpubHtmlConverter.decodeEntities(text).replace(/\s+/g, ' ').trim();
  }

  private static resolveBookPath(baseDir: string, relative: string): string {
    const decoded = decodeURIComponent(EpubHtmlConverter.withoutFragment(relative));
    return EpubHtmlConverter.normalizePath(`${baseDir}/${decoded}`);
  }

  private static localName(value: string): string {
    const index = value.indexOf(':');
    return (index >= 0 ? value.substring(index + 1) : value).toLowerCase();
  }
}
