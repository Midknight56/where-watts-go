import { createSchemaGuard, type JsonSchema } from '@kit';
import { joinWorkspaceSchemas } from '@shared/logic/domainTables';

const schemaFiles = import.meta.glob('../../../shared/schemas/**/*.json', { eager: true, import: 'default' }) as Record<string, JsonSchema>;

export function schemas(appFiles: Record<string, JsonSchema> = {}): Record<string, JsonSchema> {
  const files = Object.fromEntries(Object.entries(schemaFiles).map(([path, schema]) => [
    path.split('/shared/schemas/')[1]!, schema,
  ]));
  Object.assign(files, appFiles);
  files['workspace.schema.json'] = joinWorkspaceSchemas(files['workspace.schema.json']!, files['workspace_fields.schema.json']!);
  return files;
}

export const schemaGuard = createSchemaGuard(schemas());

export function isWorkspaceRecord(value: unknown): boolean {
  return schemaGuard.check('workspace.schema.json', value).ok;
}

export const domainCollections = {
  things: 'thing.schema.json',
  bills: 'bill.schema.json',
  readings: 'reading.schema.json',
  cards: 'card.schema.json',
} as const;

export type DomainCollection = keyof typeof domainCollections;

export function isDomainCollection(value: string | undefined): value is DomainCollection {
  return value !== undefined && Object.hasOwn(domainCollections, value);
}

export function validDomainRecord(collection: DomainCollection, id: string, value: Record<string, unknown>) {
  return value.id === id && !Object.hasOwn(value, 'photo_local_id')
    && (collection !== 'bills' || value.split === null)
    && schemaGuard.check(domainCollections[collection], value).ok;
}
