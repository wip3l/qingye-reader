import { KeyCode } from '../../platform/InputKeys';

/** Device-local bindings; independent of book, theme and cloud preferences. */
export class ReaderKeyboardSettings {
  enabled: boolean = false;
  previous: number = KeyCode.KEYCODE_PAGE_UP;
  next: number = KeyCode.KEYCODE_PAGE_DOWN;
}

export class ReaderKeyboard {
  /** 系统按住连发的间隔最长约 1 秒；隔得更久又来一次按下，说明上次的抬起没送到（蓝牙断连、休眠或焦点切走）。 */
  private static readonly HELD_TIMEOUT_MS: number = 1500;
  /** 按住的键 → 最近一次按下的时间。 */
  private pressed: Map<string, number> = new Map<string, number>();
  private consumed: Set<string> = new Set<string>();

  static hasModifiers(event: KeyEvent): boolean {
    try {
      return event.metaKey === 1 || event.getModifierKeyState?.(['Ctrl']) === true ||
        event.getModifierKeyState?.(['Alt']) === true || event.getModifierKeyState?.(['Shift']) === true;
    } catch (error) {
      // 查不到修饰键状态时按没有处理，否则这个键盘的翻页键会全部失效。
      return false;
    }
  }

  /**
   * 按键对应的翻页方向：-1 上一页，1 下一页，0 不是翻页键。
   * 映射的按键优先；方向键、PageUp/PageDown、空格不用映射也能翻（很多蓝牙键盘没有 PageUp/PageDown）。
   * rightToLeft 为从右往左翻的漫画或书，左右方向键按屏幕方向走，与点击区域一致。
   */
  static turnDirection(code: number, settings: ReaderKeyboardSettings, rightToLeft: boolean): number {
    if (code === settings.previous) return -1;
    if (code === settings.next) return 1;
    switch (code) {
      case KeyCode.KEYCODE_PAGE_UP:
      case KeyCode.KEYCODE_DPAD_UP:
        return -1;
      case KeyCode.KEYCODE_PAGE_DOWN:
      case KeyCode.KEYCODE_DPAD_DOWN:
      case KeyCode.KEYCODE_SPACE:
        return 1;
      case KeyCode.KEYCODE_DPAD_LEFT:
        return rightToLeft ? 1 : -1;
      case KeyCode.KEYCODE_DPAD_RIGHT:
        return rightToLeft ? -1 : 1;
      default:
        return 0;
    }
  }

  static isBindable(code: number): boolean {
    return Number.isInteger(code) && (
      (code >= KeyCode.KEYCODE_0 && code <= KeyCode.KEYCODE_9) ||
      (code >= KeyCode.KEYCODE_DPAD_UP && code <= KeyCode.KEYCODE_DPAD_RIGHT) ||
      (code >= KeyCode.KEYCODE_A && code <= KeyCode.KEYCODE_PERIOD) ||
      (code >= KeyCode.KEYCODE_GRAVE && code <= KeyCode.KEYCODE_PLUS) ||
      (code >= KeyCode.KEYCODE_F1 && code <= KeyCode.KEYCODE_F12) ||
      (code >= KeyCode.KEYCODE_NUMPAD_0 && code <= KeyCode.KEYCODE_NUMPAD_EQUALS) ||
      code === KeyCode.KEYCODE_SPACE || code === KeyCode.KEYCODE_ENTER ||
      code === KeyCode.KEYCODE_PAGE_UP || code === KeyCode.KEYCODE_PAGE_DOWN);
  }

