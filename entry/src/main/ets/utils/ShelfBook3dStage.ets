import {
  Camera, CustomGeometry, Environment, EnvironmentBackgroundType, Geometry, Image as SceneImage, Light, LightType,
  Material, MaterialType, MeshResource, MetallicRoughnessMaterial, Node, PostProcessSettings, PrimitiveTopology, Quaternion,
  Scene, SceneResourceFactory, Vec2, Vec3
} from '@kit.ArkGraphics3D';

/**
 * 书柜里抽出来的那一本书的 3D 场景：一本用代码搭的书（封面、封底、圆脊、书顶、书底、书口），封面图运行时贴上去，
 * 背景透明，叠在书架上那本书的位置。整个书架只有这一个场景，第一次抽书时创建，之后换封面、换厚度复用。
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

  /** 拉近 FORWARD 之后书在画面里放大的倍数：调用方据此把书抬起，书底才仍然落在搁板上。 */
  static forwardScale(viewUnits: number): number {
    const distance = viewUnits / (2 * Math.tan(ShelfBook3dStage.FOV * Math.PI / 360));
    return distance / (distance - ShelfBook3dStage.FORWARD);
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

  scene: Scene | null = null;
  private factory: SceneResourceFactory | null = null;
  private camera: Camera | null = null;
  private pivot: Node | null = null;
  private body: Node | null = null;
  private coverMaterial: MetallicRoughnessMaterial | null = null;
  private spineMaterial: MetallicRoughnessMaterial | null = null;
  private spineImage: SceneImage | null = null;
  private spineNode: Geometry | null = null;
  private spineMesh: MeshResource | null = null;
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
  async prepare(coverPath: string, spinePath: string, thick: number, lying: boolean, viewUnits: number): Promise<boolean> {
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
        try {
          previous?.destroy();
        } catch (_) {
          // 上一张已经释放。
        }
      }
      const aspect = this.image.width / this.image.height;
      this.coverAspect = Math.max(0.58, Math.min(0.82, aspect));
      this.lying = lying;
      this.thick = thick;
      this.viewUnits = viewUnits;
      this.body.scale = { x: this.coverAspect, y: 1, z: thick };
      let snapshot = false;
      if (spinePath && this.spineMaterial) {
        try {
          const spine = await factory.createImage({ name: 'shelf_book_spine_image', uri: spinePath });
          const previousSpine = this.spineImage;
          this.spineImage = spine;
          this.spineMaterial.baseColor.image = spine;
          this.spineMaterial.emissive.image = spine;
          snapshot = true;
          try {
            previousSpine?.destroy();
          } catch (_) {
            // 上一张已经释放。
          }
        } catch (error) {
          console.warn('3D 书脊贴图失败:', error);
        }
      }
      this.usesSnapshot = snapshot;
      await this.rebuildSpine(factory, thick, aspect, lying, snapshot);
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
      return;
    }
    const yaw = (90 - (90 - ShelfBook3dStage.TURN_TO) * t) * (1 - f);
    this.pivot.rotation = ShelfBook3dStage.multiply(ShelfBook3dStage.axis(1, 0, 0, ShelfBook3dStage.PITCH * t * (1 - f)),
      ShelfBook3dStage.axis(0, 1, 0, yaw));
    this.pivot.position = { x: shift * t + (this.faceX(shift) - shift * t) * f, y: lift * t,
      z: ShelfBook3dStage.FORWARD * t };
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
  }

  /**
   * 书脊贴的是架子上那条书脊的截图，明暗已经画在图里。刚换成 3D（t = 0）时让它完全按原图显示、不受灯光影响，
   * 和架子上的书脊一模一样；随着抽出再慢慢换成受灯光照的样子，亮度不跳。
   */
  private lightSpine(t: number): void {
    if (!this.spineMaterial || !this.usesSnapshot) return;
    const eased = t * t * (3 - 2 * t);
    const glow = 1 - (1 - ShelfBook3dStage.GLOW) * eased;
    this.spineMaterial.emissive.factor = { x: glow, y: glow, z: glow, w: 1 };
    this.spineMaterial.baseColor.factor = { x: eased, y: eased, z: eased, w: 1 };
  }

  /**
   * 用不用相机。场景只要有相机开着，画面组件每一帧都要重画一遍（真机测到每帧近 4ms），不管它是不是透明、
   * 有没有挂在页面上；不用的时候把相机关掉。
   */
  setActive(active: boolean): void {
    try {
      if (this.camera && this.camera.enabled !== active) this.camera.enabled = active;
    } catch (_) {
      // 场景已经释放。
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
    this.spineImage = null;
    this.spineNode = null;
    this.spineMesh = null;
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

  private static quad(a: Vec3, b: Vec3, c: Vec3, d: Vec3, normal: Vec3): CustomGeometry {
    const geometry = new CustomGeometry();
    const uvs: Vec2[] = [{ x: 0, y: 1 }, { x: 1, y: 1 }, { x: 1, y: 0 }, { x: 0, y: 0 }];
    geometry.topology = PrimitiveTopology.TRIANGLE_LIST;
    geometry.vertices = [a, b, c, d];
    geometry.indices = [0, 1, 2, 0, 2, 3];
    geometry.normals = [normal, normal, normal, normal];
    geometry.uvs = uvs;
    return geometry;
  }

  private async part(factory: SceneResourceFactory, name: string, geometry: CustomGeometry, material: Material,
    parent: Node): Promise<Geometry> {
    const mesh: MeshResource = await factory.createMesh({ name: `${name}_mesh` }, geometry);
    const node: Geometry = await factory.createGeometry({ name: name }, mesh);
    node.mesh.materialOverride = material;
    parent.children.append(node);
    return node;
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
    const pages = await this.tint(factory, 'shelf_book_pages', 0.95, 0.92, 0.85);
    const back = await this.tint(factory, 'shelf_book_back', 0.2, 0.2, 0.24);

    // 封面（朝 +z）与封底（朝 -z）
    await this.part(factory, 'shelf_book_front', ShelfBook3dStage.quad(
      { x: 0, y: -0.5, z: 0.5 }, { x: 1, y: -0.5, z: 0.5 }, { x: 1, y: 0.5, z: 0.5 }, { x: 0, y: 0.5, z: 0.5 },
      { x: 0, y: 0, z: 1 }), cover, body);
    await this.part(factory, 'shelf_book_rear', ShelfBook3dStage.quad(
      { x: 1, y: -0.5, z: -0.5 }, { x: 0, y: -0.5, z: -0.5 }, { x: 0, y: 0.5, z: -0.5 }, { x: 1, y: 0.5, z: -0.5 },
      { x: 0, y: 0, z: -1 }), back, body);
    // 书页：书顶、书底、书口，比封面缩进一点
    const px = 0.98;
    const py = 0.488;
    const pz = 0.43;
    await this.part(factory, 'shelf_book_top', ShelfBook3dStage.quad(
      { x: 0, y: py, z: pz }, { x: px, y: py, z: pz }, { x: px, y: py, z: -pz }, { x: 0, y: py, z: -pz },
      { x: 0, y: 1, z: 0 }), pages, body);
    await this.part(factory, 'shelf_book_bottom', ShelfBook3dStage.quad(
      { x: 0, y: -py, z: -pz }, { x: px, y: -py, z: -pz }, { x: px, y: -py, z: pz }, { x: 0, y: -py, z: pz },
      { x: 0, y: -1, z: 0 }), pages, body);
    await this.part(factory, 'shelf_book_edge', ShelfBook3dStage.quad(
      { x: px, y: -py, z: pz }, { x: px, y: -py, z: -pz }, { x: px, y: py, z: -pz }, { x: px, y: py, z: pz },
      { x: 1, y: 0, z: 0 }), pages, body);

    this.scene = scene;
    this.factory = factory;
    this.camera = camera;
    this.pivot = pivot;
    this.body = body;
    this.coverMaterial = cover;
    this.spineMaterial = spine;
  }

  /**
   * 圆脊：从封面左棱绕到封底左棱的一段弧面。snapshot 为 true 时整条贴架子上那条书脊的截图（0–1 铺满）；
   * 否则贴封面，范围和架子上那条平面书脊一致：立着的书脊是封面按高度铺满后居中裁的一竖条，
   * 平放的书脊是封面按宽度铺满后居中裁的一横条。
   */
  private async rebuildSpine(factory: SceneResourceFactory, thick: number, imageAspect: number, lying: boolean,
    snapshot: boolean): Promise<void> {
    if (!this.body || !this.coverMaterial || !this.spineMaterial) return;
    const geometry = new CustomGeometry();
    const vertices: Vec3[] = [];
    const normals: Vec3[] = [];
    const uvs: Vec2[] = [];
    const indices: number[] = [];
    const segments = 10;
    const bulge = 0.045;
    // 立着：横向取 0.5±spread 一竖条；平放：纵向取 0.5±spread 一横条。
    const spread = snapshot ? 0.5 : (lying ? Math.min(0.5, imageAspect * thick / 2) : Math.min(0.5, thick / (2 * imageAspect)));
    for (let index = 0; index <= segments; index++) {
      const angle = Math.PI / 2 - Math.PI * index / segments;
      const x = -bulge * Math.cos(angle);
      const z = 0.5 * Math.sin(angle);
      // across：从封面一侧（1）到封底一侧（-1）。立着时封面一侧在屏幕右边，平放时在上边。
      // 按弧面正对着看时的位置取（sin），不是按弧长均匀取：均匀取的话正对着看中间那段被拉宽一半多，
      // 书名签会比架子上的大一圈，换成 3D、换回平面的一瞬间书名就跳一下。
      const across = Math.sin(angle);
      vertices.push({ x: x, y: -0.5, z: z });
      vertices.push({ x: x, y: 0.5, z: z });
      normals.push({ x: -Math.cos(angle), y: 0, z: Math.sin(angle) });
      normals.push({ x: -Math.cos(angle), y: 0, z: Math.sin(angle) });
      if (lying) {
        // 书头（y = 0.5）在屏幕左边：u 从 0 到 1 沿书长；v 取中间一横条，封面一侧在上。
        uvs.push({ x: 1, y: 0.5 - spread * across });
        uvs.push({ x: 0, y: 0.5 - spread * across });
      } else {
        uvs.push({ x: 0.5 + spread * across, y: 1 });
        uvs.push({ x: 0.5 + spread * across, y: 0 });
      }
      if (index < segments) {
        const base = index * 2;
        indices.push(base, base + 1, base + 3, base, base + 3, base + 2);
      }
    }
    geometry.topology = PrimitiveTopology.TRIANGLE_LIST;
    geometry.vertices = vertices;
    geometry.indices = indices;
    geometry.normals = normals;
    geometry.uvs = uvs;

    const previousNode = this.spineNode;
    const previousMesh = this.spineMesh;
    const mesh: MeshResource = await factory.createMesh({ name: 'shelf_book_spine_mesh' }, geometry);
    const node: Geometry = await factory.createGeometry({ name: 'shelf_book_spine' }, mesh);
    node.mesh.materialOverride = snapshot ? this.spineMaterial : this.coverMaterial;
    this.body.children.append(node);
    this.spineNode = node;
    this.spineMesh = mesh;
    if (previousNode) {
      try {
        this.body.children.remove(previousNode);
        previousNode.destroy();
        previousMesh?.destroy();
      } catch (_) {
        // 旧的书脊已经释放。
      }
    }
  }
}
