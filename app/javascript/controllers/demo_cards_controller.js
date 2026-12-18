import { Controller } from "@hotwired/stimulus"

// Adds a card to the demonstration's documents page, and takes an added one
// off, without reloading it: a reload would rebuild the frame of every card
// there, each asking its exchanges again, where only one card changes.
//
// The form is sent as it is, with `fragment`, and the server answers with the
// header `Deferred-Fragment` (`Admin::Demo::CardsController`): with the added
// card, spliced under the others — its `oots-request-card` builds its own frame
// once in the page, the loader defining it as a custom element —, or with
// nothing when a card is taken off, the row of its requirement waiting in the
// list, hidden. A redirect — the catalogue out of reach, a card already there —
// is followed, and reloads the page when it leads back to it; any other answer,
// an error, sends the form again as it is, so that the page shows what the
// server says.
//
// From the click until the answer, what was clicked is shown at work: greyed,
// its button disabled and the region marked busy.

export default class extends Controller {
  static targets = ["cards", "section", "list"]
  static values = { none: String, field: String }

  send(event) {
    const form = event.target
    const card = form.closest('[id^="exigence-"]')
    const row = card ? this.rowOf(card) : form.closest('li')
    // A card taken off with no row to show again — the catalogue could not be
    // read when the page was — reloads the page, which says what it can.
    if (!row) return

    event.preventDefault()
    const pending = card || row
    this.wait(pending, form)

    const body = new FormData(form)
    body.append('fragment', '1')
    // Only a request that never reached the server is sent again by the form:
    // what this script throws afterwards is its own fault, said in the console,
    // and the page reloaded on what the server holds.
    fetch(form.action, { method: 'POST', body, headers: { 'Accept': 'text/html' } })
      .then((response) => this.receive(response, form, card, row), () => form.submit())
      .catch((error) => {
        console.error(error)
        window.location.reload()
      })
  }

  receive(response, form, card, row) {
    if (response.headers.get('Deferred-Fragment') === '1') {
      return response.text().then((html) => (card ? this.removed(card, row) : this.added(html, row)))
    }
    // A redirect followed by `fetch` loses its anchor: an add lands back on
    // its card.
    if (response.redirected) return this.follow(card ? response.url : `${response.url}#exigence-${row.dataset.requirement}`)

    return form.submit()
  }

  // The page's own address with an anchor is, to the browser, a move within
  // the page: `assign` loads nothing and the row stays greyed. `reload` alone
  // would drop the anchor, hence the `replaceState` before it.
  follow(url) {
    if (url.split('#')[0] !== window.location.href.split('#')[0]) return window.location.assign(url)

    window.history.replaceState(window.history.state, '', url)
    window.location.reload()
  }

  added(html, row) {
    this.cardsTarget.insertAdjacentHTML('beforeend', html)
    document.querySelector(this.noneValue)?.remove()
    this.carry(row, true)

    // The section stays open for the next one, the focus, which was on a
    // button now hidden, back in the field.
    if (!this.sectionTarget.hidden) this.field.focus({ preventScroll: true })
    this.cardsTarget.lastElementChild.scrollIntoView({ behavior: 'smooth', block: 'center' })
  }

  removed(card, row) {
    // The page with no card at all says so, which only the server words.
    if (this.cardsTarget.children.length === 1) return window.location.reload()

    card.remove()
    this.carry(row, false)

    // The focus, which was on the cross now gone, goes to the row that came
    // back, or to the heading of the section when it is folded.
    const button = row.querySelector('button')
    // A folded section is hidden by `visibility`, which the check ignores
    // unless asked.
    if (button.checkVisibility({ visibilityProperty: true })) {
      button.focus({ preventScroll: true })
    } else {
      this.sectionTarget.querySelector('[aria-expanded]').focus({ preventScroll: true })
    }
  }

  wait(element, form) {
    element.classList.add('pending-change')
    element.setAttribute('aria-busy', 'true')
    form.querySelector('button').disabled = true
  }

  // The row of a requirement whose card the page holds is hidden and left out
  // of what the field narrows; given back, it comes back where the server put
  // it, in alphabetical order. The field is emptied, as a load leaves it, and
  // reads the list again.
  carry(row, carried) {
    row.classList.remove('pending-change')
    row.removeAttribute('aria-busy')
    row.querySelector('button').disabled = false
    row.hidden = carried
    row.toggleAttribute('data-carried', carried)

    this.field.value = ''
    this.application.getControllerForElementAndIdentifier(this.field, 'filter').refresh()
    // No requirement left to add, no section, as the server renders the page.
    this.sectionTarget.hidden = this.listTarget.querySelector('li:not([data-carried])') === null
  }

  rowOf(card) {
    if (!this.hasListTarget) return null

    return this.listTarget.querySelector(`li[data-requirement="${card.id.replace('exigence-', '')}"]`)
  }

  get field() {
    return document.querySelector(this.fieldValue)
  }
}
