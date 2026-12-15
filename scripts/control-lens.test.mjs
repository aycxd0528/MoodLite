import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { runInNewContext } from 'node:vm';
import { resolve } from 'node:path';

const read=name=>readFileSync('entry/src/main/ets/'+name+'.ets','utf8');
const component='common/components/ControlLens';
const ts=createRequire(import.meta.url)(process.env.MOODLITE_TYPESCRIPT ||
  resolve(process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
    'tools/hvigor/hvigor/node_modules/typescript'));

// Test the real component state, paint settings and touch lifecycle, not native GPU behavior.
function loadLens(){
  const src=read(component);
  const code=src.slice(0,src.indexOf('  @BuilderParam'))
    .replace(/@(State|Component|StorageLink)(?:\('[^']*'\))?\s*/g,'')
    .replace('export struct ','export class ')+'\n}';
  const ctx={exports:{},TouchType:{Down:0,Up:1,Move:2,Cancel:3},Curve:{EaseOut:1},
    require:()=>({resolveColors:dark=>({CARD:dark?'#1D1D1D':'#FFFFFF'})})};
  const result=ts.transpileModule(code,{compilerOptions:{module:ts.ModuleKind.CommonJS,
    target:ts.ScriptTarget.ES2020},reportDiagnostics:true});
  assert.equal(result.diagnostics.length,0);
  runInNewContext(result.outputText,ctx);
  const lens=new ctx.exports.ControlLens();
  const motions=[];
  lens.getUIContext=()=>({animateTo:({duration},set)=>{motions.push(duration); set();}});
  return {lens,motions};
}

test('only input surfaces and the in-flow dock are lenses; blur never runs on cards or rows',()=>{
  for(const page of ['HomeTab','MainPage','AddEntry']){
    assert.equal((read('pages/'+page).match(/ControlLens\(/g)||[]).length,1);
  }
  for(const name of ['pages/TimelineTab','pages/Stats','widget/pages/MoodWidgetCard','common/components/GlassCard']){
    assert.doesNotMatch(read(name),/ControlLens|\.backdropBlur\(|\.backgroundEffect\(/);
  }
  assert.match(read('pages/MainPage'),/ControlLens\(\{ dock: true \}\)/);
  assert.match(read('pages/Profile'),/减少透明效果/);
  assert.match(read('pages/Index'),/persistProp\('reduceTransparency', false\)/);
  const src=read(component);
  assert.match(src,/\.backdropBlur\(this\.blurRadius\(\)\)/);
  assert.match(src,/\.linearGradient\(/);
  assert.doesNotMatch(src,/\.onClick\(|stopPropagation|setInterval|setTimeout|\.gesture\(|confirmWrite|\.onTouchIntercept/);
});

test('one bounded touch highlight, no drag loop or stuck press, granular accessibility fallbacks',()=>{
  const {lens,motions}=loadLens();
  const input=(type,x)=>lens.track({type,touches:x===undefined?[]:[{x}]});
  lens.span=300;
  assert.equal(lens.blurRadius(),undefined);
  lens.dock=true;assert.equal(lens.blurRadius(),8);
  const idle=lens.focus;
  input(0,300);assert.equal(lens.held,true);assert.ok(lens.focus>idle && lens.focus<=0.82);
  const pressed=lens.focus;
  for(let i=0;i<60;i++)input(2,i);
  assert.equal(lens.focus,pressed);assert.equal(motions.length,1);
  input(3);assert.equal(lens.held,false);assert.equal(lens.focus,idle);
  input(0,-20);assert.ok(lens.focus>=0.18);input(1);
  assert.equal(lens.held,false);assert.equal(motions.length,4);
  lens.reduceMotion=true;input(0,190);assert.equal(motions.length,4);
  lens.reduceMotion=false;lens.reduceTransparency=true;
  input(0,120);assert.equal(motions.length,4);assert.equal(lens.blurRadius(),undefined);
  assert.equal(lens.surface(),'#FFFFFF');lens.darkMode=true;assert.equal(lens.surface(),'#1D1D1D');
  assert.equal(lens.glint(),'#00FFFFFF');assert.equal(lens.shade(),'#00000000');
});

test('neutral paint extremes stay readable against the actual paper/ink bases, including highlight',()=>{
  const {lens}=loadLens();
  const blend=(argb,base)=>{
    const a=parseInt(argb.slice(1,3),16)/255;
    return Math.round(a*parseInt(argb.slice(-2),16)+(1-a)*base);
  };
  const light=v=>{const k=v/255;return k<=.04045?k/12.92:((k+.055)/1.055)**2.4};
  const lum=hex=>.2126*light(parseInt(hex.slice(1,3),16))+.7152*light(parseInt(hex.slice(3,5),16))+
    .0722*light(parseInt(hex.slice(5,7),16));
  const styles=read('common/styles');
  for(const dark of [false,true]){
    lens.darkMode=dark;
    const palette=styles.split('export const '+(dark?'Ink':'Paper')+': ColorTokens = {')[1].split('};')[0];
    const token=key=>palette.match(new RegExp('\\b'+key+": '(#[0-9A-F]{6})'"))[1];
    const base=blend(lens.surface(),parseInt(token('BG').slice(1,3),16));
    for(const held of [false,true]){
      lens.held=held;
      for(const stop of [lens.glint(),lens.shade()]){
        const bg=light(blend(stop,base));
        for(const key of ['TEXT_MAIN','TEXT_GRAY','ACCENT_TEXT']){
          const fg=lum(token(key));
          assert.ok((Math.max(fg,bg)+.05)/(Math.min(fg,bg)+.05)>=4.5,key+' contrast');
        }
      }
    }
  }
});

test('glass interpolates near neutral stops, not transparent black to opaque white',()=>{
  const {lens}=loadLens();
  for(const dark of [false,true]){
    lens.darkMode=dark;
    for (const held of [false,true]){
      lens.held=held;
      const ink=argb=>parseInt(argb.slice(-2),16);
      // Renderers that interpolate unpremultiplied channels must not generate dark bands.
      assert.ok(Math.abs(ink(lens.shade())-ink(lens.glint()))<=36);
    }
  }
});
