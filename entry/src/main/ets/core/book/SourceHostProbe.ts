import { BookSource, HttpClient, HttpResponse, NativeSourceService, NetworkErrorText } from '@legado/sourceengine';

/**
 * 批量校验时先看书源的站点连不连得上。死站（域名解析不了、连不上、建连就超时）走完整校验要等满请求超时再重试一次，
 * 几百个书源里有一批死站时，大部分时间都耗在这上面。同一站点只探一次，结果给这个站点的所有书源共用。
 *
 * 只把明确连不上的判为不可用：有任何 HTTP 响应（包括 404、403）、证书问题、页面读得慢、认不出的错误，都照常走完整校验。
 * 搜索地址带脚本或主机名要现算的书源不探，同样照常校验。
 */
export class SourceHostProbe {
  private static readonly CONNECT_TIMEOUT_MS: number = 5000;
  private static readonly TOTAL_TIMEOUT_MS: number = 10000;
  // 超时发生在这之前，说明卡在建连（域名解析、TCP、TLS 握手），不是页面本身慢。
  private static readonly CONNECT_PHASE_MS: number = 7000;
  private static readonly MAX_RESPONSE_BYTES: number = 64 * 1024;
  private readonly http: HttpClient;
  private readonly cancelled: () => boolean;
  private readonly results: Map<string, Promise<string>> = new Map<string, Promise<string>>();

  constructor(http: HttpClient, cancelled: () => boolean) {
    this.http = http;
    this.cancelled = cancelled;
  }

  /** 站点明确连不上时返回给读者看的原因；连得上或无法判断时返回空串。 */
  async unreachableReason(source: BookSource): Promise<string> {
    const origin = SourceHostProbe.requestOrigin(source);
    if (!origin) return '';
    let pending = this.results.get(origin);
    if (!pending) {
      pending = this.probe(origin).catch((): string => '');
      this.results.set(origin, pending);
    }
    return await pending;
  }

  /** 兼容书源搜索请求实际要连的站点（协议加主机），算不出时返回空串。 */
  static requestOrigin(source: BookSource): string {
    if (NativeSourceService.isNative(source)) return '';
    const searchUrl = (source.searchUrl || '').trim();
    // 脚本可以把整个地址改掉，探到的站点不一定是真正请求的那个。
    if (!searchUrl || /@js:|<js>|^js:/i.test(searchUrl)) return '';
    if (/^https?:\/\//i.test(searchUrl)) return SourceHostProbe.originOf(searchUrl);
    // 相对地址按书源地址补全；其他写法（模板开头、别的协议）不探。
    if (/^\/(?!\/)|^\?/.test(searchUrl)) return SourceHostProbe.originOf(source.bookSourceUrl || '');
    return '';
  }

  private static originOf(value: string): string {
    const match = /^(https?):\/\/([^/?#,\s{}<>@'"\\]+)(?=[/?#,]|$)/i.exec((value || '').trim());
    if (!match) return '';
    return `${match[1].toLowerCase()}://${match[2].toLowerCase()}`;
  }

  private async probe(origin: string): Promise<string> {
    if (this.cancelled()) return '';
    const startedAt = Date.now();
    const response: HttpResponse = await this.http.execute({
      url: `${origin}/`,
      method: 'GET',
      headers: {},
      useCookieJar: false,
      connectTimeout: SourceHostProbe.CONNECT_TIMEOUT_MS,
      readTimeout: SourceHostProbe.TOTAL_TIMEOUT_MS,
      deadlineAt: startedAt + SourceHostProbe.TOTAL_TIMEOUT_MS,
      maxResponseBytes: SourceHostProbe.MAX_RESPONSE_BYTES,
      managedRetry: true,
      cancelCheck: this.cancelled
    });
    if (this.cancelled() || response.success || response.statusCode > 0) return '';
    const error = response.error || '';
    const elapsed = Date.now() - startedAt;
    const unresolvable = /2300006|resolve\s+(the\s+)?host|could\s*n['o]?t\s+resolve|name\s+does\s+not\s+resolve/i
      .test(error);
    const refused = /2300007|could\s*n['o]?t\s+connect|connection\s+refused|failed\s+to\s+connect/i.test(error);
    const connectTimeout = /2300028|operation\s+timeout|timed?\s*out|timeout/i.test(error) &&
      elapsed < SourceHostProbe.CONNECT_PHASE_MS;
    if (!unresolvable && !refused && !connectTimeout) return '';
    const reason = NetworkErrorText.describe(error, origin) || error;
    console.info(`[SourceHostProbe] unreachable ${origin} after ${elapsed}ms: ${error}`);
    return `站点无法访问：${reason}`;
  }
}
