import image from '@ohos.multimedia.image';

class ReaderPageTextureEntry {
  bitmap: image.PixelMap;
  bytes: number;
  leases: number = 0;
  retired: boolean = false;
  private disposed: boolean = false;
  private onDispose: () => void;

  constructor(bitmap: image.PixelMap, bytes: number, onDispose: () => void) {
    this.bitmap = bitmap; this.bytes = bytes; this.onDispose = onDispose;
  }

  releaseIfUnused(): void {
    if (!this.retired || this.leases > 0 || this.disposed) return;
    this.disposed = true;
    this.bitmap.release().catch((): void => {});
    this.onDispose();
  }
}

/** Active frames retain a lease even after an LRU entry is replaced or invalidated. */
export class ReaderPageTextureLease {
  bitmap: image.PixelMap;
  private entry: ReaderPageTextureEntry;
  private released: boolean = false;

  constructor(entry: ReaderPageTextureEntry) {
    this.entry = entry; this.bitmap = entry.bitmap; entry.leases++;
  }

  release(): void {
    if (this.released) return;
    this.released = true;
    this.entry.leases--;
    this.entry.releaseIfUnused();
  }
}

/** At most two idle outgoing leaves (more when reserve() asks). In-use frames may temporarily exceed the idle budget. */
export class ReaderPageTextureCache {
  private entries: Map<string, ReaderPageTextureEntry> = new Map<string, ReaderPageTextureEntry>();
  private bytes: number = 0;
  private static readonly BASE_BYTES: number = 24 * 1024 * 1024;
  private maxBytes: number = ReaderPageTextureCache.BASE_BYTES;
  private maxEntries: number = 2;
  /** Bumped by clear(). A capture started before an invalidation must not store its result afterwards. */
  generation: number = 0;

  /**
   * 展开屏一整张跨页就超过默认预算，放进来立刻会被清掉；需要整页贴图时按 bytes 放宽，传 0 恢复默认。
   * entries 是最多留几张：水波前后两页都要备好，加上当前页是三张。
   */
  reserve(bytes: number, entries: number = 2): void {
    this.maxEntries = Math.max(2, entries);
    this.maxBytes = Math.max(ReaderPageTextureCache.BASE_BYTES, bytes);
  }

  acquire(key: string): ReaderPageTextureLease | null {
    const entry = this.entries.get(key);
    if (!entry) return null;
    this.entries.delete(key); this.entries.set(key, entry);
    return new ReaderPageTextureLease(entry);
  }

  put(key: string, bitmap: image.PixelMap, bytes: number): ReaderPageTextureLease {
    const old = this.entries.get(key);
    if (old) { this.entries.delete(key); old.retired = true; old.releaseIfUnused(); }
    const size = Math.max(0, bytes);
    this.bytes += size;
    const entry = new ReaderPageTextureEntry(bitmap, size, (): void => { this.bytes -= size; });
    const lease = new ReaderPageTextureLease(entry);
    this.entries.set(key, entry);
    while (this.entries.size > this.maxEntries || this.bytes > this.maxBytes) {
      const oldest = this.entries.keys().next().value as string | undefined;
      if (oldest === undefined) break;
      const evicted = this.entries.get(oldest);
      this.entries.delete(oldest);
      if (evicted) { evicted.retired = true; evicted.releaseIfUnused(); }
    }
    return lease;
  }

  clear(): void {
    this.generation++;
    for (const entry of this.entries.values()) { entry.retired = true; entry.releaseIfUnused(); }
    this.entries.clear();
  }
}
