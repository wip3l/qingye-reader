#!/usr/bin/env node
// EPUB XHTML → 阅读器正文转换、目录切章与图片标记的回归检查。
// 直接加载 entry 下的纯 TS 模块（EpubHtmlConverter / EpubChapterPlanner / ReaderImageMarker），
// 因此测到的就是应用实际运行的代码。
// Usage: node --experimental-strip-types scripts/epub-converter-check.mjs

import { loadReaderModules } from './lib/load-reader-modules.mjs';

const { EpubHtmlConverter, EpubImageRef, EpubChapterPlanner, EpubChapterSegment, EpubTocEntry, ReaderImageMarker,
  ReaderActionMarker, EpubNoteLink, EpubLinkTarget, EpubTextOffsetMap, EpubOriginalDocument, EpubOriginalPiece, EpubOriginalPosition,
  EpubOriginalSpot, EpubOriginalScript, EpubOriginalLayoutOptions, ReaderNightImage, EpubDuokanExtensions, EpubCssBackground, EpubPageStyle, cleanup } =
  await loadReaderModules();

let failures = 0;
const check = (condition, message, detail = '') => {
  if (condition) {
    console.log(`  ok - ${message}`);
  } else {
    failures++;
    console.error(`  FAIL - ${message}${detail ? `\n         ${detail}` : ''}`);
  }
};
const equal = (actual, expected, message) =>
  check(actual === expected, message, `expected ${JSON.stringify(expected)}\n         actual   ${JSON.stringify(actual)}`);

// 图片解析桩：路径即 src，尺寸由表给出。
const sizes = { 'cover.jpg': [1200, 1800], 'gaiji.png': [32, 32], 'divider.png': [600, 40] };
const resolve = (src) => {
  if (src === 'missing.jpg') return null;
  const ref = new EpubImageRef();
  ref.path = `/book/${src}`;
  const size = sizes[src];
  if (size) {
    ref.width = size[0];
    ref.height = size[1];
  }
  return ref;
};
const convert = (body, startId = '', endId = '') =>
  EpubHtmlConverter.convert(`<html><head><title>T</title><style>p{}</style></head><body>${body}</body></html>`,
    resolve, startId, endId);
const marker = (src) => {
  const size = sizes[src] || [0, 0];
  return ReaderImageMarker.create(`/book/${src}`, size[0], size[1]);
};

