import { readdirSync, readFileSync } from 'node:fs';
import Ajv2020 from 'ajv/dist/2020.js';
import addFormats from 'ajv-formats';
import { describe, expect, it } from 'vitest';
import method from './rules/method.json';
import duty from './rules/duty.json';
import typical from './rules/typical.json';
import strings from './tables/strings.domain.en.json';
import events from './tables/events.domain.json';
import deviceOnly from './tables/device_only.json';
import records from './fixtures/logic/domain_records.json';
import savings from './fixtures/logic/savings.json';

const read = (path: string) => readFileSync(new URL(path, import.meta.url), 'utf8');
const recordSchemas = [
  'workspace_fields.schema.json', 'thing.schema.json', 'bill.schema.json', 'reading.schema.json', 'card.schema.json',
];
const features = [
  { answer: 'f1_label_text', prompt: 'f1_label_photo' },
  { answer: 'f2_label', prompt: 'f2_label', fixture: 'f2_labels', count: 40 },
  { answer: 'f3_hours', prompt: 'f3_hours', fixture: 'f3_lines', count: 30 },
  { answer: 'f4_bill', prompt: 'f4_bill', fixture: 'f4_bills', count: 25 },
  { answer: 'f5_meter', prompt: 'f5_meter', fixture: 'f5_meter', count: 2 },
  { answer: 'f6_rates', prompt: 'f6_rates', fixture: 'f6_rates', count: 2 },
  { answer: 'f7_cuts', prompt: 'f7_cuts', fixture: 'f7_cuts', count: 2 },
  { answer: 'f8_note', prompt: 'f8_note', fixture: 'f8_note', count: 2 },
] as const;
const deviceMeterSchema = 'ai/f5_meter_device.schema.json';
const schemaPaths = ['domain_enums.json', ...recordSchemas, ...features.map(({ answer }) => `ai/${answer}.schema.json`), deviceMeterSchema];
const ajv = new Ajv2020({ strict: true, allErrors: true });
addFormats(ajv);
for (const path of schemaPaths) ajv.addSchema(JSON.parse(read(`schemas/${path}`)));

function expectValid(schema: string, value: unknown) {
  const valid = ajv.validate(schema, value);
  expect(valid, `${schema}: ${ajv.errorsText()}`).toBe(true);
}

describe('domain schemas and samples', () => {
  it('ships a valid workspace field sample for the shell tests', () => {
    const sample = JSON.parse(read('fixtures/workspace_fields.sample.json'));
    expectValid('workspace_fields.schema.json', sample);
    const schema = JSON.parse(read('schemas/workspace_fields.schema.json'));
    expect(Object.keys(sample).sort()).toEqual(Object.keys(schema.properties).sort());
  });

  it.each(schemaPaths)('%s compiles with draft 2020 rules', path => {
    expect(ajv.getSchema(path)).toBeTypeOf('function');
  });

  it.each(records.cases)('$name matches the record schema', ({ schema, record }) => {
    expectValid(schema, record);
  });

  it('accepts the phone meter example, an empty read, and the legacy cloud shape', () => {
    const schema = 'ai/f5_meter.schema.json';
    expectValid(deviceMeterSchema, { digits: '0739581', unit: 'kWh', meter_number: '537492' });
    expectValid(deviceMeterSchema, { digits: '', unit: '', meter_number: '' });
    expectValid(schema, { digits: '01234' });
    expect(ajv.validate(schema, { digits: '01234', unit: 1 })).toBe(false);
  });

  it('the savings sample uses valid records and saved changes', () => {
    expectValid('thing.schema.json', savings.thing);
    expectValid('bill.schema.json', savings.bill);
    const change = ajv.compile({
      oneOf: [
        { type: 'object', properties: { kind: { const: 'one_hour_less' } }, required: ['kind'], additionalProperties: false },
        {
          type: 'object', properties: { kind: { const: 'lower_watts' }, watts: { $ref: 'domain_enums.json#/$defs/watts' } },
          required: ['kind', 'watts'], additionalProperties: false,
        },
      ],
    });
    for (const sample of savings.cases) expect(change(sample.change), ajv.errorsText(change.errors)).toBe(true);
  });

  it('lists every domain sample file', () => {
    expect(readdirSync(new URL('fixtures/ai/', import.meta.url)).sort()).toEqual(
      features.flatMap(feature => 'fixture' in feature ? [`${feature.fixture}.json`] : []).sort(),
    );
    const shellLogicFixtures = ['bytes_text.json', 'personal_scan.json'];
    const logicFixtures = readdirSync(new URL('fixtures/logic/', import.meta.url)).filter(name => !shellLogicFixtures.includes(name));
    expect(logicFixtures.sort()).toEqual([
      'card_ids.json', 'device_reads.json', 'domain_records.json', 'hours_all_day.json', 'phone_bills.json', 'savings.json',
    ]);
  });

  for (const feature of features) {
    it(`${feature.answer} has a prompt`, () => {
      expect(read(`prompts/${feature.prompt}.txt`).trim()).not.toBe('');
    });

    if ('fixture' in feature) {
      it(`${feature.fixture} has ${feature.count} answers with the right shape`, () => {
        const { cases } = JSON.parse(read(`fixtures/ai/${feature.fixture}.json`)) as {
          cases: Array<{ name: string; answer: unknown; expect: unknown }>;
        };
        expect(cases).toHaveLength(feature.count);
        expect(new Set(cases.map(({ name }) => name)).size).toBe(feature.count);
        for (const sample of cases) {
          expect(sample.expect, sample.name).toBeDefined();
          expectValid(`ai/${feature.answer}.schema.json`, sample.answer);
        }
      });
    }
  }

  it('has the F2 prompt word for word', () => {
    expect(read('prompts/f2_label.txt').trimEnd()).toBe(
      'Read an appliance rating label. Give watts, volts, amps and yearly kWh only if each is written. '
      + 'Copy the exact words for each into quote. Do not work anything out. Leave a field empty when it is not written. Label: {text}',
    );
  });
});

