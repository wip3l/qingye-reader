import { Book } from '@legado/sourceengine';

/** 书架“有更新”角标的标记，记在书的变量里：检查更新时有新章节就写上，点开书后清掉。 */
export class ShelfUpdateBadge {
  static readonly VARIABLE: string = 'shelfHasUpdate';

  static has(book: Book): boolean {
    return book.getVariable(ShelfUpdateBadge.VARIABLE) === '1';
  }
}
