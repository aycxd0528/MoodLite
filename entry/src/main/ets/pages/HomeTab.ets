import { ControlLens } from '../common/components/ControlLens';
import { Mood, R, S, F } from '../common/styles';
import { resolveColors, symbolFilter } from '../common/ThemeManager';
import { MoodStrip } from '../common/components/MoodStrip';
import { MoodRecord, getMoodIconResource, formatDateStr, feelingText } from '../model/MoodRecord';
import { createMoodEntry, TapGuard } from '../model/MoodRecordPolicy';
import { clearEditPayload, setEditPayload, signalRefresh } from '../common/EditBridge';
import { confirmWrite, confirmUndo } from '../common/Haptics';
import DataManager from '../data/DataManager';

@Component
export struct HomeTab {
  @Prop @Watch('onRecordsChange') revision: number = -1;
  @Prop @Watch('onRecordsChange') today: string = '';
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @State recent: MoodRecord[] = [];
  @State count: number = 0;
  @State generation: number = 0;
  @State receipt: MoodRecord | null = null;
  @State busy: boolean = false;
  @State undone: boolean = false;
  @State error: string = '';
  private guard: TapGuard = new TapGuard();
  private active: boolean = false;
  private navigating: boolean = false;
  private expire: number = -1;

  aboutToAppear(): void {
    this.active = true;
    this.onRecordsChange();
  }

  aboutToDisappear(): void {
    this.active = false;
    this.dismiss();
  }

  onRecordsChange(): void {
    const rows = DataManager.todaySnapshot(this.today);
    this.generation++;
    this.recent = rows.slice(0, 3);
    this.count = rows.length;
    const receipt = this.receipt;
    if (receipt && !rows.some((r: MoodRecord) => r.id === receipt.id &&
      r.score === receipt.score && !r.daily && !r.feelings && r.text === '' && r.tags.length === 0)) this.dismiss();
  }

  private dismiss(): void {
    if (this.expire !== -1) clearTimeout(this.expire);
    this.expire = -1;
    this.receipt = null;
    this.undone = false;
  }

  private async record(score: number): Promise<void> {
    const row = createMoodEntry(score, '', []);
    if (!row || this.busy || !this.guard.begin(Date.now())) return;
    this.busy = true;
    this.undone = false;
    this.error = '';
    const saved = await DataManager.saveRecord(row);
    this.guard.end(saved, Date.now());
    if (saved) await signalRefresh();
    if (!this.active) return;
    this.busy = false;
    if (!saved) {
      this.error = '没能保存，再点一次试试';
      return;
    }
    this.dismiss();
    this.receipt = row;
    this.expire = setTimeout(() => { this.dismiss(); }, 8000);
    confirmWrite();
  }

  private async undo(): Promise<void> {
    const row = this.receipt;
    if (!row || this.busy) return;
    this.busy = true;
    const removed: boolean = await DataManager.undoNew(row);
    if (removed) await signalRefresh();
    if (!this.active) return;
    this.busy = false;
    if (removed) {
      this.dismiss();
      this.undone = true;
      this.error = '';
      confirmUndo();
      this.expire = setTimeout(() => { this.dismiss(); }, 1900);
    } else {
      this.error = '未能撤销，请在记录中核对';
    }
  }

  private async edit(): Promise<void> {
    if (this.busy || this.navigating || this.receipt === null) return;
    this.navigating = true;
    const pending = setEditPayload({ record: this.receipt });
    try {
      await this.getUIContext().getRouter().pushUrl({ url: 'pages/AddEntry', params: { fromTab: 0 } });
      this.dismiss();
    } catch (_err) {
      clearEditPayload(pending);
      this.error = '暂时无法打开编辑页';
    } finally {
      this.navigating = false;
    }
  }

  private showDetail(id: string): void {
    if (this.busy || this.navigating) return;
    this.getUIContext().getRouter().pushUrl({ url: 'pages/EntryDetail', params: { recordId: id, fromTab: 0 } })
      .catch(() => { this.error = '暂时无法打开记录'; });
  }

  private dayTitle(value: string): string {
    const date = value.length === 10 ? value : formatDateStr(new Date());
    const day = new Date(Number(date.slice(0, 4)), Number(date.slice(5, 7)) - 1, Number(date.slice(-2)));
    return (day.getMonth() + 1) + '月' + day.getDate() + '日   星期' + '日一二三四五六'.charAt(day.getDay());
  }

  private time(stamp: number): string {
    const date = new Date(stamp);
    return String(date.getHours()).padStart(2, '0') + ':' + String(date.getMinutes()).padStart(2, '0');
  }