try {
  console.log('whitespace');
  equal(convert('<p>It was the best of times,\n   it was the worst of times,\n   it was the age.</p>').content,
    'It was the best of times, it was the worst of times, it was the age.',
    '源码硬换行折叠为空格，不再拆成多个段落');
  equal(convert('<p>这是第一行\n    这是第二行</p>').content, '这是第一行这是第二行', '中文之间的源码换行不产生空格');
  equal(convert('<p>one</p>\n\n\n<p>two</p>   <div>three</div>').content, 'one\n\ntwo\n\nthree', '块级元素各成一段，段落之间是空行');
  equal(convert('<p>　　全角缩进保留</p>').content, '　　全角缩进保留', '段首全角缩进不被裁掉');
  equal(convert('<p>a<br/>b</p>').content, 'a\nb', '<br> 是块内换行，只输出单个换行');
  equal(convert('<pre>line 1\nline 2</pre>').content, 'line 1\n\nline 2', '<pre> 内的换行保留');
  equal(convert('<p>a<span>b</span><em>c</em> d</p>').content, 'abc d', '行内标签不引入空格');
  equal(convert('<h2>Chapter One</h2><p>Yes</p><p>No</p><p>诗一行<br/>诗二行<br/><img src="cover.jpg"/>诗三行</p>').content,
    `Chapter One\n\nYes\n\nNo\n\n诗一行\n诗二行\n\n${marker('cover.jpg')}\n\n诗三行`,
    '标题与短段落之间是空行（不会被阅读器当作软换行合并），块内 <br> 仍是单换行');

  console.log('semantics');
  equal(convert('<p><ruby>漢字<rp>(</rp><rt>かんじ</rt><rp>)</rp></ruby>を読む</p>').content, '漢字を読む',
    'ruby 注音不混入正文');
  equal(convert('<table><tr><td>a</td><td>b</td></tr><tr><td>c</td><td>d</td></tr></table>').content,
    'a | b\n\nc | d', '表格按行输出，单元格之间有分隔');
  equal(convert('<ul><li>one</li><li><p>two</p></li></ul>').content, '　• one\n\ntwo', '列表项带圆点，空圆点行被丢弃');
  equal(convert('<figure><img src="cover.jpg"/><figcaption>图注</figcaption></figure><p>正文</p>').content,
    `${marker('cover.jpg')}\n\n图注\n\n正文`, 'figcaption 独立成段');
  equal(convert('<dl><dt>词</dt><dd>释义</dd></dl>').content, '词\n\n释义', 'dt/dd 分行');
  equal(convert('<!-- <p>注释</p> --><p>正文</p><script>var a = "<p>x</p>";</script>').content, '正文',
    '注释与脚本不输出');
  equal(convert('<h2>第一章 <small>开端</small></h2><p>正文</p>').headingText, '第一章 开端', '提取第一个标题文本');
  equal(JSON.stringify(convert('<h1>卷一</h1><p>甲</p><h3><img src="gaiji.png"/>第一节</h3><h2></h2>').headings),
    JSON.stringify([{ level: 1, text: '卷一' }, { level: 3, text: '第一节' }]), '收集全部标题及其层级，忽略空标题');
  equal(convert('<p>水是 H<sub>2</sub>O，见注<sup>12</sup>，<sup><a href="#n">3</a></sup>，x<sup>n</sup></p>').content,
    '水是 H₂O，见注¹²，³，xn', '纯数字上下标转为 Unicode 上下标字符');

  console.log('entities');
  equal(convert('<p>&ldquo;Hi&rdquo;&mdash;he said&hellip; caf&eacute; &Eacute;cole &amp; &lt;b&gt;</p>').content,
    '“Hi”—he said… café École & <b>', '常见命名实体与大写变体');
  equal(convert('<p>&#x1F600;&#128512;&#xD800;&unknown;</p>').content, '\u{1F600}\u{1F600}&#xD800;&unknown;',
    '补充平面码点正确解码，非法实体原样保留');
  equal(convert('<p>a&nbsp;&nbsp;b</p>').content, 'a b', 'nbsp 按空白处理');

  console.log('images');
  equal(convert('<p>前文</p><div><img src="cover.jpg" alt="封面"/></div><p>后文</p>').content,
    `前文\n\n${marker('cover.jpg')}\n\n后文`, '块级图片输出带尺寸的标记');
  const info = ReaderImageMarker.parse(marker('cover.jpg'));
  check(info.source === '/book/cover.jpg' && info.width === 1200 && info.height === 1800, '标记可解析出路径与尺寸');
  equal(ReaderImageMarker.parse(ReaderImageMarker.create('https://a.b/c|d.jpg')).source, 'https://a.b/c|d.jpg',
    '无尺寸标记兼容旧格式（含 | 的地址不被误判）');
  equal(convert('<p>他写下了<img src="gaiji.png" alt="𠮷"/>这个字。</p>').content, '他写下了𠮷这个字。',
    '行内外字图片用 alt 顶替，段落不被截断');
  equal(convert('<p>他写下了<img src="gaiji.png"/>这个字。</p>').content, '他写下了这个字。', '无 alt 的行内小图被省略');
  equal(convert('<p><img src="gaiji.png"/></p>').content, marker('gaiji.png'), '独占一行的小图仍然是图片块');
  equal(convert('<p>说明文字<img src="cover.jpg"/>继续</p>').content,
    `说明文字\n\n${marker('cover.jpg')}\n\n继续`, '与文字同行的大图仍然独立成块');
  equal(convert('<p>a<img src="missing.jpg"/>b<img src="https://x/y.png"/>c</p>').content, 'a b c',
    '不存在或远程的图片被忽略');
  equal(convert('<svg><image xlink:href="cover.jpg" width="100%"/></svg>').content, marker('cover.jpg'),
    'SVG 包裹的封面图');
  equal(convert('<object data="cover.jpg" type="image/jpeg"></object><object data="a.swf"></object>').content,
    marker('cover.jpg'), 'object 只接受图片类型');
  check(convert('<img src="cover.jpg"/><img src="cover.jpg"/>').imagePaths.length === 1 &&
    !convert('<img src="cover.jpg"/>').hasText, 'imagePaths 去重，纯图片段 hasText=false');

  console.log('charset & paths');
  const bytes = (text) => Uint8Array.from(Buffer.from(text, 'latin1'));
  equal(EpubHtmlConverter.sniffCharset(bytes('<?xml version="1.0" encoding="GBK"?><html>')), 'gb18030', 'XML 声明 GBK');
  equal(EpubHtmlConverter.sniffCharset(bytes('<html><head><meta charset="Shift_JIS">')), 'shift_jis', 'meta charset');
  equal(EpubHtmlConverter.sniffCharset(bytes('<html><head><meta http-equiv="Content-Type" content="text/html; charset=big5">')),
    'big5', 'http-equiv 中的 charset');
  equal(EpubHtmlConverter.sniffCharset(Uint8Array.from([0xFF, 0xFE, 0x3C, 0x00])), 'utf-16le', 'UTF-16 BOM');
  equal(EpubHtmlConverter.sniffCharset(bytes('<html><body>plain</body></html>')), '', '未声明时返回空');
  equal(EpubHtmlConverter.resolvePath('/root/OEBPS/text', '../images/my%20pic.jpg#x', '/root'),
    '/root/OEBPS/images/my pic.jpg', '相对路径解码并归一化');
  equal(EpubHtmlConverter.resolvePath('/root/OEBPS/text', '/images/a.jpg', '/root'), '/root/images/a.jpg',
    '以 / 开头的引用相对容器根目录');

  console.log('anchors');
  const multi = '<h1 id="c1">一</h1><p>甲</p><h1 id="c2">二</h1><p>乙</p><div><a name="c3"></a><h1>三</h1><p>丙</p></div>';
  equal(convert(multi, 'c1', 'c2').content, '一\n\n甲', '按锚点切出第一段');
  equal(convert(multi, 'c2', 'c3').content, '二\n\n乙', '按锚点切出中间段');
  equal(convert(multi, 'c3', '').content, '三\n\n丙', 'name 锚点与文件结尾');
  equal(convert(multi, 'nope', '').content, convert(multi).content, '找不到起始锚点时退回整个文件');

  console.log('toc');
  const nav = `<nav epub:type="toc"><ol>
    <li><a href="text/ch1.xhtml">第一章</a><ol><li><a href="text/ch1.xhtml#s2">第二节</a></li></ol></li>
    <li><a href="text/ch%202.xhtml#top">第二章 &amp; 续</a></li>
    <li><a href="https://example.com">外链</a></li></ol></nav>
    <nav epub:type="landmarks"><a href="text/cover.xhtml">Cover</a></nav>`;
  const navEntries = EpubChapterPlanner.parseNavToc(nav, '/root/OEBPS', '/root');
  check(navEntries.length === 3 && navEntries[1].fragment === 's2' &&
    navEntries[2].path === '/root/OEBPS/text/ch 2.xhtml' && navEntries[2].title === '第二章 & 续',
    'nav 目录：嵌套条目、锚点、实体、忽略外链与 landmarks', JSON.stringify(navEntries));
  const ncx = `<ncx><navMap>
    <navPoint id="a"><navLabel><text>卷一</text></navLabel><content src="v1.xhtml"/>
      <navPoint id="b"><navLabel><text>第一章</text></navLabel><content src="v1.xhtml#c1"/></navPoint>
      <navPoint id="c"><navLabel><text>第二章</text></navLabel><content src="c2.xhtml"/></navPoint>
    </navPoint>
    <navPoint id="d"><navLabel><text>后记</text></navLabel><content src="end.xhtml"/></navPoint></navMap></ncx>`;
  const ncxEntries = EpubChapterPlanner.parseNcxToc(ncx, '/root', '/root');
  equal(ncxEntries.map((entry) => entry.title).join(','), '卷一,第一章,第二章,后记', 'NCX 嵌套 navPoint 的第一个子项不再丢失');

  console.log('chapter planning');
  const toc = (path, fragment, title) => {
    const entry = new EpubTocEntry();
    entry.path = path;
    entry.fragment = fragment;
    entry.title = title;
    return entry;
  };
  // light 为真时与导入一致（EpubSpinePlanner）：有文字的片段只做轻量扫描，没文字的才完整转换。
  const plan = (files, tocEntries, light = false) => {
    const grouped = EpubChapterPlanner.groupTocByPath(tocEntries);
    const planner = new EpubChapterPlanner(grouped.size > 0);
    for (const file of files) {
      planner.beginFile();
      for (const cut of EpubChapterPlanner.planFileCuts(file.body, grouped.get(file.path) || [])) {
        let piece = light ? EpubHtmlConverter.planBody(file.body, cut.startId, cut.endId) : null;
        if (!piece || !piece.hasText) piece = EpubHtmlConverter.convertBody(file.body, resolve, cut.startId, cut.endId);
        planner.addPiece(file.path, cut.startId, cut.endId, cut.title, piece, file.title || '');
      }
      planner.endFile();
    }
    return planner;
  };
  const planShape = (planner) => JSON.stringify(planner.chapters.map((chapter) =>
    [chapter.title, chapter.segments, chapter.headings, chapter.imageOnly])) + planner.isComicDominant();

  // 一个文件多章 + 被拆分工具切开的章节 + 未入目录的插图页
  const book = plan([
    { path: '/b/cover.xhtml', body: '<img src="cover.jpg"/>' },
    { path: '/b/v1.xhtml', body: '<div id="c1"><h1>第一章</h1><p>甲</p></div><div id="c2"><h1>第二章</h1><p>乙</p></div>' },
    { path: '/b/v1_split_001.xhtml', body: '<p>乙的后半</p>' },
    { path: '/b/illus.xhtml', body: '<img src="cover.jpg"/>' },
    { path: '/b/c3.xhtml', body: '<h1>第三章</h1><p>丙</p>' },
  ], [toc('/b/v1.xhtml', '', '卷一'), toc('/b/v1.xhtml', 'c1', '第一章'), toc('/b/v1.xhtml', 'c2', '第二章'),
    toc('/b/c3.xhtml', '', '第三章')]);
  equal(book.chapters.map((chapter) => chapter.title).join(','), '封面,卷一 第一章,第二章,第三章',
    '按目录切章：指向同一位置的条目合并标题，无目录条目的文件不单独成章');
  check(book.chapters[2].segments.length === 3 && book.chapters[2].content.includes('乙的后半') &&
    book.chapters[2].content.endsWith(marker('cover.jpg')), '拆分文件与插图页并入前一章',
    JSON.stringify(book.chapters[2]));
  check(book.chapters[1].segments[0].endId === 'c2' && book.chapters[2].segments[0].startId === 'c2',
    '片段记录锚点范围');
  check(!book.isComicDominant() && book.spineFileCount === 5 && book.imageOnlyFileCount === 2,
    '少量插图页不识别为漫画');
  {
    // 导入只做轻量扫描：分章结果（标题、片段、章内标题、纯图）与完整转换一致；有文字的章只记长度、不带正文。
    const files = [
      { path: '/l/cover.xhtml', body: '<img src="cover.jpg"/>' },
      { path: '/l/v1.xhtml', body: '<div id="c1"><h1>第一章</h1><p>甲&amp;乙</p></div><div id="c2"><h2>第二章<rt>x</rt></h2><p>乙</p></div>' },
      { path: '/l/v1_split_001.xhtml', body: '<p>乙的后半</p><!-- 注释 --><script>var a;</script>' },
      { path: '/l/blank.xhtml', body: '<p>&nbsp;</p><div> </div>' },
      { path: '/l/illus.xhtml', body: '<p><img src="cover.jpg"/></p>' },
      { path: '/l/untitled.xhtml', title: '后记', body: '<p>无目录的后记</p>' },
    ];
    const entries = [toc('/l/v1.xhtml', 'c1', '第一章'), toc('/l/v1.xhtml', 'c2', '第二章')];
    const full = plan(files, entries);
    const light = plan(files, entries, true);
    equal(planShape(light), planShape(full), '轻量扫描与完整转换分章一致（有目录）');
    equal(planShape(plan(files, [], true)), planShape(plan(files, [])), '轻量扫描与完整转换分章一致（无目录）');
    check(light.chapters[0].contentExact && light.chapters[0].content === marker('cover.jpg'),
      '纯图章节照常带正文');
    check(!light.chapters[2].contentExact && light.chapters[2].content === '' && light.chapters[2].contentLength > 0,
      '有文字的章节只记长度，正文留到阅读或后台补齐');
  }
  equal(EpubChapterPlanner.chapterIndexForPath(book.chapters, '/b/illus.xhtml'), 2, '按文件迁移阅读进度（并入的文件）');
  equal(EpubChapterPlanner.chapterIndexForPath(book.chapters, '/b/v1.xhtml#c2'), 1, '按文件迁移阅读进度（多章文件取第一章）');
  equal(EpubChapterPlanner.chapterIndexForPath(book.chapters, '/b/gone.xhtml'), -1, '找不到文件返回 -1');

  const encoded = EpubChapterPlanner.encodeVariable(book.chapters[2].segments, book.chapters[2].headings);
  equal(JSON.stringify(EpubChapterPlanner.decodeSegments(encoded)), JSON.stringify(book.chapters[2].segments),
    '片段列表可往返序列化');
  equal(JSON.stringify(EpubChapterPlanner.decodeHeadings(encoded)), JSON.stringify([{ level: 1, text: '第二章' }]),
    '章内标题随章节保存并可还原');
  equal(EpubChapterPlanner.decodeHeadings(EpubChapterPlanner.encodeVariable(book.chapters[0].segments)).length, 0,
    '没有标题的章节不写入标题列表');
  equal(EpubChapterPlanner.decodeSegments('').length + EpubChapterPlanner.decodeSegments('{"k":1}').length +
    EpubChapterPlanner.decodeSegments('{"epubSegments":').length, 0, '非法 variable 返回空片段');

  console.log('volumes');
  equal(JSON.stringify(ncxEntries.map((entry) => [entry.depth, entry.isVolume, entry.volume])),
    JSON.stringify([[0, true, '卷一'], [1, false, '卷一'], [1, false, '卷一'], [0, false, '']]),
    'NCX 按 navPoint 嵌套记层级，有子条目的是卷');
  {
    const wrapped = EpubChapterPlanner.parseNavToc(`<nav epub:type="toc"><ol><li><a href="t.xhtml">全集</a><ol>
      <li><span>第一部</span><ol><li><a href="a.xhtml">第一回</a></li><li><span><a href="b.xhtml">第二回</a></span></li></ol></li>
      <li><a href="p2.xhtml">第二部</a><ol><li><a href="c.xhtml">第一回</a></li></ol></li>
      <li><span>空标签</span></li></ol></li></ol></nav>`, '/r', '/r');
    equal(JSON.stringify(wrapped.map((entry) => [entry.title, entry.path ? 1 : 0, entry.isVolume, entry.volume])),
      JSON.stringify([['全集', 1, false, ''], ['第一部', 0, true, '第一部'], ['第一回', 1, false, '第一部'],
        ['第二回', 1, false, '第一部'], ['第二部', 1, true, '第二部'], ['第一回', 1, false, '第二部']]),
      'nav：span 卷标签、把全书包住的外壳层不算卷、没有子条目的空标签去掉');
    const nested = EpubChapterPlanner.parseNcxToc(`<ncx><navMap>
      <navPoint><navLabel><text>前言</text></navLabel><content src="f.xhtml"/></navPoint>
      <navPoint><navLabel><text>射雕</text></navLabel><content src="s.xhtml"/>
        <navPoint><navLabel><text>卷一</text></navLabel><content src="s1.xhtml"/>
          <navPoint><navLabel><text>第一回</text></navLabel><content src="s1c1.xhtml"/></navPoint></navPoint></navPoint>
      </navMap></ncx>`, '/r', '/r');
    equal(nested.map((entry) => entry.volume).join('|'), '|射雕|射雕 · 卷一|射雕 · 卷一', '多层卷名用“ · ”连起来');
  }
  {
    const volumePlan = (files, tocEntries) => {
      const grouped = EpubChapterPlanner.groupTocByPath(tocEntries);
      const planner = new EpubChapterPlanner(grouped.size > 0);
      for (const file of files) {
        planner.beginFile();
        for (const cut of EpubChapterPlanner.planFileCuts(file.body, grouped.get(file.path) || [])) {
          let piece = EpubHtmlConverter.planBody(file.body, cut.startId, cut.endId);
          if (!piece.hasText) piece = EpubHtmlConverter.convertBody(file.body, resolve, cut.startId, cut.endId);
          planner.addPiece(file.path, cut.startId, cut.endId, cut.title, piece, '', cut.volume, cut.isVolume);
        }
        planner.endFile();
      }
      return planner;
    };
    const files = [
      { path: '/v/front.xhtml', body: '<h1>制作说明</h1><p>本书由某某制作，仅供交流。</p>' },
      { path: '/v/v1.xhtml', body: '<h1 class="volume">第壹卷</h1>' },
      { path: '/v/c1.xhtml', body: '<h2>第1章 师傅</h2><p>正文一</p>' },
      { path: '/v/c2.xhtml', body: '<h2>第2章 李火旺</h2><p>正文二</p>' },
      { path: '/v/v2.xhtml', body: '<h1>第贰卷</h1><p>这一卷讲的是很长很长的一段卷首语，交代前情，不止卷名几个字，所以要保留成章。</p>' },
      { path: '/v/c3.xhtml', body: '<h2>第3章</h2><p>正文三</p>' },
      { path: '/v/v3.xhtml', body: '<h1>第叁卷</h1><h2>第4章</h2><p>正文四</p>' },
      { path: '/v/after.xhtml', body: '<h1>完结感言</h1><p>感谢一路陪伴。</p>' },
    ];
    const entries = EpubChapterPlanner.parseNcxToc(`<ncx><navMap>
      <navPoint><navLabel><text>制作说明</text></navLabel><content src="front.xhtml"/></navPoint>
      <navPoint><navLabel><text>第壹卷</text></navLabel><content src="v1.xhtml"/>
        <navPoint><navLabel><text>第1章 师傅</text></navLabel><content src="c1.xhtml"/></navPoint>
        <navPoint><navLabel><text>第2章 李火旺</text></navLabel><content src="c2.xhtml"/></navPoint></navPoint>
      <navPoint><navLabel><text>第贰卷</text></navLabel><content src="v2.xhtml"/>
        <navPoint><navLabel><text>第3章</text></navLabel><content src="c3.xhtml"/></navPoint></navPoint>
      <navPoint><navLabel><text>第叁卷</text></navLabel><content src="v3.xhtml"/>
        <navPoint><navLabel><text>第4章</text></navLabel><content src="v3.xhtml"/></navPoint></navPoint>
      <navPoint><navLabel><text>完结感言</text></navLabel><content src="after.xhtml"/></navPoint>
      </navMap></ncx>`, '/v', '/v');
    const planned = volumePlan(files, entries);
    equal(planned.chapters.map((chapter) => `${chapter.title}@${chapter.volume}`).join(','),
      '制作说明@,第1章 师傅@第壹卷,第2章 李火旺@第壹卷,第贰卷@第贰卷,第3章@第贰卷,第4章@第叁卷,完结感言@',
      '只有卷名的卷标题页不成章，有卷首语的留作本卷第一章，卷与第一章同位置时用章名');
    equal(planned.chapters.map((_chapter, index) => {
      const mark = EpubChapterPlanner.volumeMarkAt(planned.chapters, index);
      return mark.start || (mark.end ? 'END' : '-');
    }).join(','), '-,第壹卷,-,第贰卷,-,第叁卷,END', '卷名只记在每卷第一章，卷后不属于任何卷的章节记卷结束');
    const variable = EpubChapterPlanner.encodeVariable(planned.chapters[1].segments, [],
      EpubChapterPlanner.volumeMarkAt(planned.chapters, 1));
    check(JSON.parse(variable).volume === '第壹卷' && EpubChapterPlanner.decodeSegments(variable).length === 1,
      '卷名写进章节 variable，不影响片段', variable);
    check(JSON.parse(EpubChapterPlanner.encodeVariable([], [], EpubChapterPlanner.volumeMarkAt(planned.chapters, 6)))
      .volumeEnd === true, '卷结束写进章节 variable');
    equal(EpubChapterPlanner.chapterIndexForPath(planned.chapters, '/v/v1.xhtml'), 1, '旧进度在卷标题页上时落到本卷第一章');
    // 旧版分章：卷标题页各自成章。重新分章后书签、划线按片段起点挪到新序号。
    const old = plan(files, entries, true);
    equal(old.chapters.length, 8, '旧版分章里卷标题页单独成章');
    equal(EpubChapterPlanner.remapChapterIndexes(
      old.chapters.map((chapter) => EpubChapterPlanner.encodeVariable(chapter.segments)),
      old.chapters.map((chapter) => chapter.segments[0].path), planned.chapters).join(','),
    '0,1,1,2,3,4,5,6', '旧序号换到新序号');
  }

  // 锚点之前的内容归上一章
  const leading = plan([
    { path: '/b/a.xhtml', body: '<p>甲</p>' },
    { path: '/b/b.xhtml', body: '<p>甲的结尾</p><h1 id="x">乙章</h1><p>乙</p>' },
  ], [toc('/b/a.xhtml', '', '甲章'), toc('/b/b.xhtml', 'x', '乙章')]);
  check(leading.chapters.length === 2 && leading.chapters[0].content === '甲\n\n甲的结尾' &&
    leading.chapters[1].content === '乙章\n\n乙', '第一个锚点之前的内容并入上一章', JSON.stringify(leading.chapters));

  // 没有目录：一个文件一章，取标题或 <title>
  const noToc = plan([
    { path: '/b/1.xhtml', body: '<img src="cover.jpg"/>' },
    { path: '/b/2.xhtml', body: '<h2>序</h2><p>甲</p>' },
    { path: '/b/3.xhtml', body: '<p>乙</p>', title: '文档标题' },
    { path: '/b/4.xhtml', body: '<p>丙</p>' },
    { path: '/b/5.xhtml', body: '  <p> </p> ' },
  ], []);
  equal(noToc.chapters.map((chapter) => chapter.title).join(','), '封面,序,文档标题,第4节',
    '无目录时一个文件一章，空文件被跳过');

  // 目录残缺：超过长度上限后另起续篇
  const long = '<p>' + '字'.repeat(70000) + '</p>';
  const sparse = plan([
    { path: '/b/1.xhtml', body: '<p>开始</p>' }, { path: '/b/2.xhtml', body: long },
    { path: '/b/3.xhtml', body: long }, { path: '/b/4.xhtml', body: long },
  ], [toc('/b/1.xhtml', '', '正文')]);
  equal(sparse.chapters.map((chapter) => chapter.title).join(','), '正文,正文（2）,正文（3）',
    '目录残缺的长内容按长度上限拆成续篇');

  // 漫画识别
  const comic = plan([1, 2, 3, 4, 5].map((n) => ({ path: `/b/${n}.xhtml`, body: '<img src="cover.jpg"/>' })), []);
  check(comic.isComicDominant(), '纯图 spine 识别为漫画');

  // 锚点索引：与逐个正则查找的结果一致
  {
    const body = `<p>id="fake"</p><div class="x" id="a1">一</div><a name='n1'></a>` +
      '<span xml:id="x1">二</span><p id="a1">重复</p><h2 title="t" id="h-1.2">三</h2><br/>';
    equal(EpubHtmlConverter.findAnchorOffset(body, 'a1'), body.indexOf('<div class="x"'), '同名 id 取第一次出现');
    equal(EpubHtmlConverter.findAnchorOffset(body, 'n1'), body.indexOf('<a name='), 'name 属性与单引号');
    equal(EpubHtmlConverter.findAnchorOffset(body, 'x1'), body.indexOf('<span'), 'xml:id');
    equal(EpubHtmlConverter.findAnchorOffset(body, 'h-1.2'), body.indexOf('<h2'), '含正则特殊字符的 id');
    equal(EpubHtmlConverter.findAnchorOffset(body, 'fake'), -1, '正文文字里的 id= 不算锚点');
    equal(EpubHtmlConverter.findAnchorOffset(body, ' a1 '), body.indexOf('<div class="x"'), '查找前去掉首尾空白');
    equal(EpubHtmlConverter.findAnchorOffset(body, ''), 0, '空 id 表示文件开头');
    equal(EpubHtmlConverter.findAnchorOffset('<p id="z">另一个文件</p>', 'a1'), -1, '换了 body 重新建索引');
    equal(EpubHtmlConverter.findAnchorOffset(body, 'x1'), body.indexOf('<span'), '切回原 body 仍正确');
  }

  console.log('note links');
  {
    // 链接解析桩：同文件锚点记到 ch1.xhtml，其它文件按 href 原样；注释编号与书内链接用各自的地址。
    const resolveLink = (href, note) => (note ? EpubNoteLink.create : EpubNoteLink.createLink)(
      href.startsWith('#') ? 'Text/ch1.xhtml' : `Text/${EpubHtmlConverter.withoutFragment(href)}`,
      EpubHtmlConverter.fragmentOf(href));
    const withNotes = (body) => EpubHtmlConverter.convertBody(body, resolve, '', '', resolveLink).content;
    // 注释标记显示成 {文字→文件#锚点}，书内链接显示成 {文字⇒文件#锚点}，便于断言。
    const readable = (text) => text.replace(/\[\[LEGADO_READER_ACTION_V3:[^\]]+\]\]/g, (raw) => {
      const data = ReaderActionMarker.parse(raw);
      const note = data ? EpubNoteLink.parse(data.url) : null;
      if (note) return `{${data.label}→${note.path}#${note.fragment}}`;
      const link = data ? EpubNoteLink.parseLink(data.url) : null;
      return link ? `{${data.label}⇒${link.path}#${link.fragment}}` : raw;
    });
    const plainOf = (text) => text.replace(/\[\[LEGADO_READER_ACTION_V3:[^\]]+\]\]/g,
      (raw) => ReaderActionMarker.parse(raw).label);

    const epub3 = '<p>正文<a epub:type="noteref" href="#fn1">1</a>继续。</p>' +
      '<aside epub:type="footnote" id="fn1"><p>注释一</p></aside><p>下一段</p>';
    equal(readable(withNotes(epub3)), '正文{1→Text/ch1.xhtml#fn1}继续。\n\n下一段',
      'EPUB3 noteref 变成注释标记，被引用的 aside 脚注不再留在正文里');
    equal(readable(withNotes('<p>正文<sup><a href="#n2">2</a></sup>，<a href="notes.xhtml#n3">[3]</a>，' +
      '见<a href="ch2.xhtml#s1">第二章</a>。</p>')),
      '正文{²→Text/ch1.xhtml#n2}，{[3]→Text/notes.xhtml#n3}，见{第二章⇒Text/ch2.xhtml#s1}。',
      '上标编号与跨文件尾注识别为注释，普通章节链接换成书内链接');
    equal(readable(withNotes('<p>多看<a class="duokan-footnote" href="#df-1"><img src="gaiji.png"/></a>文字</p>' +
      '<ol class="duokan-footnote-content"><li id="df-1"><p><a href="#dfref-1">◎</a>多看注释</p></li></ol>')),
      '多看{注→Text/ch1.xhtml#df-1}文字', '只有图标的注释显示成“注”，多看注释列表不留在正文里');
    equal(readable(withNotes('<p id="r1"><a href="text.xhtml#ref1">[1]</a>尾注条目</p><p>正文<a href="#x">①</a>。</p>')),
      '{[1]⇒Text/text.xhtml#ref1}尾注条目\n\n正文{①→Text/ch1.xhtml#x}。', '尾注列表开头返回正文的编号不当注释，当书内链接');
    equal(readable(withNotes('<p>见<a href="#fn9" epub:type="noteref">1</a></p><aside epub:type="footnote" id="other">' +
      '<p>无人引用</p></aside>')), '见{1→Text/ch1.xhtml#fn9}\n\n无人引用', '没被引用的 aside 照常显示');
    equal(EpubHtmlConverter.convertBody(epub3, resolve).content, '正文1继续。\n\n注释一\n\n下一段',
      '不传链接解析时与以前的转换结果一致');

    console.log('text links');
    {
      const cases = [
        ['<p>沈砚翻到最后一页：<a href="ch12.xhtml#jie">见第十二章《借书簿》</a>。</p>', '跨文件锚点'],
        ['<p>前<a href="ch2.xhtml"> 第二章 </a>后</p>', '链接文字两端的空格留在外面'],
        ['<p><a href="#top">回到开头</a></p><p>下一段</p>', '同文件锚点、整段都是链接'],
        ['<ul><li><a href="ch1.xhtml">第一章 开端</a></li><li><a href="ch2.xhtml#x">第二章</a></li></ul>', '书里自带的目录页'],
        ['<p>上标<a href="ch3.xhtml#a"><sup>12</sup>页</a>说明</p>', '链接里的上标数字与正文转换一致'],
      ];
      for (const [body, name] of cases) {
        const converted = withNotes(body);
        check(ReaderActionMarker.has(converted), `${name}：换成了标记`);
        equal(plainOf(converted), EpubHtmlConverter.convertBody(body, resolve).content, `${name}：显示文字与普通转换逐字一致`);
        equal(ReaderActionMarker.strip(converted), plainOf(converted), `${name}：去标记时保留链接文字`);
        equal(ReaderActionMarker.strip(converted, true).length, converted.length, `${name}：保留偏移的去标记长度不变`);
      }
      equal(readable(withNotes(cases[0][0])), '沈砚翻到最后一页：{见第十二章《借书簿》⇒Text/ch12.xhtml#jie}。',
        '链接地址带文件与锚点');
      equal(readable(withNotes(cases[1][0])), '前 {第二章⇒Text/ch2.xhtml#} 后', '没有锚点时指向文件开头');
      equal(readable(withNotes('<h2><a href="toc.xhtml#t1">第一章</a></h2><p>正文</p>')), '第一章\n\n正文',
        '标题里回目录的链接保持普通文字');
      equal(readable(withNotes('<p>访问<a href="https://example.com/">网站</a>或<a href="mailto:a@b.c">邮件</a></p>')),
        '访问网站或邮件', '书外的网址与邮件地址不换');
      equal(readable(withNotes('<p><a href="ch2.xhtml"><img src="cover.jpg"/></a></p>')).includes('⇒'), false,
        '只有图片的链接不换');
      equal(readable(withNotes(`<p><a href="ch2.xhtml">${'长'.repeat(120)}</a></p>`)).includes('⇒'), false,
        '过长的链接文字不换');
      equal(readable(withNotes('<p><a href="ch2.xhtml">\u3000第二章</a></p>')).includes('⇒'), false,
        '两端有全角空格的链接不换（标记会裁掉它）');
      const many = Array.from({ length: 230 }, (_, i) => `<p><a href="c${i}.xhtml">第${i}章</a></p>`).join('');
      const manyText = withNotes(many);
      equal(readable(manyText).split('⇒').length - 1, 200, '一个片段最多换 200 个链接');
      equal(plainOf(manyText), EpubHtmlConverter.convertBody(many, resolve).content, '超出的链接留作普通文字');
      const noteMarker = withNotes('<p>正文<a epub:type="noteref" href="#fn1">1</a>继续。</p>');
      equal(ReaderActionMarker.strip(noteMarker), '正文继续。', '注释编号去标记时照旧去掉');
      const limited = ReaderActionMarker.limit(manyText, 3);
      equal(plainOf(limited), plainOf(manyText), '超出数量被丢弃的书内链接留下文字');

      equal(EpubLinkTarget.needle('\n\u3000\u3000有人说，簿子上的名字会自己出现：先有名字，后有来借书的人。'),
        '有人说，簿子上的名字会自己出现：先有名字', '落点文字去掉段首缩进，取前 20 字');
      const source = '第十二章\n\n　　借书簿最旧。\n\n　　有人说，簿子上的名字会自己出现。\n\n　　有人说，簿子上的名字会自己出现。';
      const second = source.lastIndexOf('有人说');
      const range = EpubLinkTarget.locate(source, '有人说，簿子上的名字', second - 2);
      equal(range[0], second, '有几处时取离估计位置最近的一处');
      equal(range[1], source.length, '闪动范围到这一段结束');
      equal(EpubLinkTarget.locate(source, '有人说，簿子上的名字', 0)[0], source.indexOf('有人说'), '估计在前面时取第一处');
      equal(EpubLinkTarget.locate(source, '有人说，簿子上的名字被替换规则改过', 0)[0], source.indexOf('有人说'),
        '整段找不到时用前 8 个字再找');
      equal(EpubLinkTarget.locate(source, '完全不存在的句子', 0)[0], -1, '找不到返回 -1');
    }

    const notes = '<aside epub:type="footnote" id="fn1"><p><a epub:type="backlink" href="#r">1</a>. 注释一内容</p></aside>' +
      '<p class="note"><a id="n5" href="#r5">[5]</a>第五条注释</p>' +
      '<p><a id="n6"></a>第六条<br/><a id="n7"></a>第七条</p>' +
      '<div><a id="n8"></a></div><p>第八条在后面一段</p>';
    const note = (id) => EpubHtmlConverter.convertNote(notes, id, resolve).content;
    equal(note('fn1'), '注释一内容', 'aside 注释去掉返回链接与开头标点');
    equal(note('n5'), '第五条注释', '锚点在段内链接上时取整段并去掉编号');
    equal(note('n6'), '第六条', '同一段里排着多条注释时只取到下一个锚点');
    equal(note('n7'), '第七条', '同一段里的最后一条注释');
    equal(note('n8'), '第八条在后面一段', '锚点所在块没有文字时取后面一段');
    equal(note('missing'), '', '找不到锚点时返回空');

    const oldText = EpubHtmlConverter.convertBody(epub3, resolve).content;
    const newText = withNotes(epub3);
    equal(plainOf(newText), '正文1继续。\n\n下一段', '标记换回显示文字后只少了脚注块');
    equal(EpubTextOffsetMap.map(oldText, newText, 2), 2, '注释编号之前的偏移不变');
    const afterNote = newText.indexOf('继续');
    equal(EpubTextOffsetMap.map(oldText, newText, oldText.indexOf('继续')), afterNote, '注释编号之后的偏移跳过标记');
    equal(EpubTextOffsetMap.map(oldText, newText, oldText.indexOf('下一段')), newText.indexOf('下一段'),
      '被去掉的脚注块之后的偏移对齐到新正文');
    equal(EpubTextOffsetMap.map(oldText, newText, oldText.indexOf('注释一') + 1), newText.indexOf('下一段'),
      '落在被去掉的脚注块里的偏移归到它后面');
    equal(readable(withNotes('<p>页<a id="pg1"/>码<a href="#n1">1</a>。</p><p id="n1">注</p>')),
      '页码{1→Text/ch1.xhtml#n1}。\n\n注', '没有结束标签的 <a id/> 不吞掉后面的注释链接');

    // 单文件几千条注释：每个注释链接都查锚点是否在 aside 里，不能每次从头扫文件。
    const count = 8000;
    const parts = [];
    for (let n = 0; n < count; n++) parts.push(`<p>正文${n}<a href="#n${n}" id="r${n}">[${n}]</a>继续。</p><a id="p${n}"></a>`);
    parts.push('<aside>');
    for (let n = 0; n < count; n++) parts.push(`<p id="n${n}"><a href="#r${n}">[${n}]</a>注释${n}</p>`);
    parts.push('</aside>');
    EpubHtmlConverter.clearAnchorIndex();
    const started = performance.now();
    const big = withNotes(parts.join(''));
    const elapsed = performance.now() - started;
    equal((big.match(/\[\[LEGADO_READER_ACTION_V3:/g) || []).length, count, `${count} 个注释编号都换成注释标记`);
    // 改前同一用例约 15 秒（主线程卡死被系统杀掉），改后约 200ms。
    check(elapsed < 1500, `单文件 ${count} 条注释转换耗时 ${elapsed.toFixed(0)}ms`);
  }

  console.log('css backgrounds');
  {
    const bgSizes = { 'vol.jpg': [1080, 1920], 'portrait.png': [600, 800], 'paper.jpg': [1080, 1920],
      'banner.png': [1200, 200], 'tile.png': [100, 100] };
    const bgResolve = (src) => {
      const ref = new EpubImageRef();
      ref.path = src.startsWith('/') ? `/book${src}` : `/book/Text/${src}`;
      const size = bgSizes[src.split('/').pop()];
      if (size) {
        ref.width = size[0];
        ref.height = size[1];
      }
      return ref;
    };
    const bgMarker = (path, name) => ReaderImageMarker.create(path, bgSizes[name][0], bgSizes[name][1]);
    const styleOf = (html, css = '') => {
      const style = new EpubPageStyle();
      style.rootTags = EpubCssBackground.rootTags(html);
      style.rules = EpubCssBackground.parseRules(css, (url) => `/OEBPS/${url.replace(/^\.\.\//, '')}`)
        .concat(EpubCssBackground.parseRules(EpubCssBackground.styleBlocks(html), null, 1000));
      return style;
    };
    const run = (html, css = '', startId = '', endId = '') =>
      EpubHtmlConverter.convertBody(EpubHtmlConverter.bodyOf(html), bgResolve, startId, endId, null, styleOf(html, css));

    const volume = '<html><head><link rel="stylesheet" href="../Styles/a.css"/></head>' +
      '<body class="vol"><div class="v-title">少年起微末</div><p>第一册</p></body></html>';
    const css = '/* c */ body.vol { background: url(../Images/vol.jpg) no-repeat center; background-size: cover; }' +
      '@media screen { .card { background-image: url("../Images/portrait.png"); } } @font-face { src: url(x.ttf); }';
    equal(EpubCssBackground.stylesheetHrefs(volume).join(','), '../Styles/a.css', '找出链接的样式表');
    equal(run(volume, css).content, `${bgMarker('/book/OEBPS/Images/vol.jpg', 'vol.jpg')}\n\n少年起微末\n\n第一册`,
      '<body> 的背景图放在卷首页最前面，文字照常保留');
    equal(run('<html><body><div class="card"><p>崔东山</p></div></body></html>', css).content,
      `${bgMarker('/book/OEBPS/Images/portrait.png', 'portrait.png')}\n\n崔东山`, '@media 里元素的背景图放在元素开头');
    equal(run('<html><body><div style="background-image:url(&quot;portrait.png&quot;)">人物</div></body></html>').content,
      `${bgMarker('/book/Text/portrait.png', 'portrait.png')}\n\n人物`, 'style 属性里的背景图相对 XHTML 解析');
    equal(run('<html><head><style>.t{background:url(banner.png) no-repeat}</style></head><body><h1 class="t">卷一</h1></body></html>')
      .content, '卷一', '扁长的标题底纹不当插图');
    equal(run('<html><head><style>body{background:url(tile.png)}</style></head><body><p>短</p></body></html>').content,
      '短', '小图不当插图');
    equal(run('<html><head><style>body{background-image:url(paper.jpg);background-repeat:repeat-y}</style></head><body><p>短</p></body></html>')
      .content, '短', '写明平铺的背景是纸纹，不当插图');
    equal(run(`<html><head><style>body{background:url(paper.jpg) no-repeat}</style></head><body><p>${'正文'.repeat(500)}</p></body></html>`)
      .content, '正文'.repeat(500), '文字多的正文页不放背景图');
    equal(run('<html><head><style>.a{background:url(vol.jpg) no-repeat} div.a{background:none}</style></head><body><div class="a">字</div></body></html>')
      .content, '字', '特异度更高的规则把背景去掉');
    equal(run('<html><head><style>.a{background:url(vol.jpg)}</style></head><body><div class="a"><img src="vol.jpg"/></div></body></html>')
      .content, bgMarker('/book/Text/vol.jpg', 'vol.jpg'), '同一张图已有 <img> 时不重复');
    equal(run('<html><head><style>p:hover{background:url(vol.jpg)} .x p{background:url(portrait.png) no-repeat}</style></head><body><p>字</p></body></html>')
      .content, `${bgMarker('/book/Text/portrait.png', 'portrait.png')}\n\n字`, '伪类规则忽略，祖先选择器按最后一段匹配');
    const unsized = EpubHtmlConverter.convertBody('<p>字</p>', (src) => { const r = new EpubImageRef(); r.path = `/u/${src}`; return r; },
      '', '', null, styleOf('<html><body style="background:url(big.jpg)"></body></html>'));
    equal(unsized.content, '字', '尺寸未知的背景图先不放进正文');
    equal(unsized.backgroundPaths.join(','), '/u/big.jpg', '尺寸未知的背景图记下来等读出尺寸');
    const split = '<html><body class="vol"><h2 id="a">一</h2><p>甲</p><h2 id="b">二</h2><p>乙</p></body></html>';
    check(run(split, css, 'a', 'b').content.startsWith(ReaderImageMarker.PREFIX), '文件第一段带 <body> 背景');
    equal(run(split, css, 'b').content, '二\n\n乙', '同一文件后面切出的章节不再带 <body> 背景');
    equal(EpubHtmlConverter.convert('<html><body style="background:url(cover.jpg)"><p>x</p></body></html>', resolve).content,
      'x', '不给样式上下文时行为不变');
  }

  console.log('original layout');
  {
    const piece = new EpubOriginalPiece();
    piece.path = 'OEBPS/Text/ch1.xhtml';
    piece.html = '<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml" lang="zh"><head><title>x</title>' +
      '<link rel="stylesheet" href="../Styles/main.css"/><link rel="alternate stylesheet" href="../Styles/alt.css"/>' +
      '<style>p{background:url(../Images/bg.png)}</style><script src="a.js"></script></head>' +
      '<body class="c1"><h1 id="t">标题</h1><p>正文<a href="#fn1">1</a><a id="p2"/>后文<img src="../Images/a.jpg"/></p>' +
      '<div style="background-image:url(\'../Images/b.png\')" onclick="x()">x</div><a href="http://e.com">外</a>' +
      '<a href="/OEBPS/x.xhtml">根</a><script>alert(1)</script><p id="end">尾</p></body></html>';
    const segment = new EpubChapterSegment();
    segment.path = piece.path;
    segment.endId = 'end';
    const html = EpubOriginalDocument.build([piece], [segment], EpubOriginalScript.injection(new EpubOriginalLayoutOptions()),
      '第一章');
    const origin = EpubOriginalDocument.ORIGIN;
    check(html.includes(`<link rel="stylesheet" href="${origin}/OEBPS/Styles/main.css">`), '样式表地址改成虚拟站点的绝对地址');
    check(!html.includes('alt.css'), '备用样式表不引入');
    check(html.includes(`url(${origin}/OEBPS/Images/bg.png)`) && html.includes(`url('${origin}/OEBPS/Images/b.png')`),
      '<style> 与内联样式里的 url() 都改写');
    check(html.includes(`href="${origin}/OEBPS/Text/ch1.xhtml#fn1"`), '本文件锚点链接带上文件路径，点开时能找到目标');
    check(html.includes(`href="${origin}/OEBPS/x.xhtml"`) && html.includes('href="http://e.com"'), '根路径改写，外部链接不动');
    check(html.includes('<a id="p2"></a>后文'), '非空元素的自闭合写法改成成对标签');
    check(!/alert\(1\)|a\.js|onclick/.test(html), '书里的脚本与事件属性都去掉');
    check(html.includes('<body class="c1">') && html.includes('lang="zh"') && !html.includes('id="end"'),
      '保留 html/body 属性，按锚点只取本章片段');
    equal(EpubOriginalDocument.pathOf(`${origin}/OEBPS/Text/ch%201.xhtml#fn1`), 'OEBPS/Text/ch 1.xhtml', '虚拟地址还原路径');
    equal(EpubOriginalDocument.pathOf(`${origin}/../secret`), '', '越出解压目录的地址不放行');
    equal(EpubOriginalDocument.pathOf('https://example.com/a.css'), '', '其它站点不放行');
    check(EpubOriginalDocument.isChapterUrl(EpubOriginalDocument.chapterUrl(3, 7)), '章节文档地址可识别');
    check(EpubOriginalDocument.isScript('OEBPS/js/a.js'), '脚本文件识别为不放行');
    let scriptOk = true;
    try {
      new Function(EpubOriginalScript.injection(new EpubOriginalLayoutOptions()).script);
    } catch (error) {
      scriptOk = false;
      console.error(error);
    }
    check(scriptOk, '注入脚本语法正确');
    // 字体：只换正文时样式只认脚本标的 data-legado-font；全部文字时覆盖 body 里所有元素；系统宋体没有字体文件时退到通用 serif。
    const bodyFont = new EpubOriginalLayoutOptions();
    bodyFont.readerFont = 'serif';
    const bodyFontStyle = EpubOriginalScript.style(bodyFont);
    const allFont = new EpubOriginalLayoutOptions();
    allFont.readerFont = 'https://epub.legado.local/__legado_reader_font/a.ttf';
    allFont.readerFontBodyOnly = false;
    const allFontStyle = EpubOriginalScript.style(allFont);
    check(bodyFontStyle.includes('[data-legado-font]{font-family:serif!important;}') && !bodyFontStyle.includes('body,body *{font-family') &&
      !bodyFontStyle.includes('@font-face') && /"fontBody":true/.test(EpubOriginalScript.injection(bodyFont).script),
      '字体：只换正文时样式只认标记、脚本开启正文标记');
    check(allFontStyle.includes('@font-face{font-family:"LegadoReaderFont"') &&
      allFontStyle.includes('body,body *{font-family:"LegadoReaderFont",sans-serif!important;}') &&
      /"fontBody":false/.test(EpubOriginalScript.injection(allFont).script), '字体：全部文字时覆盖所有元素、不做正文标记');
    const tricky = new EpubOriginalLayoutOptions();
    tricky.target.kind = 'spot';
    tricky.target.snippet = '$&</script>';
    const trickyScript = EpubOriginalScript.injection(tricky).script;
    check(!trickyScript.includes('</script>') && trickyScript.includes('$&'), '定位文字里的 </script> 与 $& 不破坏脚本');
    const baseScript = EpubOriginalScript.injection(new EpubOriginalLayoutOptions()).script;
    check(/speechInfo: speechInfo, ttsMark: ttsMark, ttsClear: ttsClear/.test(baseScript), '朗读取字、高亮与清除接口挂在 __legado 上');
    // 多看画廊：脚本识别 duokan-image-gallery 并向原生层报 gallery()；翻页模式下格子里的图让出说明与小点的高度。
    check(EpubOriginalScript.HOST_METHODS.includes('gallery') && /host\.gallery\(json\)/.test(baseScript) &&
      baseScript.includes("'.duokan-image-gallery'"), '多看画廊：脚本改造画廊并经 gallery() 回报');
    const pagedStyle = EpubOriginalScript.style(new EpubOriginalLayoutOptions());
    const scrollOptions = new EpubOriginalLayoutOptions();
    scrollOptions.paged = false;
    const scrollStyle = EpubOriginalScript.style(scrollOptions);
    check(pagedStyle.includes('overflow:clip!important;overflow-clip-margin:32px') &&
      pagedStyle.includes('grid-area:1/1!important') &&
      pagedStyle.includes('.legado-gallery-track img,.legado-gallery-track svg,.legado-gallery-track video{max-height:calc(100vh - 48px - 7em)'),
      '多看画廊：翻页模式各卡叠在同一格、裁在页边内并限制图高');
    check(scrollStyle.includes('.legado-gallery-track{display:grid') && !scrollStyle.includes('- 7em'),
      '多看画廊：滚动模式同样叠放、不限高');

    // 多看全屏页、“~slim”图、内置字体名与出血。
    equal(EpubDuokanExtensions.opfPath('<container><rootfiles><rootfile full-path="OEBPS/content.opf" ' +
      'media-type="application/oebps-package+xml"/></rootfiles></container>'), 'OEBPS/content.opf', '多看：container 找到 OPF');
    const duokanPackage = EpubDuokanExtensions.parsePackage('<package><manifest>' +
      '<item id="cover.xhtml" href="Text/cover.xhtml" media-type="application/xhtml+xml"/>' +
      '<item id="c1" href="Text/c%201.xhtml" media-type="application/xhtml+xml"/>' +
      '<item id="img" href="Images/cover.jpg" media-type="image/jpeg"/>' +
      '<item id="slim" href="Images/cover~slim.jpg" media-type="image/jpeg"/>' +
      '<item id="lone" href="Images/lone~slim.jpg" media-type="image/jpeg"/>' +
      '</manifest><spine><itemref idref="cover.xhtml" properties="duokan-page-fullscreen"/>' +
      '<itemref idref="c1"/></spine></package>', 'OEBPS/content.opf');
    equal(duokanPackage.fullscreen.join('|'), 'OEBPS/Text/cover.xhtml', '多看：spine 全屏页按 OPF 目录解析');
    equal(`${duokanPackage.slimFrom.join('|')}>${duokanPackage.slimTo.join('|')}`,
      'OEBPS/Images/cover.jpg>OEBPS/Images/cover~slim.jpg', '多看：~slim 图只认有原图的');
    const dkCss = EpubDuokanExtensions.rewriteCss('body{font-family:"DK-SONGTI","st",sans-serif;}' +
      'h1{font-family:DK-HEITI;}@font-face{font-family:"zw";src:local("DK-SONGTI"),url(../Fonts/zw.ttf);}' +
      '.k{font-family:\'DK-KAITI\';}.x{font-family:"DK-UNKNOWN";}.f{src:url(../Fonts/DK-SONGTI.ttf);}' +
      'div.logo{margin:0;duokan-bleed: lefttopright;}');
    check(dkCss.includes('font-family:"Noto Serif CJK SC","Noto Serif SC","Source Han Serif SC","st",sans-serif'),
      '多看：DK-SONGTI 换成系统宋体，书里后面的字体仍作后备');
    check(dkCss.includes('h1{font-family:"HarmonyOS Sans SC"'), '多看：不带引号的 DK-HEITI 换成黑体');
    check(dkCss.includes('src:local("Noto Serif CJK SC"),local("Noto Serif SC"),local("Source Han Serif SC"),url('),
      '多看：@font-face 里的 local("DK-SONGTI") 也换');
    check(dkCss.includes('.k{font-family:"Noto Serif CJK SC"'), '多看：楷体没有系统字体，退用宋体');
    check(dkCss.includes('"DK-UNKNOWN"') && dkCss.includes('url(../Fonts/DK-SONGTI.ttf)'), '多看：不认识的名字与文件路径不动');
    check(dkCss.includes('div.logo{margin:0;--legado-bleed: lefttopright;}'), '多看：duokan-bleed 改写成 --legado-bleed');
    const ownFace = EpubDuokanExtensions.rewriteCss('@font-face{font-family:"DK-SONGTI";src:url(a.ttf);}p{font-family:"DK-SONGTI";}');
    check(!ownFace.includes('Noto'), '多看：书自己定义了同名字体就不换');
    check(EpubOriginalDocument.build([piece], [segment], EpubOriginalScript.injection(new EpubOriginalLayoutOptions()), 'x')
      .includes('@property --legado-bleed{syntax:"*";inherits:false;}'), '多看：出血自定义属性登记为不继承');
    const fullscreenOptions = new EpubOriginalLayoutOptions();
    fullscreenOptions.fullscreen = true;
    fullscreenOptions.slimFrom = ['https://epub.legado.local/OEBPS/Images/cover.jpg'];
    fullscreenOptions.slimTo = ['https://epub.legado.local/OEBPS/Images/cover~slim.jpg'];
    const fullscreenScript = EpubOriginalScript.injection(fullscreenOptions).script;
    check(fullscreenScript.includes('"fullscreen":true') && fullscreenScript.includes('cover~slim.jpg'),
      '多看：全屏页与 ~slim 对照传进脚本');
    // 书里的音频、视频：多看音频的封面图地址改写，不自动播放、不预取；脚本把卡片点按交给原生层。
    const mediaPiece = new EpubOriginalPiece();
    mediaPiece.path = 'OEBPS/Text/m.xhtml';
    mediaPiece.html = '<html><body><input placeholder="写点什么"/>' +
      '<audio placeholder="../Images/ZJ.webp" activestate="../Images/ZJ2.webp" class="duokan-audio" title="少年无恙" ' +
      'autoplay="autoplay" preload="auto"><source src="../Audio/SN.mp3" type="audio/mpeg"/></audio>' +
      '<video class="duokan-video" poster="../Images/FM.webp" autoplay><source src="../Video/v.mp4" type="video/mp4"/></video>' +
      '</body></html>';
    const mediaSegment = new EpubChapterSegment();
    mediaSegment.path = mediaPiece.path;
    const mediaOptions = new EpubOriginalLayoutOptions();
    mediaOptions.mediaSrc = `${origin}/OEBPS/Audio/SN.mp3`;
    mediaOptions.mediaState = 'paused';
    const mediaHtml = EpubOriginalDocument.build([mediaPiece], [mediaSegment], EpubOriginalScript.injection(mediaOptions), 'm');
    check(mediaHtml.includes(`placeholder="${origin}/OEBPS/Images/ZJ.webp"`) &&
      mediaHtml.includes(`activestate="${origin}/OEBPS/Images/ZJ2.webp"`) && mediaHtml.includes('placeholder="写点什么"'),
      '音频：placeholder / activestate 只在 <audio> 上按地址改写');
    check(mediaHtml.includes('<audio preload="none" placeholder=') &&
      mediaHtml.includes('<video preload="none" class="duokan-video"') && !/<(?:audio|video)\b[^>]*(?:autoplay|preload="auto")/.test(mediaHtml),
      '音频视频：去掉自动播放，不预取');
    check(mediaHtml.includes(`<source src="${origin}/OEBPS/Audio/SN.mp3"`) && mediaHtml.includes(`poster="${origin}/OEBPS/Images/FM.webp"`),
      '音频视频：source 与海报地址改写');
    check(mediaHtml.includes('"mediaState":"paused"') && mediaHtml.includes('host.media(') &&
      mediaHtml.includes('audio{display:none!important;}') && mediaHtml.includes('content:"\\266A"'),
      '音频：脚本放卡片、点按交给原生层，载入时带上播放状态');
    check(EpubOriginalScript.HOST_METHODS.includes('media'), '音频：宿主方法登记 media');
    equal(convert('<div><img src="cover.jpg"/></div><audio placeholder="cover.jpg" title="曲"><source src="a.mp3"/></audio>' +
      '<p>词</p><video poster="cover.jpg"><source src="v.mp4"/></video><audio><source src="b.mp3"/></audio>').content,
    `${marker('cover.jpg')}\n\n${marker('cover.jpg')}\n\n词\n\n${marker('cover.jpg')}`,
    '应用排版：音频封面图与视频海报当插图，没有封面的音频不留东西');
    equal(EpubOriginalScript.ttsMarkColor('#0A59F7', false), 'rgba(10,89,247,0.3)', '朗读高亮色：#RRGGBB 浅色');
    equal(EpubOriginalScript.ttsMarkColor('#FF3D7BFF', true), 'rgba(61,123,255,0.42)', '朗读高亮色：#AARRGGBB 去掉透明度');
    check(EpubOriginalScript.ttsMarkColor('bogus', false).startsWith('rgba('), '朗读高亮色：无法解析时用默认色');

    // 夜间图片：深色时各模式给插图的滤镜，以及自动模式的判断。
    const nightStyle = (mode) => {
      const options = new EpubOriginalLayoutOptions();
      options.forceDark = true;
      options.nightImage = mode;
      return EpubOriginalScript.injection(options);
    };
    check(nightStyle('original').style.includes('img,video,canvas,svg image') &&
      nightStyle('original').style.includes('invert(1) hue-rotate(180deg)!important'), '夜间图片保持原色：插图反回来');
    check(nightStyle('dim').style.includes('brightness(0.8) invert(1)'), '夜间图片调暗：先压暗再反回来');
    check(!nightStyle('invert').style.includes('invert(1)'), '夜间图片反色：插图不再反回来');
    const autoInjection = nightStyle('auto');
    check(autoInjection.style.includes('[data-legado-night="invert"]{filter:none') &&
      autoInjection.script.includes('"auto":true'), '夜间图片自动：默认调暗、标记为反色的不加滤镜，脚本开启判断');
    check(!nightStyle('bogus').style.includes('brightness('), '未知取值按保持原色处理');
    check(nightStyle('original').style.includes('[data-legado-media]{filter:invert(1)') &&
      nightStyle('original').style.includes(') :is(img,video,canvas') &&
      nightStyle('original').script.includes('"mark":true') && !nightStyle('invert').script.includes('"mark":true'),
    '夜间图片：SVG 插图外层与样式表背景图由脚本标记后套滤镜，外层套过的里面不再叠，反色模式不标记');
    check(nightStyle('dim').style.includes('.legado-body-bg{filter:brightness(0.8)!important;}') &&
      !nightStyle('original').style.includes('.legado-body-bg{filter') &&
      nightStyle('auto').style.includes('.legado-body-bg[data-legado-night="invert"]{filter:invert(.92)') &&
      nightStyle('original').style.includes('[style*="background-image"]:not(body)'),
    '夜间图片：<body> 背景图挪到整页反色之外的一层，按设置直接加滤镜，body 本身不套插图滤镜');
    const lightOptions = new EpubOriginalLayoutOptions();
    lightOptions.nightImage = 'invert';
    check(!EpubOriginalScript.injection(lightOptions).style.includes('invert('), '浅色时不加任何反色样式');
    let autoScriptOk = true;
    try {
      new Function(autoInjection.script);
    } catch (error) {
      autoScriptOk = false;
      console.error(error);
    }
    check(autoScriptOk, '自动模式注入脚本语法正确');
    const pixels = (count, rgba) => {
      const data = new Uint8Array(count * 4);
      for (let i = 0; i < count; i++) data.set(rgba(i), i * 4);
      return data;
    };
    check(ReaderNightImage.shouldInvert(pixels(400, (i) => i % 10 === 0 ? [20, 20, 20, 255] : [250, 250, 250, 255])),
      '白底黑线的图判为反色');
    check(!ReaderNightImage.shouldInvert(pixels(400, (i) => [40 + (i % 120), 90, 160 - (i % 80), 255])),
      '深色彩色照片不反色');
    check(!ReaderNightImage.shouldInvert(pixels(400, (i) => i % 3 === 0 ? [230, 60, 60, 255] : [245, 245, 245, 255])),
      '浅底但大面积彩色的插画不反色');
    check(ReaderNightImage.shouldInvert(pixels(400, (i) => i % 8 === 0 ? [0, 0, 0, 255] : [0, 0, 0, 0])),
      '透明底黑线稿按白底合成后判为反色');
    const invert = ReaderNightImage.invertMatrix();
    const apply = (rgb) => [0, 1, 2].map((row) => Math.max(0, Math.min(1,
      invert[row * 5] * rgb[0] + invert[row * 5 + 1] * rgb[1] + invert[row * 5 + 2] * rgb[2] + invert[row * 5 + 4])));
    check(apply([1, 1, 1]).every((v) => Math.abs(v - 0.08) < 0.01) && apply([0, 0, 0]).every((v) => Math.abs(v - 0.92) < 0.01),
      '反色矩阵：白变深灰、黑变浅灰');
    const red = apply([0.9, 0.1, 0.1]);
    check(red[0] > red[1] && red[0] > red[2], '反色矩阵保留色相（红仍偏红）');

    const content = `标题\n\n正文${ReaderActionMarker.create('1', 'legado-epub-note:a#b')}后文¹ 很长的一段内容在这里继续写下去，` +
      '一直写到足够长的位置。';
    const spot = EpubOriginalPosition.spotAt(content, content.indexOf('后文'));
    check(spot.snippet.startsWith('后文1很长'), '普通阅读器偏移换成紧凑文字片段（上标统一成数字、去掉空白）');
    equal(EpubOriginalPosition.offsetFor(content, spot), content.indexOf('后文'), '片段换回同一个偏移');
    const webSpot = new EpubOriginalSpot();
    webSpot.snippet = '很长的一段内容在这里继续写下去';
    webSpot.fraction = 0.5;
    equal(EpubOriginalPosition.offsetFor(content, webSpot), content.indexOf('很长'), '网页回报的片段找到普通正文里的位置');
    const missing = new EpubOriginalSpot();
    missing.snippet = '完全不存在的文字片段';
    missing.fraction = 1;
    check(EpubOriginalPosition.offsetFor(content, missing) > content.indexOf('很长'), '找不到片段时按比例定位');
  }

  // 单文件上千章：按锚点切章不再随章数平方增长
  {
    const count = 3000;
    const parts = [];
    const entries = [];
    for (let n = 1; n <= count; n++) {
      parts.push(`<h2 id="c${n}">第${n}章</h2><p>${'正文'.repeat(40)}</p>`);
      entries.push(toc('/big.xhtml', `c${n}`, `第${n}章`));
    }
    const started = performance.now();
    const planned = plan([{ path: '/big.xhtml', body: parts.join('') }], entries);
    const elapsed = performance.now() - started;
    equal(planned.chapters.length, count, '单文件 3000 个目录锚点切成 3000 章');
    equal(planned.chapters[count - 1].title, `第${count}章`, '最后一章标题正确');
    // 改前同一用例约 1.4 秒（每切一章都从头正则扫描整个文件），改后约 50ms。
    check(elapsed < 800, `单文件 3000 章切章耗时 ${elapsed.toFixed(0)}ms`);
  }
} finally {
  cleanup();
}

console.log(failures === 0 ? '\nALL CHECKS PASSED' : `\n${failures} CHECK(S) FAILED`);
process.exit(failures === 0 ? 0 : 1);
