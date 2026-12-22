import { Controller } from "@hotwired/stimulus"
import { words, matches } from "controllers/words"

// The field of `ComboboxComponent`: typing narrows the list as the console's
// search fields do, the arrows move through what is left, Enter or a click
// chooses, Escape closes. What is chosen goes into the hidden field the form
// sends; the text typed is never sent. A change of that value is announced as
// `combobox:change`, the value in its detail, an emptied field included.
export default class extends Controller {
  static targets = ["input", "value", "panel", "option", "empty"]

  connect() {
    this.items = this.optionTargets.map((element) => {
      // An option showing its code beside its name says, in `data-label`, the
      // one text the two make.
      const name = element.dataset.label ?? element.textContent.trim()
      return { element, name, words: words(name) }
    })
  }

  open() {
    this.panelTarget.hidden = false
    this.inputTarget.setAttribute("aria-expanded", "true")
  }

  close() {
    this.panelTarget.hidden = true
    this.inputTarget.setAttribute("aria-expanded", "false")
    this.activate(null)
  }

  // The button shows the whole list, whatever was typed.
  toggle() {
    if (!this.panelTarget.hidden) return this.close()

    this.showAll()
    this.open()
    this.inputTarget.focus()
  }

  filter() {
    const terms = words(this.inputTarget.value)
    this.show((item) => matches(item.words, terms))
    this.open()
  }

  navigate(event) {
    switch (event.key) {
      case "ArrowDown":
      case "ArrowUp":
        event.preventDefault()
        this.open()
        this.move(event.key === "ArrowDown" ? 1 : -1)
        break
      case "Enter": {
        // Inside a form, Enter would send it while the reader is choosing.
        event.preventDefault()
        const item = this.active ? this.itemOf(this.active) : this.typed()
        if (item) this.pick(item)
        break
      }
      case "Escape":
        if (this.panelTarget.hidden) return
        event.preventDefault()
        this.close()
        break
    }
  }

  // A press on the list would otherwise blur the field and close the list
  // before the click lands.
  hold(event) {
    event.preventDefault()
  }

  choose(event) {
    this.pick(this.itemOf(event.currentTarget))
  }

  // Leaving the field chooses what its text designates, or puts back the
  // name of what is chosen, or chooses nothing if the field was emptied: the
  // text never says one thing while the form sends another.
  leave() {
    const typed = this.typed()
    if (typed) return this.pick(typed)

    if (this.inputTarget.value.trim() === "") this.assign("")
    this.settle(this.items.find((item) => item.element.dataset.value === this.valueTarget.value))
  }

  pick(item) {
    this.assign(item.element.dataset.value)
    this.settle(item)
  }

  assign(value) {
    if (this.valueTarget.value === value) return

    this.valueTarget.value = value
    this.dispatch("change", { detail: { value } })
  }

  settle(chosen) {
    this.inputTarget.value = chosen ? chosen.name : ""
    this.select(chosen)
    this.showAll()
    this.close()
  }

  // The option the text designates: the one whose name it is, or the only
  // one left by the filter.
  typed() {
    const text = this.inputTarget.value.trim().toLowerCase()
    if (text === "") return null

    const named = this.items.find((item) => item.name.toLowerCase() === text)
    if (named) return named

    const visible = this.items.filter((item) => !item.element.hidden)
    return visible.length === 1 ? visible[0] : null
  }

  select(chosen) {
    this.items.forEach((item) => item.element.setAttribute("aria-selected", String(item === chosen)))
  }

  showAll() {
    this.show(() => true)
  }

  show(kept) {
    let shown = 0
    this.items.forEach((item) => {
      item.element.hidden = !kept(item)
      if (!item.element.hidden) shown += 1
    })
    this.emptyTarget.hidden = shown > 0
    if (this.active?.hidden) this.activate(null)
  }

  move(step) {
    const visible = this.items.filter((item) => !item.element.hidden).map((item) => item.element)
    if (visible.length === 0) return

    const index = visible.indexOf(this.active)
    if (index === -1) return this.activate(step > 0 ? visible[0] : visible.at(-1))

    this.activate(visible[(index + step + visible.length) % visible.length])
  }

  activate(element) {
    this.active?.classList.remove("is-active")
    this.active = element
    if (element) {
      element.classList.add("is-active")
      element.scrollIntoView({ block: "nearest" })
      this.inputTarget.setAttribute("aria-activedescendant", element.id)
    } else {
      this.inputTarget.removeAttribute("aria-activedescendant")
    }
  }

  itemOf(element) {
    return this.items.find((item) => item.element === element)
  }
}
