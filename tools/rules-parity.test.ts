import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';

const rules = readFileSync(new URL('../firebase/firestore.rules', import.meta.url), 'utf8');
const readJson = (path: string) => JSON.parse(readFileSync(new URL(`../shared/${path}`, import.meta.url), 'utf8'));
const schema = (name: string) => readJson(`schemas/${name}.schema.json`);
const deviceOnly: string[] = readJson('tables/device_only.json');
const enums = readJson('schemas/domain_enums.json').$defs;

const fields: Record<string, string[]> = {
  validWorkspace: [...schema('workspace').required, ...schema('workspace_fields').required],
  validJob: schema('job').required,
  validThing: Object.keys(schema('thing').properties),
  validBill: Object.keys(schema('bill').properties),
  validReading: Object.keys(schema('reading').properties),
  validCard: Object.keys(schema('card').properties),
  validThingQuotes: Object.keys(schema('thing').properties.quotes.properties),
  validBillQuotes: Object.keys(schema('bill').properties.quotes.properties),
};

const enumFields = [
  ['validThing', 'source', enums.thing_source.enum],
  ['validThing', 'side', enums.side.enum],
  ['validBill', 'reading_kind', enums.reading_kind.enum],
  ['validReading', 'source', enums.reading_source.enum],
  ['validCard', 'topic', enums.card_topic.enum],
] as const;

function values(list: string): string[] {
  return [...list.matchAll(/'([^']+)'/g)].map((match) => match[1]).sort();
}

function fieldMismatches(text: string): string[] {
  const funcs = new Map([...text.matchAll(/function (\w+)\(d\) \{([\s\S]*?)\n    \}/g)]
    .map((match) => [match[1], match[2]]));
  return Object.entries(fields).flatMap(([fn, keys]) => {
    const expected = keys.filter((key) => !deviceOnly.includes(key)).sort();
    const list = funcs.get(fn)?.match(/(?:keysExact\(d, |d\.keys\(\)\.hasOnly\()\[([^\]]*)\]/)?.[1];
    const actual = values(list ?? '');
    return JSON.stringify(actual) === JSON.stringify(expected) ? [] : [`${fn}: [${actual}] should be [${expected}]`];
  });
}

describe('rules and schema fields', () => {
  it('require the same fields and omit all device-only field names', () => {
    expect(fieldMismatches(rules)).toEqual([]);
    for (const field of deviceOnly) expect(rules).not.toMatch(new RegExp(`\\b${field}\\b`));
  });

  it.each(enumFields)('%s uses the schema values for %s', (fn, field, expected) => {
    const body = rules.match(new RegExp(`function ${fn}\\(d\\) \\{([\\s\\S]*?)\\n    \\}`))?.[1];
    const list = body?.match(new RegExp(`d\\.${field} in \\[([^\\]]*)\\]`))?.[1];
    expect(values(list ?? '')).toEqual([...expected].sort());
  });

  it('uses the workspace currency pattern from the schemas and keeps the split null in the cloud', () => {
    expect(rules).toContain(`d.currency.matches('${enums.currency.pattern}')`);
    expect(schema('bill').properties.split.anyOf.map((s: { type: string }) => s.type)).toContain('null');
    expect(rules).toContain('&& d.split == null;');
  });

  it('detects a dropped or renamed field', () => {
    expect(fieldMismatches(rules.replace("'name',", ''))[0]).toMatch(/^validWorkspace:/);
    expect(fieldMismatches(rules.replace("'payload_ref'", "'payload_path'"))[0]).toContain('payload_path');
  });
});
