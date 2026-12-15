import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { runInNewContext } from 'node:vm';

const require = createRequire(import.meta.url);
const ts = require(process.env.MOODLITE_TYPESCRIPT ||
  resolve(process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
    'tools/hvigor/hvigor/node_modules/typescript'));
const root = resolve('entry/src/main/ets');
const sample = (id, t = 100, score = 2) => ({
  id, timestamp: t, dateStr: '2024-02-29', score, text: 'old note',
  images: ['local'], tags: ['工作'], location: 'legacy'
});
const xml = (value) => JSON.parse(JSON.stringify(value));

function fixture(initial = '[]', db = new DatabaseSync(':memory:')) {
  const store = new Map([['records',initial]]);
  const faults = {};
  const snapshots = [];
  let release;
  const held = new Promise(r => { release = r; });
  const adapter = {
    beginTransaction() { db.exec('BEGIN'); },
    commit() { db.exec('COMMIT'); },
    rollBack() { db.exec('ROLLBACK'); },
    async executeSql(sql, args = []) {
      if (faults.write && /INSERT|DELETE|UPDATE/.test(sql)) throw Error('disk');
      db.prepare(sql).run(...args);
    },
    async querySql(sql, args = []) {
      const stmt = db.prepare(sql);
      const cols = stmt.columns().map(c => c.name);
      const rows = stmt.all(...args);
      let pos = -1;
      return {
        goToFirstRow() { pos = 0; return rows.length > 0; },
        goToNextRow() { return ++pos < rows.length; },
        getColumnIndex(key) { return cols.indexOf(key); },
        getString(i) { return rows[pos][cols[i]]; },
        close() {}
      };
    },
    async batchInsert(table, rows) {
      let i = 0;
      for (const row of rows) {
        const keys = Object.keys(row);
        db.prepare('INSERT INTO ' + table + '(' + keys.join(',') + ') VALUES (' +
          keys.map(() => '?').join(',') + ')').run(...Object.values(row));
        if (faults.batch && ++i === 1) throw Error('interrupted');
      }
      return rows.length;
    }
  };
  const modules = new Map();
  const prefs = {
    get: async (key, d) => store.has(key) ? store.get(key) : d,
    put: async (key, value) => { store.set(key,value); },
    flush: async () => {}
  };
  const widgets = {
    async updateWidgets(ctx, records) {
      snapshots.push(records.map(r => r.id));
      if (faults.slow) await held;
      if (faults.widget) throw Error('widget');
    }
  };
  const os = {
    '@ohos.data.preferences': { getPreferences: async () => prefs },
    '@ohos.data.relationalStore': { SecurityLevel: {S3:3}, getRdbStore: async () => adapter }
  };
  function load(path) {
    if (modules.has(path)) return modules.get(path);
    const exports = {};
    modules.set(path, exports);
    const js = ts.transpileModule(readFileSync(path,'utf8'), {
      compilerOptions: {module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}
    }).outputText;
    runInNewContext(js, {
      exports, console: { info(){}, debug(){}, warn(){}, error(){} },
      setTimeout, clearTimeout, require(id) {
        if (id in os) return { default: os[id] };
        if (id.endsWith('/WidgetSyncManager')) return { default: widgets };
        assert.ok(id.startsWith('.'));
        return load(resolve(dirname(path),id + '.ets'));
      }
    });
    return exports;
  }
  return { db, store, faults, snapshots, release, load: name => load(resolve(root,name+'.ets')),
    manager: load(resolve(root,'data/DataManager.ets')).default };
}

