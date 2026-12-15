// The page of the request card: its controllers, beside the bridge with the
// portal's page.
import { Application } from "@hotwired/stimulus"
import CardCardController from "card/card_card_controller"
import CardRequestController from "card/card_request_controller"
import CardFrameController from "card/card_frame_controller"

const application = Application.start()
application.register("card-card", CardCardController)
application.register("card-request", CardRequestController)
application.register("card-frame", CardFrameController)
