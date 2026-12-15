import assert from 'node:assert/strict';
import { createHash } from 'node:crypto';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import test from 'node:test';

const ROOT = process.cwd();

function source(path) {
  return readFileSync(join(ROOT, path), 'utf8');
}

function sha256(path) {
  return createHash('sha256').update(readFileSync(join(ROOT, path))).digest('hex');
}

function relativeLuminance(hex) {
  const channels = hex.slice(1).match(/../g).map((part) => parseInt(part, 16) / 255);
  const linear = channels.map((channel) => channel <= 0.04045
    ? channel / 12.92
    : ((channel + 0.055) / 1.055) ** 2.4);
  return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2];
}

function contrastRatio(foreground, background) {
  const first = relativeLuminance(foreground);
  const second = relativeLuminance(background);
  return (Math.max(first, second) + 0.05) / (Math.min(first, second) + 0.05);
}

function palettes() {
  const styles = source('entry/src/main/ets/common/styles.ets');
  const result = new Map();
  for (const match of styles.matchAll(/export const (\w+): ColorTokens = \{([\s\S]*?)\n\};/g)) {
    const colors = {};
    for (const color of match[2].matchAll(/(\w+):\s+'(#[0-9A-Fa-f]{6})'/g)) {
      colors[color[1]] = color[2];
    }
    result.set(match[1], colors);
  }
  return result;
}

function expectContrast(theme, colors, foreground, background, minimum) {
  assert.ok(colors[foreground], `${theme} is missing ${foreground}`);
  assert.ok(colors[background], `${theme} is missing ${background}`);
  const actual = contrastRatio(colors[foreground], colors[background]);
  assert.ok(
    actual >= minimum,
    `${theme} ${foreground}/${background} contrast ${actual.toFixed(2)} is below ${minimum}`,
  );
}

