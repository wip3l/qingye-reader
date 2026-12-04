/** 主线程发给背景声线程的请求。type：play 播放某一种、volume 调音量、pause 暂停（保留数据）、stop 停止并释放。 */
export interface AmbientThreadRequest {
  type: string;
  kind?: string;
  /** 存放合成结果的目录。 */
  dir?: string;
  /** 0–1。 */
  volume?: number;
  rampMs?: number;
}

/**
 * 背景声线程发回的状态。state：preparing 正在合成、playing 已出声、stopped 已停止并释放、error 出错、
 * interrupted 被系统打断停下、resumable 系统通知可以接着播。
 */
export interface AmbientThreadEvent {
  type: string;
  state: string;
  kind: string;
  detail?: string;
}
