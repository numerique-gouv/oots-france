// FranceConnect+ attests two levels, by `acr`; the contract wants the level in
// the vocabulary of the TDD. Chapter 4.5.1 §3.6 makes the Evidence Requester
// answerable for the level written in the request matching the authentication
// actually performed, so any other `acr` is refused rather than defaulted.
const NIVEAUX = new Map([['eidas2', 'Substantial'], ['eidas3', 'High']])

const OBLIGATOIRES = ['family_name', 'given_name', 'birthdate']
const FACULTATIFS = ['gender', 'birthplace']

// A session the kit cannot seal a token from. `statut` is what the token
// route answers: a level FranceConnect+ did not attest is the user's
// situation, the rest is a fault of the integration its log must show.
export class RefusDeScellement extends Error {
  constructor(statut, code, message) {
    super(message)
    this.name = 'RefusDeScellement'
    this.statut = statut
    this.code = code
  }
}

// The claims of the beneficiary token, translated from what FranceConnect+
// returns in its ID Token and UserInfo. `gender` passes as FranceConnect+
// writes it (`male`, `female`, `unspecified`), which is what the contract reads.
export function claimsDuBeneficiaire(identite, reference) {
  exigerReference(reference)
  if (!identite || typeof identite !== 'object') {
    throw new RefusDeScellement(500, 'identite_manquante', "La session ne donne pas l'identité FranceConnect+ de l'usager")
  }

  const niveauGarantie = NIVEAUX.get(identite.acr)
  if (!niveauGarantie) {
    throw new RefusDeScellement(403, 'niveau_non_atteste',
      `FranceConnect+ n'a attesté aucun niveau eIDAS que le contrat accepte (acr : ${identite.acr ?? 'absent'})`)
  }

  const manquants = OBLIGATOIRES.filter((claim) => typeof identite[claim] !== 'string' || identite[claim] === '')
  if (manquants.length > 0) {
    throw new RefusDeScellement(500, 'identite_incomplete', `L'identité FranceConnect+ ne porte pas ${manquants.join(', ')}`)
  }
  const malFormes = FACULTATIFS.filter((claim) => identite[claim] != null && typeof identite[claim] !== 'string')
  if (malFormes.length > 0) {
    throw new RefusDeScellement(500, 'identite_incomplete', `L'identité FranceConnect+ porte ${malFormes.join(', ')} hors d'une chaîne`)
  }

  return {
    niveauGarantie,
    nomUsage: identite.family_name,
    prenom: identite.given_name,
    dateNaissance: identite.birthdate,
    sexe: facultatif(identite.gender),
    lieuNaissance: facultatif(identite.birthplace),
    reference,
  }
}

// A blank optional claim is an absent one: the contract refuses a blank
// `sexe` or `lieuNaissance` outright, where it accepts their absence.
function facultatif(valeur) {
  return typeof valeur === 'string' && valeur.trim() !== '' ? valeur : undefined
}

// The form the contract admits, outside of which it refuses the token.
const REFERENCE = /^[\x20-\x7E]{1,128}$/

// The token route compares it with the exchange's before sealing a call token,
// so a session without one could never be told apart from another.
export function exigerReference(reference) {
  if (reference === undefined || reference === null || reference === '') {
    throw new RefusDeScellement(500, 'reference_manquante', 'La session ne donne aucune référence de dossier')
  }
  if (typeof reference === 'string' && REFERENCE.test(reference)) return

  throw new RefusDeScellement(500, 'reference_invalide',
    'La référence de dossier doit être une chaîne de 1 à 128 caractères ASCII imprimables')
}
