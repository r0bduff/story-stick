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

test('no open release: exits without calling claude', () => {
  const ctx = setup();
  const r = run(ctx);
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /no open release/);
  assert.deepEqual(calls(ctx), []);
});

test('nothing to do: exits without calling claude', () => {
  const ctx = setup({ release: '0.3.0\n' });
  const r = run(ctx);
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /nothing to do/);
  assert.deepEqual(calls(ctx), []);
});

test('builds a Ready card on its Model, then reviews it, then stops', () => {
  const ctx = setup({
    release: '0.3.0\n',
    ready: '12\n',
    model_12: 'Opus\n',
    // build moves 12 to In review; review moves it out.
    effect_1: 'rm "$FAKE/ready"; echo 12 > "$FAKE/inReview"',
    effect_2: 'rm "$FAKE/inReview"',
  });
  const r = run(ctx);
  assert.equal(r.status, 0, r.stderr);
  const c = calls(ctx);
  assert.equal(c.length, 2, c.join('\n'));
  assert.match(c[0], /^-p \/build 12 --model opus /);
  assert.match(c[0], /agent=loop-.*-build-12/);
  assert.match(c[1], /^-p \/review --model opus /);
  assert.match(r.stdout, /nothing to do/);
});

test('default model is sonnet', () => {
  const ctx = setup({ release: '0.3.0\n', ready: '7\n', effect_1: 'rm "$FAKE/ready"' });
  run(ctx);
  assert.match(calls(ctx)[0], /--model sonnet /);
});

test('reviews before building', () => {
  const ctx = setup({
    release: '0.3.0\n', ready: '5\n', inReview: '4\n',
    effect_1: 'rm "$FAKE/inReview"', effect_2: 'rm "$FAKE/ready"',
  });
  run(ctx);
  const c = calls(ctx);
  assert.match(c[0], /\/review/);
  assert.match(c[1], /\/build 5/);
});

test('sent-back card (In progress, no claim) is rebuilt; claimed one is left alone', () => {
  const ctx = setup({
    release: '0.3.0\n', inProgress: '8\n9\n', 'claimedby_8': 'loop-x\n',
    effect_1: 'echo > "$FAKE/inProgress"',
  });
  run(ctx);
  const c = calls(ctx);
  assert.equal(c.length, 1);
  assert.match(c[0], /\/build 9 /);
});

test('cards with the question label are skipped', () => {
  const ctx = setup({ release: '0.3.0\n', inReview: '4\n', questions: '4\n' });
  const r = run(ctx);
  assert.deepEqual(calls(ctx), []);
  assert.match(r.stdout, /nothing to do/);
});

test('no progress: same step on the same card twice stops the loop', () => {
  const ctx = setup({ release: '0.3.0\n', ready: '3\n' });
  const r = run(ctx);
  assert.equal(calls(ctx).length, 2);
  assert.match(r.stdout, /no progress on #3/);
  assert.notEqual(r.status, 0);
});

test('max steps', () => {
  const ctx = setup({ release: '0.3.0\n', ready: '1\n', effect_1: 'echo 2 > "$FAKE/ready"', effect_2: 'echo 3 > "$FAKE/ready"' });
  const r = run(ctx, ['run'], { STORY_STICK_MAX_STEPS: '2' });
  assert.equal(calls(ctx).length, 2);
  assert.match(r.stdout, /reached 2 steps/);
});

test('stop file ends the loop after the current step', () => {
  const ctx = setup({
    release: '0.3.0\n', ready: '1\n',
    effect_1: `echo 2 > "$FAKE/ready"; mkdir -p "${'$'}PWD/.uat/loop"; touch "${'$'}PWD/.uat/loop/stop"`,
  });
  const r = run(ctx);
  assert.equal(calls(ctx).length, 1);
  assert.match(r.stdout, /stopped on request/);
});

test('a second loop refuses while the first holds the lock', () => {
  const ctx = setup({ release: '0.3.0\n' });
  mkdirSync(`${ctx.dir}/.uat/loop/lock`, { recursive: true });
  // A live PID: this test process's own shell.
  const sleeper = spawn('bash', ['-c', 'echo $$ > "$1/.uat/loop/lock/pid"; sleep 20', '_', ctx.dir]);
  spawnSync('bash', ['-c', 'sleep 1']);
  const r = run(ctx);
  sleeper.kill();
  assert.match(r.stdout, /already running/);
  assert.deepEqual(calls(ctx), []);
});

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

test('claude gets "/build <n>" as written, even from Git Bash', () => {
  // A native program (node), not a bash script: Git Bash only rewrites "/build 39" into
  // "C:/Program Files/Git/build 39" for Windows programs, as claude.exe is.
  const ctx = setup({ release: '0.3.0\n', ready: '39\n', model_39: 'Sonnet\n' });
  writeFileSync(`${ctx.dir}/claude.mjs`, `
import { appendFileSync, writeFileSync } from 'node:fs';
const fake = process.env.FAKE;
appendFileSync(fake + '/argv', JSON.stringify({ argv: process.argv.slice(2), excl: process.env.MSYS2_ARG_CONV_EXCL }) + '\\n');
writeFileSync(fake + '/ready', '');
`);
  const r = run(ctx, ['run'], { STORY_STICK_CLAUDE: `node ${ctx.dir}/claude.mjs` });
  assert.equal(r.status, 0, r.stdout + r.stderr);
  const [call] = readFileSync(`${ctx.fake}/argv`, 'utf8').trim().split('\n').map((l) => JSON.parse(l));
  assert.equal(call.argv[call.argv.indexOf('-p') + 1], '/build 39');
  assert.match(call.excl, /\/build/);
  assert.match(call.excl, /\/review/);
});
