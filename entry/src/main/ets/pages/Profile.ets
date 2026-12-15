import DataManager from '../data/DataManager';
import { F, R, S } from '../common/styles';
import { resolveColors, symbolFilter } from '../common/ThemeManager';

@Component
export struct Profile {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceTransparency') reduceTransparency: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @StorageLink('hapticsEnabled') hapticsEnabled: boolean = true;

  @Builder
  icon(resource: Resource) {
    Image(resource).width(24).height(24).objectFit(ImageFit.Contain).colorFilter(symbolFilter(this.darkMode))
  }

  @Builder
  option(title: string, resource: Resource, url: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: S.SM }) {
        this.icon(resource)
        Text(title).layoutWeight(1).fontSize(F.BODY).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
        Image($r('app.media.ml_next')).width(18).height(18).opacity(0.68).colorFilter(symbolFilter(this.darkMode))
      }.width('100%').constraintSize({ minHeight: 58 })
    }.width('100%').padding(0).backgroundColor(Color.Transparent)
    .accessibilityText(title)
    .onClick(() => {
      this.getUIContext().getRouter().pushUrl({ url: url }).catch(() => {
        this.getUIContext().getPromptAction().showToast({ message: '暂时无法打开页面' });
      });
    })
  }

  private switchOn(kind: string): boolean {
    if (kind === 'dark') return this.darkMode;
    if (kind === 'motion') return this.reduceMotion;
    if (kind === 'transparency') return this.reduceTransparency;
    return this.hapticsEnabled;
  }

  @Builder
  switchRow(title: string, resource: Resource, kind: string) {
    Row({ space: S.SM }) {
      this.icon(resource)
      Text(title).layoutWeight(1).fontSize(F.BODY).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
      Toggle({ type: ToggleType.Switch, isOn: this.switchOn(kind) })
        .selectedColor(resolveColors(this.darkMode).ACTION_BG)
        .switchPointColor(resolveColors(this.darkMode).BTN_TEXT)
        .accessibilityText(title)
        .onChange((value: boolean) => {
          if (kind === 'dark') {
            this.darkMode = value;
            DataManager.refreshWidgets();
          } else if (kind === 'motion') {
            this.reduceMotion = value;
          } else if (kind === 'transparency') {
            this.reduceTransparency = value;
          } else {
            this.hapticsEnabled = value;
          }
        })
    }.width('100%').constraintSize({ minHeight: 58 })
  }

  build() {
    Scroll() {
      Column({ space: S.MD }) {
        Text('设置').fontSize(F.TITLE).fontWeight(FontWeight.Bold)
          .fontColor(resolveColors(this.darkMode).TEXT_MAIN).padding({ left: 4, bottom: 6 })
        Column() {
          this.switchRow('深色模式', $r('app.media.ml_moon'), 'dark')
          Divider().color(resolveColors(this.darkMode).DIVIDER)
          this.switchRow('记录与撤销时轻振', $r('app.media.ml_touch'), 'touch')
          Divider().color(resolveColors(this.darkMode).DIVIDER)
          this.switchRow('减少动态效果', $r('app.media.ml_motion'), 'motion')
          Divider().color(resolveColors(this.darkMode).DIVIDER)
          this.switchRow('减少透明效果', $r('app.media.ml_lens'), 'transparency')
        }.width('100%').padding({ left: 16, right: 16, top: 2, bottom: 2 })
        .borderRadius(R.CARD).backgroundColor(resolveColors(this.darkMode).CARD)

        Column() {
          this.option('数据与隐私', $r('app.media.ml_shield'), 'pages/DataPrivacyPage')
          Divider().color(resolveColors(this.darkMode).DIVIDER)
          this.option('关于轻心记', $r('app.media.ml_info'), 'pages/AboutPage')
        }.width('100%').padding({ left: 16, right: 16, top: 2, bottom: 2 })
        .borderRadius(R.CARD).backgroundColor(resolveColors(this.darkMode).CARD)
        Text('记录只在本机。卸载前请留意数据与隐私说明。').fontSize(F.CAPTION)
          .fontColor(resolveColors(this.darkMode).TEXT_GRAY).padding({ left: 6, right: 6 })
      }.width('100%').constraintSize({ maxWidth: 640 }).alignItems(HorizontalAlign.Start)
      .padding({ top: S.HEADER_TOP, bottom: S.BOTTOM_BREATH, left: 18, right: 18 })
    }.width('100%').height('100%').align(Alignment.Top).edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring).scrollBar(BarState.Off)
  }
}
