// What OOTS-France answered instead of a state: `statut` is the HTTP status,
// `code` the stable name OOTS-France gives its refusal (`demande_inconnue`,
// `requeteur_inconnu`…), or `reponse_illisible` where the kit could not read
// the answer as a state.
export class ErreurOots extends Error {
  constructor(statut, code, message) {
    super(message ?? `OOTS-France a répondu ${statut}${code ? ` ${code}` : ''}`)
    this.name = 'ErreurOots'
    this.statut = statut
    this.code = code
  }
}

// The key set of OOTS-France could not be read: no fault of whoever sent what
// it was meant to verify.
export class ErreurJeuDeCles extends Error {
  constructor(message, options) {
    super(message, options)
    this.name = 'ErreurJeuDeCles'
  }
}