  @Builder
  recentRow(row: MoodRecord) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 12 }) {
        Image(getMoodIconResource(row.score)).width(38).height(38)
        Column({ space: 5 }) {
          Text(Mood.LABELS[row.score + 2]).fontWeight(FontWeight.Medium).fontSize(F.BODY)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
          if (row.text.trim() || row.feelings || row.tags.length > 0) {
            Text(row.text.trim() || feelingText(row) || row.tags.join(' · ')).fontSize(F.CAPTION).maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
          }
        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
        Text(row.daily ? '整天' : this.time(row.timestamp)).fontSize(F.CAPTION)
          .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
        Text('›').fontSize(20).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
      }.width('100%').padding({ top: 15, bottom: 15 })
    }.width('100%').borderRadius(0).padding(0).backgroundColor(Color.Transparent)
    .onClick(() => { this.showDetail(row.id); })
  }

  build() {
    Scroll() {
      Column({ space: S.MD }) {
        Column({ space: 7 }) {
          Text(this.dayTitle(this.today)).fontSize(F.CAPTION).fontWeight(FontWeight.Medium)
            .fontColor(resolveColors(this.darkMode).ACCENT_TEXT)
          Text('此刻，心情如何？').fontSize(32).fontWeight(FontWeight.Bold)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
        }.width('100%').alignItems(HorizontalAlign.Start).padding({ left: 6, bottom: 6 })

        ControlLens() {
          Column({ space: 6 }) {
            MoodStrip({ busy: this.busy, immediate: true, active: this.receipt ? this.receipt.score : 99,
              onChoose: (score: number) => { this.record(score); } })
            Divider().color(resolveColors(this.darkMode).DIVIDER).width('94%')
            if (this.receipt) {
              Row({ space: 4 }) {
                Text('已记录 · ' + Mood.LABELS[this.receipt.score + 2]).layoutWeight(1).fontSize(14)
                  .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                Button('撤销').constraintSize({ minHeight: 44 }).fontSize(14).padding({ left: 10, right: 10 }).id('undo')
                  .backgroundColor(Color.Transparent).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
                  .onClick(() => { this.undo(); })
                Button('补一句').constraintSize({ minHeight: 44 }).fontSize(14).padding({ left: 12, right: 12 }).id('annotate')
                  .backgroundColor(resolveColors(this.darkMode).SELECTED_BG)
                  .fontColor(resolveColors(this.darkMode).ACCENT_TEXT)
                  .onClick(() => { this.edit(); })
              }.width('100%').padding({ left: 8, right: 4 })
              .transition(this.reduceMotion ? TransitionEffect.IDENTITY :
                TransitionEffect.translate({ y: 5 }).combine(TransitionEffect.OPACITY)
                  .animation({ duration: 150, curve: Curve.EaseOut }))
            } else {
              Text(this.busy ? '正在保存…' : (this.undone ? '已撤销' : '点一下就记下，不必写字')).fontSize(14)
                .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
                .constraintSize({ minHeight: 44 })
            }
          }.width('100%').padding({ left: 10, right: 10, top: 14, bottom: 10 })
        }

        if (this.error) {
          Text(this.error).fontSize(F.CAPTION).fontColor(resolveColors(this.darkMode).DELETE_TEXT)
        }
        Row() {
          Text('今日记录').fontSize(20).fontWeight(FontWeight.Bold)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
          Blank()
          Text(this.count > 3 ? '最近 3 条 · 共 ' + this.count + ' 条' : this.count + ' 条').fontSize(F.CAPTION)
            .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
        }.width('100%').padding({ left: 6, right: 6, top: S.MD })

        if (this.count > 0) {
          Column() {
            ForEach(this.recent, (row: MoodRecord, index: number) => {
              if (index > 0) {
                Divider().color(resolveColors(this.darkMode).DIVIDER)
              }
              this.recentRow(row)
            }, (row: MoodRecord) => row.id + ':' + this.generation)
          }.width('100%').padding({ left: S.MD, right: S.MD })
          .borderRadius(R.CARD).backgroundColor(resolveColors(this.darkMode).CARD)
        } else {
          Column({ space: 10 }) {
            Image($r('app.media.ml_empty')).width(38).height(38).colorFilter(symbolFilter(this.darkMode))
            Text('今天还没有记录').fontSize(F.BODY).fontWeight(FontWeight.Medium)
              .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
            Text('轻点上方表情，或用下方 ＋ 写一笔').fontSize(F.CAPTION).textAlign(TextAlign.Center)
              .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
          }.width('100%').padding({ top: 32, bottom: 32 })
        }
      }.width('100%').constraintSize({ maxWidth: 640 }).alignItems(HorizontalAlign.Start)
      .padding({ top: S.HEADER_TOP, bottom: S.BOTTOM_BREATH, left: 18, right: 18 })
    }.width('100%').height('100%').scrollBar(BarState.Off).align(Alignment.Top).edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring)
  }
}
