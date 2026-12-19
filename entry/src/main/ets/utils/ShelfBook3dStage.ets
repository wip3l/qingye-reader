import {
  Camera, CustomGeometry, Environment, EnvironmentBackgroundType, Geometry, Image as SceneImage, Light, LightType,
  Material, MaterialType, MeshResource, MetallicRoughnessMaterial, Node, PostProcessSettings, PrimitiveTopology, Quaternion,
  RenderParameters, Scene, SceneResourceFactory, Vec2, Vec3
} from '@kit.ArkGraphics3D';

/** 往一块网格里一片片加面（同一种材质的面拼成一块，少建几个网格）。 */
class BookMesh {
  vertices: Vec3[] = [];
  normals: Vec3[] = [];
  uvs: Vec2[] = [];
  indices: number[] = [];

  /** a→b→c→d 从外面看是逆时针；法线取这块面自己的朝向。 */
  quad(a: Vec3, b: Vec3, c: Vec3, d: Vec3, ua: Vec2, ub: Vec2, uc: Vec2, ud: Vec2): void {
    const n = BookMesh.normal(a, b, d);
    const base = this.vertices.length;
    this.vertices.push(a, b, c, d);
    this.normals.push(n, n, n, n);
    this.uvs.push(ua, ub, uc, ud);
    this.indices.push(base, base + 1, base + 2, base, base + 2, base + 3);
  }

  /** 以 center 为中心、沿 ring 一圈的扇形（ring 从外面看逆时针）。 */
  fan(center: Vec3, ring: Vec3[], uv: Vec2): void {
    if (ring.length < 2) return;
    const n = BookMesh.normal(center, ring[0], ring[1]);
    const base = this.vertices.length;
    this.vertices.push(center);
    this.normals.push(n);
    this.uvs.push(uv);
    ring.forEach((point: Vec3): void => {
      this.vertices.push(point);
      this.normals.push(n);
      this.uvs.push(uv);
    });
    for (let index = 0; index < ring.length - 1; index++) this.indices.push(base, base + 1 + index, base + 2 + index);
  }

  get empty(): boolean {
    return this.indices.length === 0;
  }

  geometry(): CustomGeometry {
    const geometry = new CustomGeometry();
    geometry.topology = PrimitiveTopology.TRIANGLE_LIST;
    geometry.vertices = this.vertices;
    geometry.indices = this.indices;
    geometry.normals = this.normals;
    geometry.uvs = this.uvs;
    return geometry;
  }

  static normal(a: Vec3, b: Vec3, d: Vec3): Vec3 {
    const ux = b.x - a.x;
    const uy = b.y - a.y;
    const uz = b.z - a.z;
    const vx = d.x - a.x;
    const vy = d.y - a.y;
    const vz = d.z - a.z;
    const x = uy * vz - uz * vy;
    const y = uz * vx - ux * vz;
    const z = ux * vy - uy * vx;
    const length = Math.sqrt(x * x + y * y + z * z) || 1;
    return { x: x / length, y: y / length, z: z / length };
  }
}

/** 一本书的样子（按书高为 1 的真实尺寸给，搭的时候再换成网格里的单位）。 */
class BookForm {
  hard: boolean = false;
  /** 书板厚、书板比书页多出来的一圈（飘口）；平装的封皮几乎没有厚度、和书页齐平。 */
  board: number = 0.003;
  overhang: number = 0.002;
  /** 书脊鼓出去多少、鼓成什么形：shape 1 是圆弧，越小越平、只在两边圆角。 */
  bulge: number = 0.01;
  shape: number = 1;
  /** 封面上靠书脊的一道沟（精装的书沟、平装的压痕）：离书脊多远、半宽、多深。 */
  grooveAt: number = 0.05;
  grooveHalf: number = 0.004;
  grooveDepth: number = 0.002;
  /** 平装书口那头封皮微微翘起：从封面宽的几成处开始翘、翘多少度。 */
  flareFrom: number = 1;
  flare: number = 0;

  static of(thick: number): BookForm {
    const form = new BookForm();
    if (ShelfBook3dStage.isHardcover(thick)) {
      form.hard = true;
      form.board = Math.min(thick * 0.14, 0.012);
      form.overhang = 0.017;
      form.bulge = thick * 0.3;
      form.shape = 1;
      form.grooveAt = 0.052;
      form.grooveHalf = 0.007;
      form.grooveDepth = Math.min(form.board * 0.45, 0.005);
    } else {
      form.board = Math.min(thick * 0.06, 0.003);
      form.overhang = 0.002;
      form.bulge = thick * 0.07;
      form.shape = 0.2;
      form.grooveAt = 0.036;
      form.grooveHalf = 0.0035;
      form.grooveDepth = Math.min(form.board * 0.5, 0.0012);
      form.flareFrom = 0.8;
      form.flare = 3;
    }
    return form;
  }
}

/**
 * 书柜里抽出来的那一本书的 3D 场景：一本用代码搭的书，封面图运行时贴上去，背景透明，叠在书架上那本书的位置。
 * 整个书架只有这一个场景，第一次抽书时创建，之后换封面、换厚度复用。
 * 书按厚度分两种搭法（见 BookForm、isHardcover）：厚书是精装——书板有厚度、四边比书页多出一圈飘口、靠书脊一道书沟、
 * 圆脊、书头露出堵头布；薄书是平装——封皮薄、和书页齐平、书口那头微微翘起、靠书脊一道压痕、平脊。书页的切口贴一道道
 * 纸页细纹（rawfile shelf/book_pages.png），封底接着封面的底色（取封面右下一块、压暗）。
 *
 * 坐标：书高为 1，书脊中线在原点、沿 y 轴；封面朝 +z，书身往 +x 伸出去。相机在 +z 上正对原点。
 * 立着的书：绕 y 转 90° 时书脊正对相机（和书架上的书脊重合），抽出时转到 TURN_TO、略微低头露出书顶。
 * 平放的书：先转成书脊朝外，再绕视线转 90° 放倒（书头在左），展开时绕横轴抬起来，露出朝上的封面。
 * 开书、关书时还有一段“转正”：从抽出（展开）的样子转到封面正对相机、立着，阅读页就从这块封面放大、缩回到这块封面。
 */
