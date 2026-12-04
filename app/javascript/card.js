// The page of the request card. The demonstration's controllers run under
// their own names — the templates of the card are the demonstration's —, the
// card's variants in their place, beside the bridge with the portal's page.
import { Application } from "@hotwired/stimulus"
import CardCardController from "card/card_card_controller"
import CardRequestController from "card/card_request_controller"
import CardFrameController from "card/card_frame_controller"

const application = Application.start()
application.register("demo-card", CardCardController)
application.register("demo-request", CardRequestController)
application.register("card-frame", CardFrameController)
