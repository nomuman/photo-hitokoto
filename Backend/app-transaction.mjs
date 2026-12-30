import { Buffer } from 'node:buffer'
import { createHash, createHmac } from 'node:crypto'

const bundle = 'jp.nomuman.photo-hitokoto'
const app = 6852779232
const appleRootG3 = '63343abfb89a6a03ebb57e9b3f5fa7be7c4f5c756f3017b3a8c488c3653e9179'
const environments = new Set(['Production', 'Sandbox'])

export function suspensionKey(transaction, secret) {
  const { appTransactionId, receiptType, appAppleId, bundleId, receiptCreationDate } = transaction
  if (bundleId !== bundle || !environments.has(receiptType) ||
      (receiptType === 'Production' && appAppleId !== app) ||
      (appAppleId && appAppleId !== app) ||
      typeof appTransactionId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(appTransactionId) || /^0+$/.test(appTransactionId) ||
      !Number.isFinite(receiptCreationDate) || receiptCreationDate <= 0 || receiptCreationDate > Date.now() + 300_000 ||
      typeof secret !== 'string' || !/^[0-9a-f]{64}$/.test(secret)) throw new Error('store')
  return createHmac('sha256', Buffer.from(secret, 'hex'))
    .update([bundle, receiptType, appTransactionId].join(':')).digest('base64url')
}

export async function verifyDownload(proof, secret) {
  if (typeof proof !== 'string' || proof.length > 16_384 || !/^[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]{86}$/.test(proof)) {
    throw new Error('store')
  }
  const [header, payload] = proof.split('.')
  const { alg, x5c, crit } = JSON.parse(Buffer.from(header, 'base64url'))
  if (alg !== 'ES256' || crit !== undefined || !Array.isArray(x5c) || x5c.length !== 3 ||
      !x5c.every(cert => typeof cert === 'string')) throw new Error('store')
  const root = Buffer.from(x5c[2], 'base64')
  if (createHash('sha256').update(root).digest('hex') !== appleRootG3) throw new Error('store')
  const { receiptType } = JSON.parse(Buffer.from(payload, 'base64url'))
  if (!environments.has(receiptType)) throw new Error('store')
  const { SignedDataVerifier } = await import('@apple/app-store-server-library/dist/jws_verification.js')
  const verifier = new SignedDataVerifier([root], false, receiptType, bundle, app)
  return suspensionKey(await verifier.verifyAndDecodeAppTransaction(proof), secret)
}