export class ShelfBook3dStage {
  /** 相机竖直视角：小一点透视就缓，书不会夸张地变形。 */
  static readonly FOV: number = 24;
  /** 立着的书抽出后的转角（0 是封面正对）、低头的角度；平放的书展开时抬起的角度。 */
  static readonly TURN_TO: number = 32;
  static readonly PITCH: number = 9;
  static readonly TILT: number = 40;
  /** 抽出后往相机方向挪的距离（书高为 1），近大远小，书显得被拿近了一点。 */
  static readonly FORWARD: number = 0.2;
  /** 平放的书展开后往相机方向挪的距离。 */
  static readonly LIE_FORWARD: number = 0.12;
  /** 3D 画面的高度是书高（平放的书是书长）的几倍。 */
  static readonly STAND_VIEW: number = 1.44;
  static readonly LIE_VIEW: number = 2.3;
  /** 平放的书展开到头时整本抬起多高（vp）。 */
  static readonly LIE_LIFT: number = 10;

  /** 书脊宽 / 书高到这个比例算厚书，按精装搭；架上的书脊也按同一个比例画精装或平装的样子。 */
  static readonly HARDCOVER_RATIO: number = 0.24;

  /** 封面图的宽高比（宽/高）太窄、太宽时收到书的样子。 */
  static clampAspect(aspect: number): number {
    return Math.max(0.58, Math.min(0.82, aspect));
  }

  /** 书脊往外鼓出去多少（书高为 1）；平面画法按它算书脊左边看得到的轮廓。 */
  static spineBulge(thick: number): number {
    return BookForm.of(thick).bulge;
  }

  static isHardcover(thick: number): boolean {
    return thick >= ShelfBook3dStage.HARDCOVER_RATIO;
  }

  /** 拉近 FORWARD 之后书在画面里放大的倍数：调用方据此把书抬起，书底才仍然落在搁板上。 */
  static forwardScale(viewUnits: number): number {
    const distance = viewUnits / (2 * Math.tan(ShelfBook3dStage.FOV * Math.PI / 360));
    return distance / (distance - ShelfBook3dStage.FORWARD);
  }

  /** 立着的书拉近后整体放大了一圈，底边会往下多出一截：抬起同样的高度（书高为 1），书底仍然落在搁板上。 */
  static standingLift(height: number, viewUnits: number): number {
    return (ShelfBook3dStage.forwardScale(viewUnits) - 1) * 0.5 + 1 / height;
  }

  /**
   * 材质自己发的光占多少：全靠灯光封面会发灰发暗，全靠自发光各个面一样亮、没有立体感。
   * 取小一点，主要靠灯光分出封面亮、书脊暗、书顶更亮。
   */
  static readonly GLOW: number = 0.4;
  /**
   * 封面受灯光照的那部分再打个折：自发光、正对着的主光和环境光叠起来，封面比原图亮三到五成，浅色封面冲成一片白
   * （真机实测米色底顶到纯白）。打折后正对着光时大约是原图亮度，侧过去照样变暗。
   */
  static readonly COVER_LIT: number = 0.6;
  /** 书脊外层截图随抽出进度淡掉的曲线：前一小段几乎不动（刚换成 3D 时和架上那条完全一样），转开一半时基本淡完。 */
  static readonly SHADE_FADE = (t: number): number => {
    const x = Math.max(0, Math.min(1, (t - 0.04) / 0.5));
    return x * x * (3 - 2 * x);
  };
  /** 混合时引擎是否已经把颜色乘过透明度（自发光也要跟着乘）。 */
  static readonly SHADE_PREMULTIPLIED: boolean = false;

  scene: Scene | null = null;
  private factory: SceneResourceFactory | null = null;
  private camera: Camera | null = null;
  private pivot: Node | null = null;
  private body: Node | null = null;
  private coverMaterial: MetallicRoughnessMaterial | null = null;
  private spineMaterial: MetallicRoughnessMaterial | null = null;
  /**
   * 书脊外面贴着的一层“架上那条书脊”的截图（带圆柱明暗、书沟、书脚暗角），半透明混合。抽出那一刻完全不透明，
   * 和架上一模一样；随着转出来慢慢变透明，露出下面不带明暗、和封面一样受灯光照的书脊——明暗由灯光给，
   * 书脊转到封面那条棱上和封面连得上（截图里那条棱压着六成的黑，直接受光时封面亮、书脊棱黑，断成两截）。
   */
  private spineShadeMaterial: MetallicRoughnessMaterial | null = null;
  private rearMaterial: MetallicRoughnessMaterial | null = null;
  private pagesMaterial: MetallicRoughnessMaterial | null = null;
  private paperMaterial: Material | null = null;
  private hollowMaterial: Material | null = null;
  private bandMaterial: Material | null = null;
  private spineImage: SceneImage | null = null;
  private spinePlainImage: SceneImage | null = null;
  /** 书脊分两层画（见 spineShadeMaterial）。 */
  private layered: boolean = false;
  /** 现在这本书的各块网格（换一本书整本重搭）；bodyKey 记着按什么尺寸搭的，一样就不重搭。 */
  private parts: Geometry[] = [];
  private meshes: MeshResource[] = [];
  private bodyKey: string = '';
  private image: SceneImage | null = null;
  private imagePath: string = '';
  private lying: boolean = false;
  private thick: number = 0.2;
  private viewUnits: number = 1.44;
  /** 书脊贴的是截图（而不是退回用封面中间一条）。 */
  private usesSnapshot: boolean = false;
  private ensuring: Promise<void> | null = null;

