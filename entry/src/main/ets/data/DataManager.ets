import { JournalStore } from './JournalStore';
import dataPreferences from '@ohos.data.preferences';
import { MoodRecord } from '../model/MoodRecord';
import { checkedJournalRow, normalizeMoodRecord } from '../model/MoodRecordPolicy';
import WidgetSyncManager from '../common/utils/WidgetSyncManager';

const STORE_NAME = 'moodlite_db';
const KEY_FIRST_LAUNCH = 'first_launch';

class DataManager {
  private static instance: DataManager;
  private preferences: dataPreferences.Preferences | null = null;
  private context: Context | null = null;
  private writeQueue: Promise<void> = Promise.resolve();
  private initPromise: Promise<void> | null = null;
  private ready: boolean = false;
  private journal: JournalStore = new JournalStore();
  private widgetPending: boolean = false;
  private widgetRunning: boolean = false;
  private change: number = 0;
  private cache: MoodRecord[] = [];
  private months: Map<string, MoodRecord[]> = new Map<string, MoodRecord[]>();

  static getInstance(): DataManager {
    if (!DataManager.instance) {
      DataManager.instance = new DataManager();
    }
    return DataManager.instance;
  }

  /**
   * 初始化（防重复 — 并发调用共享同一 Promise）
   * 应在 Index.ets 的 aboutToAppear 中调用。
   */
  async init(context: Context): Promise<void> {
    if (this.ready) {
      console.info('[MoodLite] DataManager already initialized');
      return;
    }
    if (this.initPromise) {
      console.info('[MoodLite] Init in progress — awaiting existing promise');
      return this.initPromise;
    }
    console.info('[MoodLite] DataManager init starting...');
    this.context = context;
    this.initPromise = this.doInit();
    try {
      await this.initPromise;
    } finally {
      this.initPromise = null;
    }
  }

  private async doInit(): Promise<void> {
    try {
      this.preferences = await dataPreferences.getPreferences(this.context!, STORE_NAME);
      this.cache = await this.journal.open(this.context!, this.preferences);
      this.months.clear();
      for (const row of this.cache) {
        const key = row.dateStr.slice(0, 7);
        const page = this.months.get(key);
        if (page) page.push(row);
        else this.months.set(key, [row]);
      }
      this.ready = true;
      this.change++;
      this.refreshWidgets();
    } catch (_err) {
      this.ready = false;
      // A database error can contain private text. Do not log it.
      throw new Error('Journal unavailable');
    }
  }

  revision(): number { return this.change; }

  /** Only one publisher at a time. Coalesce edits while a slow form host is busy. */
  refreshWidgets(): void {
    if (!this.ready || this.context === null) return;
    this.widgetPending = true;
    if (this.widgetRunning) return;
    this.widgetRunning = true;
    setTimeout(() => { this.publishWidgets(); }, 0);
  }

  private async publishWidgets(): Promise<void> {
    try {
      while (this.widgetPending && this.context !== null) {
        this.widgetPending = false;
        try {
          await WidgetSyncManager.updateWidgets(this.context, this.cache);
        } catch (_err) {
          console.warn('[MoodLite] Widget refresh deferred');
        }
      }
    } finally {
      this.widgetRunning = false;
    }
  }

  /** 阻塞直到 DataManager 完全就绪（搭配超时使用） */
  async ensureInitialized(): Promise<boolean> {
    if (this.ready) return true;
    if (this.initPromise) {
      try {
        await this.initPromise;
        return this.ready;
      } catch (_err) {
        return false;
      }
    }
    return this.ready;
  }

  /** 供 Index 页查询当前就绪状态 */
  isReady(): boolean { return this.ready; }

  // ========== 记录 CRUD ==========

  /** 读取全部记录（按时间戳倒序，直接从内存缓存返回） */
  async getAllRecords(): Promise<MoodRecord[]> {
    if (!this.preferences) {
      console.warn('[MoodLite] getAllRecords — DataManager not initialized, returning []');
      return [];
    }
    return [...this.cache];
  }

  /** 按 ID 获取单条记录 */
  async getRecordById(id: string): Promise<MoodRecord | null> {
    const found = this.cache.find(r => r.id === id);
    return found || null;
  }

  /** 获取指定日期范围内的记录（含两端，dateStr YYYY-MM-DD 格式） */
  async getRecordsInRange(startDate: string, endDate: string): Promise<MoodRecord[]> {
    return this.cache.filter(r => r.dateStr >= startDate && r.dateStr <= endDate);
  }

