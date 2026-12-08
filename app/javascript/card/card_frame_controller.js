import { Controller } from "@hotwired/stimulus"

// The bridge between the card's page and the loader in the portal's page,
// which it talks to by messages restricted to the origin the loader named —
// the page checked that origin against the registrations of the procedure —,
// and receives from that window and that origin alone.
//
// What it sends: that the card is ready, its height at each change (OOTS-351 RG32),
// what the card follows and what became of it (OOTS-351 RG29, RG36, RG42), and the
// tokens it asks for (OOTS-351 RG6, RG7). What it receives: those tokens, or nothing
// where the portal's route gave none (OOTS-351 RG8).
//
// It writes no word: everything it reports is read off the attributes the
// server rendered.

// How long a token is waited for before the gesture goes on without it.
const TOKEN_DEADLINE = 15000

const BLOCK = '[data-demo-request-block]'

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
    this.resizing = new ResizeObserver(() => this.post({ type: 'oots:hauteur', hauteur: this.height(content) }))
    this.resizing.observe(content)
    this.watching = new MutationObserver(() => this.report())
    this.watching.observe(this.element, { subtree: true, childList: true, attributes: true,
      attributeFilter: ['data-state', 'data-status', 'data-issue', 'data-exchange', 'data-card-issue'] })

    this.post({ type: 'oots:pret' })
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
      this.post(exchange ? { type: 'oots:jeton', id, echange: exchange } : { type: 'oots:jeton', id })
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
    if (message.type === 'oots:jeton') this.settle(message.id, typeof message.jeton === 'string' ? message.jeton : null)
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
      tokens.forEach(([exchange, token]) => body.set(`jetons[${exchange}]`, token))

      return fetch(this.resumeUrlValue, { method: 'POST', body, headers: { 'Accept': 'text/html' } })
    }).then((response) => {
      if (response.headers.get('Deferred-Fragment') !== '1') throw new Error(`card-frame: resume answered ${response.status}`)

      return response.text().then((html) => { this.resumedTarget.outerHTML = html })
    }).catch((error) => {
      console.error(error)
      this.resumedTarget.hidden = true
      this.resumeFailureTarget.hidden = false
      this.resumeFailureTarget.dataset.cardIssue = 'indisponible'
    })
  }

  // What the card follows and what became of it, said whenever it changes.
  report() {
    const blocks = [...this.element.querySelectorAll(BLOCK)]
    const followed = blocks.filter((block) => block.dataset.exchange)
    const issues = blocks.map((block) => block.dataset.issue).filter(Boolean)
    const state = {
      echanges: followed.map((block) => block.dataset.exchange),
      blocs: followed.map((block) => ({ echange: block.dataset.exchange, statut: block.dataset.status || null,
        conversation: block.dataset.conversation || null, format: block.dataset.format || null })),
      issue: this.element.querySelector('[data-card-issue]:not([hidden])')?.dataset.cardIssue || issues.at(-1) || null,
    }
    const said = JSON.stringify(state)
    if (said === this.said) return

    this.said = said
    this.post({ type: 'oots:etat', ...state })
  }

  post(message) {
    if (window.parent !== window && this.originValue) window.parent.postMessage(message, this.originValue)
  }
}
