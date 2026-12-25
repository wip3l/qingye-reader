/** 原生崩溃事件里的一帧、一个线程；字段名是系统给的（APP_CRASH 的 exception 与 threads）。 */
interface CrashFrame {
  file?: string;
  symbol?: string;
}

interface CrashThread {
  frames?: CrashFrame[];
}

/** 从系统的 APP_CRASH 事件参数里看出事时哪些原生代码正在跑。 */
export class NativeCrashFrames {
  /**
   * 出事线程或其他任一线程的调用栈里有没有 library 的 symbol。别的线程也算：几个线程共用的系统对象（如全局字体集合）
   * 被弄坏时，倒下的常常是另一个线程。JS 异常没有原生栈，恒为 false。
   * symbol 要是 255 个字符以内、没有隐藏的函数名，否则系统给的那一帧里名字是空的。
   */
  static running(params: Record<string, Object>, library: string, symbol: string): boolean {
    if (params['crash_type'] !== 'NativeCrash') return false;
    const threads: CrashThread[] = [];
    const exception = params['exception'];
    if (exception !== null && typeof exception === 'object') threads.push(exception as CrashThread);
    const others = params['threads'];
    if (Array.isArray(others)) threads.push(...(others as CrashThread[]));
    return threads.some((thread: CrashThread): boolean => !!thread && Array.isArray(thread.frames) &&
      thread.frames.some((frame: CrashFrame): boolean => !!frame && `${frame.file || ''}`.endsWith(library) &&
        `${frame.symbol || ''}`.includes(symbol)));
  }
}
