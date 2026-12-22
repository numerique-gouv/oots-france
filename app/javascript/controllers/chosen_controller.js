import { Controller } from "@hotwired/stimulus"
import { say } from "controllers/tally"

// The boxes ticked in a list, as tags above it: whatever a filter hides, the
// reader sees what the form will send, and the cross of a tag unticks its box.
// How many are ticked is said to screen readers alone. The name of a cross is
// the server's, `NAME` standing for the box's label.
export default class extends Controller {
  static targets = ["chosen", "tags", "template", "count"]
  static values = { forms: Object, remove: String }

  connect() {
    this.render()
  }

  render() {
    const ticked = Array.from(this.element.querySelectorAll('input[type="checkbox"]:checked'))
    this.tagsTarget.replaceChildren(...ticked.map((box) => this.tag(box)))
    this.chosenTarget.hidden = ticked.length === 0
    this.countTarget.textContent = say(this.formsValue, ticked.length)
  }

  tag(box) {
    const item = this.templateTarget.content.firstElementChild.cloneNode(true)
    const button = item.querySelector("button")
    const label = this.element.querySelector(`label[for="${box.id}"]`)
    const name = label.textContent.trim()
    button.textContent = name
    if (label.lang) button.lang = label.lang
    button.setAttribute("aria-label", this.removeValue.replace("NAME", name))
    button.dataset.box = box.id
    return item
  }

  // The DSFR takes a `fr-tag--dismiss` out of the page on its own click, after
  // which no action of this controller would reach it: the click is caught
  // on its way down, and the tags are redrawn once the DSFR is done. The
  // focus then moves to the tag that takes the place of the one removed, or
  // back to the field above when none is left.
  remove(event) {
    const button = event.target.closest("button[data-box]")
    if (!button) return

    const index = Array.from(this.tagsTarget.querySelectorAll("button")).indexOf(button)
    document.getElementById(button.dataset.box).checked = false
    setTimeout(() => {
      this.render()
      const left = this.tagsTarget.querySelectorAll("button")
      const next = left[Math.min(index, left.length - 1)] || this.element.querySelector('input[type="search"]')
      next?.focus()
    })
  }
}
