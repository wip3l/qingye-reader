/**
 * 用户编号与“相遇天数”的显示规则。
 * - 编号由服务端按注册先后从 0 起连续发放（迁移 039），显示时补零到至少五位：ID 00000、ID 00549；满十万后自然变六位。
 * - 相遇天数按手机当前时区的自然日算，注册当天是第 1 天，不会出现 0 天。
 */
export class AccountIdentity {
  private static readonly DAY_MS: number = 24 * 60 * 60 * 1000;

  /** 服务端返回的编号；缺字段、不是非负整数时为 -1（未部署编号更新的服务器）。 */
  static normalizeUserNo(value: number | null | undefined): number {
    const number = Number(value);
    return value !== null && value !== undefined && Number.isInteger(number) && number >= 0 ? number : -1;
  }

  static normalizeTime(value: number | null | undefined): number {
    const time = Number(value);
    return Number.isFinite(time) && time > 0 ? Math.floor(time) : 0;
  }

  /** “00549”；编号未知时为空串。 */
  static userNoDigits(userNo: number): string {
    return userNo >= 0 ? `${userNo}`.padStart(5, '0') : '';
  }

  /** “ID 00549”；编号未知时为空串。 */
  static userNoLabel(userNo: number): string {
    const digits = AccountIdentity.userNoDigits(userNo);
    return digits ? `ID ${digits}` : '';
  }

  /** 注册日期 yyyy-MM-dd（手机当前时区）。 */
  static registeredDate(registeredAt: number): string {
    if (registeredAt <= 0) return '';
    const date = new Date(registeredAt);
    const month = `${date.getMonth() + 1}`.padStart(2, '0');
    const day = `${date.getDate()}`.padStart(2, '0');
    return `${date.getFullYear()}-${month}-${day}`;
  }

  /** 从注册那天到今天的自然日数 + 1；注册时间未知时为 0。手机时间早于注册时间时按第 1 天算。 */
  static meetDays(registeredAt: number, now: number = Date.now()): number {
    if (registeredAt <= 0) return 0;
    const start = new Date(registeredAt);
    const today = new Date(now);
    // 用各自当地零点的 UTC 日序相减，跨夏令时也不会差一天。
    const startDay = Date.UTC(start.getFullYear(), start.getMonth(), start.getDate()) / AccountIdentity.DAY_MS;
    const todayDay = Date.UTC(today.getFullYear(), today.getMonth(), today.getDate()) / AccountIdentity.DAY_MS;
    return Math.max(1, Math.round(todayDay - startDay) + 1);
  }

  /** 1189 → “1,189”。 */
  static groupDigits(value: number): string {
    return `${Math.max(0, Math.floor(value))}`.replace(/\B(?=(\d{3})+(?!\d))/g, ',');
  }
}
