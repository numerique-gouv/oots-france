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
// the application is submitted or the visitor signs out. Each portal keeps it
// under a key of its own, `storageKey`: their lists of professions differ.
const RETURN_PARAMETER = "oots_exchange"

export default class extends Controller {
  static targets = ["upload", "card", "slot", "kept"]
  static values = { storageKey: String }

  connect() {
    if (new URL(window.location.href).searchParams.has(RETURN_PARAMETER)) {
      this.restore()
      // The page opens on the card, the part that changed.
      this.slotTarget.scrollIntoView({ block: "start" })
    }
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
    sessionStorage.setItem(this.storageKeyValue, JSON.stringify(values))
  }

  forget() {
    sessionStorage.removeItem(this.storageKeyValue)
  }

  // Only into a field left empty: what the server rendered comes first.
  restore() {
    let values
    try {
      values = JSON.parse(sessionStorage.getItem(this.storageKeyValue) || "{}")
    } catch {
      return
    }

    this.keptTargets.forEach((field) => {
      if (!field.value && values[field.name]) field.value = values[field.name]
    })
  }
}
