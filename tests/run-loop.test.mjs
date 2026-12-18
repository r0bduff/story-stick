// Tests for run-loop.sh with a fake board.sh and a fake claude, both driven by files in a temp dir.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync, spawn } from 'node:child_process';
import { mkdtempSync, writeFileSync, readFileSync, existsSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const LOOP = join(dirname(fileURLToPath(import.meta.url)), '..', 'kit', '.claude', 'scripts', 'run-loop.sh')
  .replace(/\\/g, '/');

// Fake board: each command reads a file in $FAKE (one number per line). get <n> <Field> reads <field>_<n>.
const FAKE_BOARD = `#!/usr/bin/env bash
f() { cat "$FAKE/$1" 2>/dev/null || true; }
case "$1" in
  release) f release ;;
  list) f "$2" ;;
  ready) f ready ;;
  questions) f questions ;;
  get) key=$(echo "$3" | tr -d ' ' | tr '[:upper:]' '[:lower:]'); f "\${key}_$2" ;;
  clear) key=$(echo "$3" | tr -d ' ' | tr '[:upper:]' '[:lower:]'); : > "$FAKE/\${key}_$2"; echo "$2 $3" >> "$FAKE/cleared" ;;
  *) echo "fake board: $*" >&2; exit 1 ;;
esac
`;

// Fake claude: logs its args; then applies $FAKE/effect_<n> (a shell snippet), n = call count.
const FAKE_CLAUDE = `#!/usr/bin/env bash
echo "$* | agent=$STORY_STICK_AGENT | cwd=$(pwd)" >> "$FAKE/calls"
n=$(wc -l < "$FAKE/calls" | tr -d ' ')
[ -f "$FAKE/effect_$n" ] && bash "$FAKE/effect_$n"
exit 0
`;

function setup(files = {}) {
  const dir = mkdtempSync(join(tmpdir(), 'loop-')).replace(/\\/g, '/');
  const fake = `${dir}/fake`;
  mkdirSync(fake);
  writeFileSync(`${dir}/board.sh`, FAKE_BOARD);
  writeFileSync(`${dir}/claude`, FAKE_CLAUDE);
  for (const [name, body] of Object.entries(files)) writeFileSync(`${fake}/${name}`, body);
  spawnSync('git', ['init', '-q', dir]);
  return { dir, fake };
}

function env({ dir, fake }, extra = {}) {
  return {
    ...process.env,
    FAKE: fake,
    STORY_STICK_BOARD: `bash ${dir}/board.sh`,
    STORY_STICK_CLAUDE: `bash ${dir}/claude`,
    STORY_STICK_WORKTREE: dir,
    STORY_STICK_SKIP_GIT: '1',
    STORY_STICK_TOOLS: 'Read',
    ...extra,
  };
}

function run(ctx, args = ['run'], extra = {}) {
  return spawnSync('bash', [LOOP, ...args], { cwd: ctx.dir, env: env(ctx, extra), encoding: 'utf8' });
}
const calls = (ctx) => (existsSync(`${ctx.fake}/calls`) ? readFileSync(`${ctx.fake}/calls`, 'utf8').trim().split('\n') : []);
const FAST = { STORY_STICK_LIMIT_WAIT: '1', STORY_STICK_LIMIT_SLACK: '0', STORY_STICK_TICK: '1' };
const LIMIT = 'echo "Claude AI usage limit reached|1000000000"'; // reset time in the past → the short wait
const cleared = (ctx) => (existsSync(`${ctx.fake}/cleared`) ? readFileSync(`${ctx.fake}/cleared`, 'utf8') : '');
// What /build's claim step does: Ready → In progress, Claimed by = this session.
const CLAIM = (n) => `rm -f "$FAKE/ready"; echo ${n} > "$FAKE/inProgress"; echo "In progress" > "$FAKE/status_${n}"; echo "$STORY_STICK_AGENT" > "$FAKE/claimedby_${n}"`;

test('a stale lock (dead PID) is cleared', () => {
  const ctx = setup({ release: '0.3.0\n' });
  mkdirSync(`${ctx.dir}/.uat/loop/lock`, { recursive: true });
  writeFileSync(`${ctx.dir}/.uat/loop/lock/pid`, '999999\n');
  const r = run(ctx);
  assert.equal(r.status, 0, r.stdout + r.stderr);
  assert.match(r.stdout, /nothing to do/);
});

test('finds the real board.sh in a checkout whose path has a space', () => {
  const dir = mkdtempSync(join(tmpdir(), 'loop space-')).replace(/\\/g, '/');
  const fake = `${dir}/fake`;
  mkdirSync(fake);
  mkdirSync(`${dir}/.claude/scripts`, { recursive: true });
  writeFileSync(`${dir}/.claude/scripts/board.sh`, FAKE_BOARD);
  writeFileSync(`${dir}/.claude/scripts/run-loop.sh`, readFileSync(LOOP, 'utf8'));
  writeFileSync(`${dir}/claude`, FAKE_CLAUDE);
  writeFileSync(`${fake}/release`, '0.3.0\n');
  spawnSync('git', ['init', '-q', dir]);
  const r = spawnSync('bash', [`${dir}/.claude/scripts/run-loop.sh`, 'run'], {
    cwd: dir, encoding: 'utf8', env: env({ dir, fake }, { STORY_STICK_BOARD: '' }), // '' → the default board.sh
  });
  assert.equal(r.status, 0, r.stdout + r.stderr);
  assert.match(r.stdout, /nothing to do in 0\.3\.0/);
});

test('someone else\'s claim is never released', () => {
  const ctx = setup({
    release: '0.3.0\n', ready: '3\n',
    effect_1: `rm "$FAKE/ready"; echo 3 > "$FAKE/inProgress"; echo "In progress" > "$FAKE/status_3"; echo other-session > "$FAKE/claimedby_3"; exit 1`,
  });
  run(ctx, ['run'], FAST);
  assert.equal(cleared(ctx), '');
});

test('reset time: read from the limit message, else the fallback wait', () => {
  const ctx = setup();
  const log = (text) => { writeFileSync(`${ctx.dir}/msg.log`, text); return `${ctx.dir}/msg.log`; };
  const resetIn = (text) => Number(spawnSync('bash', [LOOP, 'reset-in', log(text)], {
    cwd: ctx.dir, encoding: 'utf8', env: env(ctx, { STORY_STICK_LIMIT_WAIT: '900', STORY_STICK_LIMIT_SLACK: '60' }),
  }).stdout.trim());
  const now = Math.floor(Date.now() / 1000);
  const epoch = resetIn(`Claude AI usage limit reached|${now + 3600}`);
  assert.ok(epoch >= 3600 && epoch <= 3665, `epoch: ${epoch}`);
  assert.equal(resetIn('Claude AI usage limit reached|1000000000'), 900); // already past
  assert.equal(resetIn("You've hit your limit"), 900); // no time given
  const at = new Date(Date.now() + 2 * 3600 * 1000);
  if (at.getDate() === new Date().getDate()) { // a clock time later today
    const h = at.getHours() % 12 || 12, m = String(at.getMinutes()).padStart(2, '0');
    const secs = resetIn(`You've hit your limit · resets ${h}:${m}${at.getHours() < 12 ? 'am' : 'pm'} (America/Chicago)`);
    assert.ok(secs >= 7140 && secs <= 7265, `clock time: ${secs}`);
  }
});

// The loop's own end-to-end and batching tests (shell, with a fake gh, board and Claude, and a real git origin).
const SH = (name) => join(dirname(fileURLToPath(import.meta.url)), name).replace(/\\/g, '/');
const hasJq = spawnSync('jq', ['--version']).status === 0;

test('batching: cards with one batch label and epic build together, at most 3', () => {
  const r = spawnSync('bash', [SH('run-loop.batch.test.sh'), LOOP], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});

test('end to end: claim, branch, push, PR, review, merge, send-back, red CI', { skip: !hasJq && 'needs jq on the PATH', timeout: 600000 }, () => {
  const r = spawnSync('bash', [SH('run-loop.flow.test.sh')], { encoding: 'utf8' });
  assert.equal(r.status, 0, r.stdout + r.stderr);
});
