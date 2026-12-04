import { Controller } from "@hotwired/stimulus"

// The form of the choice on the preview space. Once it has left, the button
// says so and takes no second click: the page the procedure answers with can
// take seconds to come. The DSFR's rule against a disabled submit button is
// about one disabled before the user acts. Without JavaScript the form leaves
// as it is, and the server ignores a second choice.
export default class extends Controller {
  static targets = ["submit", "status"]
  static values = { sending: String }

  connect() {
    this.label = this.submitTarget.value
  }

  // The button carries no name: disabling it leaves what the form sends
  // unchanged.
  sending() {
    this.submitTarget.disabled = true
    this.submitTarget.value = this.sendingValue
    this.statusTarget.textContent = this.sendingValue
  }

  // A page restored from the back-forward cache comes back as it was left.
  restore(event) {
    if (!event.persisted) return

    this.submitTarget.disabled = false
    this.submitTarget.value = this.label
    this.statusTarget.textContent = ""
  }
}
