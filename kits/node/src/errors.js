// What OOTS-France answered instead of a state: `status` is the HTTP status,
// `code` the stable name OOTS-France gives its refusal (`unknown_exchange`,
// `unknown_requester`…), or `unreadable_response` where the kit could not read
// the answer as a state.
export class OotsError extends Error {
  constructor(status, code, message) {
    super(message ?? `OOTS-France a répondu ${status}${code ? ` ${code}` : ''}`)
    this.name = 'OotsError'
    this.status = status
    this.code = code
  }
}

// The key set of OOTS-France could not be read: no fault of whoever sent what
// it was meant to verify.
export class KeySetError extends Error {
  constructor(message, options) {
    super(message, options)
    this.name = 'KeySetError'
  }
}
