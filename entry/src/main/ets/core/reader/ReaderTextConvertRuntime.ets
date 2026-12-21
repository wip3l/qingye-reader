import { common } from '@kit.AbilityKit';
import { util } from '@kit.ArkTS';
import { ComicChineseDictionary, TextTranslator } from '@legado/aiengine';
import { CooperativeScheduler } from '@legado/sourceengine';
import { ReaderNativeCompute } from './ReaderNativeCompute';
import { ReaderTextConvert, ReaderTextConverter } from './ReaderTextConvert';

/** 原生字典（libreader_native.so）：同步转换给短文本用，整章走 t2sConvertParts 在原生后台线程转。 */
class ReaderNativeTextConverter implements ReaderTextConverter {
  readonly handle: number;

  constructor(handle: number) {
    this.handle = handle;
  }

  convertSameLength(text: string): string {
    return ReaderNativeCompute.t2sConvert(this.handle, text);
  }
}

/**
 * 小说繁→简的进程内入口。字典与 aiengine 的 ComicChineseDictionary 同一份 OpenCC 数据（漫画文字层另用它）；
 * 小说繁→简是本地字典转换，不走 AI 授权。
 *
 * 优先用原生字典：整章转换在原生后台线程做，主线程只切片段、拼结果；结果与 ArkTS 字典逐字一致
 * （scripts/reader-native-parity-check.mjs）。原生不可用或出错时退回 ArkTS 字典，在主线程分片转换。
 */
export class ReaderTextConvertRuntime {
  private static converter: ReaderTextConverter | null = null;
  private static loading: Promise<ReaderTextConverter> | null = null;
  /** 调试包影子比对用的 ArkTS 字典。 */
  private static shadowDictionary: ComicChineseDictionary | null = null;
  /** 连续转换超过这么久就让出一次主线程（只在 ArkTS 字典上分片转换时用）。 */
  private static readonly SLICE_MS: number = 8;

  /** 已加载的字典；没加载时同步调用方（章节标题）先显示原文，加载后由宿主刷新。 */
  static ready(): ReaderTextConverter | null {
    return ReaderTextConvertRuntime.converter;
  }

  static async load(context: common.Context): Promise<ReaderTextConverter> {
    if (ReaderTextConvertRuntime.converter) return ReaderTextConvertRuntime.converter;
    if (!ReaderTextConvertRuntime.loading) {
      ReaderTextConvertRuntime.loading = ReaderTextConvertRuntime.create(context).catch((error: Error) => {
        ReaderTextConvertRuntime.loading = null;
        throw error;
      });
    }
    const converter = await ReaderTextConvertRuntime.loading;
    ReaderTextConvertRuntime.converter = converter;
    return converter;
  }

  private static async create(context: common.Context): Promise<ReaderTextConverter> {
    if (ReaderNativeCompute.available()) {
      try {
        const characters = await context.resourceManager.getRawFileContent('opencc/TSCharacters.txt');
        const phrases = await context.resourceManager.getRawFileContent('opencc/TSPhrases.txt');
        // 与 TextTranslator 读字典的解码方式相同，两边拿到的是同样的字符串。
        const handle = ReaderNativeCompute.t2sCreate(
          util.TextDecoder.create('utf-8').decodeWithStream(characters, { stream: false }),
          util.TextDecoder.create('utf-8').decodeWithStream(phrases, { stream: false }));
        if (ReaderNativeCompute.shadow) {
          ReaderTextConvertRuntime.shadowDictionary = await TextTranslator.dictionary(context);
        }
        return new ReaderNativeTextConverter(handle);
      } catch (error) {
        console.warn('[ReaderTextConvert] native dictionary unavailable, using ArkTS:', error);
      }
    }
    return await TextTranslator.dictionary(context);
  }

  static async convert(context: common.Context, text: string): Promise<string> {
    if (!text) return text;
    const converter = await ReaderTextConvertRuntime.load(context);
    const parts = ReaderTextConvert.chunks(text);
    if (converter instanceof ReaderNativeTextConverter) {
      const indexes: number[] = [];
      const inputs: string[] = [];
      for (let index = 0; index < parts.length; index++) {
        if (ReaderTextConvert.isMarker(parts[index])) continue;
        indexes.push(index);
        inputs.push(parts[index]);
      }
      const startedAt = Date.now();
      try {
        const outputs = await ReaderNativeCompute.t2sConvertParts(converter.handle, inputs);
        if (outputs.length === inputs.length) {
          for (let k = 0; k < outputs.length; k++) parts[indexes[k]] = outputs[k];
          const result = parts.join('');
          ReaderTextConvertRuntime.shadowCompare(text, result, Date.now() - startedAt);
          return result;
        }
        console.warn('[ReaderTextConvert] native conversion returned a wrong part count, converting here');
      } catch (error) {
        console.warn('[ReaderTextConvert] native conversion failed, converting here:', error);
      }
    }
    let sliceStart = Date.now();
    for (let index = 0; index < parts.length; index++) {
      if (ReaderTextConvert.isMarker(parts[index])) continue;
      parts[index] = converter.convertSameLength(parts[index]);
      if (index < parts.length - 1 && Date.now() - sliceStart >= ReaderTextConvertRuntime.SLICE_MS) {
        await CooperativeScheduler.yieldToEventLoop();
        sliceStart = Date.now();
      }
    }
    return parts.join('');
  }

  /** 同步转换短文本（章节标题、查找摘录所在的章）；字典未就绪时原样返回。 */
  static convertNow(text: string): string {
    const converter = ReaderTextConvertRuntime.converter;
    return converter && text ? ReaderTextConvert.convert(converter, text) : text;
  }

  private static shadowCompare(source: string, nativeResult: string, nativeMs: number): void {
    const dictionary = ReaderTextConvertRuntime.shadowDictionary;
    if (!ReaderNativeCompute.shadow || !dictionary) return;
    const startedAt = Date.now();
    const expected = ReaderTextConvert.convert(dictionary, source);
    const arkTsMs = Date.now() - startedAt;
    let at = -1;
    if (expected !== nativeResult) {
      const limit = Math.min(expected.length, nativeResult.length);
      at = limit;
      for (let i = 0; i < limit; i++) {
        if (expected.charCodeAt(i) !== nativeResult.charCodeAt(i)) {
          at = i;
          break;
        }
      }
    }
    ReaderNativeCompute.report('t2s', at < 0, nativeMs, arkTsMs,
      `chars=${source.length}${at >= 0 ? ` firstDiff=${at}` : ''}`);
  }
}
