// OOTS-France — the loader of the request card, version 1.0.0.
//
// Defines <oots-justificatif>, which places in the portal's page a frame served
// by OOTS-France, where the card lives, and relays what the card says: its
// height, the tokens it needs from the portal's token route, the exchanges it
// follows and what became of them. No code of the card runs in the page, and no
// script of the page acts in the card in the user's place.
//
// Attributes: `demarche` and `jeton`, required; `exigence`, `lang` and
// `echange` — one exchange identifier, or several separated by a space —,
// optional.
//
// The portal's own content — its file field — is hidden from the first paint,
// by `chargeur.css` until this script defines the element, then by the element
// itself, and shown only at an ending without a document: what `oots:sans-
// document` reports, and a card that never says it is ready.
//
// This file never changes: a portal pins it by its digest. A change is a new
// version, served at its own address.
(function () {
  'use strict'

  if (!window.customElements || window.customElements.get('oots-justificatif')) return

  var OOTS = new URL(document.currentScript.src).origin
  var CARD = OOTS + '/carte/v1/'
  var RETURN_PARAMETERS = ['oots_echange', 'echange', 'conversation']
  // How long the card may take to say it is ready before the frame is held
  // refused — a page of an origin the registration does not declare, a
  // deployment out of reach — and the portal's field shown.
  var READY_DEADLINE = 10000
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

  class OotsJustificatif extends HTMLElement {
    connectedCallback() {
      if (this.frame) return

      this.statuses = {}
      this.known = {}
      this.issue = null

      // The portal's own content, hidden until an ending without a document.
      this.content = document.createElement('div')
      this.content.hidden = true
      while (this.firstChild) this.content.appendChild(this.firstChild)

      var lang = language(this)
      var query = new URLSearchParams()
      query.set('demarche', this.getAttribute('demarche') || '')
      if (this.getAttribute('exigence')) query.set('exigence', this.getAttribute('exigence'))
      if (this.getAttribute('echange')) query.set('echange', this.getAttribute('echange'))
      query.set('lang', lang)
      query.set('origine', window.location.origin)
      query.set('page', returnPage())

      this.frame = document.createElement('iframe')
      this.frame.src = CARD + '?' + query.toString()
      this.frame.title = TITLES[lang]
      this.frame.style.cssText = 'display:block;width:100%;height:0;border:0;overflow:hidden'
      this.frame.setAttribute('scrolling', 'no')

      this.appendChild(this.frame)
      this.appendChild(this.content)

      this.listener = this.receive.bind(this)
      window.addEventListener('message', this.listener)
      this.unready = setTimeout(this.withoutDocument.bind(this, 'indisponible'), READY_DEADLINE)
    }

    disconnectedCallback() {
      window.removeEventListener('message', this.listener)
    }

    receive(event) {
      if (event.source !== this.frame.contentWindow || event.origin !== OOTS) return

      var message = event.data || {}
      if (message.type === 'oots:pret') clearTimeout(this.unready)
      if (message.type === 'oots:hauteur') this.frame.style.height = Math.max(0, Number(message.hauteur) || 0) + 'px'
      if (message.type === 'oots:jeton') this.token(message.id, message.echange)
      if (message.type === 'oots:etat') this.follow(message)
    }

    // The portal's token route, with the page's cookies: `{}` for a beneficiary
    // token, `{ "echange": … }` for a call token. Anything but `200` and a
    // token is no token, and the card says OOTS unavailable.
    token(id, exchange) {
      var frame = this.frame
      fetch(this.getAttribute('jeton'), {
        method: 'POST', credentials: 'same-origin',
        headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        body: JSON.stringify(exchange ? { echange: exchange } : {}),
      })
        .then(function (response) { return response.status === 200 ? response.json() : null })
        .then(function (body) { return body && typeof body.jeton === 'string' ? body.jeton : null })
        .catch(function () { return null })
        .then(function (token) { frame.contentWindow.postMessage({ type: 'oots:jeton', id: id, jeton: token }, OOTS) })
    }

    follow(message) {
      var element = this
      var exchanges = Array.isArray(message.echanges) ? message.echanges : []
      var left = exchanges.some(function (exchange) { return !element.known[exchange] })

      exchanges.forEach(function (exchange) { element.known[exchange] = true })
      this.field(exchanges)

      // A request left: the portal's field goes until its next ending without
      // a document.
      if (left) {
        this.content.hidden = true
        this.issue = null
      }

      ;(Array.isArray(message.blocs) ? message.blocs : []).forEach(function (block) {
        var before = element.statuses[block.echange]
        if (!block.statut || before === block.statut) return

        element.statuses[block.echange] = block.statut
        element.emit('oots:etat', { echange: block.echange, statut: block.statut })
        if (block.statut === 'delivered') {
          element.emit('oots:recu', { echange: block.echange, conversation: block.conversation, format: block.format })
        }
      })

      if (message.issue && message.issue !== this.issue) this.withoutDocument(message.issue)
      this.issue = message.issue || null
    }

    // An ending without a document: the portal's field comes back, under the
    // card.
    withoutDocument(status) {
      this.content.hidden = false
      this.emit('oots:sans-document', { statut: status })
    }

    // `oots_echange` in the form around the element, once a request is made.
    field(exchanges) {
      var input = this.querySelector('input[name="oots_echange"]')
      if (!exchanges.length) {
        if (input) input.remove()
        return
      }

      if (!input) {
        input = document.createElement('input')
        input.type = 'hidden'
        input.name = 'oots_echange'
        this.insertBefore(input, this.content)
      }
      input.value = exchanges.join(' ')
    }

    emit(name, detail) {
      this.dispatchEvent(new CustomEvent(name, { detail: detail, bubbles: true }))
    }
  }

  window.customElements.define('oots-justificatif', OotsJustificatif)
})()
