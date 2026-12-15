// Reuse the repository's pure Hypium cases in the host matrix. No SDK or device is emulated.
// Fail on unknown imports/assertions; never silently skip an ArkTS case.
import { describe, it } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { dirname, resolve } from 'node:path';
import { runInNewContext } from 'node:vm';

const require = createRequire(import.meta.url);
const ts = require(process.env.MOODLITE_TYPESCRIPT ||
  resolve(process.env.DEVECO_STUDIO_HOME || '/Applications/DevEco-Studio.app/Contents',
    'tools/hvigor/hvigor/node_modules/typescript'));
const cache = new Map();
const hypium = {
  describe,
  it(name, flags, fn) {
    assert.equal(flags, 0);
    it(name, () => fn());
  },
  expect(value) {
    return {
      assertEqual: expected => assert.equal(value,expected),
      assertTrue: () => assert.equal(value,true),
      assertFalse: () => assert.equal(value,false),
      assertNull: () => assert.equal(value,null)
    };
  }
};

function load(path) {
  if (cache.has(path)) return cache.get(path);
  const exports = {};
  cache.set(path, exports);
  const result = ts.transpileModule(readFileSync(path,'utf8'), {
    compilerOptions:{module:ts.ModuleKind.CommonJS, target:ts.ScriptTarget.ES2020},
    reportDiagnostics:true
  });
  assert.equal(result.diagnostics?.length,0,path);
  runInNewContext(result.outputText, {
    exports, console, setTimeout, clearTimeout, require(name) {
      if (name === '@ohos/hypium') return hypium;
      assert.ok(name.startsWith('.'), 'Unsupported host dependency: '+name);
      return load(resolve(dirname(path),name+'.ets'));
    }
  }, {filename:path});
  return exports;
}

load(resolve('entry/src/test/List.test.ets')).default();
