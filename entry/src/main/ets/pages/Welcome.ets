import DataManager from '../data/DataManager';
import { S, F } from '../common/styles';
import { resolveColors } from '../common/ThemeManager';
import { syncSystemBars } from '../common/SystemBarManager';

@Entry
@Component
struct Welcome {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @State starting: boolean = false;

  aboutToAppear(): void {
    syncSystemBars(this.getUIContext().getHostContext(), this.darkMode);
  }

  private async start(): Promise<void> {
    if (this.starting) return;
    this.starting = true;
    try {
      await DataManager.markLaunched();
      await this.getUIContext().getRouter().replaceUrl({ url: 'pages/MainPage' });
    } catch (_err) {
      this.starting = false;
      this.getUIContext().getPromptAction().showToast({ message: '未能打开，请重试' });
    }
  }

  build() {
    Scroll() {
      Column({ space: S.MD }) {
        Image($r('app.media.app_icon')).width(100).height(100).borderRadius(23)
          .border({ width: 1, color: resolveColors(this.darkMode).DIVIDER })
        Text('轻心记').fontSize(34).fontWeight(FontWeight.Bold).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
        Text('点一个表情，就记下了。').fontSize(22).fontWeight(FontWeight.Medium)
          .textAlign(TextAlign.Center).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
        Text('文字和标签以后再补也可以。\n不用登录，记录只在本机。')
          .fontSize(F.BODY).textAlign(TextAlign.Center).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
        Button('开始记录').fontSize(F.BODY).fontWeight(FontWeight.Bold).id('start-journal')
          .margin({ top: 26 }).width('100%').constraintSize({ minHeight: 54 })
          .fontColor(resolveColors(this.darkMode).BTN_TEXT).backgroundColor(resolveColors(this.darkMode).ACTION_BG)
          .enabled(!this.starting).onClick(() => { this.start(); })
      }.width('100%').constraintSize({ maxWidth: 460 }).padding({ left: 30, right: 30, top: 52, bottom: 44 })
    }.width('100%').height('100%').backgroundColor(resolveColors(this.darkMode).BG)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
    .scrollBar(BarState.Off).edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring)
  }
}
