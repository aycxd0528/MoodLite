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
const plain = (value) => JSON.parse(JSON.stringify(value));

function fixture(initial = '[]', db = new DatabaseSync(':memory:')) {
  const store = new Map([['records',initial]]);
  const faults = {};
  const snapshots = [];
  let release;
  const held = new Promise(r => { release = r; });
  const adapter = {
    async createTransaction() {
      db.exec('BEGIN');
      return {
        batchInsert: (table,rows) => adapter.batchInsert(table,rows),
        querySql: (sql,args) => adapter.querySql(sql,args,true),
        insert: (table,row) => adapter.batchInsert(table,[row]),
        async commit() {
          if (faults.commit) throw Error('commit failed');
          db.exec('COMMIT');
        },
        async rollback() { db.exec('ROLLBACK'); }
      };
    },
    async executeSql(sql, args = []) {
      if (faults.write && /INSERT|DELETE|UPDATE/.test(sql)) throw Error('disk');
      db.prepare(sql).run(...args);
    },
    async querySql(sql, args = [], onWriter = false) {
      // Native RdbStore reads can be served by a separate connection. Only a
      // transaction-bound query sees this import before COMMIT.
      if (db.isTransaction && !onWriter) throw Error('reader cannot verify a pending write');
      const stmt = db.prepare(sql);
      const cols = stmt.columns().map(c => c.name);
      const rows = stmt.all(...args);
      if (onWriter && faults.readback && rows.length) rows.pop();
      let pos = -1;
      return {
        goToFirstRow() { pos = 0; return rows.length > 0; },
        goToNextRow() { return ++pos < rows.length; },
        getColumnIndex(key) { return cols.indexOf(key); },
        getString(i) { return rows[pos][cols[i]]; },
        rowCount: rows.length,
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
    flush: async () => { if (faults.flush) throw Error("flush"); }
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
  assert.deepEqual(plain(await f.manager.getAllRecords()), [sample('b',200),sample('a')]);
  assert.equal(await f.manager.deleteRecord('b'), true);
  assert.equal(f.store.get('records'),raw);
  const second = fixture(raw, f.db);
  await second.manager.init({});
  assert.deepEqual(plain(await second.manager.getAllRecords()),[sample('a')]);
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
  assert.deepEqual(plain(await f.manager.getAllRecords()),[{...fresh, text:'补记',score:1,tags:['休息']}]);
  const restarted=fixture('[]',f.db);
  await restarted.manager.init({});
  assert.deepEqual(plain(await restarted.manager.getAllRecords()),plain([edited]));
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
  assert.deepEqual(plain(f.snapshots.at(-1)),['b']);
  f.faults.widget=true;
  assert.equal(await f.manager.saveRecord(sample('c',300)),true);
  assert.deepEqual(plain((await f.manager.getAllRecords()).map(r=>r.id)),['c','b']);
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

// Execute the actual controller code. Strip ArkUI declarative rendering only;
// this does not pretend to simulate a device, layout or accessibility services.
function controller(f, name) {
  const raw = readFileSync(resolve(root, 'pages/'+(name==='StatsContent'?'Stats':name)+'.ets'),'utf8');
  const classSource = raw.slice(0, raw.indexOf(name==='AddEntry'?'  pageTransition()':'  @Builder'))
    .replace(/@(Prop|State|Entry|StorageLink|Watch|Component)(?:\('[^']*'\))?\s*/g,'')
    .replace(/(?:export )?struct /,'export class ') + '\n}';
  const js = ts.transpileModule(classSource, {
    compilerOptions: {module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}
  }).outputText;
  const history = { backs:0, pushes:[], discard:false, vibration:0, undoPulse:0 };
  const mock = {
    getRouter:()=>({
      getParams:()=>({fromTab:0}), getLength:()=>2,
      pushUrl:async options=>{if(f.faults.push) throw Error('router'); history.pushes.push(options);},
      back:()=>{history.backs++;}
    }),
    getHostContext:()=>({}),getPromptAction:()=>({showDialog:async()=>({index:history.discard?1:0})})
  };
  const exports={};
  runInNewContext(js,{
    exports, setTimeout, clearTimeout, AppStorage:{setOrCreate(){}}, SliderChangeMode:{Begin:0,Moving:1,End:2,Click:3},
    require(id) {
      if (id.endsWith('/Haptics')) return {confirmWrite:()=>{history.vibration++;},confirmUndo:()=>{history.undoPulse++;}};
      if (id.endsWith('/SystemBarManager')) return {syncSystemBars(){}};
      if (id.endsWith('/ThemeManager')) return {resolveColors:()=>({})};
      return f.load(id.slice(3));
    }
  });
  const page = new exports[name]();
  page.getUIContext = () => mock;
  page.aboutToAppear();
  return {page,history};
}

test('actual home controller: double-tap commits once, failed edit navigation clears transfer, undo is durable', async () => {
  const f=fixture();
  await f.manager.init({});
  const {page,history}=controller(f,'HomeTab');
  try {
    f.faults.write=true;
    await page.record(2);
    assert.equal(page.receipt,null);
    assert.equal(history.vibration,0);
    f.faults.write=false;
    await Promise.all([page.record(0),page.record(-1)]);
    assert.equal(page.receipt.score,0);
    assert.equal(history.vibration,1);
    assert.equal((await f.manager.getAllRecords()).length,1);
    f.faults.push=true;
    await page.edit();
    assert.equal(f.load('common/EditBridge').getEditPayload(),null);
    f.faults.write=true;
    await page.undo();
    assert.equal(history.undoPulse,0);
    assert.equal(page.receipt.score,0);
    f.faults.write=false;
    await page.undo();
    assert.equal(history.undoPulse,1);
    assert.equal(page.receipt,null);
    assert.equal((await f.manager.getAllRecords()).length,0);
  } finally { page.aboutToDisappear(); }
});

test('home → annotate → retry a disk error → save preserves identity and timestamp without a second row',async()=>{
  const f=fixture();
  await f.manager.init({});
  const home=controller(f,'HomeTab');
  try {
    await home.page.record(-1);
    const original=home.page.receipt;
    await home.page.edit();
    assert.equal(home.history.pushes[0].url,'pages/AddEntry');
    const {page,history}=controller(f,'AddEntry');
    assert.equal(page.hasSelection,true);
    assert.equal(page.score,-1);
    page.txt='风很轻';
    page.customTag='散步';
    f.faults.write=true;
    await page.save();
    assert.equal(page.saving,false);
    assert.equal(history.backs,0);
    assert.equal(page.txt,'风很轻');
    assert.ok(page.error.length>0);
    f.faults.write=false;
    await Promise.all([page.save(),page.save()]);
    assert.equal(history.backs,1);
    assert.equal(history.vibration,1);
    const rows=await f.manager.getAllRecords();
    assert.equal(rows.length,1);
    assert.equal(rows[0].id,original.id);
    assert.equal(rows[0].timestamp,original.timestamp);
    assert.equal(rows[0].text,'风很轻');
    assert.deepEqual(plain(rows[0].tags),['散步']);
    assert.equal(await f.manager.undoNew(original),false);
    page.aboutToDisappear();
  } finally {home.page.aboutToDisappear();}
});

test('entry controller: no implicit neutral; dirty back keeps or discards; explicit neutral needs no text',async()=>{
  const f=fixture();
  await f.manager.init({});
  const {page,history}=controller(f,'AddEntry');
  await page.save();
  assert.equal((await f.manager.getAllRecords()).length,0);
  assert.equal(page.onBackPress(),false);
  page.txt='草稿';
  assert.equal(page.onBackPress(),true);
  await new Promise(setImmediate);
  assert.equal(history.backs,0);
  assert.equal(page.txt,'草稿');
  history.discard=true;
  assert.equal(page.onBackPress(),true);
  await new Promise(setImmediate);
  assert.equal(history.backs,1);
  const fresh=controller(f,'AddEntry');
  fresh.page.choose(0);
  await fresh.page.save();
  assert.equal(fresh.history.backs,1);
  const rows=await f.manager.getAllRecords();
  assert.equal(rows[0].score,0);
  assert.equal(rows[0].text,'');
});

test('partial preferences write cannot bypass the migration guard on retry', async()=>{
  const f=fixture(JSON.stringify([sample('old')]));
  f.faults.flush=true;
  await assert.rejects(f.manager.init({}));
  await assert.rejects(f.manager.init({}));
  assert.equal(f.manager.isReady(),false);
  f.faults.flush=false;
  await f.manager.init({});
  assert.deepEqual(plain(await f.manager.getAllRecords()),[sample('old')]);
});

test('a corrupt V2 row fails closed, never becomes a silent partial record', async()=>{
  const f=fixture(JSON.stringify([sample('old')]));
  await f.manager.init({});
  f.db.prepare('UPDATE journal SET payload=? WHERE id=?').run(JSON.stringify({...sample('old'),tags:[42]}),'old');
  const bad=fixture('[]',f.db);
  await assert.rejects(bad.manager.init({}));
  assert.equal(bad.manager.isReady(),false);
});

test('warm widget route cannot replace the active journal editor',()=>{
  const source=readFileSync(resolve(root,'entryability/EntryAbility.ets'),'utf8');
  const app=readFileSync(resolve(root,'widget/pages/MoodWidgetCard.ets'),'utf8');
  const profile=JSON.parse(readFileSync(resolve('entry/src/main/resources/base/profile/form_config.json'),'utf8'));
  assert.ok(profile.forms[0].supportDimensions.includes('2*2'));
  assert.match(app,/targetPage: 'pages\/MainPage', tab: 0/);
  assert.ok(source.includes("current.name === 'AddEntry'"));
  assert.ok(source.indexOf("current.name === 'AddEntry'")<source.indexOf('uiRouter.replaceUrl('));
  assert.doesNotMatch(app,/\b(text|tags|images|location|recordId)\b\s*:/);
});

test('only visible dates are bound; monthly indexes follow edits, failed commits and undo',async()=>{
  const first=sample('x'), second={...sample('y',200),dateStr:'2024-03-01'};
  const f=fixture(JSON.stringify([first,second]));
  await f.manager.init({});
  assert.deepEqual(plain(f.manager.monthSnapshot(2024,2)),[first]);
  assert.deepEqual(plain(f.manager.todaySnapshot('2024-03-01')),[second]);
  const corrected={...first,dateStr:'2024-03-01'};
  f.faults.write=true;
  const revision=f.manager.revision();
  assert.equal(await f.manager.saveRecord(corrected),false);
  assert.equal(f.manager.revision(),revision);
  assert.deepEqual(plain(f.manager.monthSnapshot(2024,2)),[first]);
  f.faults.write=false;
  await f.manager.saveRecord(corrected);
  assert.deepEqual(plain(f.manager.monthSnapshot(2024,2)),[]);
  assert.deepEqual(plain(f.manager.monthSnapshot(2024,3)),[second,corrected]);
  const row=f.load('model/MoodRecordPolicy').createMoodEntry(1,'',[],new Date(2024,2,1,8).getTime());
  await f.manager.saveRecord(row);
  assert.equal(f.manager.todaySnapshot('2024-03-01').length,3);
  await f.manager.undoNew(row);
  assert.deepEqual(plain(f.manager.todaySnapshot('2024-03-01')),[second,corrected]);
});

test('V1 and earlier V2 rows stay moments, even with a tag named 整天; extended rows survive SQL reopen',async()=>{
  const old={...sample('v1'),tags:['整天','开心']};
  const raw=JSON.stringify([old]);
  const f=fixture(raw);await f.manager.init({});
  const m=f.load('model/MoodRecordPolicy');
  const second=m.createMoodEntry(1,'旧版候选',[],new Date(2025,5,7,15).getTime());
  assert.equal(await f.manager.saveRecord(second),true);
  const daily={...sample('day'),daily:true,feelings:['庆幸','紧张']};
  assert.equal(await f.manager.saveRecord(daily),true);
  const g=fixture(raw,f.db);await g.manager.init({});
  assert.deepEqual(plain(await g.manager.getRecordById('v1')),old);
  assert.deepEqual(plain(await g.manager.getRecordById(second.id)),plain(second));
  assert.deepEqual(plain(await g.manager.getRecordById('day')),daily);
  assert.equal(f.store.get('records'),raw);
  for (const bad of [{daily:'yes'},{feelings:[false]},{feelings:'紧张'},{feelings:['']},{feelings:['忙','忙']}]) {
    assert.equal(await g.manager.saveRecord({...sample('corrupt'),...bad}),false);
  }
  assert.equal(await g.manager.getRecordById('corrupt'),null);
});

test('one whole-day reflection per local day, enforced in the write queue, not a tag or a quick undo',async()=>{
  const f=fixture();await f.manager.init({});
  const p=f.load('model/MoodRecordPolicy');
  const one={...p.createMoodEntry(2,'',[]),daily:true};
  const two={...one,id:'conflict',score:-1};
  assert.deepEqual(await Promise.all([f.manager.saveRecord(one),f.manager.saveRecord(two)]),[true,false]);
  assert.equal(await f.manager.undoNew(one),false);
  const minute=p.createMoodEntry(0,'',[]);
  assert.equal(await f.manager.saveRecord(minute),true);
  assert.equal(await f.manager.saveRecord({...minute,daily:true}),false);
  const extended={...minute,feelings:['安心']};
  assert.equal(await f.manager.saveRecord(extended),true);
  assert.equal(await f.manager.undoNew(minute),false);
  assert.equal(await f.manager.undoNew(extended),false);
  assert.equal(await f.manager.deleteRecord(one.id),true);
  assert.equal(await f.manager.saveRecord(two),true);
  assert.equal((await f.manager.getAllRecords()).length,2);
});

test('composer pins displayed local date over year end and preserves optional words and separate context on failure',async()=>{
  const f=fixture();await f.manager.init({});
  const {page,history}=controller(f,'AddEntry');
  const pinned=new Date(2024,11,31,23,59,59).getTime();
  page.startedAt=pinned;page.draftDate='2024-12-31';
  page.selectScope(true);
  assert.equal(page.daily,true);
  page.slide(0,0);
  assert.equal(page.hasSelection,false);
  await page.save();assert.equal((await f.manager.getAllRecords()).length,0);
  page.slide(0,2);
  assert.equal(page.hasSelection,true);
  page.toggleFeeling('放松');page.toggleFeeling('期待');page.toggleFeeling('紧张');page.toggleFeeling('紧张');
  page.toggle('运动');page.customTag='球赛';
  f.faults.write=true;await page.save();assert.equal(history.backs,0);assert.equal(history.vibration,0);
  f.faults.write=false;await page.save();
  const rows=await f.manager.getAllRecords();assert.equal(rows.length,1);
  const day=rows[0];
  assert.equal(day.timestamp,pinned);assert.equal(day.dateStr,'2024-12-31');assert.equal(day.daily,true);
  assert.deepEqual(plain(day.feelings),['放松','期待']);assert.deepEqual(plain(day.tags),['运动','球赛']);
  assert.equal(day.score,0);assert.equal(day.text,'');
  assert.equal(f.manager.todaySnapshot('2025-01-01').length,0);
  assert.equal(history.vibration,1);
});

test('daily → edit bridge → reopen retains type and instant; changing only a feeling is dirty and removable',async()=>{
  const f=fixture();await f.manager.init({});
  const data=f.load('model/MoodRecordPolicy');
  const day={...data.createMoodEntry(2,'',['阅读']),daily:true,feelings:['期待']};
  await f.manager.saveRecord(day);
  const bridge=f.load('common/EditBridge');
  bridge.setEditPayload({record:day});
  day.feelings.push('后写入');
  const {page}=controller(f,'AddEntry');
  assert.equal(page.daily,true);assert.deepEqual(plain(page.feelings),['期待']);
  page.selectScope(false);assert.equal(page.daily,true);
  assert.equal(page.dirty(),false);page.toggleFeeling('期待');assert.equal(page.dirty(),true);
  page.choose(-1);await page.save();
  const g=fixture('[]',f.db);await g.manager.init({});
  const fresh=await g.manager.getAllRecords();assert.equal(fresh.length,1);
  assert.equal(fresh[0].id,day.id);assert.equal(fresh[0].daily,true);
  assert.equal(fresh[0].timestamp,day.timestamp);assert.equal(fresh[0].feelings,undefined);
  assert.deepEqual(plain(fresh[0].tags),['阅读']);
  const editor=controller(g,'AddEntry');editor.page.txt='仍在写';
  editor.page.selectScope(true);assert.equal(editor.page.daily,false);
  assert.equal(editor.page.txt,'仍在写');assert.equal(editor.history.pushes[0].params.recordId,day.id);
});

test('review changes scope for rows, heatmap, percentages, words and contexts without double counting',async()=>{
  const f=fixture();await f.manager.init({});
  const p=f.load('model/MoodRecordPolicy');
  const t=new Date(2026,11,15,12).getTime();
  const minute={...p.createMoodEntry(-1,'',['考试'],t),feelings:['紧张']};
  const day={...p.createMoodEntry(2,'',['散步'],t+200),daily:true,feelings:['期待','安心']};
  await f.manager.saveRecord(minute);await f.manager.saveRecord(day);
  const {page}=controller(f,'StatsContent');
  page.year=2026;page.month=12;page.selectedDay='2026-12-15';page.showScope(false);
  assert.equal(page.dayRows.length,1);assert.equal(page.dayRows[0].id,minute.id);
  assert.equal(page.calendarCells.find(c=>c.dateStr===minute.dateStr).moodCode,1);
  assert.equal(page.sadPercent,100);assert.equal(page.recordDays,1);
  assert.equal(page.tagDistributions[0].tag,'考试');assert.match(page.commonFeelings,/紧张/);
  page.showScope(true);
  assert.equal(page.dayRows.length,1);assert.equal(page.dayRows[0].id,day.id);
  assert.equal(page.calendarCells.find(c=>c.dateStr===day.dateStr).moodCode,3);
  assert.equal(page.happyPercent,100);assert.equal(page.recordDays,1);
  assert.equal(page.tagDistributions[0].tag,'散步');assert.match(page.commonFeelings,/期待/);
  assert.doesNotMatch(page.commonFeelings,/紧张/);
  page.nextMonth();assert.equal(page.recordDays,0);assert.equal(page.commonFeelings,'');assert.equal(page.dayRows.length,0);
});

test('widget shows latest type, does not disclose words or mix its ratios, clears stale day',()=>{
  const f=fixture(), p=f.load('model/MoodRecordPolicy'), w=f.load('viewmodel/WidgetViewModel');
  const time=new Date(2026,11,15,20).getTime();
  const noon=p.createMoodEntry(-2,'不能外传',['考试'],time);
  const day={...p.createMoodEntry(2,'不能外传',['家事'],time+50),daily:true,feelings:['期待']};
  const view=w.buildWidgetSummary([noon,day],new Date(time+100),true);
  assert.match(view.moodLabel,/整天/);
  assert.equal(view.todayScore,2);assert.equal(view.happyPercent,100);assert.equal(view.streak,1);
  assert.doesNotMatch(JSON.stringify(view),/外传|期待|考试|家事/);
  const now=w.buildWidgetSummary([day,{...noon,timestamp:time+500}],new Date(time+600),true);
  assert.equal(now.todayScore,-2);assert.equal(now.sadPercent,100);assert.doesNotMatch(now.moodLabel,/整天/);
  assert.equal(w.snapshotForDay(view,new Date(2026,11,16)).moodLabel,'MoodLite');
});

test('a feeling-only annotation invalidates the quick undo receipt; it never replaces a whole-day reflection',async()=>{
  const f=fixture();await f.manager.init({});
  const p=f.load('model/MoodRecordPolicy');
  const day={...p.createMoodEntry(1,'',[]),daily:true};
  await f.manager.saveRecord(day);
  const home=controller(f,'HomeTab').page;
  try {
    home.today=day.dateStr;
    await home.record(-1);
    const quick=home.receipt;
    assert.ok(quick && !quick.daily);
    await home.edit();
    const editor=controller(f,'AddEntry').page;
    editor.toggleFeeling('疲惫');await editor.save();
    home.receipt=quick;home.onRecordsChange();
    assert.equal(home.receipt,null);
    assert.equal(await f.manager.undoNew(quick),false);
    assert.deepEqual(plain((await f.manager.getRecordById(quick.id)).feelings),['疲惫']);
    assert.equal((await f.manager.getRecordById(day.id)).score,1);
    assert.equal(f.manager.todaySnapshot(day.dateStr).length,2);
  } finally {home.aboutToDisappear();}
});

test('two day composers cannot overwrite each other; retrying the losing draft as a moment keeps text',async()=>{
  const f=fixture();await f.manager.init({});
  const a=controller(f,'AddEntry'),b=controller(f,'AddEntry');
  for(const editor of [a,b]) editor.page.selectScope(true);
  a.page.slide(2,3);b.page.slide(-1,1);b.page.txt='未丢失的草稿';
  await a.page.save();await b.page.save();
  assert.equal(b.history.backs,0); assert.equal(b.history.vibration,0);
  assert.match(b.page.error,/已有记录/);assert.equal(b.page.txt,'未丢失的草稿');
  b.page.selectScope(false);await b.page.save();
  const all=await f.manager.getAllRecords();
  assert.equal(all.length,2);
  assert.equal(all.find(r=>r.daily).score,2);
  assert.equal(all.find(r=>!r.daily).text,'未丢失的草稿');
});

test('legacy migration verifies both 128+1 batches inside one writer transaction',async()=>{
  const rows=Array.from({length:129},(_,i)=>sample('legacy-'+i,1000+i));
  const raw=JSON.stringify(rows);
  const f=fixture(raw);
  await f.manager.init({});
  assert.deepEqual(plain(await f.manager.getAllRecords()),rows.reverse());
  assert.equal(f.store.get('records'),raw);
  assert.equal(f.store.get('journal_v2_ready'),true);
});

test('short readback or rejected commit leaves rows, import markers and backup retryable',async()=>{
  for (const failure of ['readback','commit']){
    const raw=JSON.stringify([sample('legacy')]);
    const f=fixture(raw);
    f.faults[failure]=true;
    await assert.rejects(f.manager.init({}));
    assert.equal(f.manager.isReady(),false);
    assert.equal(f.db.isTransaction,false);
    assert.equal(f.db.prepare('SELECT count(*) n FROM journal').get().n,0);
    assert.equal(f.db.prepare('SELECT count(*) n FROM journal_meta').get().n,0);
    assert.equal(f.store.get('records'),raw);
    assert.equal(f.store.has('journal_v2_ready'),false);
    f.faults[failure]=false;
    await f.manager.init({});
    assert.deepEqual(plain(await f.manager.getAllRecords()),[sample('legacy')]);
  }
});
