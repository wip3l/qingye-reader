import { ReaderImageMarker } from '../book/ReaderImageMarker';
import { ReaderImageResults } from '../book/ReaderImageResults';

/**
 * 条漫一话里的图片是否还在陆续下载。图片到手前只有很矮的占位，整话可能才几屏高，一甩就到底；
 * 这时接上或切到再下一话，中间这一话就等于被跳过。只看还等得到结果的图片：失败、被取消的不算，
 * 连续 STALL_MS 没有一张新图到手也不再等，免得一张卡住的图把读者留在原地。
 */
export class ReaderComicImageWait {
  static readonly STALL_MS: number = 10000;
  private pages: string[] = [];
  private waiting: string[] = [];
  private progressAt: number = 0;

  /** pages 为这一话在滚动列表里的分块；换成另一组分块时重新计时。 */
  pending(pages: string[], now: number): boolean {
    if (pages !== this.pages) {
      this.pages = pages;
      this.waiting = pages.map((page: string): string =>
        ReaderImageMarker.pendingRaw(ReaderImageMarker.parse(page).source)).filter((raw: string): boolean => !!raw);
      this.progressAt = now;
    }
    if (this.waiting.length === 0) return false;
    const left = this.waiting.filter((raw: string): boolean =>
      !ReaderImageResults.current(raw) && ReaderImageResults.isAlive(raw));
    if (left.length < this.waiting.length) {
      this.waiting = left;
      this.progressAt = now;
    }
    return left.length > 0 && now - this.progressAt < ReaderComicImageWait.STALL_MS;
  }
}