// Lists the text each screen uses so the app can copy this folder before the screens exist.
const screenStrings = {
  tour: ['app.tour.1.title', 'app.tour.1.line', 'app.tour.2.title', 'app.tour.2.line', 'app.tour.3.title', 'app.tour.3.line'],
  S02: ['workspace_name_hint', 'setup_title', 'setup_money', 'start', 'add_thing', 'add_bill'],
  S03: ['no_things', 'home_title', 'home_no_bill', 'add_thing', 'add_bill', 'cut_list_title', 'bill_share', 'thing_bill_share',
    'estimate_notice', 'unexplained', 'day_kwh'],
  S04: ['photo_take', 'photo_pick', 'photo_added', 'photo_error', 'typical_from', 'typical_row_source', 'typical_source', 'typical_hours', 'typical_hours_day', 'watts_value', 'save', 'label_type_only', 'read_label', 'required_fields', 'thing_limit', 'no_model_label', 'thing_add_title', 'label_photo', 'label_type', 'label_typical', 'label_value_refused', 'label_no_model',
    'label_photo_review', 'label_text_confirm', 'confirm'],
  S05: ['delete_record', 'hour_value', 'percent_value', 'watts_value', 'volts_value', 'amps_value', 'year_value', 'label_inputs', 'thing_title', 'watts', 'volts', 'amps', 'yearly_kwh', 'hours_per_day', 'duty_percent', 'cost_month', 'edit',
    'source_label', 'source_typed', 'source_typical', 'source_words', 'label_maximum', 'check_label', 'estimate_notice'],
  S06: ['read_hours', 'device_read_timeout', 'hours_title', 'hours_example', 'hours_pick', 'hours_pick_head', 'hours_pick_ask', 'hours_pick_none', 'hours_typed_fallback', 'hours_missing', 'confirm', 'hours_suggest_confirm'],
  S07: ['delete_record', 'photo_take', 'photo_pick', 'photo_added', 'photo_error', 'service_address', 'read_bill', 'required_fields', 'date_hint', 'period', 'split_action', 'no_bills', 'no_model_bill', 'reading_kind_read', 'reading_kind_estimated', 'reading_kind_unknown', 'device_form', 'bill_amount', 'bills_title', 'add_bill', 'label_photo', 'bill_paste', 'bill_type', 'bill_on_device', 'bill_period_start',
    'bill_period_end', 'bill_energy', 'bill_total', 'bill_fixed', 'bill_reading_kind', 'bill_previous_reading',
    'bill_current_reading', 'bill_kwh_mismatch', 'bill_reading_order', 'bill_period_check'],
  S08: ['split_title', 'split_explains', 'split_over', 'bill_share_over', 'fix_hours', 'fix_percent', 'energy_kwh', 'thing_name', 'unexplained',
    'estimate_notice', 'bill_share', 'thing_bill_share'],
  S09: ['writing', 'device_read_timeout', 'export_cut', 'cut_undone', 'saving', 'cut_missing', 'replacement', 'cut_list_title', 'write', 'mark_done', 'cut_one_hour', 'cut_lower_watts', 'cut_builtin', 'cut_empty', 'estimate_notice'],
  S10: ['delete_record', 'photo_take', 'photo_pick', 'photo_added', 'photo_error', 'meter_tab', 'meter_use', 'meter_use_kwh', 'date_hint', 'verify_photo', 'meter_title', 'meter_snap', 'meter_type', 'meter_date', 'meter_value', 'meter_first', 'meter_lower', 'check_reading',
    'meter_photo_review'],
  S11: ['meter_compare', 'from_bill', 'from_meter', 'bill_check_title', 'bill_read', 'bill_estimated', 'bill_unknown', 'bill_readings_differ', 'open_note'],
  S12: ['writing', 'device_read_timeout', 'note_copied', 'note_title', 'note_name', 'note_account', 'note_readings', 'note_bill_date', 'note_subject_label',
    'note_body_label', 'write', 'copy', 'share', 'note_fill_missing', 'note_subject', 'note_body_request', 'note_body_estimated', 'note_body_readings_differ'],
  S20: ['model_still_none'],
  S21: features.map(({ answer }) => `up.feature_${answer}` as keyof typeof strings),
  S13: ['rate_file_error', 'rate_source', 'rate_public', 'read_schedule', 'queue_schedule', 'rate_no_cards', 'rate_failed', 'cloud_actions', 'rates_title', 'rates_add', 'rates_paste', 'rates_file', 'rates_empty', 'rates_energy_rate', 'rates_fixed_charge',
    'rates_tier', 'rates_time_of_use', 'rates_tax', 'rates_other', 'rates_queued', 'rates_waiting_cloud'],
} satisfies Record<string, Array<keyof typeof strings>>;

