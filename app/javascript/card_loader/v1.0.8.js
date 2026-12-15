// OOTS-France — the loader of the request card, version 1.0.8.
//
// Defines <oots-request-card>, which places in the portal's page a frame served
// by OOTS-France, where the card lives, and relays what the card says: its
// height, the tokens it needs from the portal's token route, the exchanges it
// follows and what became of them. No code of the card runs in the page, and no
// script of the page acts in the card in the user's place.
//
// Attributes: `procedure` and `token-route`, required; `requirement`, `lang`
// and `exchange` — one exchange identifier, or several separated by a space —,
// optional. `specification` — the line of the EDM the card asks in — and
// `requirement-outside-procedure` — present, the requirement is asked whether or not
// the Evidence Broker ties it to the procedure — are the demonstration's, and
// described to no service provider.
//
// Until the card is ready, the element shows a placeholder shaped like it,
// which `loader.css` draws and this script announces to screen readers.
//
// The portal's own content — its file field — is hidden from the first paint,
// by `loader.css` until this script defines the element, then by the element
// itself, and shown only at an ending without a document: what `oots:no-document`
// reports, and a card that never says it is ready.
//
// This file never changes: a portal pins it by its digest. A change is a new
// version, served at its own address.
(function () {
  'use strict'

  if (!window.customElements || window.customElements.get('oots-request-card')) return

  var OOTS = new URL(document.currentScript.src).origin
  var CARD = OOTS + '/card/v1/'
  var RETURN_PARAMETERS = ['oots_exchange', 'exchange', 'conversation']
  // How long the card may take to say it is ready before the frame is held
  // refused — a page of an origin the registration does not declare, a
  // deployment out of reach — and the portal's field shown.
  var READY_DEADLINE = 10000
  var WAITING = { fr: 'Chargement de la demande du document…', en: 'Loading the document request…' }
  var TITLES = { fr: 'Demander le document à une administration européenne', en: 'Request the document from a European administration' }

  function language(element) {
    var asked = (element.getAttribute('lang') || '').toLowerCase()
    if (asked === 'en' || asked === 'fr') return asked

    return (document.documentElement.lang || '').toLowerCase().indexOf('en') === 0 ? 'en' : 'fr'
  }

  // The page the user is brought back to, without what a previous return
  // added to it.
  function returnPage() {
    var page = new URL(window.location.href)
    RETURN_PARAMETERS.forEach(function (name) { page.searchParams.delete(name) })
    page.hash = ''
    return page.toString()
  }

  class OotsRequestCard extends HTMLElement {
    connectedCallback() {
      // Moved elsewhere in the page: the frame is there already, and what its
      // removal took away comes back — the listener, and the deadline of a card
      // not yet ready.
      if (this.frame) {
        window.addEventListener('message', this.listener)
        if (!this.ready) this.awaitReady()
        return
      }

      this.statuses = {}
      this.known = {}
      this.issue = null

      // The portal's own content, hidden until an ending without a document.
      this.content = document.createElement('div')
      this.content.hidden = true
      while (this.firstChild) this.content.appendChild(this.firstChild)

      var lang = language(this)
      var query = new URLSearchParams()
      query.set('procedure', this.getAttribute('procedure') || '')
      if (this.getAttribute('requirement')) query.set('requirement', this.getAttribute('requirement'))
      if (this.getAttribute('exchange')) query.set('exchange', this.getAttribute('exchange'))
      if (this.getAttribute('specification')) query.set('specification', this.getAttribute('specification'))
      if (this.hasAttribute('requirement-outside-procedure')) query.set('requirementOutsideProcedure', '1')
      query.set('lang', lang)
      query.set('origin', window.location.origin)
      query.set('page', returnPage())

      this.frame = document.createElement('iframe')
      this.frame.src = CARD + '?' + query.toString()
      this.frame.title = TITLES[lang]
      this.frame.style.cssText = 'display:block;width:100%;height:0;border:0;overflow:hidden'
      this.frame.setAttribute('scrolling', 'no')

      // The placeholder, until the card has its height.
      this.dataset.ootsState = 'loading'
      this.announcement = document.createElement('p')
      this.announcement.className = 'oots-request-card-announcement'
      this.announcement.setAttribute('role', 'status')
      // Written once the region is in the page: a live region announces what
      // changes in it, not what it held when it arrived.
      var announcement = this.announcement
      setTimeout(function () { announcement.textContent = WAITING[lang] }, 100)

      this.appendChild(this.announcement)
      this.appendChild(this.frame)
      this.appendChild(this.content)

      this.listener = this.receive.bind(this)
      window.addEventListener('message', this.listener)
      this.awaitReady()
    }

    // Said in the portal's console too: a frame its own policy or the browser
    // refused, or a card out of reach, leaves no other trace on its side.
    awaitReady() {
      var element = this
      this.unready = setTimeout(function () {
        console.warn('oots-request-card: the card did not say it was ready within ' + READY_DEADLINE + ' ms')
        element.withoutDocument('unavailable')
      }, READY_DEADLINE)
    }

    // Taken out of the page: it stops listening, and a removed element does not
    // tell the portal its field came back.
    disconnectedCallback() {
      window.removeEventListener('message', this.listener)
      clearTimeout(this.unready)
    }

    receive(event) {
      if (event.source !== this.frame.contentWindow || event.origin !== OOTS) return

      var message = event.data || {}
      if (message.type === 'oots:ready') {
        this.ready = true
        clearTimeout(this.unready)
      }
      if (message.type === 'oots:height') {
        this.frame.style.height = Math.max(0, Number(message.height) || 0) + 'px'
        this.loaded()
      }
      if (message.type === 'oots:token') this.token(message.id, message.exchange)
      if (message.type === 'oots:state') this.follow(message)
    }

    // The portal's token route, with the page's cookies: `{}` for a beneficiary
    // token, `{ "exchange": … }` for a call token. Anything but `200` and a
    // token is no token, and the card says OOTS unavailable.
    token(id, exchange) {
      var frame = this.frame
      fetch(this.getAttribute('token-route'), {
        method: 'POST', credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        body: JSON.stringify(exchange ? { exchange: exchange } : {}),
      })
        .then(function (response) {
          if (response.status === 200) return response.json()
          throw new Error('the token route answered ' + response.status)
        })
        .then(function (body) {
          if (body && typeof body.token === 'string') return body.token
          throw new Error('the token route answered no `token`')
        })
        // Said in the portal's console, where its integrator looks first: the
        // card itself can only say that OOTS is unavailable.
        .catch(function (error) {
          console.warn('oots-request-card:', error.message)
          return null
        })
        .then(function (token) { frame.contentWindow.postMessage({ type: 'oots:token', id: id, token: token }, OOTS) })
    }

    follow(message) {
      var element = this
      var exchanges = Array.isArray(message.exchanges) ? message.exchanges : []
      var left = exchanges.some(function (exchange) { return !element.known[exchange] })

      exchanges.forEach(function (exchange) { element.known[exchange] = true })
      this.field(exchanges)

      // A request left: the portal's field goes until its next ending without
      // a document.
      if (left) {
        this.content.hidden = true
        this.issue = null
      }

      ;(Array.isArray(message.blocks) ? message.blocks : []).forEach(function (block) {
        var before = element.statuses[block.exchange]
        if (!block.status || before === block.status) return

        element.statuses[block.exchange] = block.status
        element.emit('oots:state', { exchange: block.exchange, status: block.status })
        if (block.status === 'delivered') {
          element.emit('oots:received', { exchange: block.exchange, conversation: block.conversation, format: block.format })
        }
      })

      if (message.issue && message.issue !== this.issue) this.withoutDocument(message.issue)
      this.issue = message.issue || null
    }

    // The card in the placeholder's place, at the height it has just said: the
    // two are the size of the card at rest, so nothing below them moves.
    loaded() {
      if (!this.dataset.ootsState) return

      delete this.dataset.ootsState
      this.announcement.remove()
    }

    // An ending without a document: the portal's field comes back, under the
    // card.
    withoutDocument(status) {
      this.loaded()
      this.content.hidden = false
      this.emit('oots:no-document', { status: status })
    }

    // `oots_exchange` in the form around the element, once a request is made.
    field(exchanges) {
      var input = this.querySelector('input[name="oots_exchange"]')
      if (!exchanges.length) {
        if (input) input.remove()
        return
      }

      if (!input) {
        input = document.createElement('input')
        input.type = 'hidden'
        input.name = 'oots_exchange'
        this.insertBefore(input, this.content)
      }
      input.value = exchanges.join(' ')
    }

    emit(name, detail) {
      this.dispatchEvent(new CustomEvent(name, { detail: detail, bubbles: true }))
    }
  }

  window.customElements.define('oots-request-card', OotsRequestCard)
})()
