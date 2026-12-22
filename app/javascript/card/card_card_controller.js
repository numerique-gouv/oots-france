import { Controller } from "@hotwired/stimulus"

// The two choices the request card offers: the member state it
// resolves its requirement in, and — where that country publishes several —
// the combination of evidence types it asks for. And the answers each line of
// the card gives to the questions the Data Service Directory asks before it can
// name that line's provider, which go out together as soon as the last of them
// is given, and replace only what that line's resolution says and the zone.
// Choosing in either list sends the choice at once, and the server answers the
// card resolved on it: only what that choice changes is replaced — the country,
// everything under the list of countries; the combination, the foot of the card
// with its lines and its buttons. Neither list
// is replaced by its own answer, so it keeps the focus, and the change is
// announced by a region that is never replaced either: a content update, not the
// change of context RGAA 7.4 forbids a choice in a list to cause by itself.
// Until the last answer awaited has arrived, what it will replace is hidden
// behind the waiting the server rendered, the buttons with it: their forms
// carry the choice made before, and a click would ask for what the card no
// longer names.
//
// The server decides everything the card says, and nothing here writes a word.

// What each replaced part of the card says, read out once it has arrived.
const ANNOUNCED = '[data-card-card-announced]'

// The state the DSFR gives a list whose group carries an error text.
const ERROR = 'fr-select-group--error'

// The state the DSFR gives a list that takes no choice.
const DISABLED = 'fr-select-group--disabled'

// The two lists a card may offer.
const LISTS = ['country', 'combination']

// What the answer to each choice replaces.
const REPLACED = { country: ['top', 'foot'], combination: ['foot'] }

// What the arriving card must still offer for its answer to be spliced in: a
// card that no longer does follows a request made meanwhile, in another tab.
const OFFERED = { country: 'countrySelect', combination: 'combinationSelect' }

// A question of the Data Service Directory.
const QUESTION = '[data-card-card-question]'

// How long a choice waits for its answer, in milliseconds: the directories
// are asked two or three times over for one card.
const DEADLINE = 30000

// One line of the foot, an evidence type of the combination, by its UUID.
const LINE = 'data-card-card-line'

const WAITING = '[data-card-card-waiting]'

export default class extends Controller {
  static targets = ["top", "foot", "status", "request", "updating",
    "countrySelect", "countryGroup", "countryFailure",
    "combinationSelect", "combinationGroup", "combinationFailure"]

  waiting = 0
  masked = new Set()

  // What each list stands on, which it returns to when a choice gets no
  // answer: the card still names what it named there. A card following a
  // request renders neither list.
  countrySelectTargetConnected(select) {
    this.chosen = { ...this.chosen, country: select.value }
  }

  combinationSelectTargetConnected(select) {
    this.chosen = { ...this.chosen, combination: select.value }
  }

  // Sent as the form was built — the CSRF token and the `_method` are in it —
  // so that what leaves is what a submission would have sent. What a failure
  // said is no longer what is happening, so it goes before anything is asked.
  choose({ params: { list } }) {
    const form = this.select(list).form

    this.recover()

    // Only a request that never reached the server fails here: `fetch` rejects
    // on no status of its own, so this is the network itself and not an answer.
    // An error in handling an answer that did arrive is not an outage.
    this.send(form, list)
  }

  // Nothing leaves while a question of the line is unanswered — chapter 3.1.4
  // §4.4.3.3: « For each EvidenceProviderClassification of the DSD:ERR:0005 a
  // separate answer must be provided by the user » —: the next answer given
  // sends them all. A field left by its Enter key has already said so by its
  // `change`, so the submission that key also causes sends nothing more.
  answer(event) {
    if (event.type === 'submit') return event.preventDefault()

    const form = event.target.closest('form')
    if (![...form.querySelectorAll(QUESTION)].every(answered)) return

    this.recover()

    this.send(form, form)
  }

