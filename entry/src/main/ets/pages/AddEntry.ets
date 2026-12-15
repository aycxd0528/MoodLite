import DataManager from '../data/DataManager';
import { MoodStrip } from '../common/components/MoodStrip';
import { R, S, F, Mood } from '../common/styles';
import { resolveColors } from '../common/ThemeManager';
import { syncSystemBars } from '../common/SystemBarManager';
import { confirmWrite } from '../common/Haptics';
import { MoodRecord, DEFAULT_TAGS, FEELING_WORDS, formatDateStr } from '../model/MoodRecord';
import { buildEditedMoodRecord, createMoodEntry } from '../model/MoodRecordPolicy';
import { getEditPayload, signalRefresh } from '../common/EditBridge';

@Entry
@Component
struct AddEntry {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
  private startedAt: number = Date.now();
  @State draftDate: string = '';
  @State daily: boolean = false;
  @State dailyId: string = '';
  @State feelings: string[] = [];
  @State vocabulary: string[] = [...FEELING_WORDS];
  @State showWords: boolean = false;
  @State showTags: boolean = false;
  @State score: number = 99;
  @State hasSelection: boolean = false;
  @State txt: string = '';
  @State saving: boolean = false;
  @State isEdit: boolean = false;
  @State selectedTags: string[] = [];
  @State choices: string[] = [...DEFAULT_TAGS];
  @State customTag: string = '';
  @State error: string = '';
  private original: MoodRecord | null = null;
  private pageActive: boolean = false;
  private asking: boolean = false;
  private committed: boolean = false;
  private fromTab: number = 0;

  aboutToDisappear(): void { this.pageActive = false; }

  aboutToAppear(): void {
    this.pageActive = true;
    this.draftDate = formatDateStr(new Date(this.startedAt));
    syncSystemBars(this.getUIContext().getHostContext(), this.darkMode);
    const p = this.getUIContext().getRouter().getParams() as Record<string, Object>;
    if (p && typeof p['fromTab'] === 'number') this.fromTab = p['fromTab'];
    const payload = getEditPayload();
    if (payload) {
      this.isEdit = true;
      this.original = payload.record;
      this.startedAt = payload.record.timestamp;
      this.draftDate = payload.record.dateStr;
      this.daily = payload.record.daily === true;
      this.feelings = payload.record.feelings ? [...payload.record.feelings] : [];
      for (const word of this.feelings) {
        if (!this.vocabulary.includes(word)) this.vocabulary.push(word);
      }
      this.txt = payload.record.text;
      this.selectedTags = [...payload.record.tags];
      for (const tag of this.selectedTags) {
        if (!this.choices.includes(tag)) this.choices.push(tag);
      }
      this.choose(payload.record.score);
    } else if (p && typeof p['score'] === 'number') {
      this.choose(p['score']);
    }
    this.checkDay();
  }

  onPageShow(): void {
    this.pageActive = true;
    this.checkDay();
  }

  private checkDay(): void {
    if (this.isEdit) return;
    const row = DataManager.todaySnapshot(this.draftDate).find((r: MoodRecord) => r.daily === true);
    this.dailyId = row ? row.id : '';
  }

  private selectScope(daily: boolean): void {
    if (this.isEdit || this.saving || this.asking) return;
    if (daily && this.dailyId) {
      // Reviewing an existing day must not turn a new moment draft into an overwrite.
      this.getUIContext().getRouter().pushUrl({ url: 'pages/EntryDetail',
        params: { fromTab: this.fromTab, recordId: this.dailyId } })
        .catch(() => { this.error = '暂时无法打开这天的记录'; });
      return;
    }
    this.daily = daily;
    this.error = '';
  }

  private dayCaption(): string {
    return Number(this.draftDate.slice(5, 7)) + '月' + Number(this.draftDate.slice(-2)) + '日';
  }

