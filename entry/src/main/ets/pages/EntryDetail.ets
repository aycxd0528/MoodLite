/**
 * EntryDetail — 记录详情页
 */

import DataManager from '../data/DataManager';
import { Mood, R, S, F } from '../common/styles';
import { resolveColors } from '../common/ThemeManager';
import { GlassCard } from '../common/components/GlassCard';
import { MoodRecord, getMoodIconResource } from '../model/MoodRecord';
import { clearEditPayload, setEditPayload } from '../common/EditBridge';
import { syncSystemBars } from '../common/SystemBarManager';

@CustomDialog
struct DeleteConfirmDialog {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('currentTheme') currentTheme: string = 'blossomPink';
  controller: CustomDialogController = new CustomDialogController({ builder: '' });
  onConfirm: () => Promise<boolean> = async () => false;
  @State confirming: boolean = false;

  build() {
    Column() {
      Text('删除记录').fontSize(18).fontWeight(FontWeight.Bold)
        .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
        .margin({ bottom: 12 })
      Text('确定要删除这条记录吗？').fontSize(14)
        .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_HINT)
        .margin({ bottom: 24 })
      Row({ space: 12 }) {
        Button('取消').fontSize(14)
          .backgroundColor(resolveColors(this.darkMode, this.currentTheme).BAR_TRACK)
          .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
          .layoutWeight(1).onClick(() => { this.controller.close(); })
        Button(this.confirming ? '删除中…' : '删除')
          .fontSize(14)
          .backgroundColor(resolveColors(this.darkMode, this.currentTheme).DANGER_BG)
          .fontColor(resolveColors(this.darkMode, this.currentTheme).BTN_TEXT)
          .layoutWeight(1)
          .enabled(!this.confirming)
          .onClick(async () => {
            if (this.confirming) return;
            this.confirming = true;
            const deleted: boolean = await this.onConfirm();
            this.confirming = false;
            if (deleted) this.controller.close();
          })
      }
      .width('100%')
    }
    .padding(24)
    .backgroundColor(resolveColors(this.darkMode, this.currentTheme).CARD)
  }
}

@Entry
@Component
struct EntryDetail {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('currentTheme') currentTheme: string = 'blossomPink';
  @State recordId: string = '';
  @State record: MoodRecord | null = null;
  private fromTab: number = 1;
  @State notFound: boolean = false;
  @State deleting: boolean = false;
  deleteDialog: CustomDialogController | null = null;

  aboutToAppear(): void {
    syncSystemBars(this.getUIContext().getHostContext(), this.darkMode);
    this.deleteDialog = new CustomDialogController({
      builder: DeleteConfirmDialog({
        onConfirm: (): Promise<boolean> => this.doDelete()
      }),
      autoCancel: true,
      alignment: DialogAlignment.Center,
    });
    const p = this.getUIContext().getRouter().getParams() as Record<string, Object>;
    if (p && typeof p['recordId'] === 'string') {
      this.recordId = p['recordId'] as string;
      this.fromTab = p['fromTab'] === 0 ? 0 : 1;
      this.loadRecord();
    }
  }

  async loadRecord(): Promise<void> {
    const r = await DataManager.getRecordById(this.recordId);
    if (r) {
      this.record = r;
    } else {
      this.notFound = true;
    }
  }

  onEdit(): void {
    if (!this.record) return;
    const pending = setEditPayload({
      record: this.record,
    });
    this.getUIContext().getRouter().replaceUrl({
      url: 'pages/AddEntry',
      params: { fromTab: this.fromTab },
    }).catch((err: Error) => {
      clearEditPayload(pending);
      console.error('[MoodLite] edit route failed: ' + JSON.stringify(err));
    });
  }

  onDelete(): void {
    if (this.deleting) return;
    this.deleteDialog?.open();
  }

  async doDelete(): Promise<boolean> {
    if (this.deleting) return false;
    this.deleting = true;
    try {
      const deleted: boolean = await DataManager.deleteRecord(this.recordId);
      if (!deleted) {
        this.getUIContext().getPromptAction().showToast({ message: '删除失败，请重试', duration: 2000 });
        return false;
      }
      AppStorage.setOrCreate('moodlite_tab', this.fromTab);
      this.getUIContext().getRouter().back();
      return true;
    } catch (err) {
      console.error('[MoodLite] delete failed: ' + JSON.stringify(err));
      try {
        this.getUIContext().getPromptAction().showToast({ message: '删除失败，请重试', duration: 2000 });
      } catch (_toastErr) {
        console.error('[MoodLite] delete error toast failed: ' + JSON.stringify(_toastErr));
      }
      return false;
    } finally {
      this.deleting = false;
    }
  }

