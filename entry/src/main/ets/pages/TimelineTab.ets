/**
 * TimelineTab — 记录时间线
 * 月份导航 + 按日合并卡片 + 时间线竖线 + 精确设计规格
 */

import { S, F, Mood } from '../common/styles';
import { resolveColors } from '../common/ThemeManager';
import { GlassCard } from '../common/components/GlassCard';
import { MoodRecord, getMoodIconResource } from '../model/MoodRecord';
import { recordsForMonth, heatmapColor, computeMoodCode as calcMoodCode } from '../viewmodel/StatsViewModel';

interface DayGroup {
  dateStr: string;
  records: MoodRecord[];
  dominantScore: number;
}

@Component
export struct TimelineTab {
  @Prop @Watch('onGroupsChange') records: MoodRecord[] = [];
  @State generation: number = 0;
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('currentTheme') currentTheme: string = 'blossomPink';
  @State currentYear: number = new Date().getFullYear();
  @State currentMonth: number = new Date().getMonth() + 1;
  @State dayGroups: DayGroup[] = [];

  aboutToAppear(): void { this.refreshDays(); }
  onGroupsChange(): void { this.refreshDays(); }

  refreshDays(): void {
    this.generation++;
    this.dayGroups = this.buildDayGroups(recordsForMonth(this.records, this.currentYear, this.currentMonth));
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
      if (!dg) { dg = { dateStr: r.dateStr, records: [], dominantScore: 0 }; map.set(r.dateStr, dg); }
      dg.records.push(r);
    }
    const result: DayGroup[] = [];
    map.forEach((v) => {
      let sum = 0;
      for (const r of v.records) sum += r.score;
      v.dominantScore = sum / v.records.length;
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
    if (score >= 0.5) return resolveColors(this.darkMode, this.currentTheme).ACCENT_TEXT;
    if (score <= -0.5) return resolveColors(this.darkMode, this.currentTheme).BLUE_DEEP;
    return resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY;
  }

  // 委托至 StatsViewModel 共享实现
  computeMoodCode(records: MoodRecord[]): number {
    let pos = 0; let neg = 0;
    for (const r of records) {
      if (r.score >= 1) pos++;
      if (r.score <= -1) neg++;
    }
    return calcMoodCode(pos, neg);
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
            .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
        }
        .width('100%').padding({ top: S.HEADER_TOP, bottom: S.SM, left: S.LG, right: S.LG })

        // 月份导航
        Column() {
          GlassCard({ cardPadding: 6 }) {
            Row() {
              Button() { Text('‹').fontSize(25).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN) }
                .width(48).height(48).accessibilityText('上个月').backgroundColor('transparent').onClick(() => { this.prevMonth(); })
              Text(this.getMonthLabel()).fontSize(F.BODY).fontWeight(FontWeight.Medium)
                .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
                .layoutWeight(1).textAlign(TextAlign.Center)
              Button() { Text('›').fontSize(25).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN) }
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
                    Column().width(6).height(6)
                      .backgroundColor(heatmapColor(this.computeMoodCode(day.records), 2.0, true, this.darkMode))
                      .borderRadius(3)
                    Text(this.formatDate(day.dateStr))
                      .fontSize(14).fontWeight(500)
                      .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
                      .margin({ left: 8 })
                  }
                  .width('100%').height(32)
                  .padding({ left: 16, right: 16 })
                  .backgroundColor(resolveColors(this.darkMode, this.currentTheme).PINK_LIGHT)
                  .borderRadius({ topLeft: 12, topRight: 12, bottomLeft: 0, bottomRight: 0 })

                  // 记录项
                  Column({ space: 20 }) {
                    ForEach(day.records, (r: MoodRecord) => {
                      Row() {
                        Image(getMoodIconResource(r.score))
                          .width(36).height(36).sourceSize({ width: 144, height: 144 }).objectFit(ImageFit.Contain)
                        Column() {
                          Row() {
                            Text(Mood.LABELS[r.score + 2])
                              .fontSize(18).fontWeight(600)
                              .fontColor(this.getEmotionColor(r.score))
                            Text('·')
                              .fontSize(14).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_HINT)
                              .margin({ left: 4, right: 4 })
                            Text(this.formatTime(r.timestamp))
                              .fontSize(14).fontWeight(400)
                              .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_HINT)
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
                              .fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_MAIN)
                              .margin({ top: 8 }).maxLines(3).lineHeight(22)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                          }
                        }
                        .alignItems(HorizontalAlign.Start).margin({ left: 12 }).layoutWeight(1)
                      }
                      .width('100%').alignItems(VerticalAlign.Top)
                      .padding({ left: 16, right: 16 })
                      .constraintSize({ minHeight: 48 }).focusable(true)
                      .accessibilityText(this.formatTime(r.timestamp) + '，' + Mood.LABELS[r.score + 2] + '，查看详情')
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
                .backgroundColor(resolveColors(this.darkMode, this.currentTheme).CARD)
                .borderRadius(12)
                .shadow({ radius: 12, color: 'rgba(0,0,0,0.08)', offsetY: 4 })
                .padding({ bottom: 16 })
              }
            // 编辑不改变日期或记录 ID，内容变更也必须让 ArkUI 更新该日分组。
            }, (day: DayGroup) => day.dateStr + ':' + this.generation)

            ListItem() { Row() }.height(140)
          }
          .width('100%').layoutWeight(1)
          .padding({ left: 16, right: 16 })
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%').height('100%')

      if (this.dayGroups.length === 0) {
        Column() {
          Image($r('app.media.img_home_cloud'))
            .width(120).height(120).objectFit(ImageFit.Contain)
            .opacity(0.8)
          Text('这个月还没有记录').fontSize(F.BODY).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY)
            .margin({ top: S.MD })
          Text('可以切换月份，或回到今日记一笔').fontSize(F.CAPTION).fontColor(resolveColors(this.darkMode, this.currentTheme).TEXT_GRAY)
            .margin({ top: S.XS })
        }
        .width('100%').layoutWeight(1).justifyContent(FlexAlign.Center).alignItems(HorizontalAlign.Center)
      }
    }
    .width('100%').height('100%')
  }

}
