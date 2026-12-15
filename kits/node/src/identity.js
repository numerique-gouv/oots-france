// FranceConnect+ attests two levels, by `acr`; the contract wants the level in
// the vocabulary of the TDD. Chapter 4.5.1 §3.6 makes the Evidence Requester
// answerable for the level written in the request matching the authentication
// actually performed, so any other `acr` is refused rather than defaulted.
const LEVELS = new Map([['eidas2', 'Substantial'], ['eidas3', 'High']])

const REQUIRED = ['family_name', 'given_name', 'birthdate']
const OPTIONAL = ['gender', 'birthplace']

// A session the kit cannot seal a token from. `status` is what the token
// route answers: a level FranceConnect+ did not attest is the user's
// situation, the rest is a fault of the integration its log must show.
export class SealingRefusal extends Error {
  constructor(status, code, message) {
    super(message)
    this.name = 'SealingRefusal'
    this.status = status
    this.code = code
  }
}

// The claims of the beneficiary token, translated from what FranceConnect+
// returns in its ID Token and UserInfo. `gender` passes as FranceConnect+
// writes it (`male`, `female`, `unspecified`), which is what the contract reads.
export function beneficiaryClaims(identity, reference) {
  requireReference(reference)
  if (!identity || typeof identity !== 'object') {
    throw new SealingRefusal(500, 'missing_identity', "La session ne donne pas l'identité FranceConnect+ de l'usager")
  }

  const levelOfAssurance = LEVELS.get(identity.acr)
  if (!levelOfAssurance) {
    throw new SealingRefusal(403, 'level_not_attested',
      `FranceConnect+ n'a attesté aucun niveau eIDAS que le contrat accepte (acr : ${identity.acr ?? 'absent'})`)
  }

  const missing = REQUIRED.filter((claim) => typeof identity[claim] !== 'string' || identity[claim] === '')
  if (missing.length > 0) {
    throw new SealingRefusal(500, 'incomplete_identity', `L'identité FranceConnect+ ne porte pas ${missing.join(', ')}`)
  }
  const malformed = OPTIONAL.filter((claim) => identity[claim] != null && typeof identity[claim] !== 'string')
  if (malformed.length > 0) {
    throw new SealingRefusal(500, 'incomplete_identity', `L'identité FranceConnect+ porte ${malformed.join(', ')} hors d'une chaîne`)
  }

  return {
    levelOfAssurance,
    familyName: identity.family_name,
    givenName: identity.given_name,
    dateOfBirth: identity.birthdate,
    gender: optional(identity.gender),
    placeOfBirth: optional(identity.birthplace),
    reference,
  }
}

// A blank optional claim is an absent one: the contract refuses a blank
// `gender` or `placeOfBirth` outright, where it accepts their absence.
function optional(value) {
  return typeof value === 'string' && value.trim() !== '' ? value : undefined
}

// The form the contract admits, outside of which it refuses the token.
const REFERENCE = /^[\x20-\x7E]{1,128}$/

// The token route compares it with the exchange's before sealing a call token,
// so a session without one could never be told apart from another.
export function requireReference(reference) {
  if (reference === undefined || reference === null || reference === '') {
    throw new SealingRefusal(500, 'missing_reference', 'La session ne donne aucune référence de dossier')
  }
  if (typeof reference === 'string' && REFERENCE.test(reference)) return

  throw new SealingRefusal(500, 'invalid_reference',
    'La référence de dossier doit être une chaîne de 1 à 128 caractères ASCII imprimables')
}
