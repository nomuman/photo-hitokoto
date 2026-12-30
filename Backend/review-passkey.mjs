import { verifyRegistrationResponse, verifyAuthenticationResponse } from '@simplewebauthn/server'
import { decodeAttestationObject, decodeClientDataJSON, isoBase64URL } from '@simplewebauthn/server/helpers'

export const reviewSite = 'https://photo-hitokoto.nomuman625.workers.dev'
const rpID = new URL(reviewSite).hostname
const random = () => isoBase64URL.fromBuffer(crypto.getRandomValues(new Uint8Array(32)))

export function promptFor(operation, key) {
  const prompt = { challenge: random(), operation }
  const options = { challenge: prompt.challenge, timeout: 90_000 }
  if (operation === 'enroll') {
    prompt.user = random()
    options.rp = { name: 'Photo Hitokoto', id: rpID }
    options.user = { id: prompt.user, name: 'Photo Hitokoto', displayName: 'Photo Hitokoto' }
    options.pubKeyCredParams = [{ type: 'public-key', alg: -7 }]
    options.authenticatorSelection = {
      authenticatorAttachment: 'platform', residentKey: 'required', requireResidentKey: true, userVerification: 'required'
    }
    options.attestation = 'none'
  } else {
    options.rpId = rpID
    options.userVerification = 'required'
    options.allowCredentials = [{ type: 'public-key', id: key.id, transports: ['internal'] }]
  }
  return { prompt, options }
}

export async function verifyPasskey({ prompt, key }, response) {
  if (response?.type !== 'public-key' || !response.id || response.id !== response.rawId) return
  const client = decodeClientDataJSON(response.response.clientDataJSON)
  if (client.crossOrigin || client.topOrigin || client.origin !== reviewSite) return
  const common = {
    response, expectedChallenge: prompt.challenge, expectedOrigin: reviewSite,
    expectedRPID: rpID, requireUserVerification: true, requireUserPresence: true
  }
  if (prompt.operation === 'enroll') {
    const bytes = isoBase64URL.toBuffer(response.response.attestationObject)
    if (decodeAttestationObject(bytes).get('fmt') !== 'none') return
    const { verified, registrationInfo } = await verifyRegistrationResponse({ ...common, supportedAlgorithmIDs: [-7] })
    if (!verified || !registrationInfo?.userVerified || registrationInfo.credential.id !== response.id) return
    const { id, publicKey, counter } = registrationInfo.credential
    return { id, publicKey: isoBase64URL.fromBuffer(publicKey), counter, user: prompt.user, opened: false }
  }
  if (response.id !== key.id || (response.response.userHandle != null && response.response.userHandle !== key.user)) return
  const { verified, authenticationInfo } = await verifyAuthenticationResponse({
    ...common, credential: { id: key.id, publicKey: isoBase64URL.toBuffer(key.publicKey), counter: key.counter }
  })
  if (!verified || !authenticationInfo?.userVerified) return
  return { ...key, counter: authenticationInfo.newCounter, opened: true }
}