test('one-tap is intentional, uses the same local instant for timestamp and date, can undo only once', async () => {
  const f = fixture();
  const p = f.load('model/MoodRecordPolicy');
  const at = new Date(2026, 11, 31, 23, 59, 59).getTime();
  const record = p.createMoodEntry(-2, '', [], at);
  assert.equal(record.dateStr, '2026-12-31');
  assert.equal(record.timestamp, at);
  assert.equal(record.text, '');
  assert.equal(p.createMoodEntry(3,'',[],at), null);
  const gate = new p.TapGuard();
  assert.equal(gate.begin(at), true);
  assert.equal(gate.begin(at+1000), false);
  gate.end(true, at+1200);
  assert.equal(gate.begin(at+1220), false);
  assert.equal(gate.begin(at+2000), true);
  gate.end(false, at+2001);
  assert.equal(gate.begin(at+2002), true);
  await f.manager.init({});
  assert.equal(await f.manager.saveRecord(record), true);
  assert.equal(await f.manager.undoNew(record), true);
  assert.equal(await f.manager.undoNew(record), false);
});

test('legacy copy is exact, idempotent, sorted and does not resurrect deleted records', async () => {
  const raw = JSON.stringify([sample('a'),sample('b',200)]);
  const f = fixture(raw);
  await Promise.all([f.manager.init({}),f.manager.init({})]);
  assert.deepEqual(xml(await f.manager.getAllRecords()), [sample('b',200),sample('a')]);
  assert.equal(await f.manager.deleteRecord('b'), true);
  assert.equal(f.store.get('records'),raw);
  const second = fixture(raw, f.db);
  await second.manager.init({});
  assert.deepEqual(xml(await second.manager.getAllRecords()),[sample('a')]);
});

test('bad root, corrupt item and duplicate ID stop migration; original remains untouched', async () => {
  for (const raw of ['{bad','{}',JSON.stringify([sample('a'),null]),JSON.stringify([sample('a'),sample('a')])]) {
    const f=fixture(raw);
    await assert.rejects(f.manager.init({}));
    assert.equal(f.manager.isReady(),false);
    assert.equal(await f.manager.saveRecord(sample('x')),false);
    assert.equal(f.store.get('records'),raw);
  }
});

test('mid-import restart rolls back rows and marker atomically', async () => {
  const raw=JSON.stringify([sample('a'), sample('b')]);
  const f=fixture(raw);
  f.faults.batch=true;
  await assert.rejects(f.manager.init({}));
  f.faults.batch=false;
  await f.manager.init({});
  assert.equal((await f.manager.getAllRecords()).length,2);
  assert.equal(f.store.get('records'),raw);
});

test('a failed write never updates cache or claims success; edits keep the same id', async () => {
  const f=fixture();
  await f.manager.init({});
  f.faults.write = true;
  assert.equal(await f.manager.saveRecord(sample('a')), false);
  assert.equal((await f.manager.getAllRecords()).length, 0);
  f.faults.write = false;
  const fresh = {...sample('a'),text:'',tags:[]};
  assert.equal(await f.manager.saveRecord(fresh),true);
  const edited = f.load('model/MoodRecordPolicy').buildEditedMoodRecord(fresh,1,'补记',['休息']);
  assert.equal(await f.manager.saveRecord(edited),true);
  assert.equal(await f.manager.undoNew(fresh),false);
  assert.deepEqual(xml(await f.manager.getAllRecords()),[{...fresh, text:'补记',score:1,tags:['休息']}]);
  const restarted=fixture('[]',f.db);
  await restarted.manager.init({});
  assert.deepEqual(xml(await restarted.manager.getAllRecords()),[edited]);
});

test('slow or failed card updates never block commits or revert a newer revision', {timeout: 3500}, async () => {
  const f=fixture();
  await f.manager.init({});
  f.faults.slow=true;
  await new Promise(r => setTimeout(r,20));
  const saved = await Promise.all([f.manager.saveRecord(sample('a')),f.manager.saveRecord(sample('b',200))]);
  assert.deepEqual(saved,[true,true]);
  await f.manager.deleteRecord('a');
  f.faults.slow=false;
  f.release();
  await new Promise(r=>setTimeout(r,50));
  assert.deepEqual(xml(f.snapshots.at(-1)),['b']);
  f.faults.widget=true;
  assert.equal(await f.manager.saveRecord(sample('c',300)),true);
  assert.deepEqual(xml((await f.manager.getAllRecords()).map(r=>r.id)),['c','b']);
});

