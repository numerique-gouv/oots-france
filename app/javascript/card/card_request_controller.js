import DemoRequestController from "controllers/demo_request_controller"

const BLOCK = '[data-demo-request-block]'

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

  // The link to a document France holds (OOTS-394 RG4): the route asks a call
  // token a link cannot carry, so the document is fetched under the one the
  // frame obtains for the block's exchange, and shown as it arrived (RG6).
  //
  // The window is opened in the gesture itself, before the token is waited
  // for: opened after, the browser's popup blocker refuses it. Where the route
  // no longer hands the document over — its term passed meanwhile —, the
  // window closes and the zone is read again, which renders it without a link.
  open(event) {
    event.preventDefault()
    const opened = window.open('', '_blank')
    if (opened) opened.opener = null

    this.held(event.currentTarget, (address) => {
      if (opened) opened.location = address
      else window.open(address, '_blank', 'noopener')
    }, () => opened?.close())
  }

  // The same document, saved under the name the link carries in `download`:
  // a PDF viewer opened on a `blob:` address names the file after that address,
  // never after what the document is.
  download(event) {
    event.preventDefault()
    const link = event.currentTarget

    this.held(link, (address) => {
      const saved = document.createElement('a')
      saved.href = address
      saved.download = link.getAttribute('download')
      saved.click()
      setTimeout(() => URL.revokeObjectURL(address), 60000)
    })
  }

  held(link, show, abandon = () => {}) {
    const exchange = link.closest(BLOCK).dataset.exchange

    this.frame.token(exchange)
      .then((token) => {
        if (!token) throw new Error('card: no call token for the document')

        return fetch(link.href, { headers: { 'Authorization': `Bearer ${token}` } })
      })
      .then((response) => {
        if (!response.ok) throw new Error(`card: the document route answered ${response.status}`)

        return response.blob()
      })
      .then((blob) => show(URL.createObjectURL(blob)))
      .catch((error) => {
        console.error(error)
        abandon()
        this.ask(this.urlValue)
      })
  }

  // The exchanges the zone follows, in its order.
  exchanges() {
    return exchangesOf(this.element)
  }
}

function exchangesOf(root) {
  return [...root.querySelectorAll(`${BLOCK}[data-exchange]`)].map((block) => block.dataset.exchange)
}
