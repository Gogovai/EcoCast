// Removes `const` from any const-expression that references a brightness-aware
// AppColors getter (background, textPrimary, zinc*, glassBg, glassBorder,
// miniPlayerBg). These tokens became runtime getters, so the enclosing const
// expression is no longer a compile-time constant. The script is bracket-aware
// and skips string/comment contents.
import { readFileSync, writeFileSync } from 'node:fs';

const TOKEN_RE = /AppColors\.(background|textPrimary|zinc\d+|glassBg|glassBorder|miniPlayerBg)\b/;

function isTokenInRange(text, start, end) {
  return TOKEN_RE.test(text.slice(start, end));
}

// Returns the index just past the end of the expression that starts at `from`
// (the char right after `const `). Bracket-depth aware, skips strings and
// comments.
function expressionEnd(text, from) {
  const stack = [];
  let sawOpen = false;
  let i = from;
  while (i < text.length) {
    const ch = text[i];
    if (ch === "'" || ch === '"') {
      const quote = ch;
      i++;
      while (i < text.length) {
        if (text[i] === '\\') { i += 2; continue; }
        if (text[i] === quote) break;
        i++;
      }
      i++;
      continue;
    }
    if (ch === '/' && text[i + 1] === '/') {
      while (i < text.length && text[i] !== '\n') i++;
      continue;
    }
    if (ch === '/' && text[i + 1] === '*') {
      i += 2;
      while (i < text.length && !(text[i] === '*' && text[i + 1] === '/')) i++;
      i += 2;
      continue;
    }
    if (ch === '(' || ch === '[' || ch === '{') {
      stack.push(ch);
      sawOpen = true;
      i++;
      continue;
    }
    if (ch === ')' || ch === ']' || ch === '}') {
      const open = { ')': '(', ']': '[', '}': '{' }[ch];
      if (stack.length && stack[stack.length - 1] === open) {
        stack.pop();
        if (sawOpen && stack.length === 0) return i + 1;
      }
      i++;
      continue;
    }
    i++;
  }
  return i;
}

function processFile(path) {
  let text = readFileSync(path, 'utf8');
  const constRe = /\bconst\s+/g;
  let m;
  const removals = [];
  while ((m = constRe.exec(text)) !== null) {
    const constStart = m.index;
    // Skip if part of `static const` / `final const` / `abstract const`.
    const before = text.slice(Math.max(0, constStart - 20), constStart);
    if (/\b(static|final|abstract)\s+$/.test(before)) continue;
    // Skip if preceded by a `.` (e.g. `Foo.const`? not applicable, but safe).
    const from = constRe.lastIndex;
    const end = expressionEnd(text, from);
    if (end <= from) continue;
    if (isTokenInRange(text, constStart, end)) {
      removals.push([constStart, constRe.lastIndex]);
      // Advance past the whole expression so nested consts aren't double-processed.
      constRe.lastIndex = end;
    }
  }
  // Apply removals from the end.
  for (let i = removals.length - 1; i >= 0; i--) {
    const [start, end] = removals[i];
    text = text.slice(0, start) + text.slice(end);
  }
  if (removals.length) {
    writeFileSync(path, text, 'utf8');
    console.log(`${path}: removed ${removals.length} const`);
  } else {
    console.log(`${path}: no changes`);
  }
}

const files = process.argv.slice(2);
for (const f of files) processFile(f);
