import { HttpClient, HttpRequest, HttpResponse, digestHashHex } from '@legado/sourceengine';
import { OpdsError } from './OpdsError';
import { bookOrbitSyncUrl } from './BookOrbitSync';

export class BookOrbitRemoteProgress {
  /** 服务器认不出这本书，或者还没有任何进度时为 false。 */
  found: boolean = false;
  /** 全书读到的比例，0..1。 */
  fraction: number = 0;
  /** 最后同步的那台设备的名字。 */
  device: string = '';
  deviceId: string = '';
}

interface KosyncProgressBody {
  percentage?: number;
  device?: string;
  device_name?: string;
  device_id?: string;
}

/**
 * BookOrbit 的阅读进度同步，走 KOReader 同步协议：按文件指纹认书，只交换全书百分比。
 * 账号是 BookOrbit「设置 › KOReader」里建的同步账号；密码按协议约定发 MD5。
 * 错误统一抛 OpdsError：auth（账号不对或同步被关）、not-found（服务器认不出这本书）、network（其余）。
 */
export class BookOrbitSyncClient {
  private readonly root: string;
  private readonly username: string;
  private readonly key: string;
  private readonly httpClient: HttpClient = new HttpClient(15000);

  constructor(baseUrl: string, username: string, password: string) {
    this.root = bookOrbitSyncUrl(baseUrl);
    this.username = (username || '').trim();
    this.key = password ? digestHashHex('MD5', password) : '';
  }

  /** 校验同步账号。 */
  async authorize(): Promise<void> {
    this.check(await this.send('GET', 'users/auth', ''), false);
  }

  async pull(document: string): Promise<BookOrbitRemoteProgress> {
    const response = await this.send('GET', `syncs/progress/${encodeURIComponent(document)}`, '');
    this.check(response, false);
    const result = new BookOrbitRemoteProgress();
    let body: KosyncProgressBody | null = null;
    try {
      body = JSON.parse(response.body || '{}') as KosyncProgressBody;
    } catch (_) {
      throw new OpdsError('network', '同步服务返回的内容无法识别');
    }
    const percentage = body ? Number(body.percentage) : NaN;
    if (!body || !Number.isFinite(percentage)) return result;
    result.found = true;
    result.fraction = Math.max(0, Math.min(1, percentage));
    result.device = String(body.device_name || body.device || '').trim();
    result.deviceId = String(body.device_id || '').trim();
    return result;
  }

  async push(document: string, fraction: number, device: string, deviceId: string): Promise<void> {
    // 不带 progress（KOReader 的文内定位串）：本应用的章节位置换不成它，服务器按百分比记。
    // 比例留到百万分之一：上千章的书一章不到千分之一，只留四位小数会偏出好几页。
    const body: Record<string, string | number> = {
      'document': document,
      'percentage': Math.round(Math.max(0, Math.min(1, fraction)) * 1000000) / 1000000,
      'device': device,
      'device_id': deviceId
    };
    this.check(await this.send('PUT', 'syncs/progress', JSON.stringify(body)), true);
  }

  private async send(method: string, path: string, body: string): Promise<HttpResponse> {
    if (!this.root || !this.username || !this.key) {
      throw new OpdsError('auth', '还没有填写同步账号');
    }
    const request: HttpRequest = {
      url: `${this.root}/${path}`,
      method: method,
      headers: {
        'Accept': 'application/vnd.koreader.v1+json, application/json',
        'x-auth-user': this.username,
        'x-auth-key': this.key
      },
      useCookieJar: false,
      maxResponseBytes: 256 * 1024
    };
    if (body) {
      request.headers['Content-Type'] = 'application/json';
      request.body = body;
    }
    return await this.httpClient.execute(request);
  }

  private check(response: HttpResponse, pushing: boolean): void {
    const status = response.statusCode;
    if (status >= 200 && status < 300) return;
    if (status === 401) {
      throw new OpdsError('auth',
        '同步账号或密码不对。要用 BookOrbit 设置里「KOReader」一栏的同步账号', status);
    }
    if (status === 403) {
      throw new OpdsError('auth', 'BookOrbit 里没有给这个账号开进度同步', status);
    }
    if (status === 404) {
      throw new OpdsError('not-found',
        pushing ? '书库认不出这本书，进度没有同步' : '这个地址上没有进度同步服务', status);
    }
    if (status === 429) {
      throw new OpdsError('network', '尝试次数太多，请过一会儿再试', status);
    }
    if (status === 0) throw new OpdsError('network', response.error || '网络连接失败');
    throw new OpdsError('network', `同步请求失败（HTTP ${status}）`, status);
  }
}
