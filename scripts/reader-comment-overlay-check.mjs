// Run with: node --experimental-strip-types scripts/reader-comment-overlay-check.mjs
// 段评整屏卡片：网页脚本认评论、校验与原文定位、读取时序与回落、打开方式设置，以及阅读页的分流和收尾。
import assert from 'node:assert/strict';
import fs from 'node:fs';
import vm from 'node:vm';
import { stripTypeScriptTypes } from 'node:module';
import { ReaderCommentCards as Cards } from '../entry/src/main/ets/core/reader/ReaderCommentCards.ts';

const read = path => fs.readFileSync(new URL(`../entry/src/main/${path}`, import.meta.url), 'utf8');
const plain = value => JSON.parse(JSON.stringify(value));

// ---------------------------------------------------------------- 最小的网页环境，只有取评论脚本用到的那几样

class Node {
  constructor(type, tag = '', value = '') {
    this.nodeType = type; this.tagName = tag.toUpperCase(); this.nodeValue = value;
    this.childNodes = []; this.attributes = {}; this.parentElement = null; this.clicked = 0;
  }
  get children() { return this.childNodes.filter(node => node.nodeType === 1); }
  get textContent() { return this.nodeType === 3 ? this.nodeValue : this.childNodes.map(node => node.textContent).join(''); }
  get src() { return this.attributes.src || ''; }
  getAttribute(name) { return this.attributes[name] ?? null; }
  getBoundingClientRect() {
    for (let node = this; node; node = node.parentElement) if ('hidden' in node.attributes) return { width: 0, height: 0 };
    const box = (this.attributes.box || (this.tagName === 'IMG' ? '40x40' : '300x20')).split('x').map(Number);
    return { width: box[0], height: box[1] };
  }
  click() { this.clicked++; this.onclick?.(); }
  append(child) { child.parentElement = this; this.childNodes.push(child); return child; }
  html(text) { for (const child of parseHtml(text)) this.append(child); return this; }
}

