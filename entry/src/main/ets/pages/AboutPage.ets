/**
 * AboutPage — 本地应用说明
 */

import { GlassCard } from '../common/components/GlassCard';
import { F, R, S } from '../common/styles';
import { resolveColors, symbolFilter } from '../common/ThemeManager';
import { syncSystemBars } from '../common/SystemBarManager';

@Entry
@Component
struct AboutPage {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;

  aboutToAppear(): void {
    syncSystemBars(this.getUIContext().getHostContext(), this.darkMode);
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {

      Column() {
        Stack({ alignContent: Alignment.Center }) {
          Text('关于 MoodLite')
            .fontSize(F.BODY)
            .fontWeight(FontWeight.Medium)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)

          Row() {
            Image($r('app.media.ml_back')).width(44).height(44).padding(10).focusable(true).accessibilityText('返回').objectFit(ImageFit.Contain)
              .colorFilter(symbolFilter(this.darkMode))
              .onClick(() => { this.getUIContext().getRouter().back(); })
            Blank()
          }
          .width('100%')
        }
        .width('100%')
        .padding({ top: S.HEADER_TOP, bottom: S.MD, left: S.LG, right: S.LG })

        Scroll() {
          Column({ space: S.MD }) {
            GlassCard() {
              Column({ space: S.SM }) {
                Image($r('app.media.app_icon'))
                  .width(88).height(88).objectFit(ImageFit.Contain).borderRadius(20)
                  .borderRadius(R.SMALL)
                Text('MoodLite 轻心记')
                  .fontSize(F.TITLE).fontWeight(FontWeight.Bold)
                  .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                Text('版本 2.0.0')
                  .fontSize(F.CAPTION)
                  .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
              }
              .width('100%').alignItems(HorizontalAlign.Center)
            }

            GlassCard() {
              Column({ space: S.SM }) {
                Text('轻一点记录，更清楚地看见自己')
                  .fontSize(F.SUBTITLE).fontWeight(FontWeight.Bold)
                  .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                Text('轻点表情就能记下心情。想写时再补一句，月底回看自己的每一天。')
                  .fontSize(F.BODY).lineHeight(26)
                  .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
                Text('应用完全离线运行，无需登录。你的记录不会离开这台设备。')
                  .fontSize(F.BODY).lineHeight(26)
                  .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                  .padding(S.SM)
                  .backgroundColor(resolveColors(this.darkMode).SELECTED_BG)
                  .borderRadius(R.SMALL)
              }
              .width('100%').alignItems(HorizontalAlign.Start)
            }

            Row().height(S.BOTTOM_BREATH)
          }
          .padding({ left: S.LG, right: S.LG })
        }
        .layoutWeight(1).scrollBar(BarState.Off).edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring)
      }
      .width('100%').height('100%')
    }
    .width('100%').height('100%')
    .backgroundColor(resolveColors(this.darkMode).BG)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.BOTTOM])
  }
}