  private scopeCaption(whole: boolean): string {
    if (!whole) return this.momentCaption();
    return this.dayCaption() + (this.dailyId ? ' · 查看已有' : '');
  }

  private momentCaption(): string {
    const stamp = new Date(this.startedAt);
    return this.dayCaption() + ' ' + String(stamp.getHours()).padStart(2, '0') + ':' +
      String(stamp.getMinutes()).padStart(2, '0');
  }

  private slide(score: number, mode: SliderChangeMode): void {
    // A thumb rendered at the midpoint isn't consent to log a neutral mood.
    if (mode !== SliderChangeMode.Begin) this.choose(Math.round(score));
  }

  private choiceSummary(words: boolean): string {
    const selected = words ? this.feelings : this.selectedTags;
    return selected.length > 0 ? selected.join(' · ') : '选填，可多选';
  }

  private selectedChoice(tag: string, word: boolean): boolean {
    return word ? this.feelings.includes(tag) : this.selectedTags.includes(tag);
  }

  private toggleFeeling(word: string): void {
    if (this.saving) return;
    const index = this.feelings.indexOf(word);
    if (index < 0) this.feelings.push(word);
    else this.feelings.splice(index, 1);
  }

  private paperMark(): Resource {
    if (!this.hasSelection) return $r('app.media.ml_paper_open');
    if (this.score === -2) return $r('app.media.ml_paper_close');
    if (this.score === -1) return $r('app.media.ml_paper_turn');
    if (this.score === 0) return $r('app.media.ml_paper_rest');
    if (this.score === 1) return $r('app.media.ml_paper_lift');
    return $r('app.media.ml_paper_sun');
  }

  private choose(value: number): void {
    if (this.saving || !Number.isInteger(value) || value < -2 || value > 2) return;
    this.score = value;
    this.hasSelection = true;
    this.error = '';
  }

  private toggle(tag: string): void {
    if (this.saving) return;
    const idx = this.selectedTags.indexOf(tag);
    if (idx >= 0) this.selectedTags.splice(idx, 1);
    else this.selectedTags.push(tag);
  }

  private finishTag(): void {
    const tag = this.customTag.trim();
    if (!tag || this.saving) return;
    if (!this.choices.includes(tag)) this.choices.push(tag);
    if (!this.selectedTags.includes(tag)) this.selectedTags.push(tag);
    this.customTag = '';
  }

  private dirty(): boolean {
    if (this.customTag.trim().length > 0) return true;
    if (this.original === null) return this.hasSelection || this.txt.length > 0 ||
      this.selectedTags.length > 0 || this.feelings.length > 0;
    if (JSON.stringify(this.feelings) !== JSON.stringify(this.original.feelings || [])) return true;
    return this.score !== this.original.score || this.txt !== this.original.text ||
      JSON.stringify(this.selectedTags) !== JSON.stringify(this.original.tags);
  }

  onBackPress(): boolean {
    if (this.committed) return false;
    if (this.saving || this.asking) return true;
    if (!this.dirty()) return false;
    this.askLeave();
    return true;
  }

  private async askLeave(): Promise<void> {
    this.asking = true;
    try {
      const colors = resolveColors(this.darkMode);
      const choice = await this.getUIContext().getPromptAction().showDialog({
        title: '放弃修改？', message: '这次还没保存，离开后修改会丢失。',
        buttons: [{ text: '继续写', color: colors.ACCENT_TEXT }, { text: '放弃', color: colors.DELETE_TEXT }]
      });
      if (choice.index === 1 && this.pageActive) this.getUIContext().getRouter().back();
    } catch (_err) {
      // Dismissing the dialog keeps the draft.
    } finally {
      this.asking = false;
    }
  }

