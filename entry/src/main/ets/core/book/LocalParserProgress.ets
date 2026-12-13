/**
 * 本地书重建目录（解析版本升级、导入中途失败后重来）的进度。打开书的阅读页和后台提前整理（LocalParserUpgrader）
 * 可能等的是同一轮重建，所以进度按书地址广播，谁在等谁订阅；后订阅的立刻拿到最近一次进度。
 */
export class LocalParserProgress {
  /** 读取文件 / 切分章节 / 写入目录 / 对齐进度。 */
  static readonly STEP_READ: number = 0;
  static readonly STEP_SPLIT: number = 1;
  static readonly STEP_WRITE: number = 2;
  static readonly STEP_ALIGN: number = 3;
  static readonly STEP_LABELS: string[] = ['读取文件', '切分章节', '写入目录', '对齐进度'];

  step: number = 0;
  /** 已写入的章数；还没开始写时为 0。 */
  chapters: number = 0;
  /** 已知的总章数（EPUB 解析完就知道）；TXT 边切边写，为 0。 */
  total: number = 0;
  /** 整体进度 0–1：读取 0–0.1，切分 0.1–0.35，写入 0.35–0.92，对齐 0.92–1。 */
  fraction: number = 0;
  /** 这一轮重建开始的时间，等待页据此决定要不要展开进度（很快做完的只闪转圈）。 */
  startedAt: number = 0;

  static stepStart(step: number): number {
    if (step <= LocalParserProgress.STEP_READ) return 0;
    if (step === LocalParserProgress.STEP_SPLIT) return 0.1;
    if (step === LocalParserProgress.STEP_WRITE) return 0.35;
    return 0.92;
  }

  static stepEnd(step: number): number {
    return step >= LocalParserProgress.STEP_ALIGN ? 1 : LocalParserProgress.stepStart(step + 1);
  }
}

export type LocalParserProgressListener = (progress: LocalParserProgress) => void;

export class LocalParserProgressHub {
  private static listeners: Map<string, LocalParserProgressListener[]> = new Map();
  private static latest: Map<string, LocalParserProgress> = new Map();

  /** 订阅一本书的重建进度；正在重建时立刻回调一次当前进度。返回取消订阅。 */
  static watch(bookUrl: string, listener: LocalParserProgressListener): () => void {
    const list = LocalParserProgressHub.listeners.get(bookUrl) || [];
    list.push(listener);
    LocalParserProgressHub.listeners.set(bookUrl, list);
    const current = LocalParserProgressHub.latest.get(bookUrl);
    if (current) listener(current);
    return (): void => {
      const left = (LocalParserProgressHub.listeners.get(bookUrl) || [])
        .filter((item: LocalParserProgressListener): boolean => item !== listener);
      if (left.length > 0) LocalParserProgressHub.listeners.set(bookUrl, left);
      else LocalParserProgressHub.listeners.delete(bookUrl);
    };
  }

  static begin(bookUrl: string): void {
    const progress = new LocalParserProgress();
    progress.startedAt = Date.now();
    LocalParserProgressHub.latest.set(bookUrl, progress);
    LocalParserProgressHub.emit(bookUrl, progress);
  }

  /** within 是这一步里做到的比例（0–1），按步骤区间换成整体进度；进度只往前走。 */
  static report(bookUrl: string, step: number, within: number = 0, chapters: number = -1, total: number = -1): void {
    // 没经过 begin 的重建（换目录规则、导入）没人在等，不记。
    const last = LocalParserProgressHub.latest.get(bookUrl);
    if (!last) return;
    const progress = new LocalParserProgress();
    progress.startedAt = last.startedAt;
    progress.step = Math.max(step, last.step);
    progress.chapters = chapters >= 0 ? chapters : (last.step === progress.step ? last.chapters : 0);
    progress.total = total >= 0 ? total : last.total;
    const start = LocalParserProgress.stepStart(progress.step);
    const end = LocalParserProgress.stepEnd(progress.step);
    const clamped = Math.max(0, Math.min(1, within));
    progress.fraction = Math.max(last.fraction, start + (end - start) * clamped);
    LocalParserProgressHub.latest.set(bookUrl, progress);
    LocalParserProgressHub.emit(bookUrl, progress);
  }

  static end(bookUrl: string): void {
    LocalParserProgressHub.latest.delete(bookUrl);
  }

  private static emit(bookUrl: string, progress: LocalParserProgress): void {
    const list = LocalParserProgressHub.listeners.get(bookUrl);
    if (!list) return;
    for (const listener of list.slice()) {
      try {
        listener(progress);
      } catch (e) {
        console.warn('[LocalParserProgress] listener failed:', e);
      }
    }
  }
}
