import taskpool from '@ohos.taskpool';
import {
  buildGenericCatalogLinks,
  extractGenericReadableContent,
  GENERIC_FALLBACK_BUDGET_MS
} from '../book/GenericHtmlFallback';

/** 目录兜底：后台线程里从目录页猜章节链接，回传 JSON 数组 [{title, url}]。 */
@Concurrent
function buildGenericCatalogLinksInTask(body: string, baseUrl: string, bookKey: string, budgetMs: number): string {
  return JSON.stringify(buildGenericCatalogLinks(body, baseUrl, bookKey, Date.now() + budgetMs));
}

/** 正文兜底：后台线程里从正文页猜正文。 */
@Concurrent
function extractGenericReadableContentInTask(body: string, budgetMs: number): string {
  return extractGenericReadableContent(body, Date.now() + budgetMs);
}

/**
 * 书源规则取不到目录或正文时的网页结构兜底，应用启动时注入给 WebBookService。
 * 网页可能有一两兆，放在主线程上会卡住界面（曾经卡死六秒以上）。
 */
export class GenericHtmlFallbackTask {
  static async catalogLinks(body: string, baseUrl: string, bookKey: string): Promise<Record<string, string>[]> {
    const json = await taskpool.execute(buildGenericCatalogLinksInTask, body, baseUrl, bookKey,
      GENERIC_FALLBACK_BUDGET_MS) as string;
    return JSON.parse(json || '[]') as Record<string, string>[];
  }

  static async readableContent(body: string): Promise<string> {
    const value = await taskpool.execute(extractGenericReadableContentInTask, body, GENERIC_FALLBACK_BUDGET_MS);
    return typeof value === 'string' ? value : '';
  }
}
