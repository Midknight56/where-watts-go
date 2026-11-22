/// <reference types="node" />
// The first load must stay within 600 KB compressed.
import { describe, it, expect, beforeAll } from 'vitest';
import { execSync } from 'node:child_process';
import { readFileSync, readdirSync, existsSync, rmSync } from 'node:fs';
import { join } from 'node:path';
import { gzipSync } from 'node:zlib';
import { fileURLToPath } from 'node:url';

const WEB = fileURLToPath(new URL('../..', import.meta.url));
const OUT = join(WEB, 'dist-size');
type Chunk = { file: string; imports?: string[]; dynamicImports?: string[]; css?: string[]; isEntry?: boolean };

beforeAll(() => {
  if (existsSync(OUT)) rmSync(OUT, { recursive: true, force: true });
  // A production build stops without its Firebase keys (requireKeys); stand-in values are enough to measure sizes.
  const keys = ['VITE_FIREBASE_API_KEY', 'VITE_FIREBASE_APP_ID', 'VITE_FIREBASE_AUTH_DOMAIN', 'VITE_FIREBASE_PROJECT_ID', 'VITE_RECAPTCHA_ENTERPRISE_SITE_KEY'];
  const env = { ...process.env, ...Object.fromEntries(keys.map((k) => [k, process.env[k] || 'stand-in'])) };
  execSync(`npx vite build --outDir dist-size --manifest --logLevel error`, { cwd: WEB, stdio: 'pipe', env });
}, 180000);

describe('T31 first load size', () => {
  it('index.html, the entry chunk, its static imports and their CSS: 600 KB or less gzipped', () => {
    const man = JSON.parse(readFileSync(join(OUT, '.vite', 'manifest.json'), 'utf8')) as Record<string, Chunk>;
    const entry = Object.values(man).find((c) => c.isEntry)!;
    const files = new Set<string>(['index.html']);
    const take = (c: Chunk) => {
      if (files.has(c.file)) return;
      files.add(c.file);
      (c.css ?? []).forEach((f) => files.add(f));
      (c.imports ?? []).forEach((k) => take(man[k]!));
    };
    take(entry);
    const sizes = [...files].map((f) => ({ f, gz: gzipSync(readFileSync(join(OUT, f))).length }));
    const total = sizes.reduce((n, s) => n + s.gz, 0);
    expect(total, sizes.map((s) => `${s.f} ${s.gz}`).join('\n')).toBeLessThanOrEqual(600 * 1024);
  });
});

describe('release build has no model trace', () => {
  // The device proof receipt (src/ai/trace.ts) is for dev and test builds only; a release build must not keep answers.
  it('no file of the production build names __modelTrace', () => {
    const walk = (d: string): string[] => readdirSync(d, { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(join(d, e.name)) : [join(d, e.name)]));
    const hits = walk(OUT).filter((f) => /\.(js|html)$/.test(f) && readFileSync(f, 'utf8').includes('__modelTrace'));
    expect(hits).toEqual([]);
  });
});

it('does not ship a feature prompt with the empty registry', async () => {
  const { features } = await import('../../src/ai/features');
  expect(Object.keys(features)).toEqual([]);
});
