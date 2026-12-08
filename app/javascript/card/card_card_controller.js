import DemoCardController from "controllers/demo_card_controller"

// The card of the demonstration, whose questions are answered line by line
// but resolved together: the card holds no session, so the answers of every
// line travel with the answers of the one just given.
export default class extends DemoCardController {
  // What the card says of itself beside its classes — whether anything can
  // still be asked —, which the frame reports to the portal.
  splice(html, choice) {
    const card = new DOMParser().parseFromString(html, 'text/html').body.firstElementChild
    super.splice(html, choice)

    if (card?.dataset.cardIssue) this.element.dataset.cardIssue = card.dataset.cardIssue
    else delete this.element.dataset.cardIssue
  }

  formData(form) {
    const body = super.formData(form)
    if (form.dataset.demoCardTarget !== 'questions') return body

    this.element.querySelectorAll('form[data-demo-card-target~="questions"]').forEach((other) => {
      if (other === form) return

      for (const [name, value] of new FormData(other)) {
        if (name.startsWith('reponses[')) body.append(name, value)
      }
    })
    return body
  }
}