  /** The view layer never binds the full journal to every tab. */
  monthSnapshot(year: number, month: number): MoodRecord[] {
    const key = year + '-' + String(month).padStart(2, '0');
    const rows = this.months.get(key);
    return rows ? [...rows] : [];
  }

  todaySnapshot(date: string): MoodRecord[] {
    const rows = this.months.get(date.slice(0, 7));
    return rows ? rows.filter((r: MoodRecord) => r.dateStr === date) : [];
  }

  async getRecordsByMonth(year: number, month: number): Promise<MoodRecord[]> {
    return this.monthSnapshot(year, month);
  }

  private changeMonth(old: MoodRecord | undefined, saved: MoodRecord | null): void {
    if (old) {
      const key = old.dateStr.slice(0, 7);
      const rows = this.months.get(key);
      if (rows) {
        const next = rows.filter((item: MoodRecord) => item.id !== old.id);
        if (next.length > 0) this.months.set(key, next);
        else this.months.delete(key);
      }
    }
    if (saved) {
      const key = saved.dateStr.slice(0, 7);
      const page: MoodRecord[] = this.months.get(key) || [];
      this.insertSorted(page, saved);
      this.months.set(key, page);
    }
  }

  private insertSorted(rows: MoodRecord[], saved: MoodRecord): void {
    const pos: number = rows.findIndex((item: MoodRecord) =>
      item.timestamp < saved.timestamp || (item.timestamp === saved.timestamp && item.id > saved.id));
    rows.splice(pos < 0 ? rows.length : pos, 0, saved);
  }

  /** Publish a new, immutable list only after the single-row commit succeeds. */
  async saveRecord(record: MoodRecord): Promise<boolean> {
    return this.enqueue(async () => {
      if (!this.ready) return false;
      const saved: MoodRecord = checkedJournalRow(record);
      const previous = this.cache.find((item: MoodRecord) => item.id === saved.id);
      // Resolve conflicts inside the serialized write, not only in the composer.
      if (previous && (previous.daily !== saved.daily ||
        (saved.daily && (previous.dateStr !== saved.dateStr || previous.timestamp !== saved.timestamp)))) return false;
      if (saved.daily && this.todaySnapshot(saved.dateStr).some((row: MoodRecord) =>
        row.daily === true && row.id !== saved.id)) return false;
      const next: MoodRecord[] = previous ? this.cache.filter((item: MoodRecord) => item.id !== saved.id) : [...this.cache];
      this.insertSorted(next, saved);
      await this.journal.put(saved);
      this.changeMonth(previous, saved);
      this.cache = next;
      this.change++;
      this.refreshWidgets();
      return true;
    });
  }

  async deleteRecord(id: string): Promise<boolean> {
    return this.remove(id, null);
  }

  async undoNew(record: MoodRecord): Promise<boolean> {
    if (record.daily || record.feelings || record.text.length || record.tags.length || record.location.length || record.images.length) return false;
    return this.remove(record.id, record);
  }

  private async remove(id: string, expected: MoodRecord | null): Promise<boolean> {
    return this.enqueue(async () => {
      if (!this.ready) return false;
      const current = this.cache.find((row: MoodRecord) => row.id === id);
      if (!current) return false;
      if (expected && JSON.stringify(current) !== JSON.stringify(normalizeMoodRecord(expected))) return false;
      const next = this.cache.filter((row: MoodRecord) => row.id !== id);
      await this.journal.remove(id);
      this.changeMonth(current, null);
      this.cache = next;
      this.change++;
      this.refreshWidgets();
      return true;
    });
  }

  /** 将写操作串行入队，避免并发读写覆盖 */
  private enqueue(fn: () => Promise<boolean>): Promise<boolean> {
    return new Promise<boolean>((resolve) => {
      this.writeQueue = this.writeQueue.then(async () => {
        try {
          resolve(await fn());
        } catch (err) {
          console.error('[MoodLite] Journal write failed');
          resolve(false);
        }
      });
    });
  }

  // ========== 启动状态 ==========

  /** 是否为首次启动 */
  async isFirstLaunch(): Promise<boolean> {
    if (!this.preferences) return true;
    try {
      return await this.preferences.get(KEY_FIRST_LAUNCH, true) as boolean;
    } catch (err) {
      return true;
    }
  }

  /** 标记已启动（Welcome 页“开始体验”点击后调用） */
  async markLaunched(): Promise<void> {
    if (!this.preferences) return;
    try {
      await this.preferences.put(KEY_FIRST_LAUNCH, false);
      await this.preferences.flush();
    } catch (err) {
      console.error('[MoodLite] markLaunched failed: ' + JSON.stringify(err));
    }
  }

}

export default DataManager.getInstance();
