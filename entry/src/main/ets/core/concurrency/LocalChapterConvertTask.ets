import taskpool from '@ohos.taskpool';
import { ChapterWordCounts } from '../book/ChapterWordCounts';
import { LocalChapterContentLoader, LocalHtmlFileCache } from '../book/LocalChapterContentLoader';

/** 一批本地书章节的正文与字数，下标与传入的章节一一对应；转换失败的章节正文为空串。 */
export class LocalChapterConvertResult {
  contents: string[] = [];
  chars: number[] = [];
}

/** 后台线程里按章节变量转换本地 EPUB/MOBI 正文并数字数，同步读文件。 */
@Concurrent
async function convertLocalChaptersInTask(extractRoot: string, variables: string[],
  resourceUrls: string[]): Promise<string> {
  // 并发函数里只能用导入的和局部的变量，结果不能用本文件里定义的类，拼成同样字段的对象。
  const contents: string[] = [];
  const chars: number[] = [];
  const files = new LocalHtmlFileCache();
  for (let i = 0; i < variables.length; i++) {
    let content = '';
    try {
      content = await LocalChapterContentLoader.loadSegments(extractRoot, variables[i], resourceUrls[i], true, files);
    } catch (error) {
      console.warn('[LocalChapterConvertTask] convert failed:', resourceUrls[i], error);
    }
    contents.push(content);
    chars.push(ChapterWordCounts.count(content));
  }
  const result: Record<string, Object> = {};
  result['contents'] = contents;
  result['chars'] = chars;
  return JSON.stringify(result);
}

export class LocalChapterConvertTask {
  /**
   * 默认低优先级执行，不和阅读页的排版、图片解码抢线程；线程池出故障时抛出，由调用方决定是否放弃。
   * 阅读页正等着的章节用高优先级（见 convertForReader）。
   */
  static async convert(extractRoot: string, variables: string[], resourceUrls: string[],
    priority: taskpool.Priority = taskpool.Priority.LOW): Promise<LocalChapterConvertResult> {
    const task = new taskpool.Task(convertLocalChaptersInTask, extractRoot, variables, resourceUrls);
    const value = await taskpool.execute(task, priority);
    if (typeof value !== 'string' || !value) throw new Error('本地书正文转换没有结果');
    return JSON.parse(value) as Object as LocalChapterConvertResult;
  }

  /** 阅读页打开或预读的一章：后台线程高优先级转换，主线程只等结果。 */
  static async convertForReader(extractRoot: string, variable: string, resourceUrl: string): Promise<string> {
    const result = await LocalChapterConvertTask.convert(extractRoot, [variable], [resourceUrl],
      taskpool.Priority.HIGH);
    return result.contents.length > 0 ? (result.contents[0] || '') : '';
  }
}

// 模块加载时登记给 LocalChapterContentLoader.load（它在 .ts 里，不能反过来导入这里）。
LocalChapterContentLoader.foregroundConverter = (extractRoot: string, variable: string,
  resourceUrl: string): Promise<string> => LocalChapterConvertTask.convertForReader(extractRoot, variable, resourceUrl);