  // One choice after another, each sent once the answer to the one before has
  // been spliced in: the server writes the card whole at each choice, from
  // what it read of the one before, and two answers sent at once — one line's
  // questions and another's — would each write the card without the other.
  // `FormData` is read now, so that what leaves is what was chosen at this
  // moment.
  //
  // Each with a deadline counted from its own departure, so that one the
  // directories never answer fails as the network does rather than holding
  // every choice after it.
  send(form, choice) {
    const body = this.formData(form)
    this.wait(choice)

    const sent = (this.sent ?? 0) + 1
    this.sent = sent
    if (typeof choice === 'string') this.lastSent = { ...this.lastSent, [choice]: sent }

    this.queue = (this.queue ?? Promise.resolve())
      .then(() => {
        this.answering = sent
        // The answers of a line the foot no longer holds: a choice made since
        // replaced it, and what they would resolve is no longer on screen.
        if (typeof choice !== 'string' && !choice.isConnected) throw new Error('card-card: line replaced before its answers left')
      })
      .then(() => fetch(new Request(form.action, { method: 'POST', body, headers: { 'Accept': 'text/html' }, signal: AbortSignal.timeout(DEADLINE) }))
        .then((response) => this.receive(response, choice), () => this.fail(choice)))
      // An answer that arrived and could not be spliced in leaves the card half
      // written: the page says it whole again, and the console keeps why. The
      // queue goes on from there.
      .catch((error) => {
        console.error(error)
        this.reload()
      })
      .finally(() => this.settle())
  }

  // What the answer will replace, hidden rather than emptied: what is hidden
  // can be neither clicked nor focused, and a choice that gets no answer has
  // nothing to restore — the hidden content is the last answer that arrived.
  wait(choice) {
    this.waiting += 1

    const resolution = typeof choice === 'string' ? null : choice.closest(`[${LINE}]`).querySelector('[data-card-card-target~="resolution"]')
    const [parts, anchor] = resolution
      ? [[resolution, this.requestTarget], resolution]
      : [REPLACED[choice].map((name) => this.part(name)), this.footTarget]
    parts.forEach((part) => {
      part.hidden = true
      this.masked.add(part)
    })

    if (!anchor.previousElementSibling?.matches(WAITING)) {
      anchor.before(this.updatingTarget.content.cloneNode(true))
    }
    this.announce(this.updatingTarget.content.querySelectorAll(WAITING))
  }

  // Shown again once no answer is awaited any more, whatever became of it —
  // but not while the page reloads: until it unloads, the buttons shown again
  // would still ask for the choice made before.
  settle() {
    this.waiting -= 1
    if (this.waiting > 0 || this.reloading) return

    this.element.querySelectorAll(WAITING).forEach((waiting) => waiting.remove())
    this.masked.forEach((part) => { if (part.isConnected) part.hidden = false })
    this.masked.clear()
  }

  // An answer followed by another choice still on its way is written under
  // the waiting and not announced: the region keeps saying the card is being
  // updated, which is what the user sees.
  announceLast(parts) {
    if (this.waiting === 1) this.announce(parts)
  }

  reload() {
    this.reloading = true
    window.location.reload()
  }

  // What a choice sends: the form as it was built. The questions of a line are
  // answered line by line but resolved together: the card holds no session, so
  // the answers of every line travel with the answers of the one just given.
  formData(form) {
    const body = new FormData(form)
    if (form.dataset.cardCardTarget !== 'questions') return body

    this.element.querySelectorAll('form[data-card-card-target~="questions"]').forEach((other) => {
      if (other === form) return

      for (const [name, value] of new FormData(other)) {
        if (name.startsWith('answers[')) body.append(name, value)
      }
    })
    return body
  }

  // Only what this application wrote for this address is spliced into the card,
  // and only a header it sets itself can say so. A `5xx` without it — the
  // directories out of reach, an error of the server, a proxy with nothing
  // behind it — is the card's to say. Anything else is the page's: a session
  // gone redirects to the login page, a form token refused answers `422`, and
  // reloading is what shows either.
  //
  // `choice` is the list chosen in, or the form of a line's questions.
  receive(response, choice) {
    if (response.redirected) return this.reload()

    if (response.headers.get('Deferred-Fragment') !== '1') {
      return response.status >= 500 ? this.fail(choice) : this.reload()
    }

    // A body cut short is the network again, and only that.
    return response.text().then((html) => this.splice(html, choice), () => this.fail(choice))
  }

  // What the card says of itself beside its classes — whether anything can
  // still be asked — goes in whatever is replaced, and the frame reports it to
  // the portal.
  splice(html, choice) {
    const card = new DOMParser().parseFromString(html, 'text/html').body.firstElementChild
    this.spliceCard(card, choice)

    ;['cardReason', 'cardIssue'].forEach((name) => {
      if (card?.dataset[name]) this.element.dataset[name] = card.dataset[name]
      else delete this.element.dataset[name]
    })
  }

