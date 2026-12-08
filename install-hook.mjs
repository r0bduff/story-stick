#!/usr/bin/env node
// install-hook.mjs - add Story Stick's docs guard hook to a project's .claude/settings.json.
// Usage: node install-hook.mjs <path to .claude/settings.json>
// Prints one word first: "added", "kept" (already there) or "skipped (invalid JSON)".
// Never removes or rewrites anything else in the file; never touches a file it can't parse.
import { readFileSync, writeFileSync, existsSync, mkdirSync } from 'node:fs';
import { dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

export const GUARD_ENTRY = {
  matcher: 'Edit|Write|MultiEdit|NotebookEdit',
  hooks: [{ type: 'command', command: 'node "$CLAUDE_PROJECT_DIR/.claude/scripts/guard-docs.mjs"' }],
};

export function mergeSettings(settings) {
  const s = settings && typeof settings === 'object' && !Array.isArray(settings) ? settings : {};
  s.hooks ??= {};
  s.hooks.PreToolUse ??= [];
  const present = s.hooks.PreToolUse.some((e) =>
    (e?.hooks ?? []).some((h) => String(h?.command ?? '').includes('guard-docs.mjs')));
  if (present) return { settings: s, changed: false };
  s.hooks.PreToolUse.push(structuredClone(GUARD_ENTRY));
  return { settings: s, changed: true };
}

function main(file) {
  if (!file) {
    console.error('usage: node install-hook.mjs <settings.json>');
    return 2;
  }
  let settings = {};
  if (existsSync(file)) {
    try {
      settings = JSON.parse(readFileSync(file, 'utf8'));
    } catch {
      console.log(`skipped (invalid JSON) ${file}: add the guard hook by hand, see docs/story-stick/workflow.md`);
      return 0;
    }
  }
  const { settings: merged, changed } = mergeSettings(settings);
  if (!changed) {
    console.log('kept     docs guard hook (already in settings)');
    return 0;
  }
  mkdirSync(dirname(file), { recursive: true });
  writeFileSync(file, JSON.stringify(merged, null, 2) + '\n');
  console.log('added    docs guard hook to .claude/settings.json');
  return 0;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main(process.argv[2]);
}