  static label(code: number): string {
    if (code >= KeyCode.KEYCODE_A && code <= KeyCode.KEYCODE_Z) {
      return String.fromCharCode(65 + code - KeyCode.KEYCODE_A);
    }
    if (code >= KeyCode.KEYCODE_0 && code <= KeyCode.KEYCODE_9) return `${code - KeyCode.KEYCODE_0}`;
    if (code >= KeyCode.KEYCODE_F1 && code <= KeyCode.KEYCODE_F12) return `F${code - KeyCode.KEYCODE_F1 + 1}`;
    if (code >= KeyCode.KEYCODE_NUMPAD_0 && code <= KeyCode.KEYCODE_NUMPAD_9) {
      return `小键盘 ${code - KeyCode.KEYCODE_NUMPAD_0}`;
    }
    switch (code) {
      case KeyCode.KEYCODE_PAGE_UP: return 'PageUp';
      case KeyCode.KEYCODE_PAGE_DOWN: return 'PageDown';
      case KeyCode.KEYCODE_DPAD_UP: return '↑';
      case KeyCode.KEYCODE_DPAD_DOWN: return '↓';
      case KeyCode.KEYCODE_DPAD_LEFT: return '←';
      case KeyCode.KEYCODE_DPAD_RIGHT: return '→';
      case KeyCode.KEYCODE_SPACE: return '空格';
      case KeyCode.KEYCODE_ENTER: return 'Enter';
      case KeyCode.KEYCODE_COMMA: return ',';
      case KeyCode.KEYCODE_PERIOD: return '.';
      case KeyCode.KEYCODE_GRAVE: return '`';
      case KeyCode.KEYCODE_MINUS: return '-';
      case KeyCode.KEYCODE_EQUALS: return '=';
      case KeyCode.KEYCODE_LEFT_BRACKET: return '[';
      case KeyCode.KEYCODE_RIGHT_BRACKET: return ']';
      case KeyCode.KEYCODE_BACKSLASH: return '\\';
      case KeyCode.KEYCODE_SEMICOLON: return ';';
      case KeyCode.KEYCODE_APOSTROPHE: return "'";
      case KeyCode.KEYCODE_SLASH: return '/';
      case KeyCode.KEYCODE_AT: return '@';
      case KeyCode.KEYCODE_PLUS: return '+';
      case KeyCode.KEYCODE_NUMPAD_DIVIDE: return '小键盘 /';
      case KeyCode.KEYCODE_NUMPAD_MULTIPLY: return '小键盘 *';
      case KeyCode.KEYCODE_NUMPAD_SUBTRACT: return '小键盘 -';
      case KeyCode.KEYCODE_NUMPAD_ADD: return '小键盘 +';
      case KeyCode.KEYCODE_NUMPAD_DOT: return '小键盘 .';
      case KeyCode.KEYCODE_NUMPAD_COMMA: return '小键盘 ,';
      case KeyCode.KEYCODE_NUMPAD_ENTER: return '小键盘 Enter';
      case KeyCode.KEYCODE_NUMPAD_EQUALS: return '小键盘 =';
      default: return `按键 ${code}`;
    }
  }

  static normalize(source: ReaderKeyboardSettings): ReaderKeyboardSettings {
    const result = new ReaderKeyboardSettings();
    result.enabled = typeof source.enabled === 'boolean' ? source.enabled : false;
    if (ReaderKeyboard.isBindable(source.previous)) result.previous = source.previous;
    if (ReaderKeyboard.isBindable(source.next)) result.next = source.next;
    if (result.previous === result.next) {
      result.previous = KeyCode.KEYCODE_PAGE_UP;
      result.next = KeyCode.KEYCODE_PAGE_DOWN;
    }
    return result;
  }

  /** Keep held keys until Up, even when a panel blocks the initial Down. */
  press(code: number, device: number, now: number = Date.now()): boolean {
    const token = `${device}:${code}`;
    const last = this.pressed.get(token);
    this.pressed.set(token, now);
    if (last !== undefined && now - last <= ReaderKeyboard.HELD_TIMEOUT_MS) return false;
    this.consumed.delete(token);
    return true;
  }

  consume(code: number, device: number): void {
    this.consumed.add(`${device}:${code}`);
  }

  release(code: number, device: number): boolean {
    const token = `${device}:${code}`;
    this.pressed.delete(token);
    const handled = this.consumed.has(token);
    this.consumed.delete(token);
    return handled;
  }

  reset(): void {
    this.pressed.clear();
    this.consumed.clear();
  }
}
