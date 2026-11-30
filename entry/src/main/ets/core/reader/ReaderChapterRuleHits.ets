import { ReadTextSlice } from './ReaderPageModels';
import { ReaderRuleHit, ReaderRuleMatchSpec } from './ReaderRegexRuleHits';
import { ReaderV2Document } from './ReaderV2Document';

/** 一处整章命中，起止是章节源文本里的位置。 */
export class ReaderSourceRuleHit {
  sourceStart: number = 0;
  sourceEnd: number = 0;
  ruleIndex: number = -1;
  overlay: boolean = false;
}

/**
 * 滚动阅读按页分块排版、每块单独解析，块里自己找命中时，跨块的【】和跨段对话会被块边界切断。
 * 这里存一章整章找出的命中（换成源文本位置），每块只取落在本块的部分换成块里的显示位置。
 */
export class ReaderChapterRuleHits {
  source: string = '';
  specs: ReaderRuleMatchSpec[] = [];
  hits: ReaderSourceRuleHit[] = [];

  static build(document: ReaderV2Document, hits: ReaderRuleHit[], specs: ReaderRuleMatchSpec[]): ReaderChapterRuleHits {
    const result = new ReaderChapterRuleHits();
    result.source = document.sourceText;
    result.specs = specs;
    for (const hit of hits) {
      const item = new ReaderSourceRuleHit();
      item.sourceStart = document.sourceOffsetForDisplay(hit.start);
      item.sourceEnd = document.sourceOffsetForDisplay(hit.end);
      item.ruleIndex = hit.ruleIndex;
      item.overlay = hit.overlay;
      if (item.sourceEnd > item.sourceStart) result.hits.push(item);
    }
    return result;
  }

  /** chunk 是源文本 [sourceStart, sourceStart + length) 解析出的文档；返回落在里面的命中，按起点排好。 */
  slicesFor(chunk: ReaderV2Document, sourceStart: number, length: number): ReadTextSlice[] {
    const result: ReadTextSlice[] = [];
    const sourceEnd = sourceStart + length;
    for (const hit of this.hits) {
      if (hit.sourceEnd <= sourceStart || hit.sourceStart >= sourceEnd) continue;
      const start = chunk.displayOffsetForSource(Math.max(0, hit.sourceStart - sourceStart));
      const end = chunk.displayOffsetForSource(Math.min(length, hit.sourceEnd - sourceStart));
      if (end <= start) continue;
      result.push({
        text: chunk.displayText.substring(start, end),
        start: start,
        end: end,
        highlighted: true,
        ruleIndex: hit.ruleIndex,
        overlay: hit.overlay,
        key: `regex_hit_${hit.ruleIndex}_${start}_${end}${hit.overlay ? '_o' : ''}`
      });
    }
    return result;
  }
}
