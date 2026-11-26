import type { FeatureSpec } from '@kit';
import { readBillValue, readHoursValue, readLabelValue } from './deviceAnswerReaders';

export type { FeatureSpec };

export const features: FeatureSpec[] = [
  { id: 'f1_label_text', mode: 'PREFER_ON_DEVICE', expectedInputs: ['text', 'image'], payloadKind: 'photo', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f1_label_text.schema.json' },
  { id: 'f2_label', mode: 'PREFER_ON_DEVICE', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f2_label.schema.json', deviceSalvage: true, deviceRetype: readLabelValue },
  { id: 'f3_hours', mode: 'PREFER_ON_DEVICE', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f3_hours.schema.json', deviceSalvage: true, deviceRetype: readHoursValue },
  { id: 'f4_bill', mode: 'ONLY_ON_DEVICE', deviceOnly: true, expectedInputs: ['text', 'image'], modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f4_bill.schema.json', deviceSalvage: true, deviceRetype: readBillValue },
  { id: 'f5_meter', mode: 'PREFER_ON_DEVICE', expectedInputs: ['text', 'image'], payloadKind: 'photo', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f5_meter.schema.json' },
  { id: 'f6_rates', mode: 'ONLY_IN_CLOUD', modelListKey: 'cloud_models_heavy', output: 'json', schemaId: 'ai/f6_rates.schema.json' },
  { id: 'f7_cuts', mode: 'PREFER_IN_CLOUD', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f7_cuts.schema.json' },
  { id: 'f8_note', mode: 'PREFER_IN_CLOUD', modelListKey: 'cloud_models_light', output: 'json', schemaId: 'ai/f8_note.schema.json' },
];

export const deviceMeter: FeatureSpec = {
  id: 'f5_meter_device',
  mode: 'ONLY_ON_DEVICE',
  deviceOnly: true,
  expectedInputs: ['text', 'image'],
  payloadKind: 'photo',
  modelListKey: 'cloud_models_light',
  output: 'json',
  schemaId: 'ai/f5_meter_device.schema.json',
};

export const modelTest: FeatureSpec = {
  id: 'model_test',
  mode: 'ONLY_ON_DEVICE',
  modelListKey: 'cloud_models_light',
  output: 'text',
};
