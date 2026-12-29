const writes = new Set(['create', 'join', 'post', 'rename', 'invite', 'publish', 'showcase', 'choose', 'laugh', 'report'])
const removals = new Set(['withdraw', 'erase', 'removeFlag', 'forget', 'unshare', 'revoke', 'leave', 'remove', 'close'])

export async function allowedAtEdge(limiter, action, credential, network) {
  const keys = [credential]
  if (writes.has(action)) keys.push('write:' + network)
  if (removals.has(action)) keys.push('delete:' + network)
  const limits = await Promise.all(keys.map(key => limiter.limit({ key }).catch(() => null)))
  return !limits.some(result => result?.success === false)
}
