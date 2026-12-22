// OOTS-France — the loader of the request card, version 1.2.0.
//
// Defines <oots-request-card>, which places in the portal's page a frame served
// by OOTS-France, where the card lives, and relays what the card says: its
// height, the tokens it needs from the portal's token route, the exchanges it
// follows and what became of them. No code of the card runs in the page, and no
// script of the page acts in the card in the user's place.
//
// Attributes: `procedure` and `token-route`, required; `requirement`, `lang`,
// `country` — the country the card opens on, which the user may change — and
// `exchange` — one exchange identifier, or several separated by a space —,
// optional. `country` reaches the card as `defaultCountry`: `country` is the
// user's own choice there, and a reload comes back to the portal's.
// `specification` — the line of the EDM the card asks in — and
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
// `oots:no-document` carries `status`, and `reason` beside an `unavailable`,
// which is said in the console too (OOTS-499 RG1, RG3). `oots:state` carries
// `awaitingUser` while the card shows the document awaiting the user's consent
// (OOTS-499 RG4).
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
  // What an `unavailable` ending means, said in the portal's console where its
  // integrator looks first: the cause, and what to correct.
  var ADVICE = {
    no_procedure: 'the element has no `procedure` attribute: give it the code of the procedure your registration carries.',
    page_outside_origin: 'the address of this page is not of its origin: the page cannot be one the user is brought back to.',
    resolution_refused: 'OOTS-France refused to resolve the procedure or the requirement: check the `procedure` and `requirement` attributes against your registration.',
    nothing_to_ask: 'the resolution offers nothing to ask in this country: nothing to correct, the content you placed in the element is shown instead.',
    not_ready: 'the card did not say it was ready within ' + READY_DEADLINE + ' ms: check that the Content-Security-Policy of the page allows a frame of ' + OOTS + ', and that OOTS-France can be reached.',
    token_route_failed: 'the token route gave no token: check that it answers 200 and `{ "token": … }` to the user\'s session.',
    request_refused: 'the requester contract refused the request, or could not be reached: if it refused it, check the token your route seals — its key, its claims, its lifetime.',
    exchange_unreadable: 'the state of the exchange could not be read: check the call token your route seals for it.',
    gave_up_waiting: 'the card stopped waiting for the answer; the exchange goes on, and its state can still be read.',
    preview_unconfirmed: 'the confirmation of the preview failed: check the beneficiary token your route seals.',
    preview_unpresentable: 'the preview space of the correspondent cannot be presented: nothing to correct on the portal.',
    exchange_failed: 'the exchange failed with no error code from the correspondent: OOTS-France could not complete it.',
    rate_limited: 'the card made too many calls: wait a minute before loading it again.',
    resume_failed: 'the card could not resume the exchanges the page named in `exchange`: check the call tokens your route seals for them.',
  }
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
      // Moved elsewhere in the page: the frame is there already, if any, and
      // what its removal took away comes back — the listener, and the deadline
      // of a card not yet ready.
      if (this.content) {
        if (!this.frame) return

        window.addEventListener('message', this.listener)
        if (!this.ready) this.awaitReady()
        return
      }

      this.statuses = {}
      this.awaiting = {}
      this.known = {}
      this.issue = null
      this.reason = null

      // The portal's own content, hidden until an ending without a document.
      this.content = document.createElement('div')
      this.content.hidden = true
      while (this.firstChild) this.content.appendChild(this.firstChild)

      // Nothing to frame: said at once, after the page's listeners are in place.
      if (!this.getAttribute('procedure')) {
        var element = this
        setTimeout(function () { element.withoutDocument('unavailable', 'no_procedure') }, 0)
        this.appendChild(this.content)
        return
      }

      var lang = language(this)
      var query = new URLSearchParams()
      query.set('procedure', this.getAttribute('procedure'))
      if (this.getAttribute('requirement')) query.set('requirement', this.getAttribute('requirement'))
      if (this.getAttribute('country')) query.set('defaultCountry', this.getAttribute('country'))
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
      this.unready = setTimeout(function () { element.withoutDocument('unavailable', 'not_ready') }, READY_DEADLINE)
    }

    // Taken out of the page: it stops listening, and a removed element does not
    // tell the portal its field came back.
    disconnectedCallback() {
      if (!this.frame) return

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
        this.reason = null
      }

      ;(Array.isArray(message.blocks) ? message.blocks : []).forEach(function (block) {
        var awaiting = block.awaitingUser === true
        if (!block.status || (element.statuses[block.exchange] === block.status && element.awaiting[block.exchange] === awaiting)) return

        var changed = element.statuses[block.exchange] !== block.status
        element.statuses[block.exchange] = block.status
        element.awaiting[block.exchange] = awaiting
        var detail = { exchange: block.exchange, status: block.status }
        if (awaiting) detail.awaitingUser = true
        element.emit('oots:state', detail)
        if (changed && block.status === 'delivered') {
          element.emit('oots:received', { exchange: block.exchange, conversation: block.conversation, format: block.format })
        }
      })

      var reason = message.reason || null
      if (message.issue && (message.issue !== this.issue || reason !== this.reason)) this.withoutDocument(message.issue, reason)
      this.issue = message.issue || null
      this.reason = message.issue ? reason : null
    }

    // The card in the placeholder's place, at the height it has just said: the
    // two are the size of the card at rest, so nothing below them moves.
    loaded() {
      if (!this.dataset.ootsState) return

      delete this.dataset.ootsState
      this.announcement.remove()
    }

    // An ending without a document: the portal's field comes back, under the
    // card. Its cause, for an `unavailable`, goes with it and to the console.
    withoutDocument(status, reason) {
      this.loaded()
      this.content.hidden = false

      var detail = { status: status }
      if (status === 'unavailable') {
        detail.reason = reason
        console.warn('oots-request-card: OOTS is unavailable (' + reason + '): ' + this.advice(reason))
      }
      this.emit('oots:no-document', detail)
    }

    advice(reason) {
      if (reason === 'origin_not_registered') {
        return 'no registration of the procedure ' + JSON.stringify(this.getAttribute('procedure')) + ' declares the origin ' +
          window.location.origin + ': declare it in the service provider space, or check the `procedure` attribute.'
      }
      return ADVICE[reason] || 'the card gave no cause.'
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