  spliceCard(card, choice) {
    if (typeof choice !== 'string') return this.spliceLine(card, choice)

    const names = REPLACED[choice]
    const arriving = names.map((name) => card?.querySelector(`[data-card-card-target~="${name}"]`))
    const offered = card?.querySelector(`[data-card-card-target~="${OFFERED[choice]}"]`)

    // A card that no longer offers the choice follows a request made meanwhile,
    // in another tab: the page says that better than a list left dangling.
    if (!offered || arriving.includes(null)) {
      return this.reload()
    }

    this.element.className = card.className
    names.forEach((name, index) => { this.part(name).innerHTML = arriving[index].innerHTML })

    // The prompt is offered only until a combination is chosen, and the list is
    // not replaced: it goes here, the server rendering the list without it.
    if (choice === 'combination') this.combinationSelectTarget.querySelector('option[value=""]')?.remove()

    // What the arriving card names, not what the list shows: a choice made
    // while this answer travelled is not answered by it.
    this.chosen = { ...this.chosen, [choice]: offered.value }
    this.announceLast(names.flatMap((name) => [...this.part(name).querySelectorAll(ANNOUNCED)]))
  }

  // The answer to a line's questions: the resolution of that line, and the
  // zone, which appears once every line names its provider. The questions stay
  // as they are, with the focus and what was typed.
  spliceLine(card, form) {
    const line = form.closest(`[${LINE}]`)
    const selector = `[${LINE}="${line.getAttribute(LINE)}"]`
    const arrivingLine = card?.querySelector(selector)
    const resolution = arrivingLine?.querySelector('[data-card-card-target~="resolution"]')
    const request = card?.querySelector('[data-card-card-target~="request"]')

    if (!arrivingLine?.querySelector('[data-card-card-target~="questions"]') || !resolution || !request) {
      return this.reload()
    }

    this.element.className = card.className
    line.querySelector('[data-card-card-target~="resolution"]').innerHTML = resolution.innerHTML
    this.requestTarget.innerHTML = request.innerHTML

    form.querySelectorAll('select option[value=""]').forEach((prompt) => prompt.remove())

    this.announceLast([...line.querySelectorAll(ANNOUNCED), ...this.requestTarget.querySelectorAll(ANNOUNCED)])
  }

  // The list back on what the card stands on, and the sentence the server
  // rendered shown beside it, in the error state the DSFR gives the group and
  // announced by the region the card already has. For a line's questions, the
  // sentence under them.
  fail(choice) {
    if (typeof choice !== 'string') {
      const failure = choice.querySelector('[data-card-card-target~="answerFailure"]')
      failure.hidden = false
      return this.announce([failure])
    }

    // A later choice is on its way, and says more than this one.
    if (this.lastSent?.[choice] !== this.answering) return

    const select = this.select(choice)
    const failure = this.failure(choice)

    select.value = this.chosen[choice]
    failure.hidden = false
    this.group(choice).classList.add(ERROR)
    select.setAttribute('aria-describedby', failure.id)
    this.announce([failure])
  }

  // A card rendered while a request holds it offers no list, and has nothing
  // to hold. What a failed choice said is no longer what is happening once a
  // request holds the card.
  hold({ detail: { held } }) {
    const lists = LISTS.filter((list) => this.hasList(list))
    if (!lists.length) return

    if (held) this.recover()

    for (const list of lists) {
      this.select(list).disabled = held
      this.group(list).classList.toggle(DISABLED, held)
    }
  }

  recover() {
    this.element.querySelectorAll('[data-card-card-target~="answerFailure"]').forEach((failure) => { failure.hidden = true })

    for (const list of LISTS) {
      if (!this.hasList(list)) continue

      this.failure(list).hidden = true
      this.group(list).classList.remove(ERROR)
      this.select(list).removeAttribute('aria-describedby')
    }
    this.statusTarget.textContent = ''
  }

  announce(parts) {
    this.statusTarget.textContent = [...parts]
      .map((part) => part.textContent.replace(/\s+/g, ' ').trim())
      .join(' ')
  }

  hasList(list) { return this[`has${capitalised(list)}SelectTarget`] }

  select(list) { return this[`${list}SelectTarget`] }

  group(list) { return this[`${list}GroupTarget`] }

  failure(list) { return this[`${list}FailureTarget`] }

  part(name) { return this[`${name}Target`] }
}

function capitalised(word) { return word.charAt(0).toUpperCase() + word.slice(1) }

// A list on something other than its prompt, a radio button checked, a field
// holding more than blanks.
function answered(question) {
  const fields = [...question.querySelectorAll('select, input')]
  if (fields.some((field) => field.type === 'radio')) return fields.some((field) => field.checked)

  return fields.every((field) => field.value.trim() !== '')
}

