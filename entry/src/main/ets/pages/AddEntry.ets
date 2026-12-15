import DataManager from '../data/DataManager';
import { MoodStrip } from '../common/components/MoodStrip';
import { R, S, F } from '../common/styles';
import { resolveColors } from '../common/ThemeManager';
import { syncSystemBars } from '../common/SystemBarManager';
import { confirmWrite } from '../common/Haptics';
import { MoodRecord, DEFAULT_TAGS } from '../model/MoodRecord';
import { buildEditedMoodRecord, createMoodEntry } from '../model/MoodRecordPolicy';
import { getEditPayload, signalRefresh } from '../common/EditBridge';

@Entry
@Component
struct AddEntry {
  @StorageLink('darkMode') darkMode: boolean = false;
  @StorageLink('reduceMotion') reduceMotion: boolean = false;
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
    syncSystemBars(this.getUIContext().getHostContext(), this.darkMode);
    const p = this.getUIContext().getRouter().getParams() as Record<string, Object>;
    if (p && typeof p['fromTab'] === 'number') this.fromTab = p['fromTab'];
    const payload = getEditPayload();
    if (payload) {
      this.isEdit = true;
      this.original = payload.record;
      this.txt = payload.record.text;
      this.selectedTags = [...payload.record.tags];
      for (const tag of this.selectedTags) {
        if (!this.choices.includes(tag)) this.choices.push(tag);
      }
      this.choose(payload.record.score);
    } else if (p && typeof p['score'] === 'number') {
      this.choose(p['score']);
    }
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
    if (this.original === null) return this.hasSelection || this.txt.length > 0 || this.selectedTags.length > 0;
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
      createMoodEntry(this.score, this.txt, this.selectedTags) :
      buildEditedMoodRecord(this.original, this.score, this.txt, this.selectedTags);
    if (!record) return;
    this.saving = true;
    this.error = '';
    const ok = await DataManager.saveRecord(record);
    if (!ok) {
      if (this.pageActive) {
        this.saving = false;
        this.error = '保存失败，内容还在。请再试一次。';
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
  tagChip(tag: string) {
    Button({ type: ButtonType.Normal }) {
      Text(tag).fontSize(F.CAPTION)
        .fontColor(this.selectedTags.includes(tag) ? resolveColors(this.darkMode).BTN_TEXT :
          resolveColors(this.darkMode).TEXT_MAIN)
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    }.padding(0).borderRadius(22).constraintSize({ minHeight: 44, maxWidth: '100%' })
    .margin({ right: 8, bottom: 8 }).enabled(!this.saving)
    .backgroundColor(this.selectedTags.includes(tag) ? resolveColors(this.darkMode).ACTION_BG :
      resolveColors(this.darkMode).CARD)
    .accessibilityText(tag + (this.selectedTags.includes(tag) ? '，已选中' : '，未选中'))
    .onClick(() => { this.toggle(tag); })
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
          Text(this.isEdit ? '编辑记录' : '记一笔').fontSize(F.TITLE).fontWeight(FontWeight.Bold)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
          Column({ space: 6 }) {
            Text(this.hasSelection ? '心情' : '选一个心情').fontWeight(FontWeight.Medium)
              .fontSize(F.CAPTION).fontColor(resolveColors(this.darkMode).TEXT_GRAY)
              .width('100%').padding({ left: 8 })
            MoodStrip({ active: this.score, busy: this.saving, onChoose: (score: number) => { this.choose(score); } })
          }.width('100%').padding({ top: 16, bottom: 12, left: 10, right: 10 })
          .backgroundColor(resolveColors(this.darkMode).CARD).borderRadius(R.CARD)

          TextArea({ text: this.txt, placeholder: '想记下什么？（选填）' })
            .width('100%').constraintSize({ minHeight: 152 }).maxLines(10)
            .borderRadius(R.CARD).padding(18).fontSize(17).id('note')
            .backgroundColor(resolveColors(this.darkMode).CARD)
            .fontColor(resolveColors(this.darkMode).TEXT_MAIN)
            .caretColor(resolveColors(this.darkMode).ACCENT_TEXT)
            .placeholderColor(resolveColors(this.darkMode).TEXT_GRAY)
            .enabled(!this.saving).onChange((value: string) => { this.txt = value; })

          Text('标签 · 选填').fontSize(F.CAPTION).fontWeight(FontWeight.Medium)
            .fontColor(resolveColors(this.darkMode).TEXT_GRAY)
          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.choices, (tag: string) => { this.tagChip(tag) }, (tag: string) => tag)
          }.width('100%')
          Row({ space: 8 }) {
            TextInput({ text: this.customTag, placeholder: '自定义标签' }).height(48).layoutWeight(1)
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
        }.width('100%').constraintSize({ maxWidth: 640 }).alignItems(HorizontalAlign.Start)
        .padding({ top: 12, left: 18, right: 18, bottom: 44 })
      }.width('100%').layoutWeight(1).scrollBar(BarState.Off).edgeEffect(this.reduceMotion ? EdgeEffect.None : EdgeEffect.Spring)
    }.width('100%').height('100%').backgroundColor(resolveColors(this.darkMode).BG)
  }
}
