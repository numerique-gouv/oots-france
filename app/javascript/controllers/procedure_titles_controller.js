import { Controller } from "@hotwired/stimulus"

// The form of a procedure: choosing a code writes into each title field the
// title the `Procedures` list gives it in that language, as long as the field
// is empty or still holds what the list gave the code chosen before. Anything
// else in it was typed by the administrator, and stays.
//
// Under a field it fills, a hint says where the title comes from, until the
// administrator types into that field. The sentence is the server's, `CODE`
// standing where the code goes.

// An `<input>` drops the line breaks the list's French titles carry, so both
// sides are compared with their spaces collapsed.
const squish = (text) => (text || "").replace(/\s+/g, " ").trim()

export default class extends Controller {
  static targets = ["title"]
  static values = { titles: Object, code: String }

  choose(event) {
    const previous = this.titlesValue[this.codeValue] || {}
    const code = event.detail.value
    const next = this.titlesValue[code] || {}

    this.titleTargets.forEach((field) => {
      const lang = field.dataset.lang
      const replaceable = field.value.trim() === "" || (previous[lang] && squish(field.value) === squish(previous[lang]))
      if (!replaceable) return

      field.value = next[lang] || ""
      this.hint(field, next[lang] && code)
    })
    this.codeValue = code
  }

  typed(event) {
    if (this.titleTargets.includes(event.target)) this.hint(event.target)
  }

  hint(field, code) {
    const hint = field.closest(".fr-input-group")?.querySelector("[data-filled-hint]")
    if (!hint) return

    hint.hidden = !code
    if (code) hint.textContent = hint.dataset.filledHint.replace("CODE", code)
  }
}
