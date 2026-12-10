import fs from '@ohos.file.fs';
import util from '@ohos.util';
import { image } from '@kit.ImageKit';
import { Context } from '@kit.AbilityKit';
import { subjectSegmentation } from '@kit.CoreVisionKit';

/** 收拾好、可以当摆件的一张图：缓存目录里的 PNG，以及裁掉透明边以后的宽高比。 */
export class PreparedOrnamentImage {
  path: string = '';
  aspect: number = 1;
  /** 整张图没有一点透明：四周会带着原来的底色。 */
  opaque: boolean = false;
}

/** 解码出来的工作图最长边；再大扫透明边太慢，摆件也用不上。 */
const WORK_SIDE: number = 1024;
/** 存下来的摆件图最长边（书柜里最高 130vp，约四倍）。 */
const OUTPUT_SIDE: number = 560;
/** 透明度高于这个才算“有东西”，抠图边缘的淡淡一圈不算。 */
const ALPHA_EDGE: number = 8;

/**
 * 用户摆件的图片处理：解码、裁掉四周透明边、缩到合适大小、存成 PNG。
 * SVG 交给隐藏的网页画成 PNG（ArkUI 的 Image 画 SVG 时渐变只剩一个颜色），页面内容由 svgHtml 生成。
 */
export class ShelfOrnamentImage {
  static isSvg(uriOrPath: string): boolean {
    let text = uriOrPath || '';
    try {
      text = decodeURIComponent(text);
    } catch (_) {
      // 地址里有不成对的 %，按原样判断。
    }
    return /\.svg$/i.test(text.split('?')[0]);
  }

  static async decodeUri(uriOrPath: string, maxSide: number = WORK_SIDE): Promise<image.PixelMap> {
    const file = fs.openSync(uriOrPath, fs.OpenMode.READ_ONLY);
    try {
      return await ShelfOrnamentImage.decodeSource(image.createImageSource(file.fd), maxSide);
    } finally {
      fs.closeSync(file);
    }
  }

  static async decodeBuffer(buffer: ArrayBuffer, maxSide: number = WORK_SIDE): Promise<image.PixelMap> {
    return ShelfOrnamentImage.decodeSource(image.createImageSource(buffer), maxSide);
  }

  static readBytes(uriOrPath: string): Uint8Array {
    const file = fs.openSync(uriOrPath, fs.OpenMode.READ_ONLY);
    try {
      const size = fs.statSync(file.fd).size;
      const buffer = new ArrayBuffer(size);
      let offset = 0;
      while (offset < size) {
        const read = fs.readSync(file.fd, buffer, { offset: offset, length: size - offset });
        if (read <= 0) break;
        offset += read;
      }
      return new Uint8Array(buffer, 0, offset);
    } finally {
      fs.closeSync(file);
    }
  }

