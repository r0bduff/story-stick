// Tests for board.sh with a fake gh on PATH, driven by files in a temp dir.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, writeFileSync, readFileSync, existsSync, mkdirSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';

const BOARD = join(dirname(fileURLToPath(import.meta.url)), '..', 'kit', '.claude', 'scripts', 'board.sh')
  .replace(/\\/g, '/');

// Fake gh. The card is on the board once $FAKE/item exists. item-add behaves per $FAKE/add_mode:
// "warn" (success with a warning on stderr), "exists" (auto-add got there first), "fail".
const FAKE_GH = `#!/usr/bin/env bash
case "$1 $2" in
  "api graphql") [ -f "$FAKE/item" ] && cat "$FAKE/item"; exit 0 ;;
  "project view") echo PVT_1 ;;
  "project field-list") echo '{"fields":[{"id":"F_CLAIM","name":"Claimed by"}]}' ;;
  "project item-edit") echo "$*" >> "$FAKE/edits" ;;
  "project item-add")
    case "$(cat "$FAKE/add_mode")" in
      warn)   echo "warning: gh 9.9 is available" >&2; echo PVTI_new ;;
      exists) echo PVTI_auto > "$FAKE/item"; echo "GraphQL: item already exists" >&2; exit 1 ;;
      *)      echo "GraphQL: Resource not accessible by integration" >&2; exit 1 ;;
    esac ;;
  *) echo "fake gh: $*" >&2; exit 1 ;;
esac
`;

function setup(addMode) {
  const dir = mkdtempSync(join(tmpdir(), 'board-')).replace(/\\/g, '/');
  const fake = `${dir}/fake`;
  mkdirSync(fake);
  mkdirSync(`${dir}/bin`);
  writeFileSync(`${dir}/bin/gh`, FAKE_GH, { mode: 0o755 });
  writeFileSync(`${fake}/add_mode`, addMode);
  writeFileSync(`${dir}/story-stick.json`, JSON.stringify({ repo: 'me/app', project: { owner: 'me', number: 1 } }));
  spawnSync('git', ['init', '-q', dir]);
  return { dir, fake };
}

function claim(ctx) {
  // PATH gets bash's own form of the bin dir (/c/... on Windows): a C:/ path would split at its colon.
  return spawnSync('bash', ['-c', 'PATH="$(cd "$BIN" && pwd):$PATH" bash "$BOARD" set 5 "Claimed by" loop-1'], {
    cwd: ctx.dir, encoding: 'utf8',
    env: { ...process.env, FAKE: ctx.fake, BIN: `${ctx.dir}/bin`, BOARD, STORY_STICK_CONFIG: `${ctx.dir}/story-stick.json`,
      BOARD_CACHE_DIR: `${ctx.dir}/cache` },
  });
}
const edits = (ctx) => (existsSync(`${ctx.fake}/edits`) ? readFileSync(`${ctx.fake}/edits`, 'utf8') : '');

test('a card new to the board: a warning from gh does not spoil its item id', () => {
  const ctx = setup('warn');
  const r = claim(ctx);
  assert.equal(r.status, 0, r.stderr);
  assert.match(r.stdout, /#5 Claimed by = loop-1/);
  assert.match(edits(ctx), /--id PVTI_new .*--field-id F_CLAIM --text loop-1/);
});

test('auto-add put the card on the board first: uses that item', () => {
  const ctx = setup('exists');
  const r = claim(ctx);
  assert.equal(r.status, 0, r.stderr);
  assert.match(edits(ctx), /--id PVTI_auto /);
});

test('item-add fails for another reason: stops with gh\'s message', () => {
  const ctx = setup('fail');
  const r = claim(ctx);
  assert.notEqual(r.status, 0);
  assert.match(r.stderr, /couldn't put #5 on project 1: GraphQL: Resource not accessible/);
  assert.equal(edits(ctx), '');
});