test('emotion inks, green actions and destructive text keep contrast in both appearances',()=>{
  const foregrounds=['ACCENT_TEXT','MOOD_LOW','MOOD_CALM','MOOD_MIXED','DELETE_TEXT'];
  for(const [theme, colors] of palettes()){
    for(const key of foregrounds){
      for(const surface of ['BG','CARD','SELECTED_BG']) {
        expectContrast(theme,colors,key,surface,4.5);
      }
      assert.doesNotMatch(colors[key],/^#([0-9A-F]{2})\1\1$/);
    }
    assert.equal(new Set(foregrounds.map(key=>colors[key])).size,foregrounds.length);
    expectContrast(theme,colors,'DANGER_FG','DANGER_BG',4.5);
    for(const mark of ['ACCENT_TEXT','MOOD_LOW','MOOD_CALM']) {
      expectContrast(theme,colors,mark,'BAR_TRACK',3);
    }
  }
});

test('five mood stamps match the preview and preserve contrast in the widget and selected strip',()=>{
  const preview=source('docs/moodlite-v2-preview.svg');
  const colors=new Set();
  const names=['terrible','bad','neutral','good','awesome'];
  for(const [i,name] of names.entries()){
    const icon=source('entry/src/main/resources/base/media/ml_face_'+name+'.svg');
    const [,paper,ink]=icon.match(/<rect [^>]*fill="(#[0-9A-F]{6})" stroke="(#[0-9A-F]{6})"/);
    assert.doesNotMatch(paper,/^#([0-9A-F]{2})\1\1$/);
    assert.ok(contrastRatio(paper,ink)>=4.5,name+' feature contrast');
    assert.match(icon,/<path [^>]*stroke="#181818"/);
    assert.equal(ink,'#181818');
    const symbol=preview.split('<symbol id="face'+i+'"')[1].split('</symbol>')[0];
    const paths=xml=>xml.slice(xml.indexOf('<rect'),xml.lastIndexOf('/>')+2).trim();
    assert.equal(paths(symbol),paths(icon),name+' differs in preview');
    for(const base of ['#1D1D1D','#353535','#171717']) assert.ok(contrastRatio(paper,base)>=3);
    for(const base of ['#FFFFFF','#EAEAEA','#FAFAFA']) assert.ok(contrastRatio(ink,base)>=3);
    colors.add(paper);
  }
  assert.equal(colors.size,5);
});

test('all theme text and action colors meet the cloud-test contrast thresholds', () => {
  const themes = palettes();
  assert.deepEqual([...themes.keys()], ['Paper','Ink']);
  for (const [theme, colors] of themes) {
    for (const background of ['BG', 'CARD']) {
      expectContrast(theme, colors, 'TEXT_GRAY', background, 4.5);
      expectContrast(theme, colors, 'TEXT_HINT', background, 4.5);
      expectContrast(theme, colors, 'ACCENT_TEXT', background, 4.5);
      expectContrast(theme, colors, 'SUBTLE_INK', background, 4.5);
    }
    expectContrast(theme, colors, 'ACCENT_TEXT', 'SELECTED_BG', 4.5);
    expectContrast(theme, colors, 'BTN_TEXT', 'ACTION_BG', 4.5);
    expectContrast(theme, colors, 'TEXT_MAIN', 'BAR_TRACK', 4.5);
    expectContrast(theme, colors, 'DELETE_TEXT', 'CARD', 4.5);
    expectContrast(theme, colors, 'BTN_TEXT', 'DANGER_BG', 4.5);
  }

  const widgetSource = source('entry/src/main/ets/widget/pages/MoodWidgetCard.ets');
  const widgetColors = {};
  for (const color of widgetSource.matchAll(/const (WIDGET_\w+): string = '(#[0-9A-Fa-f]{6})'/g)) {
    widgetColors[color[1]] = color[2];
  }
  expectContrast('WidgetLight', widgetColors, 'WIDGET_LIGHT_SECONDARY', 'WIDGET_LIGHT_BG', 4.5);
  expectContrast('WidgetDark', widgetColors, 'WIDGET_DARK_SECONDARY', 'WIDGET_DARK_BG', 4.5);
});

test('every release icon surface uses the 2.0 folded-page artwork', () => {
  const approvedHash = 'e9c5f5e597b38479bff160cdf910d8afed3991557bfb84b406cbb5b6bebc93b0';
  const iconPaths = [
    'AppScope/resources/base/media/app_icon.png',
    'entry/src/main/resources/base/media/app_icon.png',
  ];
  for (const path of iconPaths) {
    assert.ok(existsSync(join(ROOT, path)), `${path} is missing`);
    assert.equal(sha256(path), approvedHash, `${path} does not contain the 2.0 release icon`);
  }

  const appProfile = source('AppScope/app.json5');
  assert.match(appProfile, /"icon"\s*:\s*"\$media:app_icon"/);
  assert.doesNotMatch(appProfile, /\$media:layered_image/);

  const moduleProfile = source('entry/src/main/module.json5');
  assert.match(moduleProfile, /"icon"\s*:\s*"\$media:app_icon"/);
  assert.match(moduleProfile, /"startWindowIcon"\s*:\s*"\$media:app_icon"/);
  assert.doesNotMatch(moduleProfile, /\$media:layered_image/);

  for (const path of [
    'entry/src/main/ets/pages/AboutPage.ets',
    'entry/src/main/ets/pages/Index.ets',
  ]) {
    assert.match(source(path), /app\.media\.app_icon/, `${path} does not use the 2.0 app icon`);
  }
});

test('the desktop icon resolves to MoodLite EntryAbility', () => {
  const moduleProfile = JSON.parse(source('entry/src/main/module.json5'));
  const entryAbility = moduleProfile.module.abilities.find((ability) => ability.name === 'EntryAbility');
  assert.ok(entryAbility, 'EntryAbility is missing from the module profile');
  const launcherSkill = (entryAbility.skills ?? []).find((skill) =>
    skill.actions?.includes('ohos.want.action.home') &&
    skill.entities?.includes('entity.system.home'));
  assert.ok(launcherSkill, 'EntryAbility is not registered as the desktop launcher target');
});

test('decorative brand colors are not used directly for text, icons, or selected controls', () => {
  const runtime = [
    'entry/src/main/ets/pages/AboutPage.ets',
    'entry/src/main/ets/pages/AddEntry.ets',
    'entry/src/main/ets/pages/DataPrivacyPage.ets',
    'entry/src/main/ets/pages/EntryDetail.ets',
    'entry/src/main/ets/pages/HomeTab.ets',
    'entry/src/main/ets/pages/Index.ets',
    'entry/src/main/ets/pages/MainPage.ets',
    'entry/src/main/ets/pages/Profile.ets',
    'entry/src/main/ets/pages/Stats.ets',
    'entry/src/main/ets/pages/TimelineTab.ets',
    'entry/src/main/ets/pages/Welcome.ets',
    'entry/src/main/ets/widget/pages/MoodWidgetCard.ets',
  ];
  const violations = [];
  for (const path of runtime) {
    const hasDecorativeForeground = source(path).split(/\r?\n/).some((line) =>
      /\.(?:fontColor|fillColor|selectedColor|blockColor)\([^\n]*\.PINK\b/.test(line));
    if (hasDecorativeForeground) {
      violations.push(path);
    }
  }
  assert.deepEqual(violations, []);
  assert.doesNotMatch(
    runtime.map((path) => source(path)).join('\n'),
    /\.(?:fontColor|fillColor)\([^\n]*\.TEXT_SECONDARY\b/,
    'TEXT_SECONDARY is not guaranteed to meet the foreground contrast threshold',
  );
});

test('every entry page synchronizes immersive system-bar content with the active color mode', () => {
  const helper = 'entry/src/main/ets/common/SystemBarManager.ets';
  assert.ok(existsSync(join(ROOT, helper)), 'SystemBarManager.ets is missing');
  const entryPages = [
    'AboutPage.ets',
    'AddEntry.ets',
    'DataPrivacyPage.ets',
    'EntryDetail.ets',
    'Index.ets',
    'MainPage.ets',
    'Welcome.ets',
  ];
  for (const page of entryPages) {
    const content = source(`entry/src/main/ets/pages/${page}`);
    assert.match(content, /syncSystemBars\s*\(/, `${page} does not synchronize system bars`);
  }
  assert.doesNotMatch(
    source('entry/src/main/ets/entryability/EntryAbility.ets'),
    /isStatusBarLightIcon\s*:/,
  );
});

test('standard page transitions are at least 200 ms; reduced motion disables movement', () => {
  const pages = [
    'entry/src/main/ets/pages/AddEntry.ets',
    'entry/src/main/ets/pages/EntryDetail.ets',
    'entry/src/main/ets/pages/MainPage.ets',
  ];
  for (const path of pages) {
    const durations = [...source(path).matchAll(/PageTransition(?:Enter|Exit)\(\{\s*duration:\s*this\.reduceMotion \? 0 : (\d+)/g)]
      .map((match) => Number(match[1]));
    assert.equal(durations.length, 2, `${path} has no explicit page transition duration`);
    assert.ok(durations.every((duration) => duration >= 200), `${path} contains a transition below 200 ms`);
  }
});

test('all scrollable screens disable spring feedback for reduced motion', () => {
  const scrollableScreens = [
    'entry/src/main/ets/pages/AboutPage.ets',
    'entry/src/main/ets/pages/AddEntry.ets',
    'entry/src/main/ets/pages/DataPrivacyPage.ets',
    'entry/src/main/ets/pages/EntryDetail.ets',
    'entry/src/main/ets/pages/HomeTab.ets',
    'entry/src/main/ets/pages/Profile.ets',
    'entry/src/main/ets/pages/Stats.ets',
    'entry/src/main/ets/pages/TimelineTab.ets',
  ];
  for (const path of scrollableScreens) {
    assert.match(source(path), /\.edgeEffect\(this\.reduceMotion \? EdgeEffect\.None : EdgeEffect\.Spring\)/, `${path} lacks spring edge feedback`);
  }
});