  /** 封面图贴上去之后的宽高比（宽/高），调用方据此算封面在屏幕上的宽度。 */
  coverAspect: number = 0.7;

  /**
   * 准备好给一本书用：贴封面、贴书脊、定厚度、定相机。coverPath 是沙箱里的绝对路径；spinePath 是架子上那条书脊
   * 截下来存成的图（带书名签和明暗），贴到 3D 书脊上，抽出前后看到的书脊才是同一个样子，为空时退回用封面中间一条；
   * thick 是书脊宽/书高；viewUnits 是 3D 画面的高度相当于几个书高。
   * 封面贴不上（不是本地文件、格式不认）返回 false，调用方改用平面画法。
   */
  async prepare(coverPath: string, spinePath: string, thick: number, lying: boolean, viewUnits: number,
    plainSpinePath: string = ''): Promise<boolean> {
    try {
      if (!this.ensuring) this.ensuring = this.ensure();
      await this.ensuring;
      const factory = this.factory;
      if (!factory || !this.coverMaterial || !this.body || !this.camera) return false;
      if (coverPath !== this.imagePath || !this.image) {
        const image = await factory.createImage({ name: 'shelf_book_cover', uri: coverPath });
        if (image.width <= 0 || image.height <= 0) return false;
        const previous = this.image;
        this.image = image;
        this.imagePath = coverPath;
        this.coverMaterial.baseColor.image = image;
        // 只靠灯光照封面会发灰，让它自己再发一部分光，颜色才接近原图。
        this.coverMaterial.emissive.image = image;
        if (this.rearMaterial) {
          this.rearMaterial.baseColor.image = image;
          this.rearMaterial.emissive.image = image;
        }
        try {
          previous?.destroy();
        } catch (_) {
          // 上一张已经释放。
        }
      }
      const aspect = this.image.width / this.image.height;
      this.coverAspect = ShelfBook3dStage.clampAspect(aspect);
      this.lying = lying;
      this.thick = thick;
      this.viewUnits = viewUnits;
      this.body.scale = { x: this.coverAspect, y: 1, z: thick };
      let snapshot = false;
      let layered = false;
      if (spinePath && this.spineMaterial && this.spineShadeMaterial) {
        try {
          const loads: Promise<SceneImage>[] = [factory.createImage({ name: 'shelf_book_spine_image', uri: spinePath })];
          if (plainSpinePath) loads.push(factory.createImage({ name: 'shelf_book_spine_plain_image', uri: plainSpinePath }));
          const images = await Promise.all(loads);
          const spine = images[0];
          const plain: SceneImage | null = images.length > 1 && images[1].width > 0 ? images[1] : null;
          const previousSpine = this.spineImage;
          const previousPlain = this.spinePlainImage;
          this.spineImage = spine;
          this.spinePlainImage = plain;
          if (plain) {
            this.spineMaterial.baseColor.image = plain;
            this.spineMaterial.emissive.image = plain;
            this.spineShadeMaterial.baseColor.image = spine;
            this.spineShadeMaterial.emissive.image = spine;
            layered = true;
          } else {
            this.spineMaterial.baseColor.image = spine;
            this.spineMaterial.emissive.image = spine;
          }
          snapshot = true;
          try {
            previousSpine?.destroy();
            previousPlain?.destroy();
          } catch (_) {
            // 上一张已经释放。
          }
        } catch (error) {
          console.warn('3D 书脊贴图失败:', error);
        }
      }
      this.usesSnapshot = snapshot;
      this.layered = layered;
      await this.rebuildBody(factory, thick, aspect, lying, snapshot, layered);
      const distance = viewUnits / (2 * Math.tan(ShelfBook3dStage.FOV * Math.PI / 360));
      this.camera.position = { x: 0, y: 0, z: distance };
      this.pose(0, 0, 0);
      return true;
    } catch (error) {
      console.warn('准备 3D 书失败:', error);
      return false;
    }
  }

  /**
   * progress 0–1：0 时和书架上的书脊重合，1 时抽出（展开）到头。shift、lift 是抽出到头时往右、往上挪的距离（书高为 1）。
   * face 0–1：从抽出到头的样子转到封面正对相机（平放的书同时立起来），只在 progress 为 1 时有意义。
   */
  pose(progress: number, shift: number, lift: number, face: number = 0): void {
    if (!this.pivot) return;
    const t = Math.max(0, Math.min(1, progress));
    const f = Math.max(0, Math.min(1, face));
    this.lightSpine(t);
    this.lightCover(f);
    if (this.lying) {
      const laid = ShelfBook3dStage.multiply(ShelfBook3dStage.axis(0, 0, 1, 90), ShelfBook3dStage.axis(0, 1, 0, 90));
      const opened = ShelfBook3dStage.multiply(ShelfBook3dStage.axis(1, 0, 0, ShelfBook3dStage.TILT * t), laid);
      this.pivot.rotation = f > 0 ? ShelfBook3dStage.slerp(opened, { x: 0, y: 0, z: 0, w: 1 }, f) : opened;
      this.pivot.position = {
        x: shift * t + (this.faceX(shift) - shift * t) * f,
        y: lift * t + (this.faceY(lift) - lift * t) * f,
        z: ShelfBook3dStage.LIE_FORWARD * t
      };
      this.requestFrame();
      return;
    }
    const yaw = (90 - (90 - ShelfBook3dStage.TURN_TO) * t) * (1 - f);
    this.pivot.rotation = ShelfBook3dStage.multiply(ShelfBook3dStage.axis(1, 0, 0, ShelfBook3dStage.PITCH * t * (1 - f)),
      ShelfBook3dStage.axis(0, 1, 0, yaw));
    this.pivot.position = { x: shift * t + (this.faceX(shift) - shift * t) * f, y: lift * t,
      z: ShelfBook3dStage.FORWARD * t };
    this.requestFrame();
  }

