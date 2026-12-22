import { Controller } from "@hotwired/stimulus"

// The bridge between the card's page and the loader in the portal's page,
// which it talks to by messages restricted to the origin the loader named —
// the page checked that origin against the registrations of the procedure —,
// and receives from that window and that origin alone.
//
// What it sends: that the card is ready, its height at each change (OOTS-351 RG32),
// what the card follows and what became of it (OOTS-351 RG29, RG36, RG42), why
// an ending is `unavailable` and which exchange awaits the user's consent
// (OOTS-499 RG1, RG4), and the tokens it asks for (OOTS-351 RG6, RG7). What it
// receives: those tokens, or nothing where the portal's route gave none
// (OOTS-351 RG8).
//
// It writes no word: everything it reports is read off the attributes the
// server rendered.

// How long a token is waited for before the gesture goes on without it.
const TOKEN_DEADLINE = 15000

const BLOCK = '[data-card-request-block]'

// The state of a block whose document awaits the user's consent on the
// preview space, which `CardRequestComponent#state` writes.
const AWAITING_USER = 'preview'

export default class extends Controller {
  static targets = ["resumed", "resumeFailure"]
  static values = { origin: String, carried: Object, resumeUrl: String, confirmUrl: String }

  connect() {
    this.waiting = new Map()
    this.asked = 0
    this.receive = this.receive.bind(this)
    window.addEventListener('message', this.receive)

    // The content and not the body: the DSFR stretches the body over the
    // frame, whose height is what is being set.
    const content = this.element.querySelector('main')
    this.resizing = new ResizeObserver(() => this.post({ type: 'oots:height', height: this.height(content) }))
    this.resizing.observe(content)
    this.watching = new MutationObserver(() => this.report())
    this.watching.observe(this.element, { subtree: true, childList: true, attributes: true,
      attributeFilter: ['data-state', 'data-status', 'data-issue', 'data-reason', 'data-exchange', 'data-card-issue',
        'data-card-reason'] })

    this.post({ type: 'oots:ready' })
    this.report()
    if (this.hasResumedTarget) this.resume()
  }

  disconnect() {
    window.removeEventListener('message', this.receive)
    this.resizing.disconnect()
    this.watching.disconnect()
  }

  height(content) {
    return Math.ceil(content.getBoundingClientRect().bottom + parseFloat(getComputedStyle(this.element).paddingBottom))
  }

  // A beneficiary token without an exchange, a call token with one.
  token(exchange) {
    this.asked += 1
    const id = this.asked

    return new Promise((resolve) => {
      const timer = setTimeout(() => {
        console.warn(`card-frame: no token from the portal within ${TOKEN_DEADLINE} ms`)
        this.settle(id, null)
      }, TOKEN_DEADLINE)
      this.waiting.set(id, (token) => { clearTimeout(timer); resolve(token) })
      this.post(exchange ? { type: 'oots:token', id, exchange } : { type: 'oots:token', id })
    })
  }

  // `[exchange, token]` for each exchange, the token empty where the portal
  // gave none: the card then says it could not read that exchange.
  callTokens(exchanges) {
    return Promise.all(exchanges.map((exchange) => this.token(exchange).then((token) => [exchange, token || ''])))
  }

  // What every request of the card carries.
  carriedForm() {
    const body = new FormData()
    Object.entries(this.carriedValue).forEach(([name, value]) => body.set(name, value))
    return body
  }

  receive(event) {
    if (event.source !== window.parent || event.origin !== this.originValue) return

    const message = event.data || {}
    if (message.type === 'oots:token') this.settle(message.id, typeof message.token === 'string' ? message.token : null)
  }

  settle(id, token) {
    const resolve = this.waiting.get(id)
    if (!resolve) return

    this.waiting.delete(id)
    resolve(token)
  }

  // The card on the exchanges the portal named, once their call tokens are in
  // hand.
  resume() {
    const exchanges = this.resumedTarget.dataset.exchanges.split(' ').filter(Boolean)

    this.callTokens(exchanges).then((tokens) => {
      const body = this.carriedForm()
      tokens.forEach(([exchange, token]) => body.set(`tokens[${exchange}]`, token))

      return fetch(this.resumeUrlValue, { method: 'POST', body, headers: { 'Accept': 'text/html' } })
    }).then((response) => {
      if (response.headers.get('Deferred-Fragment') !== '1') throw new Error(`card-frame: resume answered ${response.status}`)

      return response.text().then((html) => { this.resumedTarget.outerHTML = html })
    }).catch((error) => {
      console.error(error)
      this.resumedTarget.hidden = true
      this.resumeFailureTarget.hidden = false
      this.resumeFailureTarget.dataset.cardReason = 'resume_failed'
      this.resumeFailureTarget.dataset.cardIssue = 'unavailable'
    })
  }

  // What the card follows and what became of it, said whenever it changes.
  // The ending is the card's own where it shows one, the last block's
  // otherwise, and its reason goes with it.
  report() {
    const blocks = [...this.element.querySelectorAll(BLOCK)]
    const followed = blocks.filter((block) => block.dataset.exchange)
    const ending = this.element.querySelector('[data-card-issue]:not([hidden])')
    const ended = blocks.filter((block) => block.dataset.issue).at(-1)
    const state = {
      exchanges: followed.map((block) => block.dataset.exchange),
      blocks: followed.map((block) => ({ exchange: block.dataset.exchange, status: block.dataset.status || null,
        conversation: block.dataset.conversation || null, format: block.dataset.format || null,
        ...(block.dataset.state === AWAITING_USER ? { awaitingUser: true } : {}) })),
      issue: ending?.dataset.cardIssue || ended?.dataset.issue || null,
      reason: (ending ? ending.dataset.cardReason : ended?.dataset.reason) || null,
    }
    const said = JSON.stringify(state)
    if (said === this.said) return

    this.said = said
    this.post({ type: 'oots:state', ...state })
  }

  // An origin that is no origin — anyone writes the query string of a page
  // framed by any origin — makes `postMessage` throw: the card then says
  // nothing, as it would to a page of another origin.
  post(message) {
    if (window.parent === window || !this.originValue) return

    try {
      window.parent.postMessage(message, this.originValue)
    } catch (error) {
      console.warn(`card-frame: cannot speak to ${this.originValue}:`, error)
    }
  }
}
