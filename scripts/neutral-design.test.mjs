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
const modules = [...pages, 'common/components/MoodStrip','common/components/GlassCard','common/components/ControlLens','common/ThemeManager',
  'common/styles','common/SystemBarManager','widget/pages/MoodWidgetCard','viewmodel/StatsViewModel','model/MoodRecord'];

test('paper, ink, card, selection and control backgrounds stay neutral; only semantic inks can vary',()=>{
  const pigment = /\b(?:ACCENT_TEXT|MOOD_LOW|MOOD_CALM|MOOD_MIXED|DELETE_TEXT|DANGER_FG)\b/g;
  const invalid=[];
  for(const name of modules){
    // Data bars represent scores, not page backgrounds. No other surface may take a foreground tint.
    const source=ui(name);
    const code=name==='common/styles'
      ? source.replace(/\b(?:ACCENT_TEXT|MOOD_LOW|MOOD_CALM|MOOD_MIXED|DELETE_TEXT|DANGER_FG):\s*'#[0-9A-F]{6}'/g,'')
      : source;
    for(const m of code.matchAll(/\.backgroundColor\(((?:[^()]|\([^()]*\))*)\)/g)){
      if(!m[1].includes('td.avgScore')) assert.doesNotMatch(m[1],pigment,name+': background tint');
    }
    if (name!=='common/components/ControlLens' && /\.(?:linearGradient|radialGradient|sweepGradient)\(/.test(code)) invalid.push(name+':gradient');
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

test('navigation stays monochrome; colored moods remain distinguishable by shape alone',()=>{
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
    const face = name.startsWith('ml_face_');
    const strokes = face ? xml.replace(/<rect ([^>]*)fill="#[0-9A-F]{6}"/,'<rect $1') : xml;
    for(const color of strokes.matchAll(/#([a-f0-9]{2})([a-f0-9]{2})([a-f0-9]{2})\b/gi)) {
      assert.equal(color[1],color[2]);assert.equal(color[2],color[3]);
    }
    if(face){
      assert.ok(ui('widget/pages/MoodWidgetCard').includes('app.media.'+name));
      assert.ok(ui('model/MoodRecord').includes('app.media.'+name));
      faces.add(createHash('sha256').update(xml.replace(/#[0-9A-F]{6}/g, '#000000')).digest('hex'));
    }
  }
  assert.equal(faces.size,5);
  assert.ok(names.size>=20);
});

test('calendar symbols, selected navigation, text cursors and destructive actions use the correct ink',()=>{
  const stats=ui('pages/Stats');
  assert.match(stats,/Text\(this\.dayMark\(cell\)\)[^\n]*\n\s*\.fontColor\(this\.dayInk\(cell\)\)/);
  assert.ok(stats.includes("['', '−', '○', '+', '±']"));
  for(const token of ['MOOD_LOW','MOOD_CALM','MOOD_MIXED','ACCENT_TEXT']) {
    assert.ok(stats.includes('.'+token));
  }
  assert.match(ui('pages/MainPage'),/this\.tab === key \? resolveColors\(this\.darkMode\)\.ACCENT_TEXT/);
  assert.equal((ui('pages/AddEntry').match(/\.caretColor\(resolveColors\(this\.darkMode\)\.ACCENT_TEXT\)/g)||[]).length,2);
  assert.match(ui('pages/EntryDetail'),/\.DANGER_BG\)\s*\.fontColor\(resolveColors\(this\.darkMode\)\.DANGER_FG\)/);
  assert.match(ui('pages/HomeTab'),/Text\(this\.error\).*\.DELETE_TEXT/);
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

test('the compact composer has no decorative artwork, orphan assets or corresponding animation',()=>{
  const composer=ui('pages/AddEntry');
  assert.doesNotMatch(composer,/paperMark|ml_paper_|\.scale\(|\.animation\(/);
  assert.deepEqual(readdirSync(assets).filter(name=>name.startsWith('ml_paper_')),[]);
  for(const path of ['README.md','docs/V2-RELEASE.md','docs/moodlite-v2-preview.svg']){
    assert.doesNotMatch(read(path),/折纸|paper-(?:open|close|turn|rest|lift|sun)|ml_paper_/i);
  }
  assert.match(read('docs/moodlite-v2-preview.svg'),/想记下什么？（选填）/);
});

test('five snap points, both entry types and the accessible tap alternative remain available',()=>{
  const composer=ui('pages/AddEntry'),home=ui('pages/HomeTab'),stats=ui('pages/Stats');
  assert.match(composer,/Slider\(\{.*min: 0, max: 4, step: 1/);
  assert.match(composer,/MoodStrip\(\{/);
  assert.match(composer,/confirmWrite\(\)/);
  for(const id of ['scope-day','scope-now','expand-feelings','expand-contexts','valence-slider'])assert.ok(composer.includes(id));
  assert.doesNotMatch(home,/scope-day|valence-slider/);
  assert.match(home,/immediate: true/);
  assert.match(stats,/review-moment/);
  assert.match(stats,/review-day/);
  assert.match(ui('pages/EntryDetail'),/feelingText\(this\.record\)/);
  assert.match(ui('pages/TimelineTab'),/feelingText\(r\)/);
  assert.match(ui('pages/HomeTab'),/row\.daily \? '整天'/);
});

test('phone controls avoid status bars and short scroll content stays anchored during updates',()=>{
  assert.match(ui('entryability/EntryAbility'),/\.setWindowLayoutFullScreen\(false\)/);
  for (const page of ['HomeTab','Profile','AddEntry']) {
    assert.ok(ui('pages/'+page).includes('.align(Alignment.Top)'),page);
  }
});

test('SVG templates keep their transparent corners, and selection strokes keep rounded corners',()=>{
  const invalid=pages.filter(p=>ui(p).includes('.invert('));
  assert.deepEqual(invalid,[]);
  assert.ok(ui('pages/MainPage').includes('.colorFilter('));
  for (const page of ['pages/AddEntry','common/components/MoodStrip']) {
    assert.ok(ui(page).includes('.borderWidth('));
    assert.ok(ui(page).includes('.borderRadius('));
  }
});