  /**
   * 转正后书脊中线的位置。阅读页缩回来时垫在后面的书架图里这本书还在架上（被盖住的书架页不重画），所以转正的封面要
   * 把架上那条书脊盖住：立着的书往左挪半个书脊宽，封面左边对齐书脊左边；平放的书立在原地，书底对齐那条书脊的下沿。
   */
  private faceX(shift: number): number {
    return this.lying ? -this.coverAspect / 2 : shift - this.thick / 2;
  }

  private faceY(lift: number): number {
    return this.lying ? 0.5 - this.thick / 2 : lift;
  }

  /**
   * 转正之后封面在 3D 画面里占的那一块：[左, 上, 宽, 高]，单位是书高，相对画面中心，往右、往下为正。
   * shift、lift 与 pose 的含义相同。阅读页的封面就落在这一块上。
   */
  facing(shift: number, lift: number): number[] {
    const distance = this.viewUnits / (2 * Math.tan(ShelfBook3dStage.FOV * Math.PI / 360));
    const x = this.faceX(shift);
    const y = this.faceY(lift);
    const z = (this.lying ? ShelfBook3dStage.LIE_FORWARD : ShelfBook3dStage.FORWARD) + this.thick / 2;
    const scale = distance / (distance - z);
    return [x * scale, -(y + 0.5) * scale, this.coverAspect * scale, scale];
  }

  /**
   * 立着的书抽出到头时在画面里横向占的那一段：[左, 右]，单位是书高，相对书脊中线（=架上书脊的中心），带近大远小。
   * 书架页按它让两侧的东西挤开。
   */
  pulledSpan(): number[] {
    return ShelfBook3dStage.standingSpan(this.thick, this.coverAspect, this.viewUnits);
  }

  /** 同 pulledSpan，不用先把书摆进场景：平面画法的书（预先抽出、固定展开）按它占一样宽的位置。 */
  static standingSpan(thick: number, coverAspect: number, viewUnits: number): number[] {
    const distance = viewUnits / (2 * Math.tan(ShelfBook3dStage.FOV * Math.PI / 360));
    const yaw = ShelfBook3dStage.TURN_TO * Math.PI / 180;
    const form = BookForm.of(thick);
    const half = thick / 2;
    const points: number[][] = [[-form.bulge, 0], [0, half], [0, -half], [coverAspect, half], [coverAspect, -half]];
    let left = 0;
    let right = 0;
    points.forEach((point: number[]): void => {
      const x = point[0] * Math.cos(yaw) + point[1] * Math.sin(yaw);
      const z = -point[0] * Math.sin(yaw) + point[1] * Math.cos(yaw) + ShelfBook3dStage.FORWARD;
      const screen = x * distance / (distance - z);
      left = Math.min(left, screen);
      right = Math.max(right, screen);
    });
    return [left, right];
  }

  /**
   * 转正到头时封面完全按原图显示、不受灯光影响：阅读页接上来的那张封面就是原图，亮度不跳。
   * 没贴书脊截图时书脊也用这块材质，跟着一起变，无妨。
   */
  private lightCover(f: number): void {
    if (!this.coverMaterial) return;
    const eased = f * f * (3 - 2 * f);
    const glow = ShelfBook3dStage.GLOW + (1 - ShelfBook3dStage.GLOW) * eased;
    this.coverMaterial.emissive.factor = { x: glow, y: glow, z: glow, w: 1 };
    const lit = (1 - eased) * ShelfBook3dStage.COVER_LIT;
    this.coverMaterial.baseColor.factor = { x: lit, y: lit, z: lit, w: 1 };
    // 分两层时下面那层书脊和封面一个受光法，转到棱上两边亮度接得上。
    if (this.layered && this.spineMaterial) {
      this.spineMaterial.emissive.factor = { x: glow, y: glow, z: glow, w: 1 };
      this.spineMaterial.baseColor.factor = { x: lit, y: lit, z: lit, w: 1 };
    }
  }

  /**
   * 书脊贴的是架子上那条书脊的截图，明暗已经画在图里。刚换成 3D（t = 0）时让它完全按原图显示、不受灯光影响，
   * 和架子上的书脊一模一样；随着抽出再慢慢换成受灯光照的样子，亮度不跳。
   */
  private lightSpine(t: number): void {
    if (!this.spineMaterial || !this.usesSnapshot) return;
    if (this.layered && this.spineShadeMaterial) {
      // 外面那层截图只自发光（=原图），不受灯光；按抽出进度淡掉。
      const shown = 1 - ShelfBook3dStage.SHADE_FADE(t);
      this.spineShadeMaterial.baseColor.factor = { x: 0, y: 0, z: 0, w: shown };
      const glow = ShelfBook3dStage.SHADE_PREMULTIPLIED ? shown : 1;
      this.spineShadeMaterial.emissive.factor = { x: glow, y: glow, z: glow, w: 1 };
      return;
    }
    const eased = t * t * (3 - 2 * t);
    const glow = 1 - (1 - ShelfBook3dStage.GLOW) * eased;
    this.spineMaterial.emissive.factor = { x: glow, y: glow, z: glow, w: 1 };
    this.spineMaterial.baseColor.factor = { x: eased, y: eased, z: eased, w: 1 };
  }

  /**
   * 用不用相机。场景只按需渲染（见 requestFrame），相机关着时请求了也不画；不用的时候关掉，打开时补画一帧当前的样子。
   */
  setActive(active: boolean): void {
    try {
      if (this.camera && this.camera.enabled !== active) this.camera.enabled = active;
    } catch (_) {
      // 场景已经释放。
    }
    if (active) this.requestFrame();
  }

