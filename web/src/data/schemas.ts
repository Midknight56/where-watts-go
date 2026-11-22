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
