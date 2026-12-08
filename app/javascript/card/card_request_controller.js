import DemoRequestController from "controllers/demo_request_controller"

// The zone of the demonstration, whose every request carries what the portal
// sealed for it: the click a beneficiary token, every reading a call token per
// exchange the zone follows, each obtained by the frame from the portal's
// token route. Without a beneficiary token the click still leaves, and the
// card's page answers that OOTS is unavailable without asking the contract.
//
// A reading that finds a preview awaiting confirmation confirms it at once,
// under a beneficiary token of its own: the confirmation is the second round
// trip of the same exchange (chapter 4.9 §2 step 12), and the departure page
// stands on its answer.
export default class extends DemoRequestController {
  connect() {
    this.confirmed = new Set()
    super.connect()
    this.confirmAwaited(this.element)
  }

  get frame() {
    return this.application.getControllerForElementAndIdentifier(document.body, 'card-frame')
  }

  ask(url, options = {}, flags = {}) {
    const frame = this.frame
    const body = options.body || frame.carriedForm()
    const beneficiary = flags.click ? frame.token() : Promise.resolve(null)

    return Promise.all([beneficiary, frame.callTokens(this.exchanges())]).then(([token, callTokens]) => {
      if (token) body.set('jeton', token)
      callTokens.forEach(([exchange, callToken]) => body.set(`jetons[${exchange}]`, callToken))

      return super.ask(url, { method: 'POST', body }, flags)
    })
  }

  // A zone naming other exchanges than the one on screen is news even when it
  // says the same states: the waiting a click put on screen names none, and
  // the frame asks the call tokens of the exchanges the zone names.
  splice(html) {
    const arriving = new DOMParser().parseFromString(html, 'text/html').body
    if (this.body && exchangesOf(arriving).join(' ') !== this.exchanges().join(' ')) delete this.body.dataset.outcome

    super.splice(html)
    this.confirmAwaited(arriving)
  }

  confirmAwaited(root) {
    root.querySelectorAll('[data-confirm]').forEach((block) => this.confirm(block.dataset.confirm))
  }

  confirm(exchange) {
    if (this.confirmed.has(exchange)) return
    this.confirmed.add(exchange)

    const body = this.frame.carriedForm()
    body.set('echange', exchange)

    clearTimeout(this.timer)
    this.clicks += 1
    this.clicking = true
    this.offerButtons(false)
    this.ask(this.frame.confirmUrlValue, { method: 'POST', body }, { click: true })
  }

  // The exchanges the zone follows, in its order.
  exchanges() {
    return exchangesOf(this.element)
  }
}

function exchangesOf(root) {
  return [...root.querySelectorAll('[data-demo-request-block][data-exchange]')].map((block) => block.dataset.exchange)
}