  private async save(): Promise<void> {
    if (!this.hasSelection || this.saving || this.asking || !this.pageActive || this.committed) return;
    this.finishTag();
    const record: MoodRecord | null = this.original === null ?
      createMoodEntry(this.score, this.txt, this.selectedTags, this.startedAt) :
      buildEditedMoodRecord(this.original, this.score, this.txt, this.selectedTags);
    if (!record) return;
    // Keep the day displayed when the editor opened, even across local midnight.
    record.dateStr = this.draftDate;
    if (this.daily) record.daily = true;
    record.feelings = this.feelings.length > 0 ? [...this.feelings] : undefined;
    this.saving = true;
    this.error = '';
    const ok = await DataManager.saveRecord(record);
    if (!ok) {
      if (this.pageActive) {
        this.saving = false;
        this.checkDay();
        this.error = this.daily && this.dailyId ? '这天已有记录。请查看原记录，或改记为此刻。' :
          '保存失败，内容还在。请再试一次。';
      }
      return;
    }
    this.committed = true;
    // The parent also reconciles revision on page show. Never block navigation on animation.
    signalRefresh();
    if (!this.pageActive) return;
    confirmWrite();
    AppStorage.setOrCreate('moodlite_tab', this.fromTab);
    const router = this.getUIContext().getRouter();
    if (Number(router.getLength()) > 1) {
      router.back();
    } else {
      router.replaceUrl({ url: 'pages/MainPage' }).catch(() => {
        this.error = '记录已保存，请返回首页查看。';
        this.saving = false;
      });
    }
  }

  pageTransition() {
    PageTransitionEnter({ duration: this.reduceMotion ? 0 : 230, curve: Curve.EaseOut })
      .translate({ y: this.reduceMotion ? 0 : 20 }).opacity(this.reduceMotion ? 1 : 0.72)
    PageTransitionExit({ duration: this.reduceMotion ? 0 : 210, curve: Curve.EaseIn })
      .translate({ y: this.reduceMotion ? 0 : 12 }).opacity(this.reduceMotion ? 1 : 0.42)
  }

  @Builder
  scopeChoice(whole: boolean, label: string) {
    Button({ type: ButtonType.Normal }) {
      Column({ space: 4 }) {
        Row({ space: 4 }) {
          Text(label).layoutWeight(1).fontSize(16).fontWeight(FontWeight.Bold)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
          Text(whole && this.dailyId ? '›' : (this.daily === whole ? '✓' : '○'))
            .fontSize(18).fontWeight(FontWeight.Bold).fontColor(this.daily === whole ?
            resolveColors(this.darkMode).ACCENT_TEXT : resolveColors(this.darkMode).TEXT_GRAY)
        }.width('100%')
        Text(this.scopeCaption(whole)).width('100%').fontSize(F.SMALL).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
      }.width('100%').padding({ left: 13, right: 13, top: 13, bottom: 13 })
    }.layoutWeight(1).constraintSize({ minHeight: 68 }).padding(0).borderRadius(18)
    .backgroundColor(resolveColors(this.darkMode).CARD)
    .border({ width: this.daily === whole ? 1.6 : 0, color: resolveColors(this.darkMode).ACCENT_TEXT })
    .id(whole ? 'scope-day' : 'scope-now')
    .accessibilityText(label + '，' + this.scopeCaption(whole) + (this.daily === whole ? '，已选中' : ''))
    .enabled(!this.saving).onClick(() => { this.selectScope(whole); })
  }

  @Builder
  detailsToggle(words: boolean, title: string) {
    Button({ type: ButtonType.Normal }) {
      Row({ space: 10 }) {
        Column({ space: 4 }) {
          Text(title).fontSize(16).fontWeight(FontWeight.Medium)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
          Text(this.choiceSummary(words)).fontSize(F.CAPTION)
            .fontColor((words ? this.feelings.length : this.selectedTags.length) > 0 ? resolveColors(this.darkMode).ACCENT_TEXT :
              resolveColors(this.darkMode).TEXT_GRAY)
        }.layoutWeight(1).alignItems(HorizontalAlign.Start)
        Text((words ? this.showWords : this.showTags) ? '收起' : '选择').fontSize(F.CAPTION).fontWeight(FontWeight.Medium)
          .fontColor(resolveColors(this.darkMode).ACCENT_TEXT)
      }.width('100%').padding({ left: 18, right: 18, top: 13, bottom: 13 })
    }.width('100%').padding(0).constraintSize({ minHeight: 60 }).borderRadius(R.CARD)
    .backgroundColor(resolveColors(this.darkMode).CARD)
    .id(words ? 'expand-feelings' : 'expand-contexts')
    .enabled(!this.saving).onClick(() => {
      if (words) this.showWords = !this.showWords;
      else this.showTags = !this.showTags;
    })
  }

