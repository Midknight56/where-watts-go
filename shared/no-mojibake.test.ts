// Text saved with the wrong encoding shows as runs of accented capital A and odd quote marks on screen. No app source or table may hold one.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const roots = ['web/src', 'android/app/src', 'ios', 'shared', 'web/public', 'PRIVACY.md', 'README.md', 'docs/JUDGES.md'];
const broken = /\u00c3[\u0080-\u00bf\u0192\u201a\u2020\u2026\u0161]|\u00e2\u20ac/;

describe('no broken text', () => {
  it('no app file holds a mojibake run', () => {
    const files = execFileSync('git', ['ls-files', '-co', '--exclude-standard', '--', ...roots], { encoding: 'utf8' })
      .split('\n').filter((f) => f && !f.includes('/kit/') && /\.(ts|tsx|kt|swift|json|md|txt|xml|html|css|webmanifest)$/.test(f));
    const hits: string[] = [];
    for (const f of files) {
      let text = '';
      try { text = readFileSync(f, 'utf8'); } catch { continue; }
      text.split('\n').forEach((line, i) => { if (broken.test(line)) hits.push(`${f}:${i + 1}`); });
    }
    expect(files.length).toBeGreaterThan(50);
    expect(hits).toEqual([]);
  });
});
