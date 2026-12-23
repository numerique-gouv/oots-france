module Card
  # It reads and never asks anew — chapter 4.4 §4.1.
  class StatesController < BaseController
    # One waiting card calls the route every `INTERVAL` of `card_request_controller.js`.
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