function parseHtml(text) {
  const root = new Node(1, 'root');
  let at = root;
  for (const token of text.match(/<[^>]+>|[^<]+/g) || []) {
    if (token.startsWith('</')) { at = at.parentElement; continue; }
    if (!token.startsWith('<')) { at.append(new Node(3, '', token)); continue; }
    const node = at.append(new Node(1, /^<([\w-]+)/.exec(token)[1]));
    for (const [, name, value] of token.matchAll(/\s([\w-]+)(?:="([^"]*)")?/g)) node.attributes[name] = value ?? '';
    if (!/^<(?:img|br)\b/.test(token)) at = node;
  }
  return root.childNodes;
}

const script = read('resources/rawfile/reader/comment_cards.js');
function page(html, readyState = 'complete') {
  const body = new Node(1, 'body').html(html);
  const root = new Node(1, 'html');
  root.append(body);
  const document = { body, documentElement: root, readyState, scrollingElement: null };
  const context = vm.createContext({ document, console });
  context.window = context;
  vm.runInContext(script, context);
  const api = context.__legadoCommentCards;
  return { body, api, read: () => Cards.parse(api.read()) };
}

{
  // 小六番茄的条目：点赞数没有类名，回复要点开才有，“作者”是单独一块。
  const item = (id, extra = '') => `<div class="para-item"><div class="para-item-user"><div class="para-item-avatar">` +
    `<img src="https://a.example/${id}.png"></div><span class="para-item-name">读者${id}</span>` +
    `${id === 1 ? '<span class="para-item-author">作者</span>' : ''}<span class="para-item-time">3天前</span></div>` +
    `<div class="para-item-content">第${id}条<div class="para-comment-imgs"><img class="para-comment-img" src="//p.example/${id}.jpg"></div></div>` +
    `<div class="para-item-stat"><span> ${id * 3}</span><span class="reply-btn"> 2</span></div>${extra}</div>`;
  const web = page(`<span id="topTitle">第 3 段段评</span><div id="commentList">${item(1)}${item(2)}</div>` +
    '<button class="para-load-more" id="loadMore">加载更多</button>');
  let result = web.read();
  assert.equal(result.state, 'ready');
  assert.equal(result.more, true, 'a visible load-more button means there is another batch');
  assert.deepEqual(plain(result.cards[0]), { id: 1, name: '读者1', avatar: 'https://a.example/1.png', badges: ['作者'],
    text: '第1条', images: ['https://p.example/1.jpg'], time: '3天前', place: '', likes: '3', replyCount: '2',
    replies: [], emoji: {}, canExpand: true, restReplies: 0 });
  const list = web.body.children[1];
  const button = list.children[0].children[2].children[1];
  button.onclick = () => list.children[0].html('<div class="para-reply-list"><div class="para-reply-header">回复 · 1</div>' +
    '<div class="para-reply-item"><div class="para-reply-avatar">乙</div><span class="para-reply-name">乙</span>' +
    '<span class="para-reply-time">昨天</span><div class="para-reply-content"><span class="para-reply-at">↩ @甲</span>同感</div></div>' +
    // 只有图的回复；头像也在正文里的，不能当成配图。
    '<div class="para-reply-item"><span class="para-reply-name">丙</span><div class="para-reply-content">' +
    '<div class="para-reply-avatar"><img class="user-img" src="https://a.example/c.png"></div><div class="para-comment-imgs">' +
    [1, 2, 3, 4].map(id => `<img class="para-comment-img" src="//p.example/r${id}.jpg">`).join('') + '</div></div></div></div>');
  assert.equal(web.api.expand(1), 1);
  result = web.read();
  assert.deepEqual(plain(result.cards[0].replies), [{ name: '乙', text: '↩ @甲 同感', images: [], time: '昨天', likes: '' },
    { name: '丙', text: '', images: [1, 2, 3].map(id => `https://p.example/r${id}.jpg`), time: '', likes: '' }],
  'a reply that is only pictures is kept');
  assert.equal(result.cards[0].canExpand, false, 'clicking that button again would collapse the replies');
  assert.equal(result.cards[0].text, '第1条', 'replies never leak into the comment itself');
  web.body.children[2].onclick = () => list.html(item(3));
  assert.equal(web.api.more(), 1);
  assert.deepEqual(plain(web.read().cards.map(card => card.id)), [1, 2, 3], 'known cards keep their ids');
  assert.equal(web.api.expand(99), 0);
}
{
  // 书山：头像框、等级图标不是头像，表情图换成说明文字，骨架不算评论。
  const web = page('<div class="header-count">共 57 条评论</div><ul class="comment-list"><li class="comment-card skeleton-card"><b>x</b></li>' +
    '<li class="comment-card"><div class="avatar-wrap"><div class="avatar-fallback">书</div><img class="avatar-frame" src="https://f.example/f.png"></div>' +
    '<span class="user-name">书友</span><img class="level-icon" box="28x14" src="https://l.example/l.png"><span class="user-badge">书虫</span>' +
    '<div class="rating-tags"><span class="rating-tag">推荐</span></div><div class="comment-body"><span class="seg-text">看得过瘾</span>' +
    '<img class="bq" box="22x22" alt="笑哭" src="https://e.example/e.png"></div><div class="comment-footer"><time>2小时前</time><span class="loc">浙江</span>' +
    '<button class="reply-action">回复</button><span class="like-count"><span>1.2万</span></span></div><div class="reply-section">' +
    '<button class="reply-toggle"><span>展开 12 条回复</span></button><div class="reply-list"><div class="reply-item"><span class="reply-name">甲</span>' +
    '<div class="reply-content">对</div><span class="like-count">7</span></div></div></div></li></ul><p class="list-end">— 没有更多了 —</p>');
  const result = web.read();
  assert.equal(result.total, '57');
  assert.equal(result.more, false);
  assert.equal(result.cards.length, 1);
  const card = plain(result.cards[0]);
  assert.deepEqual([card.name, card.avatar, card.badges, card.text, card.time, card.place, card.likes, card.replyCount, card.canExpand],
    ['书友', '', ['书虫'], '看得过瘾[笑哭]', '2小时前', '浙江', '1.2万', '12', true]);
  assert.deepEqual(card.replies, [{ name: '甲', text: '对', images: [], time: '', likes: '7' }]);
}
{
  // 光遇：展开按钮里嵌着箭头图标，点开后变成“收起回复”；作者会带两个一样的标签；表情是带说明的小图。
  const item = (id, tail = '') => `<div class="comment-item"><div class="comment-main"><div class="comment-avatar"><img src="https://a.example/${id}.png">` +
    '<div class="default-avatar" hidden><i class="fas fa-user"></i></div></div><div class="comment-body"><div class="comment-header">' +
    `<span class="comment-username">读者${id}</span><span class="comment-tag tag-author">作者</span><span class="comment-tag tag-custom">作者</span></div>` +
    `<div class="comment-content">第${id}条<img class="inline-emoji" box="20x20" alt="[舔屏]" src="https://e.example/23.png"></div><div class="comment-footer">` +
    '<div class="comment-meta"><span class="comment-time">2026-08-28 23:54</span><span class="comment-reply-btn" hidden>回复</span></div>' +
    `<div class="comment-likes"><i class="far fa-heart"></i><span>13</span></div></div>${tail}</div></div></div>`;
  const tail = '<div class="expand-replies">展开2条回复<i class="fas fa-chevron-down"></i></div><div class="reply-list" hidden></div>';
  const html = `<section class="hot-section" hidden><div class="comment-list"></div></section><div class="comment-list">${item(1, tail)}${item(2)}</div>` +
    '<div class="empty" hidden><div class="empty-title">暂无评论</div></div><div class="no-more" hidden>— 已经到底了 —</div>';
  const web = page(html);
  let result = web.read();
  assert.deepEqual([result.state, result.partial, result.cards.length], ['ready', false, 2]);
  const card = plain(result.cards[0]);
  assert.deepEqual([card.name, card.badges, card.text, card.emoji, card.time, card.likes, card.replyCount, card.canExpand],
    ['读者1', ['作者'], '第1条[舔屏]', { '[舔屏]': 'https://e.example/23.png' }, '2026-08-28 23:54', '13', '2', true]);
  assert.deepEqual([result.cards[1].replyCount, result.cards[1].canExpand], ['', false]);
  const body = web.body.children[1].children[0].children[0].children[1];
  const [toggle, list] = body.children.slice(-2);
  toggle.onclick = () => {
    toggle.childNodes[0].nodeValue = '收起回复';
    delete list.attributes.hidden;
    list.html('<div class="reply-item"><div class="reply-main"><div class="reply-avatar"><img src="https://a.example/9.png"></div><div class="reply-body">' +
      '<div class="reply-header"><span class="reply-username">乙</span></div><div class="reply-content">我只是睡前随便看看</div><div class="reply-footer">' +
      '<span class="reply-time">2026-09-26 23:07</span><div class="reply-likes"><i class="far fa-heart"></i><span>0</span></div></div></div></div></div>' +
      '<div class="collapse-replies">收起</div>');
  };
  assert.equal(web.api.expand(result.cards[0].id), 1);
  assert.equal(toggle.clicked, 1);
  result = web.read();
  assert.deepEqual(plain(result.cards[0].replies), [{ name: '乙', text: '我只是睡前随便看看', images: [], time: '2026-09-26 23:07', likes: '' }]);
  assert.equal(result.cards[0].canExpand, false);

  // 配图和正文是并排的两块；只发了图时正文那块是空的，标签不能顶上来。没排好版的图没有大小，小图标不算配图。
  const pictured = id => item(id, '<div class="comment-pics"><img box="252x254" alt="评论图片" src="https://p.example/a.jpg">' +
    '<img box="0x0" alt="评论图片" src="https://p.example/b.jpg"><img class="vip-img" box="18x18" src="https://p.example/vip.png"></div>');
  const list2 = '<div class="expand-replies">收起回复</div><div class="reply-list"><div class="reply-item"><div class="reply-avatar">' +
    '<img src="https://a.example/9.png"></div><div class="reply-body"><span class="reply-username">乙</span><div class="reply-content"></div>' +
    '<div class="reply-pics"><img box="120x90" alt="评论图片" src="https://p.example/r.jpg"></div><span class="reply-time">昨天</span></div></div></div>';
  const pictures = page(`<div class="comment-list">${pictured(1)}` +
    `${pictured(2).replace(/第2条<img[^>]*>/, '')}${item(3, list2)}</div>`).read().cards;
  assert.deepEqual(plain(pictures.map(entry => [entry.text, entry.images])), [
    ['第1条[舔屏]', ['https://p.example/a.jpg', 'https://p.example/b.jpg']],
    ['', ['https://p.example/a.jpg', 'https://p.example/b.jpg']], ['第3条[舔屏]', []]
  ], 'pictures beside the text are found, reply pictures stay with the reply');
  assert.deepEqual(plain(pictures[2].replies), [{ name: '乙', text: '', images: ['https://p.example/r.jpg'], time: '昨天', likes: '' }]);

  // 回复多时先给 3 条，末尾另有一个按钮，点一次再给几条，给完按钮就没了；上面写的是剩下几条，不是总数。
  const row = id => `<div class="reply-item"><span class="reply-username">回${id}</span><div class="reply-content">第${id}句</div><span class="reply-time">昨天</span></div>`;
  for (const button of [rest => `<div class="load-more-replies">查看${rest}条回复<i class="fas fa-chevron-down"></i></div>`,
    rest => `<button class="more"><span>查看${rest}条回复</span><i></i></button>`, () => '<div class="reply-more"><span>展开更多</span></div>']) {
    const many = page(`<div class="comment-list">${item(1, tail.replace('2条', '8条'))}</div>`);
    const [toggle, list] = many.body.children[0].children[0].children[0].children[1].children.slice(-2);
    const batches = [3, 6, 8];
    let given = 0;
    const fill = () => {
      const from = given;
      given = batches.shift();
      list.childNodes = list.childNodes.filter(node => /reply-item/.test(node.attributes.class));
      list.html(Array.from({ length: given - from }, (_, index) => row(from + index + 1)).join(''));
      if (given < 8) {
        list.html(button(8 - given));
        const last = list.children.at(-1);
        // 点在按钮里的文字上也会传到按钮；这里直接挂在两处。
        for (const node of [last, ...last.children]) node.onclick = fill;
      }
    };
    toggle.onclick = () => { toggle.childNodes[0].nodeValue = '收起回复'; delete list.attributes.hidden; fill(); };
    const state = () => { const entry = many.read().cards[0]; return [entry.replies.length, entry.replyCount, entry.canExpand, entry.restReplies, Cards.restLabel(entry)]; };
    const named = /\d/.test(button(1));
    const id = many.read().cards[0].id;
    assert.deepEqual(state(), [0, '8', true, 0, '']);
    many.api.expand(id);
    assert.deepEqual(state(), [3, '8', true, 5, '查看剩余 5 条回复'], `rest button ${named ? 'with' : 'without'} a number`);
    many.api.expand(id);
    assert.deepEqual(state(), [6, '8', true, 2, '查看剩余 2 条回复']);
    many.api.expand(id);
    assert.deepEqual(state(), [8, '8', false, 0, '']);
    assert.equal(toggle.clicked, 1, 'asking for the rest never folds the replies again');
    assert.equal(many.api.expand(id), 0);
  }
  // 一次画出很多条的页面：显示满了就停，剩下的指向原网页。
  const crowded = page(`<div class="comment-list">${item(1, '<div class="expand-replies">收起回复</div><div class="reply-list">' +
    Array.from({ length: 34 }, (_, index) => row(index + 1)).join('') + '</div>')}</div>`).read().cards[0];
  assert.deepEqual([crowded.replies.length, crowded.canExpand, crowded.restReplies, Cards.restLabel(crowded)],
    [30, false, 4, '其余 4 条回复在原网页里看']);

  const early = page(html, 'loading').read();
  assert.deepEqual([early.state, early.partial, early.more, early.cards.length], ['ready', true, false, 2],
    'known comments are handed over while the page still waits for its scripts');
}
{
  // 类名看不出含义的页面：从头像往外找。页头的图标和发言框旁自己的头像不算评论。
  const item = id => `<div class="x1"><img class="x2" box="44x44" src="https://a.example/${id}.png"><div class="x3"><b>昵称${id}</b><em>Lv.${id}</em>` +
    `<p class="x5">这是第${id}条评论，说说感受。</p><div><span>2025-09-0${id} 11:27</span><span>♡</span><span>${id * 7}</span></div>` +
    '<div class="x7">展开3条回复</div></div></div>';
  const web = page(`<div><img src="https://a.example/logo.png"><b>97条评论</b></div><p>本段原文</p><div>${item(1)}${item(2)}</div>` +
    '<div><img class="x2" box="44x44" src="https://a.example/me.png"><span>说点什么</span></div>');
  const result = web.read();
  assert.equal(result.total, '97');
  assert.deepEqual(plain(result.cards.map(card => [card.name, card.text, card.time, card.likes, card.replyCount])), [
    ['昵称1', '这是第1条评论，说说感受。', '2025-09-01 11:27', '7', '3'],
    ['昵称2', '这是第2条评论，说说感受。', '2025-09-02 11:27', '14', '3']
  ]);
  assert.equal(page('<p>还没有段评</p>').read().state, 'empty');
  assert.equal(page('<p hidden>还没有段评</p><div id="loading">段评加载中...</div>').read().state, 'loading');
  assert.equal(page('<section role="alert"><h2>网络异常</h2></section>').read().state, 'failed');
  assert.equal(page('<img src="https://a.example/logo.png"><h1>登录</h1><p>请先登录后再查看</p>').read().state, 'unknown');
  assert.equal(page('<p>还没有段评</p>', 'loading').read().state, 'loading');
  assert.equal(page(`<div>${item(1)}${item(2)}</div>`, 'loading').read().state, 'loading', 'guessing waits for the whole page');
}
console.log('PASS: comments are read from known pages, unknown pages, and empty or failing pages');

// ---------------------------------------------------------------- 校验与原文定位

{
  assert.equal(Cards.parse(''), null);
  assert.equal(Cards.parse('"broken'), null);
  assert.equal(Cards.parse('{"state":"other"}'), null);
  const wrapped = JSON.stringify(JSON.stringify({ state: 'ready', items: [
    { id: 1, name: 'a'.repeat(99), avatar: 'javascript:alert(1)', images: ['file:///data/x', 'https://ok.example/a.png'], text: 'x'.repeat(5000), likes: 0 },
    { id: 2, name: '只有名字' }] }));
  const result = Cards.parse(wrapped);
  assert.equal(result.cards.length, 1, 'cards without content are dropped');
  assert.deepEqual([result.cards[0].name.length, result.cards[0].avatar, result.cards[0].text.length, result.cards[0].likes], [40, '', 1200, '']);
  assert.deepEqual(plain(result.cards[0].images), ['https://ok.example/a.png']);
  const pictures = ['file:///data/x', ...[1, 2, 3, 4].map(id => `https://ok.example/${id}.png`)];
  assert.deepEqual(plain(Cards.parse(JSON.stringify({ state: 'ready', items: [{ text: 'x', replies: [{ name: '乙', images: pictures },
    { name: '丙', images: ['file:///data/x'] }] }] })).cards[0].replies.map(reply => [reply.name, reply.images.length])), [['乙', 3]]);
  assert.equal(Cards.parse('{"state":"ready","items":[]}').state, 'unknown');
  assert.deepEqual(plain(Cards.parse('{"state":"ready","items":[{"text":"x","emoji":{"[a]":"https://e.example/a.png","b":"https://e.example/b.png","[c]":"file:///c"}}]}')
    .cards[0].emoji), { '[a]': 'https://e.example/a.png' });

  assert.equal(Cards.countLabel('97', '12'), '97 条评论');
  assert.equal(Cards.countLabel('', '段评 12'), '12 条评论');
  assert.equal(Cards.countLabel('', '99+'), '99+ 条评论');
  assert.equal(Cards.countLabel('', '79条评论'), '79 条评论');
  assert.equal(Cards.countLabel('', '段评'), '');

  const inline = Cards.fromData(JSON.stringify({ title: '段评', count: 2, items: [
    { nickName: '甲', content: '好[fn=12]<br>第二行', createTime: 1700000000000, likeCount: 5, rootReviewReplyCount: 1, authorReview: true,
      avatar: 'https://a.example/x.png', replyList: [{ nickName: '乙', content: '嗯', createTime: '昨天', images: ['https://a.example/r.png'] }] }, { nickName: '空' }] }));
  assert.equal(inline.state, 'ready');
  assert.equal(inline.total, '2');
  assert.deepEqual([inline.cards[0].text, inline.cards[0].avatar, inline.cards[0].likes, inline.cards[0].badges[0], inline.cards[0].replies[0].text],
    ['好\n第二行', '', '5', '作者', '嗯'], 'the offline page policy keeps external pictures out');
  assert.deepEqual(plain(inline.cards[0].replies[0].images), []);
  assert.match(inline.cards[0].time, /^2023-11-1\d \d\d:\d\d$/);
  assert.equal(Cards.fromData('{"items":[]}').state, 'empty');
  assert.equal(Cards.fromData('{"error":"评论加载失败","items":[]}'), null);
  assert.equal(Cards.fromData('{"rows":[1,2]}'), null);
  assert.equal(Cards.fromData('{'), null);

  const marker = id => `[[LEGADO_READER_ACTION_V3:${id}${'%22'.repeat(3000)}]]`;
  const text = `第一章 标题${marker('t')}\n　　第一段。${marker('a')}\n　　前半。${marker('b')}后半。${marker('c')}${marker('d')}\n` +
    `　　单独一行的。\n${marker('e')}\n${marker('f')}　　写在前面的。\n[[LEGADO_READER_IMAGE:x]]\n${marker('g')}`;
  const quote = id => { const range = Cards.quoteRange(text, marker(id)); return range && text.substring(range[0], range[1]); };
  assert.deepEqual(['t', 'a', 'b', 'c', 'd', 'e', 'f', 'g'].map(quote),
    ['第一章 标题', '第一段。', '前半。', '后半。', '后半。', '单独一行的。', '写在前面的。', '写在前面的。']);
  assert.equal(Cards.quoteRange(text, marker('none')), null);
  assert.equal(Cards.quoteRange(marker('a'), marker('a')), null);
  assert.equal(Cards.isChapterEntry('本章说', ''), true);
  assert.equal(Cards.isChapterEntry('12', '章评'), false);
  assert.equal(Cards.isChapterEntry('查看', '本章说'), true);
}
console.log('PASS: untrusted results are bounded and every entry finds the text it comments on');

// ---------------------------------------------------------------- 读取时序

const readerSource = stripTypeScriptTypes(read('ets/core/reader/ReaderCommentCardsReader.ts').replace(/^import .*;\n/gm, '')
  .replace(/^export /gm, '')) + '\nglobalThis.Reader = ReaderCommentCardsReader;';
function reading(pageAt) {
  let now = 0;
  const timers = [];
  const calls = [];
  const context = vm.createContext({ ReaderCommentCards: Cards, Date: { now: () => now },
    setTimeout: (fn, ms) => { timers.push({ at: now + ms, fn }); return timers.length; } });
  vm.runInContext(readerSource, context);
  let injected = false;
  const phases = [];
  const reader = new context.Reader(() => 'SCRIPT', async code => {
    calls.push(code);
    if (code === 'SCRIPT') { injected = true; return ''; }
    if (code === Cards.READ) {
      if (!injected) return '""';
      const value = pageAt(now, calls);
      if (value instanceof Error) throw value;
      return JSON.stringify(JSON.stringify(value));
    }
    return '1';
  }, () => { if (phases.at(-1) !== reader.phase) phases.push(reader.phase); });
  const flush = async () => { for (let i = 0; i < 20; i++) await Promise.resolve(); };
  return { reader, phases, calls, now: () => now, async advance(ms) {
    const end = now + ms;
    await flush();
    for (;;) {
      timers.sort((a, b) => a.at - b.at);
      if (!timers.length || timers[0].at > end) break;
      const timer = timers.shift();
      now = timer.at; timer.fn(); await flush();
    }
    now = end;
  } };
}
const cards = (count, replies = 0) => Array.from({ length: count }, (_, index) => ({ id: index + 1, name: `读者${index + 1}`, text: '好',
  canExpand: true, replyCount: '2', replies: index === 0 ? Array.from({ length: replies }, () => ({ name: '乙', text: '嗯' })) : [] }));
{
  // 出卡片后还会补看几次：页面分批画出来的不会漏。
  const h = reading(now => now < 700 ? { state: 'loading' } : { state: 'ready', items: cards(now < 1200 ? 2 : 5), more: true });
  h.reader.start();
  await h.advance(600);
  assert.equal(h.reader.phase, 'loading');
  await h.advance(300);
  assert.equal(h.reader.phase, 'cards');
  assert.equal(h.reader.cards.length, 2);
  await h.advance(3000);
  assert.equal(h.reader.cards.length, 5);
  const reads = h.calls.length;
  await h.advance(20000);
  assert.equal(h.calls.length, reads, 'an idle page is not polled');
  assert.deepEqual(h.phases, ['loading', 'cards']);
}
{
  // 网页还没传完时先出几张，传完再补齐；这期间不去点“加载更多”，也不会退回网页。
  const h = reading(now => now < 3000 ? { state: 'ready', partial: true, items: cards(2) } :
    (now < 3500 ? { state: 'failed' } : { state: 'ready', more: true, items: cards(6) }));
  h.reader.start();
  await h.advance(300);
  assert.deepEqual([h.reader.phase, h.reader.cards.length, h.reader.more], ['cards', 2, 3]);
  await h.advance(5500);
  assert.deepEqual([h.reader.phase, h.reader.cards.length, h.reader.more], ['cards', 6, 1]);
  assert.deepEqual(h.phases, ['loading', 'cards']);
  const stuck = reading(() => ({ state: 'ready', partial: true, items: cards(2) }));
  stuck.reader.start();
  await stuck.advance(16000);
  const reads = stuck.calls.length;
  await stuck.advance(20000);
  assert.deepEqual([stuck.reader.phase, stuck.calls.length], ['cards', reads], 'a page that never finishes is not polled forever');
  assert.equal(stuck.reader.more, 0, 'and stops saying that more is coming');
}
{
  // 网页自己一条一条往外出：来几条接几条，超过 2 秒才来的下一批也不漏；停下来以后才轮到“加载更多”。
  const at = [300, 700, 1300, 2900, 4800, 6800];
  const h = reading(now => ({ state: 'ready', more: true, items: cards(at.filter(time => time <= now).length) }));
  const seen = [];
  h.reader.start();
  for (let step = 0; step < 110; step++) {
    await h.advance(100);
    if (h.reader.cards.length !== seen.at(-1)) seen.push(h.reader.cards.length);
    if (h.reader.cards.length === 3) assert.equal(h.reader.more, 3, 'the list says that it is still reading');
  }
  assert.deepEqual(seen, [0, 1, 2, 3, 4, 5, 6]);
  assert.equal(h.reader.more, 1);
  assert.equal(h.calls.includes(Cards.MORE), false, 'a page that is still going is not asked for more');
  const endless = reading(now => ({ state: 'ready', items: cards(Math.min(250, Math.floor(now / 200))) }));
  endless.reader.start();
  await endless.advance(40000);
  const reads = endless.calls.length;
  await endless.advance(20000);
  assert.equal(endless.calls.length, reads, 'an endless page is not followed forever');
}
{
  // 补的途中列表已经滑到底：补完没有新的就接着去取下一批；途中又补上几条则不用。
  const run = async grows => {
    const h = reading(now => ({ state: 'ready', more: true, partial: now < 1500, items: cards(now < 1000 || !grows ? 2 : 4) }));
    h.reader.start();
    await h.advance(500);
    h.reader.loadMore();
    assert.equal(h.calls.includes(Cards.MORE), false);
    await h.advance(4500);
    return h.calls.filter(code => code === Cards.MORE).length;
  };
  assert.deepEqual([await run(false), await run(true)], [1, 0]);
}
{
  const h = reading(() => ({ state: 'failed' }));
  h.reader.start();
  await h.advance(700);
  assert.equal(h.reader.phase, 'page', 'a page that reports an error is shown as it is');
}
{
  const h = reading(() => ({ state: 'unknown' }));
  h.reader.start();
  await h.advance(4000);
  assert.equal(h.reader.phase, 'loading', 'an unfinished page keeps waiting');
  h.reader.pageReady();
  await h.advance(2000);
  h.reader.pageReady();
  assert.equal(h.reader.phase, 'loading');
  await h.advance(1000);
  assert.equal(h.reader.phase, 'page', 'an unreadable page falls back to the web page');
}
{
  const busy = reading(() => ({ state: 'loading' }));
  busy.reader.start();
  busy.reader.pageReady();
  await busy.advance(5000);
  assert.equal(busy.reader.phase, 'loading');
  await busy.advance(1500);
  assert.equal(busy.reader.phase, 'page', 'a spinner that never leaves does not hide the page forever');
}
{
  const h = reading(() => new Error('controller not attached'));
  h.reader.start();
  await h.advance(12500);
  assert.equal(h.reader.phase, 'page', 'the wait is always bounded');
  const blank = reading(now => now < 400 ? { state: 'empty' } : { state: 'ready', items: cards(1) });
  blank.reader.start();
  await blank.advance(1000);
  assert.deepEqual(blank.phases, ['loading', 'cards'], 'one empty frame is not an empty list');
  const empty = reading(() => ({ state: 'empty' }));
  empty.reader.start();
  await empty.advance(1000);
  assert.equal(empty.reader.phase, 'empty');
}
{
  const h = reading(() => ({ state: 'ready', items: cards(1) }));
  h.reader.start();
  h.reader.stop();
  await h.advance(5000);
  assert.equal(h.reader.phase, 'loading', 'closing stops reading');
  assert.equal(h.calls.length, 0);
}
{
  let extra = 0;
  let replies = 0;
  const h = reading((_now, calls) => ({ state: 'ready', more: true,
    items: cards(2 + (calls.includes(Cards.MORE) ? extra : 0), calls.includes(Cards.expand(1)) ? replies : 0) }));
  h.reader.start();
  await h.advance(4000);
  extra = 3; replies = 1;
  h.reader.loadMore();
  h.reader.loadMore();
  assert.equal(h.reader.more, 2);
  await h.advance(1000);
  assert.equal(h.reader.cards.length, 5);
  assert.equal(h.reader.more, 1);
  assert.equal(h.calls.filter(code => code === Cards.MORE).length, 1);
  const expanded = h.reader.expand(1);
  await h.advance(1000);
  assert.equal(await expanded, true);
  assert.equal(h.reader.cards[0].replies.length, 1);
  h.reader.loadMore();
  await h.advance(9000);
  assert.equal(h.reader.more, 0, 'no further batch means the list has ended');
  const missing = h.reader.expand(2);
  await h.advance(6000);
  assert.equal(await missing, false);
  const again = h.reader.expand(1);
  await h.advance(6000);
  assert.equal(await again, false);
  assert.deepEqual([h.reader.cards[0].canExpand, h.reader.cards[1].canExpand], [false, true],
    'loaded replies stop asking the page, missing ones may be tried again');
  h.reader.cards[0].canExpand = true;
  const none = h.reader.moreReplies(1);
  await h.advance(6000);
  assert.equal(await none, false);
  assert.equal(h.reader.cards[0].canExpand, true, 'the row for the rest stays so it can be tried again');
  h.reader.showPage();
  assert.equal(h.reader.phase, 'page');
  h.reader.showCards();
  assert.equal(h.reader.phase, 'cards', 'the page opened from the cards leads back to them');
}
{
  // 网页点一次给 3 条：连点到多出十来条，每到一批先显示；按钮比回复晚一点换字也不会提前停。
  const total = 40;
  let settledAt = 0;
  let clicks = 0;
  const shown = [];
  const h = reading((now, calls) => {
    const count = calls.filter(code => code === Cards.expand(1)).length;
    if (count !== clicks) { clicks = count; settledAt = now + 500; }
    const replies = Math.min(total, count * 3);
    return { state: 'ready', items: [{ id: 1, name: '甲', text: '好', replyCount: `${total}`, canExpand: count === 0 || now >= settledAt,
      restReplies: total - replies, replies: Array.from({ length: Math.min(30, replies) }, () => ({ name: '乙', text: '嗯' })) }] };
  });
  h.reader.start();
  await h.advance(4000);
  h.reader.expand(1);
  await h.advance(2000);
  assert.deepEqual([h.reader.cards[0].replies.length, h.reader.cards[0].canExpand], [3, true]);
  const more = h.reader.moreReplies(1);
  for (let index = 0; index < 40; index++) { await h.advance(200); shown.push(h.reader.cards[0].replies.length); }
  assert.equal(await more, true);
  assert.deepEqual([...new Set(shown)].filter(count => count > 3), [6, 9, 12, 15], 'every batch shows up as it arrives');
  for (let round = 0; round < 3; round++) { const next = h.reader.moreReplies(1); await h.advance(9000); await next; }
  assert.equal(h.reader.cards[0].replies.length, 30);
  assert.equal(clicks, 10, 'a full card stops asking the page');
  assert.equal(await h.reader.moreReplies(1), false);
  const stopped = h.reader.moreReplies(1);
  h.reader.stop();
  assert.equal(await stopped, false);
}
{
  const h = reading(() => ({ state: 'loading' }));
  h.reader.reset();
  h.reader.show(Cards.fromData('{"items":[{"nickName":"甲","content":"好"}]}'));
  assert.equal(h.reader.phase, 'cards');
  h.reader.show(Cards.fromData('{"items":[]}'));
  assert.equal(h.reader.phase, 'empty');
  h.reader.show(null);
  assert.equal(h.reader.phase, 'page');
}
console.log('PASS: polling settles, falls back to the web page in time and stops when closed');

// ---------------------------------------------------------------- 设置与阅读页

const strip = source => stripTypeScriptTypes(source, { mode: 'strip' });
{
  // LazyForEach 不许 onDatasetChange 和 onDataReloaded、onDataAdd 等旧接口混用，混了会闪退：续读之后再关闭就碰得到。
  const overlay = read('ets/components/reader/ReaderCommentOverlay.ets');
  const cut = (from, to) => overlay.slice(overlay.indexOf(from), overlay.indexOf('\n}\n', overlay.indexOf(to)) + 2);
  const context = vm.createContext({ ReaderCommentCard: class { }, DataOperationType: { ADD: 'add', RELOAD: 'reload' } });
  vm.runInContext(strip(cut('export class ReaderCommentCardItem', 'export class ReaderCommentCardSource').replace(/^export /gm, '')) +
    '\nglobalThis.Source = ReaderCommentCardSource;', context);
  const list = new context.Source();
  const operations = [];
  list.registerDataChangeListener(new Proxy({}, { get: (_target, name) => name === 'onDatasetChange' ? value => operations.push(...plain(value)) :
    () => assert.fail(`${String(name)} must not be mixed with onDatasetChange`) }));
  const batch = ids => ids.map(id => ({ id, text: `t${id}` }));
  list.apply(batch([1, 2]));
  list.getData(0).expanded = true;
  list.apply(batch([1, 2, 3, 4, 5]));
  assert.equal(list.getData(0).expanded, true, 'appending keeps what the reader has opened');
  list.apply([]);
  list.apply([]);
  list.apply(batch([1]));
  assert.deepEqual(operations, [{ type: 'reload' }, { type: 'add', index: 2, count: 3 }, { type: 'reload' }, { type: 'reload' }]);
  assert.equal(list.getData(0).expanded, false);
}
// 离列表末尾还剩几条就取下一批，不等滑到底。
assert.match(read('ets/components/reader/ReaderCommentOverlay.ets'), /end >= this\.source\.totalCount\(\) - MORE_AHEAD\) this\.onMore\(\)/);
{
  // @ObjectLink 的对象当参数传给回调时，编译器会换成没有被观察的原对象：外面改“已展开、正在读”，卡片不会重画。
  const overlay = read('ets/components/reader/ReaderCommentOverlay.ets');
  const card = overlay.slice(overlay.indexOf('struct ReaderCommentCardView'), overlay.indexOf('\n}\n', overlay.indexOf('struct ReaderCommentCardView')));
  assert.match(card, /@ObjectLink item: ReaderCommentCardItem;/);
  assert.doesNotMatch(card, /this\.\w+\([^()\n]*\bthis\.item\s*[,)]/, 'the observed item never travels as an argument');
  assert.match(overlay, /onExpand: \(\): void => this\.toggleReplies\(item\)/, 'the list changes the observed item it holds');
  assert.match(overlay, /onRest: \(\): void => this\.loadRest\(item\)/);
  assert.match(overlay, /if \(ReaderCommentCards\.repliesFull\(item\.card\)\) \{\n\s+this\.onOpenPage\(\);/, 'a full card leads to the page');
  assert.match(overlay, /!item\.card\.canExpand \|\| \(loaded && item\.repliesAsked\)/, 'folding and unfolding again does not click the page');
  assert.match(read('ets/pages/ReadBook.ets'), /onMoreReplies: \(id: number\): Promise<boolean> => this\.readerCommentCards\(\)\.moreReplies\(id\)/);
  // 评论和回复的配图是同一个缩略图组件，都能点开；查看层要盖在评论层上面，不然点了看不见。
  assert.equal(card.match(/ReaderCommentThumb\(\{/g).length, 2);
  assert.equal(card.match(/onOpen: \(spec: ReaderImageViewerSpec\): void => this\.onImage\(spec\)/g).length, 2);
  const readBook = read('ets/pages/ReadBook.ets');
  assert.ok(readBook.indexOf('this.readerImageViewerLayer(this.readerImageViewer)') > readBook.indexOf('this.readerCommentOverlayLayer()'));
  assert.match(readBook, /onImage: \(spec: ReaderImageViewerSpec\): void => \{\n\s+if \(!this\.readerImageViewer\) this\.readerImageViewer = spec;/);
}
const stored = new Map();
const appStorage = new Map();
const context = vm.createContext({ console, AppStorage: { setOrCreate: (key, value) => appStorage.set(key, value) },
  ReaderCommentLine: { DEFAULT: '', normalize: value => value },
  preferences: { getPreferences: async () => ({ get: async (key, fallback) => stored.get(key) ?? fallback,
    put: async (key, value) => { stored.set(key, value); }, flush: async () => {} }) } });
vm.runInContext(strip(read('ets/utils/ReaderCommentCardSettings.ets').replace(/^import .*;\n/gm, '').replace(/^export /gm, '')) +
  '\nglobalThis.Settings = ReaderCommentCardSettings;', context);
const Settings = context.Settings;
{
  const bubble = Settings.DEFAULT;
  const line = Settings.withEntry(bubble, Settings.ENTRY_LINE);
  assert.equal(Settings.opensFull('', line), true, 'underlined text opens the full-screen cards');
  assert.equal(Settings.opensFull('', bubble), false, 'bubbles keep the half-screen panel');
  assert.equal(Settings.opensFull('', Settings.withEntry(line, Settings.ENTRY_OFF)), true, 'hidden entries keep the remembered style');
  const half = Settings.withOpen('', line, false);
  assert.equal(half, '0,0');
  assert.equal(Settings.opensFull(Settings.withOpen(half, bubble, true), line), false, 'each style keeps its own choice');
  assert.equal(Settings.normalizeOpen('9,1,3'), '1,1');
  await Settings.saveOpen({}, '0,1');
  appStorage.clear();
  await Settings.loadOpen({});
  assert.equal(appStorage.get(Settings.OPEN_KEY), '0,1');
  assert.match(read('ets/entryability/EntryAbility.ets'), /ReaderCommentCardSettings\.loadOpen\(this\.context\)/);
}

const source = read('ets/pages/ReadBook.ets');
function method(name) {
  const start = new RegExp(`^  (?:private )?(?:async )?${name}\\(`, 'm').exec(source)?.index;
  assert.notEqual(start, undefined, name);
  return source.slice(start, source.indexOf('\n  }', start) + 4).replace(/^  private /, '  ');
}
function reader(open, card, chapterText) {
  const timers = [];
  const log = [];
  class Quote { chapterIndex = -1; start = -1; end = -1; text = ''; chapter = false; }
  const action = { url: 'https://c.example/p', label: '12', title: '段评', count: '' };
  const host = vm.createContext({ ReaderCommentCards: Cards, ReaderCommentQuote: Quote, ReaderCommentCardSettings: Settings, console,
    ReaderCommentCardsReader: { LOADING: 'loading', PAGE: 'page', MORE_NONE: 0 }, ReaderInvisibleText: { strip: value => value },
    ReaderActionMarker: { parse: marker => marker.includes('TITLE') ? { ...action, label: '本章说', title: '本章说', count: '79条评论' } :
      (marker.includes('LOGIN') ? { ...action, label: '登录', title: '登录' } : action) },
    NativeCommentPage: Object.assign(class { }, { isAction: () => false }), webview: { WebviewController: class { } },
    HdsFeedback: { showToast: text => log.push(text) }, setTimeout: fn => { timers.push(fn); return timers.length; }, clearTimeout() { } });
  const names = ['prepareReaderCommentOverlay', 'readerCommentQuoteOf', 'readerCommentOpensFull', 'onReaderCommentPanelVisibleChanged',
    'onReaderCommentSheetChanged', 'closeReaderCommentPanel', 'resetReaderCommentPanelState', 'runReaderCommentQuoteAction',
    'isReaderCommentAction', 'isReaderParagraphCommentAction', 'listenFromReaderOffset'];
  const page = vm.runInContext(strip(`({${names.map(method).join(',')}})`), host);
  Object.assign(page, { showReaderCommentPanel: false, showReaderCommentSheet: false, readerCommentOverlay: false, currentChapterIndex: 3,
    readerCommentOpen: open, readerCommentCard: card, readerCommentPanelReadyTimerId: -1, readerAnnotationSettings: { autoPanel: false },
    readerContinuousSourceOf: index => index === 3 ? chapterText : (index === 4 ? '下一章\n　　开头一段。[[LEGADO_READER_ACTION_V3:NEXT]]' : ''),
    getChapterTitle: index => index === 4 ? '下一章' : '第四章', clearReaderCommentFocus() { log.push('unfocus'); }, restoreReaderKeyboardFocus() { },
    readerCommentCards: () => ({ reset: () => log.push('reset'), stop() { } }), readerAnnotationRangesFor: () => [],
    createReaderAnnotation: async (...args) => { log.push(args); }, copyReaderCommentQuote: text => log.push(`copy:${text}`),
    restartTtsAtSourceOffset: offset => log.push(`restart:${offset}`), startTtsReadingFromCurrentPosition: async (...args) => { log.push(['start', args[3]]); } });
  const show = value => { page.showReaderCommentPanel = value; page.onReaderCommentPanelVisibleChanged(); };
  return { page, log, timers, show };
}
{
  const line = Settings.withEntry(Settings.DEFAULT, Settings.ENTRY_LINE);
  const marker = '[[LEGADO_READER_ACTION_V3:A]]';
  const text = `第四章\n　　一段原文。${marker}\n　　第二段。`;
  const h = reader('', line, text);
  h.page.prepareReaderCommentOverlay(marker);
  h.show(true);
  assert.equal(h.page.readerCommentOverlay, true);
  assert.equal(h.page.showReaderCommentSheet, false, 'only one of the two containers is shown');
  assert.deepEqual(plain(h.page.readerCommentQuote), { chapterIndex: 3, start: 6, end: 11, text: '一段原文。', chapter: false });
  assert.equal(h.page.readerCommentOverlayCount, '12 条评论');
  h.page.runReaderCommentQuoteAction('copy');
  h.page.runReaderCommentQuoteAction('underline');
  assert.deepEqual(plain(h.log.slice(-2)), ['copy:一段原文。', [3, 6, 11, false, false]]);
  assert.equal(h.page.showReaderCommentPanel, true, 'copying and underlining stay in the comments');
  h.page.readerAnnotationRangesFor = () => [{ start: 6, end: 11, annotation: { excerpt: false } }];
  h.page.runReaderCommentQuoteAction('underline');
  assert.equal(h.log.at(-1), '这段已经划过线');
  h.page.runReaderCommentQuoteAction('excerpt');
  assert.deepEqual(plain(h.log.at(-1)), [3, 6, 11, false, true]);
  h.page.runReaderCommentQuoteAction('listen');
  assert.equal(h.page.showReaderCommentPanel, false);
  assert.deepEqual(plain(h.log.at(-1)), ['start', 6]);
  assert.equal(h.page.readerCommentOverlay, true, 'the layer stays mounted while it fades');
  h.timers.at(-1)();
  assert.equal(h.page.readerCommentOverlay, false, 'and is always cleaned up afterwards');

  h.page.prepareReaderCommentOverlay('[[LEGADO_READER_ACTION_V3:TITLE]]');
  assert.deepEqual([h.page.readerCommentQuote.chapter, h.page.readerCommentQuote.text, h.page.readerCommentOverlayCount], [true, '第四章', '79 条评论']);
  h.page.runReaderCommentQuoteAction('copy');
  h.page.readerCommentOverlay = false;
  h.page.prepareReaderCommentOverlay('[[LEGADO_READER_ACTION_V3:NEXT]]');
  assert.deepEqual([h.page.readerCommentQuote.chapterIndex, h.page.readerCommentQuote.text], [4, '开头一段。']);
  h.page.prepareReaderCommentOverlay('');
  assert.equal(h.page.readerCommentOverlay, false, 'a custom source button keeps the panel');
  h.page.prepareReaderCommentOverlay('[[LEGADO_READER_ACTION_V3:LOGIN]]');
  assert.equal(h.page.readerCommentOverlay, false);

  const bubble = reader('', Settings.DEFAULT, text);
  bubble.page.prepareReaderCommentOverlay(marker);
  bubble.show(true);
  assert.deepEqual([bubble.page.readerCommentOverlay, bubble.page.showReaderCommentSheet], [false, true]);
  assert.deepEqual([bubble.page.readerCommentQuote.text, bubble.page.readerCommentOverlayCount], ['一段原文。', '12 条评论'],
    'the half sheet also knows the paragraph, for its header in wide windows');
  bubble.page.showReaderCommentSheet = false;
  bubble.page.onReaderCommentSheetChanged();
  assert.equal(bubble.page.showReaderCommentPanel, false, 'dragging the sheet away closes the comments');
  bubble.page.resetReaderCommentPanelState();
  bubble.page.prepareReaderCommentOverlay('[[LEGADO_READER_ACTION_V3:LOGIN]]');
  assert.deepEqual([bubble.page.readerCommentQuote.text, bubble.page.readerCommentOverlayCount], ['', ''],
    'a page that is not about comments does not show the previous paragraph');
}
{
  // 书源自取的评论：一章停稳后备一次上下文；只是路过、退到后台的不备，回来再备。
  const timers = [];
  const prepared = [];
  let finish = () => { };
  const host = vm.createContext({ HttpClient: class { }, setTimeout: fn => timers.push(fn),
    NativeCommentPage: { SCHEME: 'legado-native-page:', isAction: url => url.startsWith('legado-native-page:') },
    ReaderActionMarker: { findFirst: (text, from = 0) => {
      const match = /\[(.+?)\]/g; match.lastIndex = from;
      const found = match.exec(text);
      return found ? { data: { url: found[1] }, end: match.lastIndex } : null;
    } },
    NativeSourceService: { prepareCommentPage: (_source, _http, _book, chapter, action) => {
      prepared.push([chapter.url, action]);
      return new Promise(resolve => { finish = resolve; });
    } } });
  const page = vm.runInContext(strip(`({${['prepareReaderCommentsLater', 'firstReaderInlineCommentAction'].map(method).join(',')}})`), host);
  Object.assign(page, { book: { bookUrl: '/b' }, chapters: [{ url: '/1' }, { url: '/2' }], currentChapterIndex: 0, readerPageVisible: true,
    readerCommentPreparedKey: '', pagedContentText: '一[https://c.example/1]二[legado-native-page:a]三[legado-native-page:b]',
    currentReaderSource: () => ({ bookSourceUrl: 's' }), readerParagraphCommentsEnabledForPagination: () => true });
  const flush = () => new Promise(resolve => setImmediate(resolve));
  const later = async () => { page.prepareReaderCommentsLater(); timers.splice(0).forEach(fn => fn()); await flush(); };
  await later(); await later();
  assert.deepEqual(prepared, [['/1', 'legado-native-page:a']], 'each chapter is prepared once');
  page.readerPageVisible = false;
  finish(false); await flush();
  page.readerPageVisible = true;
  await later();
  assert.equal(prepared.length, 2, 'a preparation cut short by leaving the page is made up for');
  page.currentChapterIndex = 1;
  page.prepareReaderCommentsLater();
  page.currentChapterIndex = 0;
  timers.splice(0).forEach(fn => fn());
  assert.equal(prepared.length, 2, 'passing through a chapter sends nothing');
  page.pagedContentText = '一[https://c.example/1]二';
  page.currentChapterIndex = 1;
  await later();
  page.readerParagraphCommentsEnabledForPagination = () => false;
  page.currentChapterIndex = 0;
  await later();
  assert.equal(prepared.length, 2, 'web comments and switched-off comments need no preparation');
}
assert.match(source, /\.bindSheet\(\$\$this\.showReaderCommentSheet, this\.readerCommentSheetContent\(\)/);
assert.match(method('openReaderSourceAction'), /if \(this\.readerCommentOverlay && !this\.showReaderCommentPanel\) return;/);
assert.match(method('openReaderCommentPanel'), /prepareReaderCommentOverlay\(marker\);\n    this\.showReaderCommentPanel = true;/);
console.log('PASS: each entry style keeps its own way to open comments; quote actions and cleanup');
