import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { resolve } from 'node:path';
import { runInNewContext } from 'node:vm';

const require=createRequire(import.meta.url);
const ts=require(process.env.MOODLITE_TYPESCRIPT || resolve(
  process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
  'tools/hvigor/hvigor/node_modules/typescript'));
const code=n=>readFileSync('entry/src/main/ets/'+n+'.ets','utf8');

function motor(mode) {
  const events=[];
  let now=1000;
  const api={};
  const source=ts.transpileModule(code('common/Haptics'),{
    compilerOptions:{module:ts.ModuleKind.CommonJS,target:ts.ScriptTarget.ES2020}
  }).outputText;
  runInNewContext(source,{
    exports:api,Date:{now:()=>now},AppStorage:{get:key=>key==='hapticsEnabled'&&mode!=='disabled'},
    require(name){
      assert.equal(name,'@ohos.vibrator');
      return {default:{startVibration(effect,attr){
        events.push([effect.type,effect.duration,attr.usage]);
        if(mode==='absent')throw Error('unsupported');
        if(mode==='denied')return Promise.reject(Error('denied'));
        if(mode==='pending')return new Promise(()=>{});
        return Promise.resolve();
      }}};
    }
  });
  return {api,events,advance:ms=>{now+=ms;}};
}

test('single brief success pulse; undo is lighter and adjacent actions never stack',()=>{
  const {api,events,advance}=motor('enabled');
  api.confirmWrite();
  api.confirmWrite();
  advance(80);
  api.confirmUndo();
  assert.equal(events.length,1);
  advance(300);
  api.confirmUndo();
  assert.deepEqual(events,[['time',14,'touch'],['time',8,'touch']]);
});

test('opt-out, denied, unsupported and indefinitely pending motors never block the journal',async()=>{
  for(const kind of ['disabled','denied','absent','pending']){
    const f=motor(kind);
    assert.equal(f.api.confirmWrite(),undefined);
    f.advance(500);
    assert.equal(f.api.confirmUndo(),undefined);
    assert.equal(f.events.length,kind==='disabled'?0:2);
    await new Promise(setImmediate);
  }
});

test('reduced-motion preference controls presses, navigation, receipt and editor movement',()=>{
  assert.match(code('pages/Index'),/persistProp\('reduceMotion', false\)/);
  assert.match(code('pages/Profile'),/减少动态效果/);
  assert.match(code('common/components/MoodStrip'),/TouchType\.Cancel/);
  assert.match(code('common/components/MoodStrip'),/this\.reduceMotion/);
  assert.match(code('pages/MainPage'),/animationDuration\(this\.reduceMotion \? 0 : 200\)/);
  assert.match(code('pages/AddEntry'),/\.translate\(/);
  assert.match(code('pages/HomeTab'),/已撤销/);
  assert.match(code('pages/HomeTab'),/\.transition\(/);
  for(const page of ['AddEntry','MainPage','EntryDetail','HomeTab']){
    assert.match(code('pages/'+page),/@StorageLink\('reduceMotion'\)/);
  }
});
