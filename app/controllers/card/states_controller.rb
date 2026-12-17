module Card
  # What the zone of the card re-asks while it waits: the state of each
  # exchange it follows, under the call token the portal sealed for it (OOTS-351 RG7).
  # It reads and never asks anew — chapter 4.4 §4.1.
  class StatesController < BaseController
    # Its own count: one waiting card calls the route every `INTERVAL` of
    # `card_request_controller.js` (OOTS-426 RG20).
    STATE_LIMIT = 300

    def create
      render_fragment followed_zone(followed_exchanges)
    end

    private

    def throttle
      refuse_rate if calls_exceeded?('card-state', STATE_LIMIT)
    end
  end
end
