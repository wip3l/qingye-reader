/**
 * 陪伴书架上有声书封套里滑出来的那张黑胶：纹路、高光不动，唱片心（label，通常是这本书的封面）在这本书正在
 * 听书播放、而且唱片在屏幕上看得见时慢慢转；暂停、缓冲、换了别的书或滑出屏幕就按转到的角度停住。
 */
@Component
export struct ShelfRecordDisc {
  @Prop @Watch('syncSpin') bookUrl: string = '';
  @Prop discSize: number = 64;
  /** 唱片落在封套后面的影；radius 为 0 时不画。影挂在圆形的唱片底上，不挂在外层方形容器上（那样会画出一块方框）。 */
  @Prop castRadius: number = 0;
  @Prop castColor: string = '#00000000';
  @BuilderParam label: () => void = this.emptyLabel;
  @StorageProp('globalTtsBookUrl') @Watch('syncSpin') ttsBookUrl: string = '';
  @StorageProp('globalTtsMode') @Watch('syncSpin') ttsMode: string = '';
  @StorageProp('globalTtsPaused') @Watch('syncSpin') ttsPaused: boolean = false;
  @StorageProp('globalTtsBusy') @Watch('syncSpin') ttsBusy: boolean = false;
  @State labelAngle: number = 0;
  private shown: boolean = false;
  private spinning: boolean = false;
  private spinBaseAngle: number = 0;
  private spinStartedAt: number = 0;

  static readonly SPIN_DURATION: number = 7200;

  @Builder
  emptyLabel() {
  }

  aboutToDisappear(): void {
    this.spinning = false;
  }

  labelSize(): number {
    return Math.round(this.discSize * 0.4);
  }

  shouldSpin(): boolean {
    return this.shown && this.bookUrl.length > 0 && this.ttsBookUrl === this.bookUrl && this.ttsMode === 'audio' &&
      !this.ttsPaused && !this.ttsBusy;
  }

  syncSpin(): void {
    if (this.shouldSpin()) {
      this.startSpin();
    } else {
      this.stopSpin();
    }
  }

  /** 无限循环动画从当前角度转一整圈；停的时候按经过的时间算出角度，终点值变了，循环才会被顶掉。 */
  startSpin(): void {
    if (this.spinning) return;
    this.spinning = true;
    this.spinBaseAngle = this.labelAngle % 360;
    this.labelAngle = this.spinBaseAngle;
    this.spinStartedAt = Date.now();
    const target = this.spinBaseAngle + 360;
    this.getUIContext().animateTo({
      duration: ShelfRecordDisc.SPIN_DURATION,
      curve: Curve.Linear,
      iterations: -1
    }, (): void => {
      this.labelAngle = target;
    });
  }

  stopSpin(): void {
    if (!this.spinning) return;
    this.spinning = false;
    const elapsed = (Date.now() - this.spinStartedAt) % ShelfRecordDisc.SPIN_DURATION;
    const angle = (this.spinBaseAngle + elapsed / ShelfRecordDisc.SPIN_DURATION * 360) % 360;
    // 停下的角度正好等于起转角度（几乎不会）时终点值没变，循环顶不掉，错开一点。
    const settled = Math.abs(angle - this.spinBaseAngle) < 0.01 ? angle + 0.02 : angle;
    this.getUIContext().animateTo({ duration: 0 }, (): void => {
      this.labelAngle = settled;
    });
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      // 圆形的唱片底，投影挂在这一层。
      Column()
        .width(this.discSize)
        .height(this.discSize)
        .borderRadius(this.discSize / 2)
        .backgroundColor('#141414')
        .shadow({ radius: this.castRadius, color: this.castColor, offsetX: this.castRadius > 0 ? 2 : 0,
          offsetY: this.castRadius > 0 ? 3 : 0 })
      // 纹路：深浅两道相间的同心圆。各层渐变都按圆形裁，不让方形的底露出来。
      Column()
        .width(this.discSize)
        .height(this.discSize)
        .borderRadius(this.discSize / 2)
        .clip(true)
        .radialGradient({
          center: [this.discSize / 2, this.discSize / 2], radius: 2, repeating: true,
          colors: [['#131313', 0], ['#131313', 0.5], ['#242424', 0.5], ['#242424', 1]]
        })
      // 两道对角的反光，不跟着转。
      Column()
        .width(this.discSize)
        .height(this.discSize)
        .borderRadius(this.discSize / 2)
        .clip(true)
        .sweepGradient({
          center: [this.discSize / 2, this.discSize / 2],
          colors: [['#00FFFFFF', 0], ['#00FFFFFF', 0.05], ['#45FFFFFF', 0.095], ['#00FFFFFF', 0.15],
            ['#00FFFFFF', 0.55], ['#30FFFFFF', 0.595], ['#00FFFFFF', 0.65], ['#00FFFFFF', 1]]
        })
      // 外圈一道细亮边，深色书架上也看得出唱片的轮廓。
      Column()
        .width(this.discSize)
        .height(this.discSize)
        .borderRadius(this.discSize / 2)
        .border({ width: 0.8, color: '#2EFFFFFF' })
      Stack() {
        this.label()
      }
      .width(this.labelSize())
      .height(this.labelSize())
      .borderRadius(this.labelSize() / 2)
      .clip(true)
      .rotate({ angle: this.labelAngle })
      Column()
        .width(this.labelSize() + 3)
        .height(this.labelSize() + 3)
        .borderRadius((this.labelSize() + 3) / 2)
        .border({ width: 1.5, color: '#B30A0A0A' })
      // 中心孔：浅色垫圈里一个黑点。
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width(2.6)
          .height(2.6)
          .borderRadius(1.3)
          .backgroundColor('#0B0B0B')
      }
      .width(7)
      .height(7)
      .borderRadius(3.5)
      .backgroundColor('#E8E1D3')
      .shadow({ radius: 1.5, color: '#66000000' })
    }
    .width(this.discSize)
    .height(this.discSize)
    .borderRadius(this.discSize / 2)
    .hitTestBehavior(HitTestMode.None)
    .onVisibleAreaChange([0.0, 0.05], (isExpanding: boolean, ratio: number): void => {
      this.shown = isExpanding || ratio > 0;
      this.syncSpin();
    })
  }
}
