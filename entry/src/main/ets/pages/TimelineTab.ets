/**
 * TimelineTab — 记录时间线
 * 月份导航 + 按日合并卡片 + 时间线竖线 + 精确设计规格
 */

import { S, F, Mood } from '../common/styles';
import { resolveColors, symbolFilter } from '../common/ThemeManager';
import { GlassCard } from '../common/components/GlassCard';
import { MoodRecord, getMoodIconResource, feelingText } from '../model/MoodRecord';
import DataManager from '../data/DataManager';

interface DayGroup {
  dateStr: string;
  records: MoodRecord[];
}

@Component
export struct TimelineTab {
  @Prop @Watch('onGroupsChange') revision: number = -1;
  @State generation: number = 0;
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  @State currentYear: number = new Date().getFullYear();
  @State currentMonth: number = new Date().getMonth() + 1;
  @State dayGroups: DayGroup[] = [];

  aboutToAppear(): void { this.refreshDays(); }
  onGroupsChange(): void { this.refreshDays(); }

  refreshDays(): void {
    this.generation++;
    this.dayGroups = this.buildDayGroups(DataManager.monthSnapshot(this.currentYear, this.currentMonth));
  }

  prevMonth(): void {
    if (this.currentMonth === 1) { this.currentMonth = 12; this.currentYear--; }
    else this.currentMonth--;
    this.refreshDays();
  }

  nextMonth(): void {
    if (this.currentMonth === 12) { this.currentMonth = 1; this.currentYear++; }
    else this.currentMonth++;
    this.refreshDays();
  }

  buildDayGroups(records: MoodRecord[]): DayGroup[] {
    const map = new Map<string, DayGroup>();
    for (const r of records) {
      let dg = map.get(r.dateStr);
      if (!dg) { dg = { dateStr: r.dateStr, records: [] }; map.set(r.dateStr, dg); }
      dg.records.push(r);
    }
    const result: DayGroup[] = [];
    map.forEach((v) => {
      // 最新记录优先，与本地存储和首页的排序保持一致。
      v.records.sort((a, b) => b.timestamp - a.timestamp);
      result.push(v);
    });
    result.sort((a, b) => b.dateStr.localeCompare(a.dateStr));
    return result;
  }

  formatDate(dateStr: string): string {
    const parts = dateStr.split('-');
    return parseInt(parts[1]) + '月' + parseInt(parts[2]) + '日';
  }

  formatTime(ts: number): string {
    const d = new Date(ts);
    return String(d.getHours()).padStart(2, '0') + ':' + String(d.getMinutes()).padStart(2, '0');
  }

  getEmotionColor(score: number): string {
    if (score >= 0.5) return resolveColors(this.darkMode).ACCENT_TEXT;
    if (score <= -0.5) return resolveColors(this.darkMode).MOOD_LOW;
    return resolveColors(this.darkMode).MOOD_CALM;
  }

  getMonthLabel(): string {
    return this.currentYear + '年' + this.currentMonth + '月';
  }

