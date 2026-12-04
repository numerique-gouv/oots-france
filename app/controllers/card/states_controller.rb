module Card
  # What the zone of the card re-asks while it waits: the state of each
  # exchange it follows, under the call token the portal sealed for it (RG7).
  # It reads and never asks anew — chapter 4.4 §4.1.
  class StatesController < BaseController
    def create
      return refuse_fragment unless carried.framed?

      render_fragment followed_zone(followed_exchanges)
    end
  end
end