  @Builder
  choiceChip(tag: string, word: boolean) {
    Button({ type: ButtonType.Normal }) {
      Text((this.selectedChoice(tag, word) ? '✓ ' : '') + tag).fontSize(F.CAPTION)
        .fontColor(this.selectedChoice(tag, word) ? resolveColors(this.darkMode).BTN_TEXT :
          resolveColors(this.darkMode).TEXT_MAIN)
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    }.padding(0).borderRadius(22).constraintSize({ minHeight: 44, maxWidth: '100%' })
    .margin({ right: 8, bottom: 8 }).enabled(!this.saving)
    .backgroundColor(this.selectedChoice(tag, word) ? resolveColors(this.darkMode).ACTION_BG :
      resolveColors(this.darkMode).CARD)
    .accessibilityText(tag + (this.selectedChoice(tag, word) ? '，已选中' : '，未选中'))
    .onClick(() => {
      if (word) this.toggleFeeling(tag);
      else this.toggle(tag);
    })
  }

  @Builder
  noteField() {
    TextArea({ text: this.txt, placeholder: '想记下什么？（选填）' })
      .width('100%').constraintSize({ minHeight: 112 }).maxLines(10)
      .borderRadius(R.CARD).padding(18).fontSize(17).id('note')
      .backgroundColor(resolveColors(this.darkMode).CARD)
      .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
      .caretColor(resolveColors(this.darkMode).ACCENT_TEXT)
      .placeholderColor(resolveColors(this.darkMode).TEXT_GRAY)
      .enabled(!this.saving).onChange((value: string) => { this.txt = value; })
  }

  @Builder
  contextFields() {
    Flex({ wrap: FlexWrap.Wrap }) {
      ForEach(this.choices, (tag: string) => {
        this.choiceChip(tag, false)
      }, (tag: string) => tag)
    }.width('100%')
    Row({ space: 8 }) {
      TextInput({ text: this.customTag, placeholder: '自定义事件或标签' }).height(48).layoutWeight(1)
        .fontSize(F.BODY).maxLength(24).enabled(!this.saving)
        .backgroundColor(resolveColors(this.darkMode).CARD)
        .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
        .caretColor(resolveColors(this.darkMode).ACCENT_TEXT)
        .placeholderColor(resolveColors(this.darkMode).TEXT_GRAY)
        .onChange((input: string) => { this.customTag = input; }).onSubmit(() => { this.finishTag(); })
      Button('添加').constraintSize({ minHeight: 44 }).fontSize(F.BODY).enabled(!this.saving && this.customTag.trim().length > 0)
        .backgroundColor(resolveColors(this.darkMode).CARD)
        .fontColor(resolveColors(this.darkMode).ACCENT_TEXT)
        .onClick(() => { this.finishTag(); })
    }.width('100%')
  }