  build() {
    Stack({ alignContent: Alignment.Center }) {
      Column() {
        // 标题
        Row() {
          Text('记录').fontSize(F.TITLE).fontWeight(FontWeight.Bold)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
        }
        .width('100%').padding({ top: S.HEADER_TOP, bottom: S.SM, left: S.LG, right: S.LG })

        // 月份导航
        Column() {
          GlassCard({ cardPadding: 6 }) {
            Row() {
              Button() { Text('‹').fontSize(25).fontColor(resolveColors(this.darkMode).TEXT_MAIN) }
                .width(48).height(48).accessibilityText('上个月').backgroundColor('transparent').onClick(() => { this.prevMonth(); })
              Text(this.getMonthLabel()).fontSize(F.BODY).fontWeight(FontWeight.Medium)
                .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                .layoutWeight(1).textAlign(TextAlign.Center)
              Button() { Text('›').fontSize(25).fontColor(resolveColors(this.darkMode).TEXT_MAIN) }
                .width(48).height(48).accessibilityText('下个月').backgroundColor('transparent').onClick(() => { this.nextMonth(); })
            }
            .width('100%').alignItems(VerticalAlign.Center)
          }
        }
        .width('100%').padding({ left: S.MD, right: S.MD, bottom: S.MD })

        // 时间线列表
        if (this.dayGroups.length > 0) {
          List({ space: 16 }) {
            ForEach(this.dayGroups, (day: DayGroup) => {
              ListItem() {
                Column() {
                  // 日期头部 — 背景与热力图同色，文字用强色确保可读
                  Row() {
                    Text(this.formatDate(day.dateStr))
                      .fontSize(14).fontWeight(500)
                      .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                      .margin({ left: 8 })
                  }
                  .width('100%').constraintSize({ minHeight: 40 })
                  .padding({ left: 16, right: 16 })
                  .backgroundColor(resolveColors(this.darkMode).SELECTED_BG)
                  .borderRadius({ topLeft: 12, topRight: 12, bottomLeft: 0, bottomRight: 0 })

                  // 记录项
                  Column({ space: 20 }) {
                    ForEach(day.records, (r: MoodRecord) => {
                      Row() {
                        Image(getMoodIconResource(r.score))
                          .width(36).height(36).objectFit(ImageFit.Contain)
                        Column() {
                          Row() {
                            Text(Mood.LABELS[r.score + 2])
                              .fontSize(18).fontWeight(600)
                              .fontColor(this.getEmotionColor(r.score))
                            Text('·')
                              .fontSize(14).fontColor(resolveColors(this.darkMode).TEXT_HINT)
                              .margin({ left: 4, right: 4 })
                            Text(r.daily ? '整天' : this.formatTime(r.timestamp))
                              .fontSize(14).fontWeight(400)
                              .fontColor(resolveColors(this.darkMode).TEXT_HINT)
                          }
                          if (r.feelings) {
                            Text(feelingText(r)).fontSize(F.CAPTION)
                              .fontColor(resolveColors(this.darkMode).TEXT_MAIN).margin({ top: 4 })
                          }
                          if (r.tags && r.tags.length > 0) {
                            Text(r.tags.join(' · '))
                              .fontSize(12).fontWeight(400)
                              .fontColor(this.getEmotionColor(r.score))
                              .margin({ top: 2 })
                          }
                          if (r.text) {
                            Text(r.text)
                              .fontSize(F.BODY).fontWeight(400)
                              .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
                              .margin({ top: 8 }).maxLines(3)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                          }
                        }
                        .alignItems(HorizontalAlign.Start).margin({ left: 12 }).layoutWeight(1)
                      }
                      .width('100%').alignItems(VerticalAlign.Top)
                      .padding({ left: 16, right: 16 })
                      .constraintSize({ minHeight: 48 }).focusable(true)
                      .accessibilityText((r.daily ? '整天' : this.formatTime(r.timestamp)) + '，' +
                    Mood.LABELS[r.score + 2] + '，' + feelingText(r) + '，查看详情')
                      .onClick(() => {
                        this.getUIContext().getRouter().pushUrl({
                          url: 'pages/EntryDetail',
                          params: { recordId: r.id, fromTab: 1 }
                        });
                      })
                    }, (r: MoodRecord) => r.id)
                  }
                  .margin({ top: 16 })
                }
                .width('100%')
                .backgroundColor(resolveColors(this.darkMode).CARD)
                .borderRadius(12)
                .shadow({ radius: 12, color: 'rgba(0,0,0,0.08)', offsetY: 4 })
                .padding({ bottom: 16 })
              }
            // 编辑不改变日期或记录 ID，内容变更也必须让 ArkUI 更新该日分组。
            }, (day: DayGroup) => day.dateStr + ':' + this.generation)

            ListItem() { Row() }.height(32)
          }
          .width('100%').layoutWeight(1)
          .padding({ left: 16, right: 16 })
          .edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring)
        }
      }
      .width('100%').height('100%')

      if (this.dayGroups.length === 0) {
        Column() {
          Image($r('app.media.ml_empty'))
            .width(54).height(54).objectFit(ImageFit.Contain).colorFilter(symbolFilter(this.darkMode))
            .opacity(0.8)
          Text('这个月还没有记录').fontSize(F.BODY).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
            .margin({ top: S.MD })
          Text('可以切换月份，或回到今日记一笔').fontSize(F.CAPTION).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
            .margin({ top: S.XS })
        }
        .width('100%').padding({ top: 74, left: 16, right: 16 }).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%').height('100%')
  }

}
