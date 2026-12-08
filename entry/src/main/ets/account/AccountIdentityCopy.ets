import { pasteboard } from '@kit.BasicServicesKit';
import { HdsFeedback } from '../utils/HdsFeedback';
import { AccountIdentity } from './AccountIdentity';

/** 点 ID 复制编号（只复制数字），提示“已复制 ID 00549”。 */
export async function copyUserNo(userNo: number): Promise<void> {
  const digits = AccountIdentity.userNoDigits(userNo);
  if (!digits) return;
  try {
    await pasteboard.getSystemPasteboard().setData(pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, digits));
    HdsFeedback.showToast(`已复制 ID ${digits}`);
  } catch (e) {
    HdsFeedback.showToast('复制失败');
  }
}
