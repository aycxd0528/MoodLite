import { resolveColors } from '../ThemeManager';

/**
 * A native control surface, not a simulated camera/refraction filter.
 * Only one small in-flow dock samples its backdrop. Scrolling controls use
 * a translucent neutral wash and a moving reflection, never a live blur.
 */
@Component
export struct ControlLens {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @StorageLink('reduceTransparency') reduceTransparency: boolean = false;
  @State private held: boolean = false;
  @State private focus: number = 0.28;
  dock: boolean = false;
  private span: number = 320;

  private blurRadius(): number | undefined {
    return this.dock && !this.reduceTransparency ? 8 : undefined;
  }

  private surface(): string {
    if (this.reduceTransparency) return resolveColors(this.darkMode).CARD;
    return this.darkMode ? '#DE1D1D1D' : '#B8FFFFFF';
  }

  private glint(): string {
    if (this.reduceTransparency) return '#00FFFFFF';
    const active = !this.reduceMotion && this.held;
    if (this.darkMode) return active ? '#B83E3E3E' : '#A3363636';
    return active ? '#FFFFFFFF' : '#D0FFFFFF';
  }

  private shade(): string {
    if (this.reduceTransparency) return '#00000000';
    return this.darkMode ? '#951B1B1B' : '#B5EDEDED';
  }

  private track(event: TouchEvent): void {
    // Do not intercept the child button/slider or repaint on every drag event.
    if (this.reduceMotion || this.reduceTransparency) {
      if (this.held) {
        this.held = false;
        this.focus = 0.28;
      }
      return;
    }
    const down = event.type === TouchType.Down;
    if (!down && event.type !== TouchType.Up && event.type !== TouchType.Cancel) return;
    if (this.held === down) return;
    let next: number = 0.28;
    if (down && event.touches.length > 0) {
      const local = event.touches[0].x;
      if (Number.isFinite(local)) next = Math.min(0.82, Math.max(0.18, local / this.span));
    }
    this.getUIContext().animateTo({ duration: down ? 105 : 190, curve: Curve.EaseOut }, () => {
      this.held = down;
      this.focus = next;
    });
  }

  @BuilderParam content: () => void = this.empty;
  @Builder empty() {}

  build() {
    Column() { this.content() }
      .width('100%')
      .backdropBlur(this.blurRadius())
      .backgroundColor(this.surface())
      .linearGradient({
        angle: 115,
        colors: [
          [this.glint(), 0], [this.shade(), this.focus - 0.17],
          [this.glint(), this.focus], [this.shade(), this.focus + 0.17],
          [this.glint(), 1]
        ]
      })
      .borderWidth(1)
      .borderColor({
        top: this.reduceTransparency ? resolveColors(this.darkMode).DIVIDER :
          (this.darkMode ? '#55FFFFFF' : '#FFFFFFFF'),
        left: this.reduceTransparency ? resolveColors(this.darkMode).DIVIDER :
          (this.darkMode ? '#32FFFFFF' : '#FFFFFFFF'),
        right: this.reduceTransparency ? resolveColors(this.darkMode).DIVIDER :
          (this.darkMode ? '#24FFFFFF' : '#14000000'),
        bottom: this.reduceTransparency ? resolveColors(this.darkMode).DIVIDER :
          (this.darkMode ? '#14FFFFFF' : '#19000000')
      })
      .borderRadius(this.dock ? 27 : 22)
      .shadow({ radius: this.reduceTransparency ? 0 : (this.held && !this.reduceMotion ? 9 : 16),
        color: this.darkMode ? '#55000000' : '#17000000', offsetY: this.reduceTransparency ? 0 : 5 })
      .onAreaChange((_old: Area, area: Area) => {
        const width = Number(area.width);
        if (width > 0 && Number.isFinite(width)) this.span = width;
      })
      .onTouch((event: TouchEvent) => { this.track(event); })
  }
}
