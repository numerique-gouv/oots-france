import { Controller } from "@hotwired/stimulus"

// Two ways of filling one form, a radio button for each: only the block of
// the one checked is shown, and the fields of the other are disabled, so that
// the browser neither checks nor sends them. Without JavaScript both blocks
// stay in sight, and the server reads the radio button checked.
export default class extends Controller {
  static targets = ["radio", "block"]

  connect() {
    this.show()
  }

  show() {
    const checked = this.radioTargets.find((radio) => radio.checked)
    if (!checked) return

    this.blockTargets.forEach((block) => {
      const shown = block.dataset.choice === checked.value
      block.hidden = !shown
      block.querySelectorAll("input, textarea, select").forEach((field) => { field.disabled = !shown })
    })
  }
}