  formatDate(dateStr: string): string {
    const parts = dateStr.split('-');
    const date = new Date(this.record ? this.record.timestamp : Date.now());
    return parts[0] + '年' + parseInt(parts[1]) + '月' + parseInt(parts[2]) + '日   ' +
      String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0');
  }

  pageTransition() {
    PageTransitionEnter({ duration: 220, curve: Curve.EaseOut })
      .opacity(0.6)
    PageTransitionExit({ duration: 220, curve: Curve.EaseIn })
      .opacity(0)
  }

  build() {
    Column() {
      // 头部（Stack 居中标题，两侧分别放置返回和编辑按钮）
      Stack({ alignContent: Alignment.Center }) {
        Text('详情').fontSize(F.BODY).fontWeight(FontWeight.Medium)
          .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)

        Row() {
          Image($r('app.media.ic_back')).width(44).height(44).padding(10).focusable(true).accessibilityText('返回').objectFit(ImageFit.Contain)
            .fillColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
            .onClick(() => { this.getUIContext().getRouter().back(); })
          Blank()
          Row({ space: 6 }) {
            Image($r('app.media.ic_edit')).width(16).height(16).fillColor(resolveColors(this.darkMode, this.currentTheme).BTN_TEXT)
            Text('编辑').fontSize(14).fontWeight(FontWeight.Medium).fontColor(resolveColors(this.darkMode, this.currentTheme).BTN_TEXT)
          }
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .backgroundColor(resolveColors(this.darkMode, this.currentTheme).ACTION_BG).borderRadius(R.FULL)
          .constraintSize({ minHeight: 44 }).focusable(true).accessibilityText('编辑记录')
          .onClick(() => { this.onEdit(); })
        }
        .width('100%')
      }
      .width('100%')
      .padding({ top: S.HEADER_TOP, bottom: S.SM, left: S.LG, right: S.LG })

      if (this.notFound) {
        Column() {
          Text('记录不存在').fontSize(F.BODY)
            .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY)
        }
        .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center)
      } else if (this.record !== null) {
        Scroll() {
          Column({ space: S.MD }) {
            GlassCard() {
              Column() {
                Image(getMoodIconResource(this.record.score))
                  .width(80).height(80).objectFit(ImageFit.Contain)
                  .margin({ bottom: 12 })

                Text(Mood.LABELS[this.record.score + 2])
                  .fontSize(22).fontWeight(FontWeight.Bold)
                  .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)

                Text(this.formatDate(this.record.dateStr))
                  .fontSize(14)
                  .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY)
                  .margin({ top: 4, bottom: 20 })

                if (this.record.tags && this.record.tags.length > 0) {
                  Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Center }) {
                    ForEach(this.record.tags, (t: string) => {
                      Text(t)
                        .fontSize(F.CAPTION).padding({ left: 10, right: 10, top: 3, bottom: 3 })
                        .borderRadius(R.FULL)
                        .fontColor(resolveColors(this.darkMode, this.currentTheme).ACCENT_TEXT)
                        .backgroundColor(resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT)
                        .margin({ right: 6, bottom: 6 })
                    }, (t: string) => t)
                  }
                  .margin({ bottom: 16 })
                }

                if (this.record.text.trim().length > 0) {
                  Text(this.record.text).fontSize(17)
                    .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
                    .lineHeight(28).textAlign(TextAlign.Start).width('100%')
                }
              }
              .width('100%').alignItems(HorizontalAlign.Center).padding(20)
            }

            // 删除按钮
            Button() {
              Row({ space: 6 }) {
                Image($r('app.media.ic_delete')).width(16).height(16)
                  .fillColor(resolveColors(this.darkMode, this.currentTheme).DELETE_RED)
                Text('删除记录').fontSize(F.BODY)
                  .fontColor(resolveColors(this.darkMode, this.currentTheme).DELETE_RED)
              }
              .justifyContent(FlexAlign.Center)
            }
            .width('100%').height(44)
            .backgroundColor(resolveColors(this.darkMode, this.currentTheme).CARD)
            .borderRadius(12)
            .shadow({ radius: 12, color: 'rgba(0,0,0,0.08)', offsetY: 4 })
            .enabled(!this.deleting)
            .onClick(() => { this.onDelete(); })
          }
          .padding({ left: S.LG, right: S.LG, top: S.XS })
        }
        .layoutWeight(1).scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%').height('100%')
    .linearGradient({
      direction: GradientDirection.Bottom,
      colors: [[resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT, 0.0],
               [resolveColors(this.darkMode, this.currentTheme).BG, 1.0]],
    })
  }
}
