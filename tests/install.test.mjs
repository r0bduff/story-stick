import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, readFileSync, readdirSync, existsSync, statSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..');

const files = (dir) => readdirSync(dir).flatMap((n) => {
  const p = join(dir, n);
  return statSync(p).isDirectory() ? files(p) : [p];
});

test('installs into an empty repo with a generic, valid config', () => {
  const dest = mkdtempSync(join(tmpdir(), 'ss-install-'));
  assert.equal(spawnSync('git', ['init', '-q', dest]).status, 0);
  const r = spawnSync('bash', [join(ROOT, 'install.sh'), dest], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stderr + r.stdout);
  assert.match(r.stdout, /\/setup/);
  for (const f of ['.claude/skills/setup/SKILL.md', '.claude/scripts/run-loop.sh',
    'docs/story-stick/requirements.md', 'REVIEW.md', '.claude/settings.json'])
    assert.ok(existsSync(join(dest, f)), f);
  const cfg = JSON.parse(readFileSync(join(dest, '.claude/story-stick.json'), 'utf8'));
  assert.equal(cfg.uat.mode, 'none');
  assert.equal(cfg.repo, 'OWNER/REPO');
});

// Story Stick is public: nothing from the project it grew up in may leak into the kit.
test('kit and docs carry no project-specific names', () => {
  const banned = /c1x|cut once|duffhome|robert|dotnet|plans\.(core|uat|api)|tote|proxmox|cr-06|versionprefix|directory\.build/i;
  const scanned = [...files(join(ROOT, 'kit')), join(ROOT, 'README.md'), join(ROOT, 'install.sh')];
  const hits = scanned.flatMap((f) => readFileSync(f, 'utf8').split('\n')
    .map((line, i) => banned.test(line) ? `${f.slice(ROOT.length + 1)}:${i + 1}: ${line.trim()}` : null)
    .filter(Boolean));
  assert.deepEqual(hits, []);
});
