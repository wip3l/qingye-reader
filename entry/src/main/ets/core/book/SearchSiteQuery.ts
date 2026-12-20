/**
 * 搜索框里的“书名@源站”写法，例如“最美的牛马@番茄”：只要这个源站的结果，多用于聚合书源（一个书源背后接着多个站）。
 *
 * 末尾一个“@”或“＠”（两边可以有空格），后面 1～10 个字、中间没有空白，前面还有书名时才算；带点、冒号、斜杠的后缀像邮箱或网址，不当源站。
 * 各书源收到的关键词：
 * - 脚本自己拆“@”的兼容（阅读格式）书源拿“书名@源站”整串，由书源分站；
 * - 其余书源只拿书名，应用按结果里的分站只留这一站：原生书源看 site，兼容书源看详情地址或原始结果里的 source 等字段
 *   （书山聚合这类兼容聚合书源把分站写在 source 里，脚本却不认“@”，整串发给服务端只会搜出各站的书）；
 *   看不出分站的结果当作别的站去掉。名字里带源站名的书源（如“番茄小说”）全留。
 * 相关度、精准搜索、排序都只比书名。
 * 书名本身就带“@”（例如《X@Y》）时分不清用户要的是哪种，所以书名里有整串的结果不管来自哪一站都留下。
 */
export class SearchSiteQuery {
  /** “@”前面的书名。 */
  readonly bookKeyword: string;
  /** “@”后面的源站名，按用户打的原样。 */
  readonly site: string;
  private readonly separator: string;
  private readonly normalizedSite: string;

  private constructor(bookKeyword: string, separator: string, site: string) {
    this.bookKeyword = bookKeyword;
    this.separator = separator;
    this.site = site;
    this.normalizedSite = SearchSiteQuery.normalize(site);
  }

  static parse(keyword: string): SearchSiteQuery | null {
    const value = (keyword || '').trim();
    const at = Math.max(value.lastIndexOf('@'), value.lastIndexOf('＠'));
    if (at <= 0) return null;
    const site = value.substring(at + 1).trim();
    const bookKeyword = value.substring(0, at).trim();
    if (!bookKeyword || site.length === 0 || site.length > 10 || /[\s.:/\\]/.test(site)) return null;
    return new SearchSiteQuery(bookKeyword, value.charAt(at), site);
  }

  /** 交给兼容书源的关键词：书名（或它的简繁另一写法）接回“@源站”。 */
  requestKeyword(bookKeyword: string): string {
    return `${bookKeyword}${this.separator}${this.site}`;
  }

  /** 去掉兼容书源关键词末尾的“@源站”，拿来比相关度。 */
  stripSuffix(keyword: string): string {
    const suffix = `${this.separator}${this.site}`;
    return keyword.endsWith(suffix) ? keyword.substring(0, keyword.length - suffix.length) : keyword;
  }

  /** 书源名里带源站名（“番茄小说”对“番茄”），这个书源的结果都算这一站。 */
  matchesSourceName(name: string): boolean {
    return !!this.normalizedSite && SearchSiteQuery.normalize(name).includes(this.normalizedSite);
  }

  /** 结果标的分站与源站名互相包含即算同一站（“番茄小说”与“番茄”）。 */
  matchesSiteLabel(label: string): boolean {
    const site = SearchSiteQuery.normalize(label);
    if (!site || !this.normalizedSite) return false;
    return site.includes(this.normalizedSite) || (site.length >= 2 && this.normalizedSite.includes(site));
  }

  /** 兼容聚合书源常把分站写在结果的这些字段里，按顺序取第一个像站名的短文本。 */
  private static readonly RECORD_SITE_KEYS: string[] = ['site', 'siteName', 'site_name', 'source', 'sourceName',
    'source_name', 'platform', 'platformName', 'platform_name', 'from', 'channel'];

  /** 原始结果（JSON 对象）里的分站名；网址、纯数字编号不算。 */
  static siteFromRecord(record: Record<string, Object>): string {
    for (const key of SearchSiteQuery.RECORD_SITE_KEYS) {
      const value = record[key];
      if (typeof value !== 'string') continue;
      const text = value.trim();
      if (text && text.length <= 20 && !/[/:]/.test(text) && !/^\d+$/.test(text)) return text;
    }
    return '';
  }

  /** 书源脚本自己拆“@”（split('@')、indexOf('@') 之类）时，才把“书名@源站”整串交给它。 */
  static scriptSplitsSite(script: string): boolean {
    return /\b(?:split|indexOf|lastIndexOf|includes|startsWith|endsWith)\s*\(\s*(['"`])[@＠]\1/.test(script || '');
  }

  private static normalize(value: string): string {
    return (value || '').replace(/\s+/g, '').toLowerCase();
  }
}
