import { HttpClient, HttpRequest, HttpResponse } from '@legado/sourceengine';
import { OpdsServerConfig } from './OpdsModels';
import { OpdsError } from './OpdsError';
import { OpdsSecretStore } from './OpdsSecretStore';
import { OpdsSettingsStore } from './OpdsSettingsStore';
import {
  BookOrbitTokens,
  bookOrbitLoginBody,
  bookOrbitLoginFailure,
  bookOrbitLoginOptionsUrl,
  bookOrbitLoginUrl,
  bookOrbitLogoutUrl,
  bookOrbitPasswordLoginEnabled,
  bookOrbitRefreshBody,
  bookOrbitRefreshUrl,
  bookOrbitTokensFromResponse,
  bookOrbitTokensFromSecret,
  bookOrbitTokensToSecret
} from './BookOrbitWeb';

/**
 * 一个用网页账号登录的 BookOrbit 书库的登录状态。
 * 登录只换回两枚令牌：访问令牌随请求发，几分钟到十几分钟就过期；续期令牌用来换新的访问令牌，
 * 每换一次自己也换新（旧的随即作废），所以换到手要立刻落盘，同一时刻也只能有一个续期请求。
 * 密码只在登录那一下用，不保存。续期令牌失效（太久没用、在网页端被下线、改了密码）就是“登录已过期”。
 */
export class BookOrbitSession {
  private static readonly EXPIRED_MESSAGE: string = '登录已过期，请回到书库列表重新登录';
  private static readonly sessions: Map<string, BookOrbitSession> = new Map();
  private static readonly http: HttpClient = new HttpClient(20000);

  private readonly serverId: string;
  private readonly baseUrl: string;
  private tokens: BookOrbitTokens | null;
  private renewing: Promise<string> | null = null;

  private constructor(serverId: string, baseUrl: string, tokens: BookOrbitTokens | null) {
    this.serverId = serverId;
    this.baseUrl = baseUrl;
    this.tokens = tokens;
  }

  /**
   * 用账号密码登录，返回令牌。不落盘：书库保存成功后由调用方交给 adopt。
   * 错误抛 OpdsError：auth（账号密码不对、被锁、站点不让用密码登录）、not-found（地址上没有 BookOrbit）、
   * certificate、network。
   */
  static async login(site: string, username: string, password: string, deviceLabel: string): Promise<BookOrbitTokens> {
    // 先问登录选项：站点关了密码登录（只留单点登录）时直接说明，不拿密码去白试一次。
    // 旧版本没有这个接口，问不到就照常登录。
    const options = await BookOrbitSession.http.execute(BookOrbitSession.jsonRequest('GET', bookOrbitLoginOptionsUrl(site), ''));
    if (options.statusCode === 0) throw BookOrbitSession.transportError(options);
    if (options.success && !bookOrbitPasswordLoginEnabled(options.body || '')) {
      throw new OpdsError('auth', '这个站点关闭了密码登录，只能单点登录。请改用 OPDS 账号');
    }
    const response = await BookOrbitSession.http.execute(BookOrbitSession.jsonRequest('POST', bookOrbitLoginUrl(site),
      bookOrbitLoginBody(username, password, deviceLabel)));
    if (response.statusCode === 0) throw BookOrbitSession.transportError(response);
    if (!response.success) {
      const status = response.statusCode;
      throw new OpdsError(status === 401 || status === 403 ? 'auth' : (status === 404 ? 'not-found' : 'network'),
        bookOrbitLoginFailure(status, response.body || ''), status);
    }
    const tokens = bookOrbitTokensFromResponse(response.body || '');
    if (!tokens) {
      // 回了 200 却不是令牌：多半地址填到了别的网站，或是反向代理的登录页。
      throw new OpdsError('not-found', '这个地址回的不是 BookOrbit 的登录结果，请检查站点地址');
    }
    return tokens;
  }

  /** 已保存的书库的登录状态；secret 是凭据库里存的令牌。同一书库在各页面间共用一份，续期结果互相看得到。 */
  static of(server: OpdsServerConfig, secret: string): BookOrbitSession {
    let session = BookOrbitSession.sessions.get(server.id);
    if (!session || session.baseUrl !== server.baseUrl) {
      session = new BookOrbitSession(server.id, server.baseUrl, bookOrbitTokensFromSecret(secret));
      if (server.id) BookOrbitSession.sessions.set(server.id, session);
    } else if (!session.tokens) {
      session.tokens = bookOrbitTokensFromSecret(secret);
    }
    return session;
  }

  /** 登录成功、书库也保存好了：把令牌记到这个书库名下。返回要存进凭据库的文本。 */
  static adopt(server: OpdsServerConfig, tokens: BookOrbitTokens): string {
    BookOrbitSession.sessions.set(server.id, new BookOrbitSession(server.id, server.baseUrl, tokens));
    return bookOrbitTokensToSecret(tokens);
  }

  /** 删除书库：让服务器作废这次登录（尽力而为），并忘掉内存里的令牌。 */
  static async drop(server: OpdsServerConfig, secret: string): Promise<void> {
    const session = BookOrbitSession.sessions.get(server.id);
    const tokens = (session ? session.tokens : null) || bookOrbitTokensFromSecret(secret);
    BookOrbitSession.sessions.delete(server.id);
    if (!tokens || !tokens.refreshToken) return;
    try {
      const request = BookOrbitSession.jsonRequest('POST', bookOrbitLogoutUrl(server.baseUrl),
        bookOrbitRefreshBody(tokens.refreshToken));
      if (tokens.accessToken) request.headers['Authorization'] = `Bearer ${tokens.accessToken}`;
      await BookOrbitSession.http.execute(request);
    } catch (_) {
    }
  }

