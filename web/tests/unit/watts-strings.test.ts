import { readdirSync, readFileSync } from 'node:fs';
import { expect, it } from 'vitest';
import shell from '@shared/tables/strings.en.json';
import domain from '@shared/tables/strings.domain.en.json';
import { features } from '../../src/ai/features';

const screens = new URL('../../src/screens/', import.meta.url);
const table: Record<string, string> = { ...shell, ...domain };

it('adds S02 through S13 to the directory scanned by the shell text check', () => {
  const files = readdirSync(screens).filter(name => /^S(?:0[2-9]|1[0-3]).*\.tsx$/.test(name));
  expect(files).toHaveLength(12);
  for (const name of files) {
    const source = readFileSync(new URL(name, screens), 'utf8');
    for (const [, key] of source.matchAll(/\b(?:t|words)\(['"]([\w.]+)['"]/g)) expect(table[key!], key).toBeDefined();
  }
});

it('supplies each feature name in the table read by the unchanged shell test', () => {
  expect(features).toHaveLength(8);
  expect(features.map(({ id }) => id)).not.toContain('task');
  for (const { id } of features) expect(table).toHaveProperty([`up.feature_${id}`]);
});
