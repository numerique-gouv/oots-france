import { Controller } from "@hotwired/stimulus"

// A client-side filter: the page renders everything the directory answered,
// and the field hides the entries that do not match what is typed.
//
// Server-side, the same would take a request and a reload per keystroke, where
// these listings hold a few dozen entries already loaded.
//
// The tally is rewritten from the forms the server rendered into `data-tally`:
// the plurals live in `config/locales/fr.yml` and `config/locales/en.yml` and
// nowhere else, `COUNT` standing there for the number and `PART` for the
// sentence of a part the tally also counts (`TallyHelper`).
//
// What is narrowed is named by CSS selector rather than by target: what is
// narrowed, what tallies it, what is said when nothing is left and the list
// that narrows beside the field are four parts of a page, and
// `SearchFieldComponent` says why it does not reach into them.

const flatten = (text) =>
  text.toLowerCase().normalize('NFD').replace(/\p{Diacritic}/gu, '')

// The words of an entry: anything that is neither letter nor digit separates,
// so a code in brackets — « (AT) » — is searched for as a word.
const words = (text) => flatten(text).split(/[^\p{L}\p{N}]+/u).filter(Boolean)

// Each term typed must begin a word of the entry. Searched anywhere in the
// text, the two letters of a country code would turn up in half the wordings —
// « AT » inside « certificat ».
const matches = (found, terms) =>
  terms.every((term) => found.some((word) => word.startsWith(term)))

// Nothing chosen keeps everything.
const chosen = (element, value) =>
  !value || (element.dataset.filterKeys || '').split(' ').includes(value)

// A box the reader ticked stays in sight whatever is typed: hidden, it would
// still be sent, and nothing on screen would say so.
const ticked = (element) => element.querySelector('input[type="checkbox"]:checked') !== null

const say = (forms, count) => (forms[count] || forms.other).replace('COUNT', count)

// An entry weighs what it holds — a providing country counts for its evidence
// types — and one for itself failing that.
const weight = (item) => Number(item.dataset.tallyWeight || 1)

export default class extends Controller {
  static values = { entries: String, tally: String, empty: String, choice: String }

  // `connect` and not `DOMContentLoaded`: two pages of the console fetch their
  // listing after they have loaded, and the field arrives with it.
  connect() {
    this.read()
    this.tally = this.hasTallyValue && document.querySelector(this.tallyValue)
    this.empty = this.hasEmptyValue && document.querySelector(this.emptyValue)
    this.forms = this.tally && JSON.parse(this.tally.dataset.tally)
    // A tally may also count, among what is shown, the entries whose
    // `data-filter-keys` name a key of its own, said inside its sentence.
    this.partForms = this.tally?.dataset.tallyPart && JSON.parse(this.tally.dataset.tallyPart)
    this.partFilter = this.tally?.dataset.tallyPartFilter
    // A list beside the field, which keeps the entries whose
    // `data-filter-keys` name what it chose: outside this element, so listened
    // to rather than declared as an action.
    this.choice = this.hasChoiceValue ? document.querySelector(this.choiceValue) : null
    this.applied = () => this.apply()
    this.choice?.addEventListener('change', this.applied)

    this.apply()
  }

  // The words of an entry are taken once, the rendered text no longer moving;
  // a page that takes entries out or puts some back asks for `refresh`. An
  // entry that also carries a button says which of its parts is searched by
  // `data-filter-text`, so that the button's text matches nothing.
  read() {
    this.items = Array.from(document.querySelectorAll(this.entriesValue))
      .map((element) => ({ element, words: words((element.querySelector('[data-filter-text]') || element).textContent) }))
  }

  refresh() {
    this.read()
    this.apply()
  }

  // Inside a form, Enter in a field sends it: here, that would publish what
  // the form holds while the reader was only searching.
  hold(event) {
    event.preventDefault()
  }

  disconnect() {
    this.choice?.removeEventListener('change', this.applied)
  }

  apply() {
    const terms = words(this.element.value)
    let counted = 0
    let entries = 0
    let part = 0

    this.items.forEach((item) => {
      const kept = ticked(item.element) || (matches(item.words, terms) && chosen(item.element, this.choice?.value))

      item.element.hidden = !kept
      if (!kept) return

      const weighed = weight(item.element)
      entries += 1
      counted += weighed
      if (this.partForms && chosen(item.element, this.partFilter)) part += weighed
    })

    if (this.tally) {
      const tally = say(this.forms, counted)
      this.tally.textContent = this.partForms ? tally.replace('PART', say(this.partForms, part)) : tally
    }
    // The empty state answers « is anything left on screen », which is not what
    // the tally counts: an entry can be shown and weigh nothing, a country
    // declaring it issues no evidence type being one. Keyed on the tally, the
    // page would say nothing matches under an entry the reader can see.
    if (this.empty) this.empty.hidden = entries > 0
  }
}