  /** data:image/png;base64,… → 字节。 */
  static dataUrlBytes(dataUrl: string): ArrayBuffer {
    const comma = dataUrl.indexOf(',');
    const bytes = new util.Base64Helper().decodeSync(comma >= 0 ? dataUrl.substring(comma + 1) : dataUrl);
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength) as ArrayBuffer;
  }

  /**
   * 裁掉四周透明的边、缩到最长边 OUTPUT_SIDE，存成缓存目录里的 PNG。传进来的图用完就释放。
   */
  static async prepare(context: Context, source: image.PixelMap): Promise<PreparedOrnamentImage> {
    let trimmed: image.PixelMap | null = null;
    try {
      const info = await source.getImageInfo();
      let width = info.size.width;
      let height = info.size.height;
      if (width <= 0 || height <= 0) throw new Error('图片是空的');
      const longest = Math.max(width, height);
      if (longest > WORK_SIDE) {
        try {
          await source.scale(WORK_SIDE / longest, WORK_SIDE / longest);
          const scaled = await source.getImageInfo();
          width = scaled.size.width;
          height = scaled.size.height;
        } catch (_) {
          // 缩不了就按原尺寸扫，只是慢一点。
        }
      }
      const stride = source.getBytesNumberPerRow();
      const buffer = new ArrayBuffer(source.getPixelBytesNumber());
      await source.readPixelsToBuffer(buffer);
      const bytes = new Uint8Array(buffer);
      const fourBytes = stride >= width * 4;
      let left = 0;
      let top = 0;
      let right = width - 1;
      let bottom = height - 1;
      let opaque = true;
      if (fourBytes) {
        left = width;
        top = height;
        right = -1;
        bottom = -1;
        for (let y = 0; y < height; y++) {
          const row = y * stride;
          for (let x = 0; x < width; x++) {
            const alpha = bytes[row + x * 4 + 3];
            if (alpha < 250) opaque = false;
            if (alpha <= ALPHA_EDGE) continue;
            if (x < left) left = x;
            if (x > right) right = x;
            if (y < top) top = y;
            if (y > bottom) bottom = y;
          }
        }
        if (right < left || bottom < top) throw new Error('图片是全透明的');
      }
      const cropWidth = right - left + 1;
      const cropHeight = bottom - top + 1;
      // 按行把留下的那块拷成一张新图，不依赖原图能不能裁（抠图结果不一定可编辑）。
      const out = new Uint8Array(cropWidth * cropHeight * 4);
      if (fourBytes) {
        for (let y = 0; y < cropHeight; y++) {
          const from = (top + y) * stride + left * 4;
          out.set(bytes.subarray(from, from + cropWidth * 4), y * cropWidth * 4);
        }
        trimmed = await image.createPixelMap(out.buffer, {
          size: { width: cropWidth, height: cropHeight },
          srcPixelFormat: info.pixelFormat,
          pixelFormat: info.pixelFormat,
          alphaType: info.alphaType,
          editable: true
        });
      } else {
        trimmed = source;
      }
      const shrink = Math.min(1, OUTPUT_SIDE / Math.max(cropWidth, cropHeight));
      if (shrink < 1) await trimmed.scale(shrink, shrink);
      const packer = image.createImagePacker();
      let data: ArrayBuffer;
      try {
        data = await packer.packToData(trimmed, { format: 'image/png', quality: 100 });
      } finally {
        packer.release();
      }
      const path = `${context.cacheDir}/shelf_ornament_${Date.now()}.png`;
      const file = fs.openSync(path, fs.OpenMode.CREATE | fs.OpenMode.WRITE_ONLY | fs.OpenMode.TRUNC);
      try {
        fs.writeSync(file.fd, data);
      } finally {
        fs.closeSync(file);
      }
      const prepared = new PreparedOrnamentImage();
      prepared.path = path;
      prepared.aspect = cropWidth / cropHeight;
      prepared.opaque = fourBytes && opaque;
      return prepared;
    } finally {
      if (trimmed && trimmed !== source) ShelfOrnamentImage.release(trimmed);
      ShelfOrnamentImage.release(source);
    }
  }

  /** 这台设备能不能用系统的主体分割抠图。 */
  static canCutout(): boolean {
    return canIUse('SystemCapability.AI.Vision.SubjectSegmentation');
  }

  /**
   * 用系统的主体分割把照片里的主体抠出来（人、宠物、杯子这类），再收拾成摆件图。
   * 没认出主体时抛出“没认出照片里的主体”。
   */
  static async cutoutUri(context: Context, uriOrPath: string): Promise<PreparedOrnamentImage> {
    const photo = await ShelfOrnamentImage.decodeUri(uriOrPath, WORK_SIDE);
    let inited = false;
    try {
      inited = await subjectSegmentation.init();
      const result = await subjectSegmentation.doSegmentation({ pixelMap: photo }, {
        maxCount: 1,
        enableSubjectDetails: false,
        enableSubjectForegroundImage: true
      });
      const foreground = result && result.subjectCount > 0 && result.fullSubject ?
        result.fullSubject.foregroundImage : undefined;
      if (!foreground) throw new Error('没认出照片里的主体');
      return await ShelfOrnamentImage.prepare(context, foreground);
    } finally {
      ShelfOrnamentImage.release(photo);
      if (inited) {
        subjectSegmentation.release().catch((): void => {
        });
      }
    }
  }

  /** 一张图片地址直接收拾成摆件图。 */
  static async prepareUri(context: Context, uriOrPath: string): Promise<PreparedOrnamentImage> {
    return ShelfOrnamentImage.prepare(context, await ShelfOrnamentImage.decodeUri(uriOrPath));
  }

  static release(map: image.PixelMap | null | undefined): void {
    if (!map) return;
    map.release().catch((): void => {
    });
  }

  static removeTemp(path: string): void {
    if (!path) return;
    try {
      if (fs.accessSync(path)) fs.unlinkSync(path);
    } catch (_) {
      // 缓存目录里的，清不掉也无妨。
    }
  }

  /**
   * 把 SVG 画成 PNG 的网页：按 viewBox（没有就按宽高）定比例，最长边画到 OUTPUT_SIDE，
   * 结果放在 window.__ornament（data: 地址；出错时是 error: 开头的说明）。
   * SVG 当图片加载，里面的脚本不会运行，也不会去取外部资源。
   */
  static svgHtml(svgBytes: Uint8Array): string {
    const base64 = new util.Base64Helper().encodeToStringSync(svgBytes);
    return `<!doctype html><html><head><meta charset="utf-8"></head><body style="margin:0;background:transparent"><script>
(function () {
  function done(value) { window.__ornament = value; }
  try {
    var bin = atob('${base64}');
    var arr = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) arr[i] = bin.charCodeAt(i);
    var text = new TextDecoder('utf-8').decode(arr);
    var doc = new DOMParser().parseFromString(text, 'image/svg+xml');
    var svg = doc.documentElement;
    if (!svg || svg.nodeName.toLowerCase() !== 'svg') { done('error:不是 SVG 图片'); return; }
    function length(name) {
      var raw = svg.getAttribute(name) || '';
      return raw.indexOf('%') >= 0 ? 0 : (parseFloat(raw) || 0);
    }
    var box = (svg.getAttribute('viewBox') || '').trim().split(/[\\s,]+/).map(Number);
    var w = length('width'), h = length('height');
    var aspect = box.length === 4 && box[2] > 0 && box[3] > 0 ? box[2] / box[3] : (w > 0 && h > 0 ? w / h : 1);
    if ((box.length !== 4 || !(box[2] > 0)) && w > 0 && h > 0) svg.setAttribute('viewBox', '0 0 ' + w + ' ' + h);
    var side = ${OUTPUT_SIDE};
    var W = aspect >= 1 ? side : Math.max(1, Math.round(side * aspect));
    var H = aspect >= 1 ? Math.max(1, Math.round(side / aspect)) : side;
    svg.setAttribute('width', W);
    svg.setAttribute('height', H);
    var img = new Image();
    img.onload = function () {
      var canvas = document.createElement('canvas');
      canvas.width = W;
      canvas.height = H;
      canvas.getContext('2d').drawImage(img, 0, 0, W, H);
      done(canvas.toDataURL('image/png'));
    };
    img.onerror = function () { done('error:这个 SVG 画不出来'); };
    img.src = 'data:image/svg+xml;charset=utf-8,' + encodeURIComponent(new XMLSerializer().serializeToString(svg));
  } catch (e) {
    done('error:' + e);
  }
})();
</script></body></html>`;
  }

  private static async decodeSource(source: image.ImageSource, maxSide: number): Promise<image.PixelMap> {
    try {
      const info = await source.getImageInfo();
      const longest = Math.max(info.size.width, info.size.height, 1);
      const factor = Math.min(1, maxSide / longest);
      return await source.createPixelMap({
        desiredSize: {
          width: Math.max(1, Math.round(info.size.width * factor)),
          height: Math.max(1, Math.round(info.size.height * factor))
        },
        desiredPixelFormat: image.PixelMapFormat.RGBA_8888,
        editable: true
      });
    } finally {
      source.release().catch((): void => {
      });
    }
  }
}
