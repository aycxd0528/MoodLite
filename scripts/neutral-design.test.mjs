import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync, readdirSync } from 'node:fs';
import { resolve } from 'node:path';
import { execFileSync } from 'node:child_process';
import { inflateSync } from 'node:zlib';
import { createHash } from 'node:crypto';

const src = 'entry/src/main/ets';
const assets = 'entry/src/main/resources/base/media';
const read = path => readFileSync(resolve(path),'utf8');
const ui = name => read(src+'/'+name+'.ets');
const pages = readdirSync(src+'/pages').filter(n=>n.endsWith('.ets')).map(n=>'pages/'+n.slice(0,-4));
const modules = [...pages, 'common/components/MoodStrip','common/components/GlassCard','common/ThemeManager',
  'common/styles','common/SystemBarManager','widget/pages/MoodWidgetCard','viewmodel/StatsViewModel','model/MoodRecord'];

test('all runtime surfaces, highlights and chart marks stay neutral in every mode',()=>{
  const invalid=[];
  for(const name of modules){
    const code=ui(name);
    if (/\.(?:linearGradient|radialGradient|sweepGradient)\(/.test(code)) invalid.push(name+':gradient');
    const rgb=[...code.matchAll(/#(?:[a-f0-9]{2})?([a-f0-9]{2})([a-f0-9]{2})([a-f0-9]{2})\b/gi),
      ...code.matchAll(/rgba?\(\s*(\d+),\s*(\d+),\s*(\d+)/g)];
    for(const m of rgb) if(m[1]!==m[2] || m[2]!==m[3]) invalid.push(name+':'+m[0]);
  }
  assert.deepEqual(invalid.slice(0,12),[]);
  for(const path of ['entry/src/main/resources/base/element/color.json','entry/src/main/resources/dark/element/color.json']){
    const color = JSON.parse(read(path)).color.find(c=>c.name==='start_window_bg').value;
    assert.match(color,/^#(?:[a-f0-9]{2})?([a-f0-9]{2})\1\1$/i);
    if (path.includes('/dark/')) assert.ok(parseInt(color.slice(-2),16)<48);
  }
});

test('entire visible asset graph resolves to the new hand-drawn neutral glyphs',()=>{
  const names = new Set(modules.flatMap(path=>[...ui(path).matchAll(/app\.media\.(\w+)/g)].map(m=>m[1])));
  const present = readdirSync(assets);
  assert.deepEqual([...names].filter(n=>!n.startsWith('ml_') && n!=='app_icon'),[],
    'assets to migrate: '+present.join(', '));
  const faces=new Set();
  for(const name of names) {
    if(name==='app_icon') continue;
    const xml = read(assets+'/'+name+'.svg');
    assert.match(xml,/<svg[^>]+viewBox=/);
    assert.doesNotMatch(xml,/<(?:image|script|foreignObject|linearGradient|radialGradient)|href=/);
    for(const color of xml.matchAll(/#([a-f0-9]{2})([a-f0-9]{2})([a-f0-9]{2})\b/gi)) {
      assert.equal(color[1],color[2]);assert.equal(color[2],color[3]);
    }
    if(name.startsWith('ml_face_')){
      assert.ok(ui('widget/pages/MoodWidgetCard').includes('app.media.'+name));
      assert.ok(ui('model/MoodRecord').includes('app.media.'+name));
      faces.add(createHash('sha256').update(xml).digest('hex'));
    }
  }
  assert.equal(faces.size,5);
  assert.ok(names.size>=20);
});

test('launcher, splash, header and settings share the new full-size ink icon',()=>{
  const icon=readFileSync(assets+'/app_icon.png');
  const rootIcon=readFileSync('AppScope/resources/base/media/app_icon.png');
  assert.ok(icon.equals(rootIcon));
  assert.equal(icon.readUInt32BE(16),1024); assert.equal(icon.readUInt32BE(20),1024);
  assert.equal(icon[24],8); assert.equal(icon[25],6);
  const chunks=[];
  for(let p=8;p<icon.length;){
    const count=icon.readUInt32BE(p), type=icon.subarray(p+4,p+8).toString('ascii');
    if(type==='IDAT')chunks.push(icon.subarray(p+8,p+8+count));
    p+=12+count;
  }
  const pixels = inflateSync(Buffer.concat(chunks));
  assert.equal(pixels.length,1024*(1+1024*4));
  let light=0,dark=0;
  for(let row=0;row<1024;row++){
    const start=row*(1+1024*4);
    assert.equal(pixels[start],0);
    for(let i=start+1;i<start+4097;i+=4){
      if(pixels[i]!==pixels[i+1] || pixels[i+1]!==pixels[i+2] || pixels[i+3]!==255) assert.fail('not opaque neutral');
      if(pixels[i]>220)light++; if(pixels[i]<48)dark++;
    }
  }
  assert.ok(light>200000 && dark>300000);
  for(const view of ['Welcome','AboutPage','Index'])assert.match(ui('pages/'+view),/app\.media\.app_icon/);
});

test('native navigation, flexible text, undo and non-color mood feedback',()=>{
  const main=ui('pages/MainPage'),strip=ui('common/components/MoodStrip');
  assert.equal((main.match(/TabContent\(\)/g)||[]).length,4);
  assert.match(main,/Button\(\{ type: ButtonType.Normal/);
  assert.match(main,/accessibilityText\(/);
  assert.match(strip,/\.accessibilityText\(/);
  assert.match(strip,/\.constraintSize\(\{ minWidth: 44/);
  assert.match(strip,/Mood\.LABELS/);
  assert.match(ui('pages/HomeTab'),/\.id\('undo'\)/);
  assert.match(ui('pages/Stats'),/describe\(cell\)/);
  assert.match(ui('pages/Stats'),/fromTab: 3, recordId: row.id/);
  assert.match(ui('pages/EntryDetail'),/p\['fromTab'\] === 3/);
  assert.match(ui('pages/Stats'),/dayMark\(cell\)/);
  assert.doesNotMatch(ui('pages/Welcome'),/setTimeout|backdropBlur/);
});

test('all native source media references remain valid after deleting legacy artwork',()=>{
  const media = new Set(readdirSync(assets).map(n=>n.replace(/\.[^.]+$/,'')));
  const missing=[];
  for(const file of readdirSync(src,{recursive:true}).filter(p=>p.endsWith('.ets'))){
    const code=read(src+'/'+file);
    for(const match of code.matchAll(/app\.media\.(\w+)/g)){
      if(!media.has(match[1])) missing.push(file+':'+match[1]);
    }
    if (/from ['"][^'"]*(?:styles|ThemeManager)['"]/.test(code) &&
        /\b(?:Token|BlossomPinkLight|BlossomPinkDark|SkyBlueLight|ThemePreset|ThemeConfig|GlassLight|GlassDark)\b/.test(code))
      missing.push(file+':retired style reference');
  }
  assert.deepEqual(missing,[]);
  assert.deepEqual([...media].filter(n=>!n.startsWith('ml_')&&n!=='app_icon'),[]);
  const profiles=[JSON.parse(read('AppScope/app.json5')).app,
    ...JSON.parse(read('entry/src/main/module.json5')).module.abilities];
  for (const profile of profiles) {
    if(profile.icon) assert.equal(profile.icon,'$media:app_icon');
    if(profile.startWindowIcon) assert.equal(profile.startWindowIcon,'$media:app_icon');
  }
  assert.ok(!ui('pages/MainPage').includes('getAllRecords'));
  assert.ok(!ui('pages/HomeTab').includes('@Prop records'));
});

for (const check of ['verify-lightweight-scope','verify-release-hygiene']) {
  test(check,()=>{
    const result=execFileSync(process.execPath,['scripts/'+check+'.mjs'],{encoding:'utf8'});
    assert.match(result,/verification passed/);
  });
}

test('old theme preference can no longer tint the window or relaunch a retired skin',()=>{
  for(const name of modules) assert.doesNotMatch(ui(name),/blossomPink|skyBlue|lavenderPurple|currentTheme/);
  assert.match(ui('pages/Profile'),/hapticsEnabled/);
  assert.match(ui('pages/AddEntry'),/minHeight: 46/);
  assert.doesNotMatch(ui('pages/EntryDetail'),/lineHeight\(28\)/);
});

test('launcher bitmap and glyph sources stay small without a new runtime package',()=>{
  const size = readdirSync(assets).reduce((sum,file)=>sum+readFileSync(assets+'/'+file).length,0) +
    readFileSync('AppScope/resources/base/media/app_icon.png').length;
  assert.ok(size < 150*1024, 'media source bytes: '+size);
  console.log('Media sources (entry base + AppScope icon): '+size+' bytes');
});
