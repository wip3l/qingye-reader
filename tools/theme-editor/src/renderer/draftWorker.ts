// 草稿打包放到后台线程：素材合计可达 80 MB，只存不压也要整包算一遍 CRC，放在界面线程会顿。
import { zipSync, type Zippable } from 'fflate';

interface DraftJob { id: number; entries: [string, Uint8Array][] }

const scope = self as unknown as { onmessage: ((event: MessageEvent<DraftJob>) => void) | null; postMessage(data: any, transfer?: Transferable[]): void };

scope.onmessage = (event) => {
  const { id, entries } = event.data;
  try {
    const zippable: Zippable = {};
    for (const [name, data] of entries) zippable[name] = [data, { level: 0 }];
    const bytes = zipSync(zippable);
    scope.postMessage({ id, bytes }, [bytes.buffer]);
  } catch (error) {
    scope.postMessage({ id, error: error instanceof Error ? error.message : String(error) });
  }
};
