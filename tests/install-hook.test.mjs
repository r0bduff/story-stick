import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, readFileSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { mergeSettings } from '../install-hook.mjs';

const SCRIPT = join(dirname(fileURLToPath(import.meta.url)), '..', 'install-hook.mjs');
const run = (file) => spawnSync(process.execPath, [SCRIPT, file], { encoding: 'utf8' });
const guardCount = (s) => (s.hooks?.PreToolUse ?? []).flatMap((e) => e.hooks ?? [])
  .filter((h) => String(h.command).includes('guard-docs.mjs')).length;

test('creates settings when missing', () => {
  const file = join(mkdtempSync(join(tmpdir(), 'hook-')), '.claude', 'settings.json');
  const r = run(file);
  assert.equal(r.status, 0);
  assert.match(r.stdout, /^added/);
  const s = JSON.parse(readFileSync(file, 'utf8'));
  assert.equal(guardCount(s), 1);
  assert.equal(s.hooks.PreToolUse[0].matcher, 'Edit|Write|MultiEdit|NotebookEdit');
});

test('merge is idempotent and keeps other keys', () => {
  const other = { matcher: 'Bash', hooks: [{ type: 'command', command: 'echo hi' }] };
  const start = { permissions: { allow: ['Bash(ls)'] }, hooks: { PreToolUse: [other], Stop: [] } };
  const once = mergeSettings(structuredClone(start));
  assert.equal(once.changed, true);
  const twice = mergeSettings(structuredClone(once.settings));
  assert.equal(twice.changed, false);
  assert.deepEqual(twice.settings.permissions, start.permissions);
  assert.deepEqual(twice.settings.hooks.PreToolUse[0], other);
  assert.deepEqual(twice.settings.hooks.Stop, []);
  assert.equal(guardCount(twice.settings), 1);

  const file = join(mkdtempSync(join(tmpdir(), 'hook-')), 'settings.json');
  writeFileSync(file, JSON.stringify(start));
  run(file);
  const r = run(file);
  assert.match(r.stdout, /^kept/);
  assert.equal(guardCount(JSON.parse(readFileSync(file, 'utf8'))), 1);
});

test('leaves invalid json alone', () => {
  const file = join(mkdtempSync(join(tmpdir(), 'hook-')), 'settings.json');
  writeFileSync(file, '{ not json');
  const r = run(file);
  assert.equal(r.status, 0);
  assert.match(r.stdout, /^skipped \(invalid JSON\)/);
  assert.equal(readFileSync(file, 'utf8'), '{ not json');
  assert.ok(existsSync(file));
});
