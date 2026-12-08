import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync, execFileSync } from 'node:child_process';
import { mkdtempSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { decide } from '../kit/.claude/scripts/guard-docs.mjs';

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), '..', 'kit', '.claude', 'scripts', 'guard-docs.mjs');
const ROOT = '/repo';
const BLOCK = 'Requirements change: run update-requirements.';
const at = (rel, branch, config = {}) =>
  decide({ filePath: `${ROOT}/${rel}`, branch, repoRoot: ROOT, config });

test('blocks edit on main', () => {
  const r = at('docs/requirements/a.md', 'main');
  assert.equal(r.allow, false);
  assert.ok(r.reason.startsWith(BLOCK));
});
test('blocks on release branch', () => assert.equal(at('docs/requirements/a.md', 'release/0.3.0').allow, false));
test('blocks adr folder', () => assert.equal(at('docs/adr/0007-x.md', 'main').allow, false));
test('allows req branch', () => assert.equal(at('docs/requirements/a.md', 'req/tabs-answers').allow, true));
test('allows story branch', () => assert.equal(at('docs/requirements/EP-Tote-Wall/ST-02_X.md', 'story/EP-Tote-Wall/ST-02').allow, true));
test('allows fix branch', () => assert.equal(at('docs/requirements/defects/DF-003_X.md', 'fix/DF-003').allow, true));
test('allows qa branch', () => assert.equal(at('docs/requirements/releases/REL-0.3.0.md', 'qa/REL-0.3.0').allow, true));
test('blocks adr on release branch', () => assert.equal(at('docs/adr/0013-x.md', 'release/0.3.0').allow, false));
test('blocks old numeric story branch', () => assert.equal(at('docs/requirements/a.md', '42-cut-list').allow, false));

test('allows other files on main', () => assert.equal(at('src/app.ts', 'main').allow, true));
test('ignores sibling prefix', () => assert.equal(at('docs/requirements-old.md', 'main').allow, true));
test('blocks windows-style path', () => {
  const r = decide({ filePath: 'c:\\r\\docs\\requirements\\a.md', branch: 'main', repoRoot: 'C:/r', config: {} });
  assert.equal(r.allow, false);
});
test('blocks detached head', () => assert.equal(at('docs/requirements/a.md', '').allow, false));
test('honours config', () => {
  const config = { docs: { requirements: 'specs', editBranches: ['plan/'] } };
  assert.equal(at('specs/a.md', 'main', config).allow, false);
  assert.equal(at('specs/a.md', 'plan/x', config).allow, true);
  assert.equal(at('specs/a.md', 'req/x', config).allow, false);
});

function run(stdin, cwd) {
  return spawnSync(process.execPath, [SCRIPT], { input: stdin, cwd, encoding: 'utf8' });
}

test('allows outside git repo', () => {
  const dir = mkdtempSync(join(tmpdir(), 'guard-nogit-'));
  const input = JSON.stringify({ tool_name: 'Write', cwd: dir, tool_input: { file_path: join(dir, 'docs', 'requirements', 'a.md') } });
  assert.equal(run(input, dir).status, 0);
});
test('allows on bad json', () => assert.equal(run('not json', tmpdir()).status, 0));

test('blocks on main in a real repo, allows on req branch', () => {
  const dir = mkdtempSync(join(tmpdir(), 'guard-git-'));
  const git = (...a) => execFileSync('git', ['-C', dir, ...a], { encoding: 'utf8' });
  git('init', '-q', '-b', 'main');
  mkdirSync(join(dir, 'docs', 'requirements'), { recursive: true });
  const input = JSON.stringify({ tool_name: 'Edit', cwd: dir, tool_input: { file_path: join(dir, 'docs', 'requirements', 'a.md') } });
  const blocked = run(input, dir);
  assert.equal(blocked.status, 2);
  assert.ok(blocked.stderr.startsWith(BLOCK));
  git('checkout', '-q', '-b', 'req/x');
  assert.equal(run(input, dir).status, 0);
});