  /**
   * 画一帧。场景默认每一帧都渲染，画面组件跟着每帧重画（真机测到每帧近 4ms），不管它是不是透明、有没有挂在页面上；
   * 以前靠关相机停下来，现在的系统上关了相机照样每秒渲染约 60 次，静止的书架整窗跟着重画。所以每次都按需请求（第一次请求起场景就不再每帧渲染），
   * 只在书的姿势变了（pose）时画。按需之后再要回每帧渲染切不回去（真机：只画了两帧，书停在架上不转），别那样用。
   */
  private requestFrame(): void {
    if (!this.scene) return;
    try {
      const params: RenderParameters = { alwaysRender: false };
      this.scene.renderFrame(params);
    } catch (_) {
      // 旧系统没有按需渲染：本来就每帧渲染，不用请求。
    }
  }

  destroy(): void {
    try {
      this.scene?.destroy();
    } catch (_) {
      // 已经释放。
    }
    this.scene = null;
    this.factory = null;
    this.camera = null;
    this.pivot = null;
    this.body = null;
    this.coverMaterial = null;
    this.spineMaterial = null;
    this.spineShadeMaterial = null;
    this.spinePlainImage = null;
    this.layered = false;
    this.rearMaterial = null;
    this.pagesMaterial = null;
    this.paperMaterial = null;
    this.hollowMaterial = null;
    this.bandMaterial = null;
    this.spineImage = null;
    this.parts = [];
    this.meshes = [];
    this.bodyKey = '';
    this.image = null;
    this.imagePath = '';
    this.ensuring = null;
  }

  private static axis(x: number, y: number, z: number, degrees: number): Quaternion {
    const half = degrees * Math.PI / 360;
    const sin = Math.sin(half);
    return { x: x * sin, y: y * sin, z: z * sin, w: Math.cos(half) };
  }

  /** a·b：先转 b 再转 a。 */
  private static multiply(a: Quaternion, b: Quaternion): Quaternion {
    return {
      x: a.w * b.x + a.x * b.w + a.y * b.z - a.z * b.y,
      y: a.w * b.y - a.x * b.z + a.y * b.w + a.z * b.x,
      z: a.w * b.z + a.x * b.y - a.y * b.x + a.z * b.w,
      w: a.w * b.w - a.x * b.x - a.y * b.y - a.z * b.z
    };
  }

  /** 两个朝向之间按最短的弧转过去，t 从 0 到 1。 */
  private static slerp(a: Quaternion, b: Quaternion, t: number): Quaternion {
    let dot = a.x * b.x + a.y * b.y + a.z * b.z + a.w * b.w;
    const sign = dot < 0 ? -1 : 1;
    dot = Math.min(1, Math.abs(dot));
    const theta = Math.acos(dot);
    const sin = Math.sin(theta);
    const wa = sin < 0.0001 ? 1 - t : Math.sin((1 - t) * theta) / sin;
    const wb = (sin < 0.0001 ? t : Math.sin(t * theta) / sin) * sign;
    return { x: a.x * wa + b.x * wb, y: a.y * wa + b.y * wb, z: a.z * wa + b.z * wb, w: a.w * wa + b.w * wb };
  }

  private async tint(factory: SceneResourceFactory, name: string, r: number, g: number, b: number): Promise<Material> {
    const material = await factory.createMaterial({ name: name }, MaterialType.METALLIC_ROUGHNESS) as MetallicRoughnessMaterial;
    material.baseColor.factor = { x: r, y: g, z: b, w: 1 };
    material.material.factor = { x: 0, y: 0.9, z: 0, w: 0 };
    material.emissive.factor = { x: r * ShelfBook3dStage.GLOW, y: g * ShelfBook3dStage.GLOW, z: b * ShelfBook3dStage.GLOW, w: 1 };
    return material;
  }

