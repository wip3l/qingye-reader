/*
 * 在书源的评论网页里取出评论，交给阅读页画成卡片。只读页面内容，另外会替用户点“加载更多”“展开回复”。
 *
 * 各家页面的写法不同，取法分两层：先按条目的类名认已核对过的页面；认不出时从头像往外找，
 * 一个头像对应一条评论。条目里的昵称、时间、点赞数按类名和文字样子认。一条也认不出时返回空列表，
 * 阅读页改为直接显示原网页。state：loading 还在读、ready 有评论、empty 页面写明没有评论、
 * failed 页面自己报错、unknown 认不出。
 *
 * 页面在套用深浅色之前整页是 visibility: hidden，所以只用 textContent 和元素尺寸，不用 innerText。
 */
(function () {
  if (window.__legadoCommentCards) return;

  var MAX_ITEMS = 300;
  var MAX_TEXT = 1200;
  var MAX_REPLIES = 30;
  /* 已核对过的条目类名，后面的类名出现时不算（骨架占位）。 */
  var KNOWN_ITEMS = [['para-item'], ['comment-card', 'skeleton-card'], ['comment-item']];
  var TIME = /^(?:发[表布]于\s*)?(?:\d{4}\s*[-\/.年]\s*\d{1,2}(?:\s*[-\/.月]\s*\d{1,2}日?)?|\d{1,2}\s*[-\/月]\s*\d{1,2}日?|\d{1,2}:\d{2}|刚刚|昨天|前天|今天|\d+\s*(?:秒|分钟|小时|天|周|星期|个?月|年)前)(?:[\sT]*\d{1,2}:\d{2}(?::\d{2})?)?/;
  var COUNT = /^\d+(?:[.,]\d+)?\s*[万wWkK千]?\+?$/;
  var REPLY_COUNT = /(?:展开|查看|共|全部)?\s*(\d+(?:\.\d+)?[万wWkK千]?)\s*条?\s*回复/;
  /* 已经给了几条回复，还有剩下的："查看18条回复""展开更多"。 */
  var REST_REPLIES = /^(?:点击)?(?:展开|查看|加载|显示|还有|剩余)[^收]*(?:回复|更多)|^更多回复/;
  var REPLY_ROW = /repl(?:y|ies)[-_]?(?:item|row|card|cell)|(?:sub|child)[\w-]*(?:item|row|card)/i;
  var REPLY_BOX = /repl(?:y|ies)[\w-]*(?:list|box|section|wrap|container|items|area)|(?:sub|child)[\w-]*(?:list|comments?)|^replies$/i;
  var AVATAR = /avatar|head-?(?:img|pic|image|url)|face|portrait|touxiang/i;
  var EMPTY = /(?:还没有|暂无|没有|还没|快来).{0,8}(?:评论|段评|章评|书评|本章说|想法)/;
  var ENDED = /没有更多|到底[了啦]|加载完|已加载全部|已显示全部|the end/i;

  /* 正在取的这条评论用到的表情图：代号到图片地址。 */
  var faces = {};

  var idOf = typeof WeakMap === 'function' ? new WeakMap() : null;
  var byId = {};
  /* 每条评论第一次读到的回复总数：展开以后按钮上写的是剩下几条，不能当成总数。 */
  var totals = {};
  var nextId = 1;

  function cls(el) {
    return (el.getAttribute && el.getAttribute('class')) || '';
  }

  function hasClass(el, name) {
    return (' ' + cls(el).replace(/\s+/g, ' ') + ' ').indexOf(' ' + name + ' ') >= 0;
  }

  function anyClass(el, pattern) {
    var names = cls(el).split(/\s+/);
    for (var i = 0; i < names.length; i++) {
      if (names[i] && pattern.test(names[i])) return true;
    }
    return false;
  }

  function size(el) {
    var rect = el.getBoundingClientRect();
    return [rect.width || 0, rect.height || 0];
  }

  function shown(el) {
    var box = size(el);
    return box[0] > 0 && box[1] > 0;
  }

  function skipped(el) {
    return /^(?:script|style|template|noscript|svg|video|audio|textarea|input|select)$/i.test(el.tagName || '');
  }

  /* 深度优先走一遍；visit 返回 true 表示不再进这个元素里面。 */
  function walk(el, visit) {
    var list = el.children || [];
    for (var i = 0; i < list.length; i++) {
      if (skipped(list[i])) continue;
      if (!visit(list[i])) walk(list[i], visit);
    }
  }

  function find(el, test, skip) {
    var found = null;
    walk(el, function (node) {
      if (found || (skip && skip(node))) return true;
      if (test(node)) {
        found = node;
        return true;
      }
      return false;
    });
    return found;
  }

  function plain(value) {
    return (value || '').replace(/[\s\u3000\u200b\u200c\u200d\ufeff]+/g, ' ').trim();
  }

  function count(value) {
    var match = /\d+(?:[.,]\d+)?\s*[万wWkK千]?\+?/.exec(value || '');
    return match ? match[0].replace(/\s+/g, '') : '';
  }

  function address(value) {
    var url = (value || '').trim();
    if (/^\/\//.test(url)) url = 'https:' + url;
    return /^https?:\/\/\S+$/i.test(url) && url.length <= 2048 ? url : '';
  }

  function imageUrl(img) {
    return address(img.currentSrc) || address(img.src) || address(img.getAttribute('data-src')) ||
      address(img.getAttribute('data-original'));
  }

  function block(el) {
    return /^(?:p|div|li|section|article|blockquote|h\d)$/i.test(el.tagName || '');
  }

  /* 是配图，不是夹在文字里的表情。还没排好版的图没有大小，看类名和说明文字。 */
  function picture(img) {
    var box = size(img);
    if (box[0] > 64 || box[1] > 64) return true;
    return !anyClass(img, /emoji|emot|face|bq/i) &&
      (anyClass(img, /image|img|pic|photo/i) || /(?:图片|配图|照片)$/.test(plain(img.getAttribute('alt'))));
  }

  function collect(img, images) {
    var url = imageUrl(img);
    if (url && images.length < 3 && images.indexOf(url) < 0) images.push(url);
  }

  /* 正文文字：换行保留，表情图换成它的说明文字，配图收进 images。 */
  function content(el, images, skip) {
    var out = '';
    var keep = typeof getComputedStyle === 'function' && /^(?:pre|break)/.test(getComputedStyle(el).whiteSpace || '');
    function visit(node) {
      var list = node.childNodes || [];
      for (var i = 0; i < list.length; i++) {
        var child = list[i];
        if (child.nodeType === 3) {
          out += (child.nodeValue || '').replace(keep ? /[^\S\n]+/g : /\s+/g, ' ');
          continue;
        }
        if (child.nodeType !== 1 || skipped(child) || (skip && skip(child))) continue;
        var tag = (child.tagName || '').toLowerCase();
        if (tag === 'br') {
          out += '\n';
          continue;
        }
        if (tag === 'img') {
          if (picture(child)) {
            if (!within(child, el, AVATAR)) collect(child, images);
          } else {
            var alt = plain(child.getAttribute('alt'));
            if (alt && alt.length <= 12) {
              var token = /^\[.*\]$/.test(alt) ? alt : '[' + alt + ']';
              if (imageUrl(child)) faces[token] = imageUrl(child);
              out += token;
            }
          }
          continue;
        }
        if (block(child) && out && !/\n\s*$/.test(out)) out += '\n';
        visit(child);
        if (anyClass(child, /[-_]at$|reply-?to/i)) out += ' ';
        if (block(child) && out && !/\n\s*$/.test(out)) out += '\n';
      }
    }
    visit(el);
    return out.replace(/[\u200b\ufeff]/g, '').replace(/[ \t\u00a0]*\n[ \t\u00a0]*/g, '\n').replace(/\n{2,}/g, '\n').trim();
  }

  /* 自己直接带文字的元素，按出现顺序。 */
  function leaves(el, skip) {
    var out = [];
    walk(el, function (node) {
      if (skip && skip(node)) return true;
      var own = '';
      var list = node.childNodes || [];
      for (var i = 0; i < list.length; i++) {
        if (list[i].nodeType === 3) own += list[i].nodeValue || '';
      }
      own = plain(own);
      if (own) out.push({ el: node, text: own });
      return false;
    });
    return out;
  }

  function within(el, root, pattern) {
    for (var node = el; node && node !== root; node = node.parentElement) {
      if (anyClass(node, pattern)) return true;
    }
    return false;
  }

  function contains(root, el) {
    for (var node = el; node; node = node.parentElement) {
      if (node === root) return true;
    }
    return false;
  }

  function replyBox(node) {
    return anyClass(node, REPLY_BOX);
  }

  /* ---------------------------------------------------------------- 找条目 */

  function knownItems() {
    for (var k = 0; k < KNOWN_ITEMS.length; k++) {
      var names = KNOWN_ITEMS[k];
      var out = [];
      walk(document.body, function (node) {
        if (!hasClass(node, names[0])) return false;
        for (var i = 1; i < names.length; i++) {
          if (hasClass(node, names[i])) return true;
        }
        out.push(node);
        return true;
      });
      if (out.length > 0) return out;
    }
    return [];
  }

  function avatarLike(el) {
    if (anyClass(el, /frame|level|badge|logo|cover/i)) return false;
    var box = size(el);
    if (box[0] < 18 || box[0] > 84 || Math.abs(box[0] - box[1]) > box[0] * 0.2) return false;
    if (anyClass(el, AVATAR)) return true;
    return /^img$/i.test(el.tagName || '') && !anyClass(el, /emoji|emot|icon|bq/i);
  }

  /* 一块里有没有时间，以及去掉头像后有没有像样的文字。 */
  function commentLike(el) {
    var skip = function (node) { return replyBox(node) || anyClass(node, AVATAR); };
    var list = leaves(el, skip);
    var time = false;
    var number = false;
    var words = 0;
    for (var i = 0; i < list.length; i++) {
      if (TIME.test(list[i].text)) time = true;
      else if (COUNT.test(list[i].text)) number = true;
      else words++;
    }
    return words >= 2 && (time || number);
  }

  /* 从头像往外找：同一种头像里，每个头像外面只含它自己的最大一块就是一条评论。 */
  function guessedItems() {
    var groups = {};
    var order = [];
    walk(document.body, function (node) {
      if (!avatarLike(node)) return false;
      if (within(node, document.body, /repl(?:y|ies)|sub-?comment|child/i)) return true;
      var key = Math.round(size(node)[0] / 4) + '|' + cls(node).split(/\s+/)[0].replace(/\d+/g, '');
      if (!groups[key]) {
        groups[key] = [];
        order.push(key);
      }
      groups[key].push(node);
      return true;
    });
    var best = [];
    for (var g = 0; g < order.length; g++) {
      var avatars = groups[order[g]];
      var items = [];
      for (var i = 0; i < avatars.length; i++) {
        var item = itemAround(avatars[i], avatars);
        if (item && items.indexOf(item) < 0) items.push(item);
      }
      if (items.length > best.length) best = items;
    }
    return best;
  }

  function itemAround(avatar, avatars) {
    var node = avatar.parentElement;
    var found = null;
    while (node && node !== document.body && node !== document.documentElement) {
      var inside = 0;
      for (var i = 0; i < avatars.length && inside < 2; i++) {
        if (contains(node, avatars[i])) inside++;
      }
      if (inside > 1) break;
      if (!found) {
        if (commentLike(node)) found = node;
      } else if (avatars.length > 1 || (anyClass(node, /item|card|comment|cell/i) && !anyClass(node, /list|page|main|panel|container/i))) {
        found = node;
      }
      node = node.parentElement;
    }
    return found;
  }

  function items() {
    if (!document.body) return [];
    var known = knownItems();
    return known.length > 0 ? known : guessedItems();
  }

  /* ---------------------------------------------------------------- 条目里的各项 */

  function avatarOf(el, skip) {
    var url = '';
    find(el, function (node) {
      if (anyClass(node, /frame|level|badge/i)) return false;
      if (/^img$/i.test(node.tagName || '') && (within(node, el, AVATAR) || avatarLike(node))) {
        url = imageUrl(node);
        return !!url;
      }
      if (anyClass(node, AVATAR) && typeof getComputedStyle === 'function') {
        var match = /url\(["']?([^"')]+)["']?\)/.exec(getComputedStyle(node).backgroundImage || '');
        url = match ? address(match[1]) : '';
        return !!url;
      }
      return false;
    }, skip);
    return url;
  }

  function nameOf(el, texts) {
    for (var i = 0; i < texts.length; i++) {
      if (texts[i].text.length <= 40 && within(texts[i].el, el, /(?:^|[-_])(?:nick(?:name)?|u?name|user-?name)$|nickname|username/i)) return texts[i];
    }
    for (var j = 0; j < texts.length; j++) {
      var text = texts[j].text;
      if (text.length <= 24 && !TIME.test(text) && !COUNT.test(text) && !REPLY_COUNT.test(text)) return texts[j];
    }
    return null;
  }

  function timeOf(el, texts) {
    for (var i = 0; i < texts.length; i++) {
      var node = texts[i].el;
      if (texts[i].text.length <= 32 && (/^time$/i.test(node.tagName || '') || within(node, el, /(?:^|[-_])(?:time|date)/i))) return texts[i];
    }
    for (var j = 0; j < texts.length; j++) {
      if (texts[j].text.length <= 32 && TIME.test(texts[j].text)) return texts[j];
    }
    return null;
  }

  /* 配图不一定在正文那一块里，也有和正文并排放的：整条里再找一遍。头像、等级和小图标不算。 */
  function picturesOf(el, skip, images) {
    var avatar = avatarOf(el, skip);
    walk(el, function (node) {
      if ((skip && skip(node)) || anyClass(node, AVATAR) || anyClass(node, /frame|level|badge|medal|logo|icon|emoji|emot/i)) return true;
      if (!/^img$/i.test(node.tagName || '')) return false;
      var box = size(node);
      var small = box[0] > 0 && box[1] > 0 && box[0] <= 64 && box[1] <= 64;
      if (!small && picture(node) && imageUrl(node) !== avatar) collect(node, images);
      return true;
    });
    return images;
  }

  function bodyOf(el, skip, used) {
    var images = [];
    var text = '';
    var named = false;
    var node = find(el, function (candidate) {
      if (!anyClass(candidate, /(?:^|[-_])(?:content|body|text|msg|message|desc|detail)$/i)) return false;
      for (var i = 0; i < used.length; i++) {
        if (used[i] && contains(candidate, used[i].el)) return false;
      }
      named = true;
      images = [];
      text = content(candidate, images, skip);
      return !!text || images.length > 0;
    }, skip);
    if (node) return { text: text, images: picturesOf(el, skip, images) };
    images = picturesOf(el, skip, []);
    /* 正文那一块是空的、旁边有图：只发了图，别拿标签之类的文字顶上。 */
    if (named && images.length > 0) return { text: '', images: images };
    /* 没有认得的类名：自带文字最长的一处；它的上一级只比它多同一段的几行时取上一级。 */
    var longest = null;
    var list = leaves(el, skip);
    for (var i = 0; i < list.length; i++) {
      var taken = false;
      for (var j = 0; j < used.length; j++) taken = taken || (used[j] && used[j].el === list[i].el);
      if (taken || TIME.test(list[i].text) || COUNT.test(list[i].text) || REPLY_COUNT.test(list[i].text)) continue;
      if (!longest || list[i].text.length > longest.text.length) longest = list[i];
    }
    if (!longest) return { text: '', images: images };
    var inside = [];
    var words = content(longest.el, inside, skip);
    return { text: words, images: inside.concat(images.filter(function (url) { return inside.indexOf(url) < 0; })).slice(0, 3) };
  }

  function badgesOf(el, texts, name) {
    var out = [];
    for (var i = 0; i < texts.length && out.length < 2; i++) {
      var text = texts[i].text;
      if (texts[i] === name || text.length > 8 || COUNT.test(text) || TIME.test(text)) continue;
      if (anyClass(texts[i].el, /badge|(?:^|[-_])(?:author|tag|label|identity)$/i) && !anyClass(texts[i].el, /rating/i) &&
        out.indexOf(text) < 0) out.push(text);
    }
    return out;
  }

  /* 点赞数和回复数：先看类名，点赞没有类名时取昵称、时间之外的第一个数。 */
  function countsOf(el, skip, used) {
    var likes = '';
    var replies = '';
    walk(el, function (node) {
      if (replies) return true;
      if (anyClass(node, /repl(?:y|ies)/i) || !node.children || node.children.length === 0) {
        var match = REPLY_COUNT.exec(plain(node.textContent));
        if (match && plain(node.textContent).length <= 24) {
          replies = match[1];
          return true;
        }
      }
      return false;
    });
    walk(el, function (node) {
      if (likes || (skip && skip(node))) return true;
      if (anyClass(node, /like|digg|zan|praise|agree|thumb|upvote|vote/i) && !anyClass(node, /dislike|unlike/i)) {
        likes = count(plain(node.textContent));
        return !!likes;
      }
      return false;
    });
    var list = leaves(el, skip);
    for (var i = 0; i < list.length; i++) {
      if (!COUNT.test(list[i].text)) continue;
      var taken = false;
      for (var j = 0; j < used.length; j++) taken = taken || (used[j] && contains(used[j].el, list[i].el));
      if (taken || within(list[i].el, el, AVATAR)) continue;
      if (within(list[i].el, el, /repl(?:y|ies)|comment-?(?:num|count)/i)) {
        if (!replies) replies = count(list[i].text);
      } else if (!likes) {
        likes = count(list[i].text);
      }
    }
    return [likes, replies];
  }

  function locationOf(el, skip) {
    var node = find(el, function (candidate) {
      return anyClass(candidate, /(?:^|[-_])(?:loc|location|ip|region|area|address)$/i);
    }, skip);
    return node ? plain(node.textContent).substring(0, 16) : '';
  }

  function record(el, skip) {
    var texts = leaves(el, function (node) { return (skip && skip(node)) || anyClass(node, AVATAR); });
    var name = nameOf(el, texts);
    var time = timeOf(el, texts);
    var body = bodyOf(el, skip, [name, time]);
    var counts = countsOf(el, skip, [name, time]);
    return {
      name: name ? name.text.substring(0, 40) : '',
      avatar: avatarOf(el, skip),
      badges: badgesOf(el, texts, name),
      text: body.text.substring(0, MAX_TEXT),
      images: body.images,
      time: time ? time.text.substring(0, 32) : '',
      place: locationOf(el, skip),
      likes: counts[0],
      replyCount: counts[1]
    };
  }

  /* 一条评论下已经画出来的回复；最多取 MAX_REPLIES 条，hidden 是没取的条数。 */
  function repliesOf(el) {
    var box = find(el, replyBox);
    if (!box) return { list: [], hidden: 0 };
    var rows = [];
    walk(box, function (node) {
      if (!anyClass(node, REPLY_ROW)) return false;
      rows.push(node);
      return true;
    });
    if (rows.length === 0) {
      var children = box.children || [];
      for (var i = 0; i < children.length; i++) {
        if (commentLike(children[i])) rows.push(children[i]);
      }
    }
    var out = [];
    var r = 0;
    for (; r < rows.length && out.length < MAX_REPLIES; r++) {
      var reply = record(rows[r], null);
      if (!reply.text && reply.images.length === 0) continue;
      out.push({ name: reply.name, text: reply.text, images: reply.images, time: reply.time, likes: reply.likes });
    }
    return { list: out, hidden: rows.length - r };
  }

  function identify(el) {
    var id = idOf ? idOf.get(el) : 0;
    if (!id) {
      id = nextId++;
      if (idOf) idOf.set(el, id);
    }
    byId[id] = el;
    return id;
  }

  /* 里面除了自己的文字只有图标。 */
  function iconsOnly(node) {
    var list = node.children || [];
    for (var i = 0; i < list.length; i++) {
      if (plain(list[i].textContent)) return false;
    }
    return true;
  }

  function replyToggle(el) {
    return find(el, function (node) {
      if (anyClass(node, /repl(?:y|ies)[-_]?(?:btn|button|toggle|more|expand|count|num)|(?:expand|show|view)[-_]?(?:repl(?:y|ies)|sub|child)/i) &&
        shown(node)) return true;
      var text = plain(node.textContent);
      return text.length <= 24 && /(?:展开|查看|共|全部)\s*\d*\s*条?\s*回复|^\d+\s*条回复/.test(text) &&
        (/^(?:button|a)$/i.test(node.tagName || '') || iconsOnly(node));
    });
  }

  /* 已有几条回复时，再给几条的按钮。最上面那个展开后多半变成“收起”，这个另放在回复末尾。 */
  function restToggle(el) {
    return find(el, function (node) {
      var text = plain(node.textContent);
      return text.length <= 24 && REST_REPLIES.test(text) && shown(node) &&
        (/^(?:button|a)$/i.test(node.tagName || '') || iconsOnly(node));
    }, function (node) { return anyClass(node, REPLY_ROW); });
  }

  /* 该点哪个按钮。没写“展开”“查看”的，已有回复时再点会收起，不算。 */
  function nextToggle(el, loaded, total) {
    if (loaded === 0) return total && total !== '0' ? replyToggle(el) : null;
    return /^\d+$/.test(total) && parseInt(total, 10) <= loaded ? null : restToggle(el);
  }

  /* 还剩几条没显示，不知道时是 0。按钮上写的可能是剩下的，也可能是总数。 */
  function restOf(toggle, loaded, total) {
    if (!toggle || loaded === 0) return 0;
    var all = /^\d+$/.test(total) ? parseInt(total, 10) : 0;
    var match = /\d+/.exec(plain(toggle.textContent));
    var number = match ? parseInt(match[0], 10) : 0;
    return number > 0 && number !== all ? number : Math.max(0, all - loaded);
  }

  /* ---------------------------------------------------------------- 整页 */

  function outside(list) {
    return function (node) { return list.indexOf(node) >= 0; };
  }

  function moreButton(list) {
    return find(document.body, function (node) {
      if (!shown(node) || node.disabled) return false;
      if (anyClass(node, /load-?more|more-?btn/i) && !anyClass(node, /error|loading|wrap/i)) return true;
      if ((node.getAttribute('id') || '') === 'loadMore') return true;
      return (!node.children || node.children.length === 0) &&
        /^(?:点击)?(?:加载|查看|展开)更多(?:评论)?$/.test(plain(node.textContent));
    }, outside(list));
  }

  function read() {
    var result = { state: 'loading', partial: false, total: '', more: false, items: [] };
    if (!document.body) return JSON.stringify(result);
    /* 页面还没传完（多半在等脚本和样式）：认得的条目已经在的先交出去，别的结论等传完再下。 */
    var early = document.readyState === 'loading';
    var list = early ? knownItems() : items();
    for (var i = 0; i < list.length && result.items.length < MAX_ITEMS; i++) {
      faces = {};
      var item = record(list[i], replyBox);
      if (!item.text && item.images.length === 0) continue;
      item.id = identify(list[i]);
      if (!totals[item.id] && item.replyCount !== '0') totals[item.id] = item.replyCount;
      item.replyCount = totals[item.id] || item.replyCount;
      var replies = repliesOf(list[i]);
      var loaded = replies.list.length + replies.hidden;
      var toggle = nextToggle(list[i], loaded, item.replyCount);
      item.replies = replies.list;
      item.emoji = faces;
      item.canExpand = !!toggle;
      item.restReplies = replies.hidden + restOf(toggle, loaded, item.replyCount);
      result.items.push(item);
    }
    if (early && result.items.length === 0) return JSON.stringify(result);
    var texts = leaves(document.body, outside(list));
    var empty = false;
    var ended = false;
    for (var t = 0; t < texts.length; t++) {
      var text = texts[t].text;
      if (text.length > 48 || !shown(texts[t].el)) continue;
      if (!result.total) {
        var total = /(\d+(?:\.\d+)?[万wWkK千]?\+?)\s*条\s*(?:评论|段评|章评|书评)/.exec(text);
        if (total) result.total = total[1];
      }
      if (EMPTY.test(text)) empty = true;
      if (ENDED.test(text)) ended = true;
    }
    if (result.items.length > 0) {
      result.state = 'ready';
      result.partial = early;
      result.more = !early && !ended && list.length < MAX_ITEMS && (!!moreButton(list) || scrollable(list));
    } else if (empty) {
      result.state = 'empty';
    } else {
      var busy = find(document.body, function (node) {
        return shown(node) && (anyClass(node, /loading|skeleton|spinner|(?:^|-)boot/i) || (node.getAttribute('id') || '') === 'loading');
      });
      var failed = find(document.body, function (node) {
        return shown(node) && !!plain(node.textContent) &&
          (node.getAttribute('role') === 'alert' || anyClass(node, /(?:^|-)error(?:-|$)/i));
      });
      result.state = failed ? 'failed' : (busy || document.readyState !== 'complete' ? 'loading' : 'unknown');
    }
    return JSON.stringify(result);
  }

  function scroller(list) {
    for (var node = list.length > 0 ? list[list.length - 1].parentElement : null; node && node !== document.body; node = node.parentElement) {
      if (node.scrollHeight > node.clientHeight + 8 && typeof getComputedStyle === 'function' &&
        /auto|scroll/.test(getComputedStyle(node).overflowY || '')) return node;
    }
    return document.scrollingElement || document.documentElement;
  }

  function scrollable(list) {
    var node = scroller(list);
    return !!node && node.scrollHeight > node.clientHeight + 8;
  }

  /* 让页面再加载一批：有按钮就点，没有就滚到底，靠滚动加载的页面会自己接着取。 */
  function more() {
    var list = items();
    var button = moreButton(list);
    if (button) {
      button.click();
      return 1;
    }
    var node = scroller(list);
    if (!node) return 0;
    node.scrollTop = 0;
    node.scrollTop = node.scrollHeight;
    if (typeof Event === 'function') {
      node.dispatchEvent(new Event('scroll'));
      window.dispatchEvent(new Event('scroll'));
    }
    return 1;
  }

  function expand(id) {
    var el = byId[id];
    if (!el) return 0;
    var replies = repliesOf(el);
    var toggle = replies.list.length > 0 ? restToggle(el) : replyToggle(el);
    if (!toggle) return 0;
    toggle.click();
    return 1;
  }

  window.__legadoCommentCards = { read: read, more: more, expand: expand };
})();
