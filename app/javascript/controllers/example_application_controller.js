import { Controller } from "@hotwired/stimulus"

// The form of the example procedure (OOTS-408).
//
// Choosing how to provide the diploma shows the file field or places the
// request card, without reloading the page; choosing to upload takes the card
// off the page (RG18).
//
// The loader keeps the address of the page as it was when the card was placed,
// before the visitor typed anything, and brings them back to it from the
// preview space: what they typed is kept in the tab's `sessionStorage` and put
// back when the address carries `oots_exchange` (RG22). What the server
// rendered is kept too, so that a form refused by the server and left for the
// card comes back filled. It never leaves the browser, and is forgotten when
// the application is submitted or the visitor signs out.
const STORAGE_KEY = "oots-example-application"
const RETURN_PARAMETER = "oots_exchange"

export default class extends Controller {
  static targets = ["upload", "card", "slot", "kept"]

  connect() {
    if (new URL(window.location.href).searchParams.has(RETURN_PARAMETER)) this.restore()
    this.keep()
  }

  choose(event) {
    const upload = event.target.value === "upload"
    const file = this.uploadTarget.querySelector("input")

    this.uploadTarget.hidden = !upload
    file.disabled = !upload
    file.required = upload

    if (upload) {
      this.slotTarget.replaceChildren()
    } else if (!this.slotTarget.querySelector("oots-request-card")) {
      this.slotTarget.replaceChildren(this.cardTarget.content.cloneNode(true))
    }
  }

  keep() {
    const values = Object.fromEntries(this.keptTargets.map((field) => [field.name, field.value]))
    sessionStorage.setItem(STORAGE_KEY, JSON.stringify(values))
  }

  forget() {
    sessionStorage.removeItem(STORAGE_KEY)
  }

  // Only into a field left empty: what the server rendered comes first.
  restore() {
    let values
    try {
      values = JSON.parse(sessionStorage.getItem(STORAGE_KEY) || "{}")
    } catch {
      return
    }

    this.keptTargets.forEach((field) => {
      if (!field.value && values[field.name]) field.value = values[field.name]
    })
  }
}
