import { Context } from '@kit.AbilityKit';
import { DesktopCardPayload, RecentReadCardDataProvider, SHELF_CARD_FORM_NAME } from './RecentReadCardData';
import { ShelfCardDataProvider } from './ShelfCardData';

/** 按卡片名取对应的数据：书架卡片一份，最近阅读和封面阅读共用一份。名字不知道时按最近阅读算（旧版本没存名字）。 */
export class DesktopCardData {
  static empty(formName: string, dimension: number, darkMode: boolean): DesktopCardPayload {
    return formName === SHELF_CARD_FORM_NAME ? ShelfCardDataProvider.empty(dimension, darkMode) :
      RecentReadCardDataProvider.empty(dimension, darkMode);
  }

  static async load(context: Context, formName: string, dimension: number,
    darkMode: boolean): Promise<DesktopCardPayload> {
    if (formName === SHELF_CARD_FORM_NAME) return await ShelfCardDataProvider.load(context, dimension, darkMode);
    return await RecentReadCardDataProvider.load(context, dimension, darkMode);
  }
}