  /** 场景、相机、灯和一本单位大小的书（宽、厚都是 1，由 body 的缩放定成这本书的比例）；圆脊每本书另建。 */
  private async ensure(): Promise<void> {
    const context = Scene.getDefaultRenderContext();
    if (!context) throw new Error('no render context');
    const scene = await context.getRenderResourceFactory().createScene();
    const factory = scene.getResourceFactory();

    const environment: Environment = await factory.createEnvironment({ name: 'shelf_book_env' });
    environment.backgroundType = EnvironmentBackgroundType.BACKGROUND_NONE;
    environment.indirectDiffuseFactor = { x: 0.5, y: 0.5, z: 0.5, w: 1 };
    // 没有环境贴图时默认的环境反光是一层灰白，会让整本书发灰（真机实测），关掉。
    environment.indirectSpecularFactor = { x: 0, y: 0, z: 0, w: 1 };
    scene.environment = environment;

    const camera: Camera = await factory.createCamera({ name: 'shelf_book_camera' });
    camera.position = { x: 0, y: 0, z: 4 };
    camera.fov = ShelfBook3dStage.FOV * Math.PI / 180;
    // 清成全透明，书的四周露出下面的书架。
    camera.clearColor = { r: 0, g: 0, b: 0, a: 0 };
    try {
      // 抗锯齿（系统版本够新才有）：书的斜边不起毛。
      camera.msaa = true;
    } catch (_) {
      // 旧系统没有这个开关。
    }
    try {
      // 不做色调映射、暗角、色散：默认的后处理会把暗部压黑、高光压低，3D 书和架上那条书脊、和阅读页的封面
      // 就不是一个亮度了（真机实测暗部只剩四成）。暗角、色散是新系统才有的设置项，按键名给，旧系统忽略。
      camera.postProcess = JSON.parse('{"vignette":{"intensity":0},"colorFringe":{"intensity":0}}') as PostProcessSettings;
    } catch (_) {
      // 设不了就用默认的。
    }
    camera.enabled = true;

    const light: Light = await factory.createLight({ name: 'shelf_book_light' }, LightType.DIRECTIONAL);
    light.intensity = 2;
    light.color = { r: 1, g: 0.98, b: 0.95, a: 1 };
    // 从相机这边偏右上照过去：抽出后封面朝右前方，正对着光最亮；转到左侧面的书脊背光变暗；书顶受光。
    light.rotation = ShelfBook3dStage.multiply(ShelfBook3dStage.axis(0, 1, 0, 24), ShelfBook3dStage.axis(1, 0, 0, -28));

    const pivot = await factory.createNode({ name: 'shelf_book_pivot' });
    scene.root?.children.append(pivot);
    const body = await factory.createNode({ name: 'shelf_book_body' });
    pivot.children.append(body);

    const cover = await factory.createMaterial({ name: 'shelf_book_cover_material' },
      MaterialType.METALLIC_ROUGHNESS) as MetallicRoughnessMaterial;
    cover.material.factor = { x: 0, y: 0.85, z: 0, w: 0 };
    cover.emissive.factor = { x: ShelfBook3dStage.GLOW, y: ShelfBook3dStage.GLOW, z: ShelfBook3dStage.GLOW, w: 1 };
    const spine = await factory.createMaterial({ name: 'shelf_book_spine_material' },
      MaterialType.METALLIC_ROUGHNESS) as MetallicRoughnessMaterial;
    spine.material.factor = { x: 0, y: 0.85, z: 0, w: 0 };
    spine.emissive.factor = { x: ShelfBook3dStage.GLOW, y: ShelfBook3dStage.GLOW, z: ShelfBook3dStage.GLOW, w: 1 };
    const shade = await factory.createMaterial({ name: 'shelf_book_spine_shade_material' },
      MaterialType.METALLIC_ROUGHNESS) as MetallicRoughnessMaterial;
    shade.material.factor = { x: 0, y: 1, z: 0, w: 0 };
    shade.baseColor.factor = { x: 0, y: 0, z: 0, w: 1 };
    shade.emissive.factor = { x: 1, y: 1, z: 1, w: 1 };
    shade.blend = { enabled: true };
    // 封底：贴封面右下一块底色，压暗一点；不跟着转正变亮。
    const rear = await factory.createMaterial({ name: 'shelf_book_rear_material' },
      MaterialType.METALLIC_ROUGHNESS) as MetallicRoughnessMaterial;
    rear.material.factor = { x: 0, y: 0.85, z: 0, w: 0 };
    rear.baseColor.factor = { x: 0.5, y: 0.5, z: 0.5, w: 1 };
    rear.emissive.factor = { x: ShelfBook3dStage.GLOW * 0.8, y: ShelfBook3dStage.GLOW * 0.8, z: ShelfBook3dStage.GLOW * 0.8, w: 1 };
    // 书页切口：米白纸色上一道道纸页细纹；贴图读不到就是一块纸色。
    const pages = await this.tint(factory, 'shelf_book_pages', 0.97, 0.94, 0.88) as MetallicRoughnessMaterial;
    try {
      const grain = await factory.createImage({ name: 'shelf_book_pages_image', uri: $rawfile('shelf/book_pages.png') });
      pages.baseColor.image = grain;
      pages.emissive.image = grain;
    } catch (error) {
      console.warn('书页纹理贴图失败:', error);
    }
    this.paperMaterial = await this.tint(factory, 'shelf_book_paper', 0.9, 0.86, 0.78);
    this.hollowMaterial = await this.tint(factory, 'shelf_book_hollow', 0.1, 0.085, 0.075);
    this.bandMaterial = await this.tint(factory, 'shelf_book_band', 0.62, 0.2, 0.15);

    this.scene = scene;
    this.factory = factory;
    this.camera = camera;
    this.pivot = pivot;
    this.body = body;
    this.coverMaterial = cover;
    this.spineMaterial = spine;
    this.spineShadeMaterial = shade;
    this.rearMaterial = rear;
    this.pagesMaterial = pages;
  }