describe('rules and tables', () => {
  it('names every model feature for the consent sheet and the ledger (up.feature_<id>, id = its answer schema)', () => {
    for (const { answer } of features) expect(strings, answer).toHaveProperty([`up.feature_${answer}`]);
  });

  it('tour says who the app is for and what it does, in plain words', () => {
    const tour = (screenStrings.tour as string[]).map((key) => (strings as Record<string, string>)[key]);
    expect(tour.every(Boolean)).toBe(true);
    expect((strings as Record<string, string>)['app.tour.1.line']).toMatch(/home/);
    expect((strings as Record<string, string>)['app.tour.1.line']).toMatch(/power bill/);
    expect((strings as Record<string, string>)['app.tour.2.line']).toMatch(/no signal/);
    expect((strings as Record<string, string>)['app.tour.3.line']).toMatch(/cloud/);
    for (const line of tour) {
      expect(line).not.toMatch(/[–—]| - |workspace|(game|play|player|win|level|score)/i);
    }
  });

  it('lists every text key by screen', () => {
    expect([...new Set(Object.values(screenStrings).flat())].sort()).toEqual(Object.keys(strings).sort());
    for (const value of Object.values(strings)) expect(value.trim()).not.toBe('');
  });

  it('keeps the read date, method and sourced duty default together', () => {
    expect(method.url).toMatch(/^https:\/\/www\.energy\.gov\//);
    expect(method.archive_url).toContain(method.url);
    expect(method.read_date).toBe('2026-11-22');
    expect(method.quotes).toHaveLength(5);
    expect(duty.rows.find(row => row.thing === 'fridge')).toMatchObject({ duty_percent: 33, source: method.quotes[4] });
    for (const row of [duty.default, ...duty.rows.filter(row => row.thing !== 'fridge')]) {
      expect(row).toMatchObject({ duty_percent: 100, source: null, note: 'runs part of the time?' });
    }
    expect(typical.rows.length).toBeGreaterThan(0);
    expect(typical.note).not.toBe('');
  });

  it('keeps private fields out of events and allows only counts and fixed choices', () => {
    expect(deviceOnly).toEqual(expect.arrayContaining([
      'bill_picture', 'bill_text', 'account_number', 'customer_name', 'service_address', 'photo_local_id',
    ]));
    for (const params of Object.values(events)) {
      for (const [name, values] of Object.entries(params)) {
        expect(deviceOnly).not.toContain(name);
        if (values === 'int') continue;
        expect(Array.isArray(values) && values.length > 0 && values.every(value => typeof value === 'string')).toBe(true);
      }
    }
  });

  it('keeps copy free of spaced dashes and broken dash characters', () => {
    const copy = [...Object.values(strings), ...features.map(({ prompt }) => read(`prompts/${prompt}.txt`))];
    for (const line of copy) expect(line).not.toMatch(/[a-z] - [a-z]|\u00e2\u20ac\u201d|\u2014/);
  });
});