  /** 手上有没有还能用（至少还能续）的登录。 */
  loggedIn(): boolean {
    return !!this.tokens && (this.tokens.accessUsable(Date.now()) || this.tokens.renewable(Date.now()));
  }

  /** 现在可用的访问令牌；快到期时先续。登录已过期抛 OpdsError('auth')。 */
  async accessToken(): Promise<string> {
    const tokens = this.tokens;
    if (!tokens) throw BookOrbitSession.expiredError();
    if (tokens.accessUsable(Date.now())) return tokens.accessToken;
    return await this.renew(tokens.accessToken);
  }

  /** 服务器不认 rejected 这枚访问令牌了：换一枚新的。别的请求已经换过时直接用它换到的。 */
  async renew(rejected: string): Promise<string> {
    const current = this.tokens;
    if (current && current.accessToken && current.accessToken !== rejected && current.accessUsable(Date.now())) {
      return current.accessToken;
    }
    if (!this.renewing) {
      this.renewing = this.renewNow();
    }
    const pending = this.renewing;
    try {
      return await pending;
    } finally {
      if (this.renewing === pending) this.renewing = null;
    }
  }

  /** 带登录状态请求一个接口（JSON）。访问令牌被拒时续一次再发。 */
  async send(method: string, url: string, body: string = '', maxBytes: number = 4 * 1024 * 1024): Promise<HttpResponse> {
    let token = await this.accessToken();
    let response = await BookOrbitSession.http.execute(BookOrbitSession.authorized(method, url, body, token, maxBytes));
    if (response.statusCode === 401) {
      token = await this.renew(token);
      response = await BookOrbitSession.http.execute(BookOrbitSession.authorized(method, url, body, token, maxBytes));
    }
    return response;
  }

  /** 接口响应不是 2xx 时换成 OpdsError 抛出；what 是这次在做的事，如“读取书库列表”。 */
  static check(response: HttpResponse, what: string): void {
    const status = response.statusCode;
    if (status >= 200 && status < 300) return;
    if (status === 0) throw BookOrbitSession.transportError(response);
    if (status === 401) throw BookOrbitSession.expiredError();
    if (status === 403) throw new OpdsError('auth', `${what}被拒绝：这个账号在 BookOrbit 里没有相应的权限`, status);
    if (status === 404) throw new OpdsError('not-found', `${what}失败：书库里找不到（404）`, status);
    if (status === 429) throw new OpdsError('network', '请求太频繁，请过一会儿再试', status);
    throw new OpdsError('network', `${what}失败（HTTP ${status}）`, status);
  }

  private async renewNow(): Promise<string> {
    const tokens = this.tokens;
    if (!tokens || !tokens.renewable(Date.now())) {
      await this.expire();
      throw BookOrbitSession.expiredError();
    }
    const response = await BookOrbitSession.http.execute(BookOrbitSession.jsonRequest('POST',
      bookOrbitRefreshUrl(this.baseUrl), bookOrbitRefreshBody(tokens.refreshToken)));
    if (response.statusCode === 401 || response.statusCode === 403) {
      await this.expire();
      throw BookOrbitSession.expiredError();
    }
    if (response.statusCode === 0) throw BookOrbitSession.transportError(response);
    if (!response.success) {
      throw new OpdsError('network', `续期登录失败（HTTP ${response.statusCode}）`, response.statusCode);
    }
    const next = bookOrbitTokensFromResponse(response.body || '', tokens);
    if (!next) throw new OpdsError('network', '续期登录时服务器返回的内容无法识别');
    this.tokens = next;
    await this.persist(next);
    return next.accessToken;
  }

  // 新令牌立刻落盘：旧的续期令牌已经作废，进程这时被杀掉的话，没存下来就只能重新登录了。
  private async persist(tokens: BookOrbitTokens): Promise<void> {
    const context = OpdsSecretStore.rememberedContext();
    if (!this.serverId || !context) return;
    try {
      await OpdsSecretStore.savePassword(context, this.serverId, bookOrbitTokensToSecret(tokens), true);
    } catch (error) {
      console.warn('[BookOrbit] 保存登录状态失败:', OpdsError.message(error as Object));
    }
  }

  private async expire(): Promise<void> {
    this.tokens = null;
    const context = OpdsSecretStore.rememberedContext();
    if (!this.serverId || !context) return;
    try {
      await OpdsSecretStore.deletePassword(context, this.serverId);
      await OpdsSettingsStore.markLoginExpired(context, this.serverId, true);
    } catch (error) {
      console.warn('[BookOrbit] 记录登录过期失败:', OpdsError.message(error as Object));
    }
  }

  private static expiredError(): OpdsError {
    return new OpdsError('auth', BookOrbitSession.EXPIRED_MESSAGE, 401);
  }

  private static transportError(response: HttpResponse): OpdsError {
    const detail = response.error || '';
    if (detail.indexOf('证书校验失败') >= 0) return new OpdsError('certificate', detail);
    return new OpdsError('network', detail || '网络连接失败');
  }

  private static authorized(method: string, url: string, body: string, token: string, maxBytes: number): HttpRequest {
    const request = BookOrbitSession.jsonRequest(method, url, body);
    request.headers['Authorization'] = `Bearer ${token}`;
    request.maxResponseBytes = maxBytes;
    return request;
  }

  // 登录、续期这类请求不能由传输层悄悄重发：续期令牌用一次就作废，重发的那次只会被拒。
  private static jsonRequest(method: string, url: string, body: string): HttpRequest {
    const request: HttpRequest = {
      url: url,
      method: method,
      headers: { 'Accept': 'application/json' },
      useCookieJar: false,
      managedRetry: true,
      maxResponseBytes: 1024 * 1024
    };
    if (body) {
      request.headers['Content-Type'] = 'application/json';
      request.body = body;
    }
    return request;
  }
}
