export function waitMessageKey(online: boolean, hasUser: boolean) {
  if (!online) return 'wait.signal';
  return hasUser ? 'wait.cloud_pending' : 'wait.sign_in';
}
