#!/usr/bin/env node
// guard-docs.mjs - Claude Code PreToolUse hook.
// Blocks edits to the requirements and ADR folders unless the current branch is one whose changes
// reach the open release through a PR: req/* (update-requirements), story/* and fix/* (a story's own
// implementation notes) or qa/* (the QA agent's release record and defect files).
// Branch prefixes and folders come from "docs" in .claude/story-stick.json.
// Reads the hook's JSON on stdin. Exit 0 = allow; exit 2 = block, with the reason on stderr.
// Anything it can't work out (bad input, not a git repo) is allowed: the rule in rules.md still applies.
import { execFileSync } from 'node:child_process';
import { readFileSync, existsSync } from 'node:fs';
import { dirname, resolve, isAbsolute } from 'node:path';
import { fileURLToPath } from 'node:url';

export const DEFAULTS = {
  requirements: 'docs/requirements',
  decisions: 'docs/adr',
  editBranches: ['req/', 'story/', 'fix/', 'qa/'],
};
const BLOCK = 'Requirements change: run update-requirements.';

// Forward slashes, no trailing slash; lowercase Windows drive paths (case-insensitive file system).
function norm(p) {
  let s = String(p).replace(/\\/g, '/').replace(/\/+$/, '');
  if (/^[a-z]:\//i.test(s)) s = s.toLowerCase();
  return s;
}

export function decide({ filePath, branch, repoRoot, config }) {
  const docs = { ...DEFAULTS, ...(config?.docs ?? {}) };
  const root = norm(repoRoot);
  const file = norm(filePath);
  if (!file.startsWith(root + '/')) return { allow: true };
  const rel = file.slice(root.length + 1);
  const rootCased = /^[a-z]:\//.test(root); // lowercased Windows path: compare folders the same way
  const folders = [docs.requirements, docs.decisions].map((f) => {
    const n = norm(f).replace(/^\.\//, '');
    return rootCased ? n.toLowerCase() : n;
  });
  const folder = folders.find((f) => rel.startsWith(f + '/'));
  if (!folder) return { allow: true };

  const b = branch ?? '';
  if (b && docs.editBranches.some((p) => b.startsWith(p))) {
    return { allow: true };
  }
  const where = b ? `branch ${b}` : 'a detached HEAD';
  return {
    allow: false,
    reason:
      `${BLOCK} ${rel} is in ${folder}/, which only changes through a PR into the open release. ` +
      `You're on ${where}. Use the update-requirements skill: it branches to ${docs.editBranches[0]}<slug>, ` +
      `makes the edit there and opens the PR. (Branches that may edit them: ${docs.editBranches.join(', ')}.)`,
  };
}

function git(dir, ...args) {
  return execFileSync('git', ['-C', dir, ...args], { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim();
}

function main() {
  let input;
  try {
    input = JSON.parse(readFileSync(0, 'utf8'));
  } catch {
    return 0;
  }
  const ti = input?.tool_input ?? {};
  const raw = ti.file_path ?? ti.notebook_path;
  if (!raw) return 0;
  const cwd = input.cwd || process.cwd();
  const filePath = isAbsolute(raw) ? raw : resolve(cwd, raw);

  let dir = dirname(filePath);
  while (!existsSync(dir) && dirname(dir) !== dir) dir = dirname(dir);
  let repoRoot, branch;
  try {
    repoRoot = git(dir, 'rev-parse', '--show-toplevel');
    branch = git(dir, 'branch', '--show-current');
  } catch {
    return 0;
  }
  let config = {};
  try {
    config = JSON.parse(readFileSync(resolve(repoRoot, '.claude', 'story-stick.json'), 'utf8'));
  } catch {}

  const result = decide({ filePath, branch, repoRoot, config });
  if (result.allow) return 0;
  process.stderr.write(result.reason + '\n');
  return 2;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exitCode = main();
}