  build() {
    Column() {
      Row() {
        Button('取消').constraintSize({ minHeight: 46 }).fontSize(F.BODY).padding({ left: 8, right: 8 })
          .backgroundColor(Color.Transparent).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
          .enabled(!this.saving).onClick(() => {
            if (!this.onBackPress()) this.getUIContext().getRouter().back();
          })
        Blank()
        Button(this.saving ? '保存中' : '完成').fontSize(F.BODY).fontWeight(FontWeight.Medium).constraintSize({ minHeight: 46 })
          .id('commit-entry').backgroundColor(resolveColors(this.darkMode).ACTION_BG)
          .fontColor(resolveColors(this.darkMode).BTN_TEXT)
          .enabled(this.hasSelection && !this.saving)
          .onClick(() => { this.save(); })
      }.width('100%').padding({ top: 12, bottom: 12, left: 12, right: 18 })

      if (this.error) {
        Text(this.error).fontSize(F.CAPTION).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
          .padding({ left: 18, right: 18, bottom: S.SM })
      }
      Scroll() {
        Column({ space: S.MD }) {
          if (!this.isEdit) {
            Text('想记下什么？').fontSize(F.TITLE).fontWeight(FontWeight.Bold)
              .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
            Row({ space: 10 }) {
              this.scopeChoice(false, '此刻的情绪')
              this.scopeChoice(true, '整天的心情')
            }.width('100%')
          } else {
            Text(this.daily ? '这一天的心情' : '编辑此刻的情绪').fontSize(F.SUBTITLE).fontWeight(FontWeight.Bold)
              .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
            Text(this.daily ? this.draftDate : this.momentCaption()).fontSize(F.CAPTION)
              .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
          }

          Column({ space: 2 }) {
            if (!this.isEdit) {
              Image(this.paperMark()).objectFit(ImageFit.Contain).width(172).height(104)
                .scale({ x: this.reduceMotion || !this.hasSelection ? 1 : 1 + this.score * 0.035,
                  y: this.reduceMotion || !this.hasSelection ? 1 : 1 + this.score * 0.035 })
                .animation({ duration: this.reduceMotion ? 0 : 180, curve: Curve.EaseOut })
                .accessibilityLevel('no')
              Text(this.hasSelection ? Mood.LABELS[this.score + 2] :
                (this.daily ? '整体过得怎么样？' : '此刻感觉如何？'))
                .fontSize(21).fontWeight(FontWeight.Bold).fontColor(resolveColors(this.darkMode).TEXT_MAIN)
              Text('滑动或轻点表情').fontSize(F.SMALL).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
              Slider({ value: this.hasSelection ? this.score + 2 : 2, min: 0, max: 4, step: 1 })
                .width('88%').height(44).showSteps(true).showTips(false)
                .trackColor(resolveColors(this.darkMode).BAR_TRACK)
                .selectedColor(resolveColors(this.darkMode).ACCENT_TEXT)
                .blockColor(resolveColors(this.darkMode).ACCENT_TEXT)
                .id('valence-slider').enabled(!this.saving)
                .accessibilityText('从很糟糕到很棒，共五档，' +
                  (this.hasSelection ? Mood.LABELS[this.score + 2] : '尚未选择'))
                .onChange((value: number, mode: SliderChangeMode) => { this.slide(value - 2, mode); })
            }
            MoodStrip({ active: this.score, busy: this.saving, onChoose: (score: number) => { this.choose(score); } })
          }.width('100%').padding({ top: 10, bottom: 10, left: 10, right: 10 })
          .backgroundColor(resolveColors(this.darkMode).CARD).borderRadius(R.CARD)

          if (this.isEdit) { this.noteField() }

          this.detailsToggle(true, '还有哪些感受？')
          if (this.showWords) {
            Flex({ wrap: FlexWrap.Wrap }) {
              ForEach(this.vocabulary, (word: string) => {
                this.choiceChip(word, true)
              }, (word: string) => word)
            }.width('100%')
          }
          this.detailsToggle(false, '和什么有关？')
          if (this.showTags) {
            this.contextFields()
          }
          if (!this.isEdit) { this.noteField() }
        }.width('100%').constraintSize({ maxWidth: 640 }).alignItems(HorizontalAlign.Start)
        .padding({ top: 12, left: 18, right: 18, bottom: 44 })
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring)
    }.width('100%').height('100%').backgroundColor(resolveColors(this.darkMode).BG)
  }
}
