/** 一个待搜的书源。keepsSlot 为 true 时跑完才让出名额。 */
export interface SearchSlotJob {
  keepsSlot: boolean;
  run: () => Promise<void>;
}

/**
 * 搜索的并发名额。每个书源开跑时占一个名额，等满 YIELD_AFTER_MS 还没搜完就让出来给后面的书源，自己继续跑完、结果照收。
 * 连不上的站要等请求超时再重试一次，前后二十多秒；没有这一步，几个死站就能把名额占满，后面能出结果的书源都在排队。
 *
 * 让出名额后仍在跑的书源另有上限（limit 为在跑总数），免得网差时越积越多。
 */
export class SearchSlotScheduler {
  static readonly YIELD_AFTER_MS: number = 3000;
  /** 让出名额后还在跑的书源，最多比并发数多这么多个。 */
  private static readonly MAX_EXTRA: number = 12;
  private readonly concurrency: number;
  private readonly limit: number;
  private occupied: number = 0;
  private running: number = 0;
  private wakeup: (() => void) | null = null;

  constructor(concurrency: number) {
    this.concurrency = Math.max(1, Math.floor(concurrency));
    this.limit = this.concurrency + Math.min(SearchSlotScheduler.MAX_EXTRA, this.concurrency * 2);
  }

  /**
   * 反复向 take 要书源来跑，直到它给不出、并且已开跑的都结束。take 暂时给不出时，每有一个书源跑完会再问一次
   * （跑完的书源可能又排进了补搜）。
   */
  async run(take: () => SearchSlotJob | null): Promise<void> {
    while (true) {
      while (this.occupied < this.concurrency && this.running < this.limit) {
        const job = take();
        if (!job) break;
        this.start(job);
      }
      if (this.running === 0) return;
      await new Promise<void>((resolve: () => void): void => {
        this.wakeup = resolve;
      });
    }
  }

  private start(job: SearchSlotJob): void {
    this.occupied++;
    this.running++;
    let holding = true;
    const release = (): void => {
      if (!holding) return;
      holding = false;
      this.occupied--;
      this.wake();
    };
    const timer = job.keepsSlot ? -1 : setTimeout(release, SearchSlotScheduler.YIELD_AFTER_MS);
    job.run().catch((e: Error): void => {
      // 一个书源意外出错只算它自己没搜到，不能让整次搜索停下。
      console.error('[SC] source run failed:', e);
    }).finally((): void => {
      if (timer >= 0) clearTimeout(timer);
      this.running--;
      release();
      this.wake();
    });
  }

  private wake(): void {
    const wakeup = this.wakeup;
    this.wakeup = null;
    if (wakeup) wakeup();
  }
}
