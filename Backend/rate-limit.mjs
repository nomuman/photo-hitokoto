const writes = new Set(['publish', 'showcase', 'laugh', 'report'])
const removals = new Set(['withdraw', 'erase', 'removeFlag', 'removeName', 'forget'])

export async function allowedAtEdge(limiter, action, credential, network) {
  const keys = [credential]
  if (writes.has(action)) keys.push('write:' + network)
  if (removals.has(action)) keys.push('delete:' + network)
  const limits = await Promise.all(keys.map(key => limiter.limit({ key }).catch(() => null)))
  return !limits.some(result => result?.success === false)
}