test('widget rejects yesterday as today and uses the supplied local date for streaks', () => {
  const f=fixture();
  const w=f.load('viewmodel/WidgetViewModel');
  const summary=w.buildWidgetSummary([sample('x')],new Date(2024,1,29),true);
  assert.equal(summary.dayKey,'2024-02-29');
  assert.equal(summary.streak,1);
  const fresh=w.snapshotForDay(summary,new Date(2024,2,1));
  assert.equal(fresh.todayMood,'--');
  assert.equal(fresh.darkMode,1);
  assert.ok(!JSON.stringify(fresh).includes('old note'));
});

test('one visible native control for both entry points; no full-screen save timer or silent selection',()=>{
  const page = name => readFileSync(resolve(root,'pages/'+name+'.ets'),'utf8');
  for(const n of ['AddEntry','HomeTab']) assert.match(page(n),/MoodStrip\(\{/);
  assert.doesNotMatch(page('AddEntry'),/请写点什么吧|successTimer|showSuccessOverlay/);
  assert.match(page('AddEntry'),/hasSelection/);
  assert.match(page('HomeTab'),/撤销/);
  assert.match(page('HomeTab'),/补一句/);
  assert.match(page('HomeTab'),/undoNew/);
  assert.doesNotMatch(page('MainPage'),/JSON\.stringify\(.*records/);
});

test('target API 26 retains API 21 baseline, original app identity and vibration-only permissions',()=>{
  const get = name => readFileSync(resolve(name),'utf8');
  const profile = get('build-profile.json5');
  assert.match(profile,/"targetSdkVersion"\s*:\s*"26\.0\.0"/);
  assert.match(profile,/"compatibleSdkVersion"\s*:\s*"6\.0\.1\(21\)"/);
  const app = JSON.parse(get('AppScope/app.json5')).app;
  assert.equal(app.bundleName,'com.aycxd.moodlite');
  assert.equal(app.versionName,'2.0.0');
  assert.ok(app.versionCode>1000000);
  const permissions = JSON.parse(get('entry/src/main/module.json5')).module.requestPermissions;
  assert.deepEqual(permissions.map(item=>item.name),['ohos.permission.VIBRATE']);
});

test('migration refuses to resurrect a deleted entry after losing the new database', async () => {
  const f = fixture(JSON.stringify([sample('old')]));
  f.store.set('journal_v2_ready', true);
  await assert.rejects(f.manager.init({}));
  assert.equal(f.manager.isReady(), false);
});

test('a long multi-batch import and serialized conflicting edits survive a reload', async () => {
  const legacy = Array.from({length:305},(_,i)=>sample('j'+i,i+1));
  const f=fixture(JSON.stringify(legacy));
  await f.manager.init({});
  assert.equal((await f.manager.getAllRecords()).length,305);
  await Promise.all([f.manager.saveRecord({...legacy[0],text:'new'}),f.manager.deleteRecord('j0')]);
  const restarted=fixture('[]',f.db);
  await restarted.manager.init({});
  assert.equal((await restarted.manager.getAllRecords()).length,304);
  assert.equal(await restarted.manager.getRecordById('j0'),null);
});

test('local calendar streaks do not cross gaps or break on daylight-saving boundaries',()=>{
  const f=fixture();
  const {calcStreak}=f.load('viewmodel/StatsViewModel');
  const records = ['2024-03-09','2024-03-10','2024-03-11','2024-03-11'].map(dateStr=>({...sample(dateStr),dateStr}));
  assert.equal(calcStreak(records,new Date(2024,2,11)).currentStreak,3);
  assert.equal(calcStreak(records,new Date(2024,2,12)).currentStreak,3);
  assert.equal(calcStreak(records,new Date(2024,2,13)).currentStreak,0);
});