  /**
   * 按这本书的厚度和封面比例搭整本书（单位：x 是封面宽、y 是书高、z 是书厚，都为 1，body 再按比例缩放）。
   * 封面、封底按“剖面”沿 x 一段段搭，书沟、平装翘起的书口都是剖面上的折点，光照自然分出明暗。
   * 书脊从封面左棱绕到封底左棱：snapshot 为 true 时整条贴架上那条书脊的截图（0–1 铺满）；否则贴封面，范围和架上那条
   * 平面书脊一致：立着的书脊是封面按高度铺满后居中裁的一竖条，平放的书脊是封面按宽度铺满后居中裁的一横条。
   */
  private async rebuildBody(factory: SceneResourceFactory, thick: number, imageAspect: number, lying: boolean,
    snapshot: boolean, layered: boolean): Promise<void> {
    if (!this.body || !this.coverMaterial || !this.spineMaterial || !this.spineShadeMaterial || !this.rearMaterial ||
      !this.pagesMaterial || !this.paperMaterial || !this.hollowMaterial || !this.bandMaterial) {
      return;
    }
    const aspect = this.coverAspect;
    const key = `${Math.round(thick * 1000)}_${Math.round(aspect * 1000)}_${Math.round(imageAspect * 100)}_${lying}_${snapshot}_${layered}`;
    if (key === this.bodyKey && this.parts.length > 0) return;
    const form = BookForm.of(thick);
    // 真实尺寸（书高为 1）换成网格单位。
    const ux = (value: number): number => value / aspect;
    const uz = (value: number): number => value / thick;
    const board = Math.min(0.3, uz(form.board));
    const cover = new BookMesh();
    const rear = new BookMesh();
    const pages = new BookMesh();
    const paper = new BookMesh();
    const hollow = new BookMesh();
    const band = new BookMesh();
    const spine = new BookMesh();
    const shade = new BookMesh();
    const v3 = (x: number, y: number, z: number): Vec3 => ({ x: x, y: y, z: z });
    const v2 = (x: number, y: number): Vec2 => ({ x: x, y: y });

    // 封面剖面：[x, z]，从书脊到书口。
    const front: number[][] = [];
    const g0 = ux(form.grooveAt - form.grooveHalf);
    const g1 = ux(form.grooveAt);
    const g2 = ux(form.grooveAt + form.grooveHalf);
    const sink = uz(form.grooveDepth);
    front.push([0, 0.5], [g0, 0.5], [g1, 0.5 - sink], [g2, 0.5]);
    if (form.flare > 0) {
      const angle = form.flare * Math.PI / 180;
      const rest = (1 - form.flareFrom) * aspect;
      front.push([form.flareFrom, 0.5], [form.flareFrom + ux(rest * Math.cos(angle)), 0.5 + uz(rest * Math.sin(angle))]);
    } else {
      front.push([1, 0.5]);
    }
    for (let index = 0; index < front.length - 1; index++) {
      const a = front[index];
      const b = front[index + 1];
      cover.quad(v3(a[0], -0.5, a[1]), v3(b[0], -0.5, b[1]), v3(b[0], 0.5, b[1]), v3(a[0], 0.5, a[1]),
        v2(a[0], 1), v2(b[0], 1), v2(b[0], 0), v2(a[0], 0));
    }
    // 封底剖面同样带书沟；贴封面右下一块（多半只有底色和纹理，没有书名）。
    const back: number[][] = [[1, -0.5], [g2, -0.5], [g1, -0.5 + sink], [g0, -0.5], [0, -0.5]];
    const ru = (x: number): number => 0.55 + 0.4 * (1 - x);
    for (let index = 0; index < back.length - 1; index++) {
      const a = back[index];
      const b = back[index + 1];
      rear.quad(v3(a[0], -0.5, a[1]), v3(b[0], -0.5, b[1]), v3(b[0], 0.5, b[1]), v3(a[0], 0.5, a[1]),
        v2(ru(a[0]), 0.95), v2(ru(b[0]), 0.95), v2(ru(b[0]), 0.55), v2(ru(a[0]), 0.55));
    }

    const ov = form.overhang;
    const xe = 1 - ux(ov);
    const yt = 0.5 - ov;
    const zt = 0.5 - board - uz(0.0006);
    const join = ux(0.004);
    if (form.hard) {
      // 书板的三条边：包着封面纸，取封面最边上那一圈的颜色。
      [[0.5 - board, 0.5], [-0.5, -0.5 + board]].forEach((range: number[]): void => {
        const z0 = range[0];
        const z1 = range[1];
        cover.quad(v3(0, 0.5, z1), v3(1, 0.5, z1), v3(1, 0.5, z0), v3(0, 0.5, z0), v2(0, 0.004), v2(1, 0.004), v2(1, 0.004), v2(0, 0.004));
        cover.quad(v3(0, -0.5, z0), v3(1, -0.5, z0), v3(1, -0.5, z1), v3(0, -0.5, z1), v2(0, 0.996), v2(1, 0.996), v2(1, 0.996), v2(0, 0.996));
        cover.quad(v3(1, -0.5, z1), v3(1, -0.5, z0), v3(1, 0.5, z0), v3(1, 0.5, z1), v2(0.996, 1), v2(0.996, 1), v2(0.996, 0), v2(0.996, 0));
      });
      // 书板里面（环衬）：只在飘口那一圈看得到。
      paper.quad(v3(1, -0.5, 0.5 - board), v3(0, -0.5, 0.5 - board), v3(0, 0.5, 0.5 - board), v3(1, 0.5, 0.5 - board),
        v2(0, 0), v2(0, 0), v2(0, 0), v2(0, 0));
      paper.quad(v3(0, -0.5, -0.5 + board), v3(1, -0.5, -0.5 + board), v3(1, 0.5, -0.5 + board), v3(0, 0.5, -0.5 + board),
        v2(0, 0), v2(0, 0), v2(0, 0), v2(0, 0));
    } else if (form.flare > 0) {
      // 翘起的那一截封皮的里面。
      const a = front[front.length - 2];
      const b = front[front.length - 1];
      paper.quad(v3(b[0], -0.5, b[1] - 0.001), v3(a[0], -0.5, a[1] - 0.001), v3(a[0], 0.5, a[1] - 0.001), v3(b[0], 0.5, b[1] - 0.001),
        v2(0, 0), v2(0, 0), v2(0, 0), v2(0, 0));
    }
    // 书页：书顶、书底、书口。纹理横向是书的厚度方向（u 0 在封底一侧，1 在封面一侧）。
    pages.quad(v3(join, yt, zt), v3(xe, yt, zt), v3(xe, yt, -zt), v3(join, yt, -zt), v2(1, 0), v2(1, 1), v2(0, 1), v2(0, 0));
    pages.quad(v3(join, -yt, -zt), v3(xe, -yt, -zt), v3(xe, -yt, zt), v3(join, -yt, zt), v2(0, 0), v2(0, 1), v2(1, 1), v2(1, 0));
    pages.quad(v3(xe, -yt, zt), v3(xe, -yt, -zt), v3(xe, yt, -zt), v3(xe, yt, zt), v2(1, 1), v2(0, 1), v2(0, 0), v2(1, 0));

    // 书脊：从封面左棱（angle π/2）绕到封底左棱（-π/2）。
    const segments = 14;
    const bulge = ux(form.bulge);
    const spread = snapshot ? 0.5 : (lying ? Math.min(0.5, imageAspect * thick / 2) : Math.min(0.5, thick / (2 * imageAspect)));
    const arc: number[][] = [];
    for (let index = 0; index <= segments; index++) {
      const angle = Math.PI / 2 - Math.PI * index / segments;
      arc.push([-bulge * Math.pow(Math.max(0, Math.cos(angle)), form.shape), 0.5 * Math.sin(angle), Math.sin(angle)]);
    }
    const spineBase = spine.vertices.length;
    arc.forEach((point: number[], index: number): void => {
      // 法线按相邻两点的走向算（在网格单位里，缩放后引擎会换成真实朝向）。
      const prev = arc[Math.max(0, index - 1)];
      const next = arc[Math.min(segments, index + 1)];
      const tx = next[0] - prev[0];
      const tz = next[1] - prev[1];
      const length = Math.sqrt(tx * tx + tz * tz) || 1;
      const normal: Vec3 = { x: tz / length, y: 0, z: -tx / length };
      // across：从封面一侧（1）到封底一侧（-1），按正对着看时的位置取（不是按弧长均匀取），书名签大小和架上一致。
      const across = point[2];
      spine.vertices.push(v3(point[0], -0.5, point[1]), v3(point[0], 0.5, point[1]));
      spine.normals.push(normal, normal);
      const uvs: Vec2[] = lying ? [v2(1, 0.5 - spread * across), v2(0, 0.5 - spread * across)] :
        [v2(0.5 + spread * across, 1), v2(0.5 + spread * across, 0)];
      spine.uvs.push(uvs[0], uvs[1]);
      if (index < segments) {
        const base = spineBase + index * 2;
        spine.indices.push(base, base + 1, base + 3, base, base + 3, base + 2);
      }
      if (layered) {
        // 外层：沿法线往外浮一丝（真实尺寸约 0.15%），压在书脊上不打架。
        const lift = 0.0015;
        const sx = point[0] + normal.x * lift / aspect;
        const sz = point[1] + normal.z * lift / thick;
        shade.vertices.push(v3(sx, -0.5, sz), v3(sx, 0.5, sz));
        shade.normals.push(normal, normal);
        shade.uvs.push(uvs[0], uvs[1]);
        if (index < segments) {
          const base = index * 2;
          shade.indices.push(base, base + 1, base + 3, base, base + 3, base + 2);
        }
      }
    });
    // 书头、书尾：书脊和书页之间那一圈空的封上（不然从上面能看穿），精装再露出一道堵头布。
    const capRing = (y: number): Vec3[] => arc.map((point: number[]): Vec3 => v3(Math.min(point[0], 0) * 0.96, y,
      Math.max(-zt, Math.min(zt, point[1]))));
    const topRing = capRing(yt + 0.0005);
    hollow.fan(v3(join, yt + 0.0005, 0), topRing.slice().reverse(), v2(0, 0));
    hollow.fan(v3(join, -yt - 0.0005, 0), capRing(-yt - 0.0005), v2(0, 0));
    if (form.hard) {
      // 书脊在飘口那一段的里面（深色），从上往下看进书脊不会看穿。
      for (let index = 0; index < segments; index++) {
        const a = arc[index];
        const b = arc[index + 1];
        [[yt, 0.5], [-0.5, -yt]].forEach((span: number[]): void => {
          // 朝书里面（+x）的一面：从书里往外看到的是它。
          hollow.quad(v3(a[0] * 0.9, span[0], a[1]), v3(b[0] * 0.9, span[0], b[1]), v3(b[0] * 0.9, span[1], b[1]),
            v3(a[0] * 0.9, span[1], a[1]), v2(0, 0), v2(0, 0), v2(0, 0), v2(0, 0));
        });
      }
      const bw = ux(0.006);
      band.quad(v3(join, yt + 0.001, zt * 0.98), v3(join + bw, yt + 0.001, zt * 0.98), v3(join + bw, yt + 0.001, -zt * 0.98),
        v3(join, yt + 0.001, -zt * 0.98), v2(0, 0), v2(0, 0), v2(0, 0), v2(0, 0));
      band.quad(v3(join, -yt - 0.001, -zt * 0.98), v3(join + bw, -yt - 0.001, -zt * 0.98), v3(join + bw, -yt - 0.001, zt * 0.98),
        v3(join, -yt - 0.001, zt * 0.98), v2(0, 0), v2(0, 0), v2(0, 0), v2(0, 0));
    }

    const previousParts = this.parts;
    const previousMeshes = this.meshes;
    const parts: Geometry[] = [];
    const meshes: MeshResource[] = [];
    const pieces: BookMesh[] = [cover, rear, pages, paper, hollow, band, spine, shade];
    const materials: Material[] = [this.coverMaterial, this.rearMaterial, this.pagesMaterial, this.paperMaterial,
      this.hollowMaterial, this.bandMaterial, snapshot ? this.spineMaterial : this.coverMaterial, this.spineShadeMaterial];
    // 各块互不依赖，一起交给引擎建，不一块块等（真机：依次等七块约 45ms）。
    const used: number[] = [];
    pieces.forEach((piece: BookMesh, index: number): void => {
      if (!piece.empty) used.push(index);
    });
    const built: MeshResource[] = await Promise.all(used.map((index: number): Promise<MeshResource> =>
      factory.createMesh({ name: `shelf_book_part_${index}_mesh` }, pieces[index].geometry())));
    const nodes: Geometry[] = await Promise.all(used.map((index: number, at: number): Promise<Geometry> =>
      factory.createGeometry({ name: `shelf_book_part_${index}` }, built[at])));
    if (!this.body) return;
    used.forEach((index: number, at: number): void => {
      const node = nodes[at];
      node.mesh.materialOverride = materials[index];
      this.body?.children.append(node);
      parts.push(node);
      meshes.push(built[at]);
    });
    this.parts = parts;
    this.meshes = meshes;
    this.bodyKey = key;
    previousParts.forEach((node: Geometry, index: number): void => {
      try {
        this.body?.children.remove(node);
        node.destroy();
        previousMeshes[index]?.destroy();
      } catch (_) {
        // 旧的已经释放。
      }
    });
  }
}
