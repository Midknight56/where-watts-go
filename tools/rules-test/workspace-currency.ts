// The saved shell payloads predate the currency field. Use a sample currency for replay.
export function withWorkspaceCurrency<T extends { kind: string; data?: object }>(write: T) {
  if (write.kind !== 'workspace' || !write.data) return write;
  return { ...write, data: { currency: 'USD', ...write.data } };
}
