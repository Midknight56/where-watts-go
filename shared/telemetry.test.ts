import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { createTelemetry } from '@kit';
import events from './tables/events.json';

describe('shell events', () => {
  it('documents all 38 events and allows fixed values and counts only', () => {
    const privacy = readFileSync(new URL('../PRIVACY.md', import.meta.url), 'utf8');
    expect(Object.keys(events)).toHaveLength(38);
    for (const [name, params] of Object.entries(events)) {
      expect(privacy).toContain(`\`${name}\``);
      const rules: unknown[] = Object.values(params);
      for (const rule of rules) {
        expect(rule === 'int' || (Array.isArray(rule) && rule.every((value) => typeof value === 'string'))).toBe(true);
      }
    }
  });

  it('rejects user text and unknown events', () => {
    const telemetry = createTelemetry({ events, sink: () => undefined, strict: true });
    expect(() => telemetry.log('model_state', { platform: 'my phone', state: 'available' })).toThrow();
    expect(() => telemetry.log('workspace_create', { name: 'My workspace' })).toThrow();
    expect(() => telemetry.log('made_up_event', {})).toThrow();
  });

  it('reports a known event with known values', () => {
    const sent: string[] = [];
    const telemetry = createTelemetry({ events, sink: (name) => sent.push(name), strict: true });
    expect(telemetry.log('model_state', { platform: 'web', state: 'available' })).toBe(true);
    expect(sent).toEqual(['model_state']);
  });
});
