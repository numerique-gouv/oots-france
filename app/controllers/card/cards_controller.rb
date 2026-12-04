module Card
  # The page the loader frames: the card of one requirement of the procedure,
  # in the deployment's own country until the user picks another. Nothing is
  # asked of the directories but through the resolution of the contract, and
  # nothing is opened (RG15).
  #
  # Reloaded on exchanges the portal names (`echange`, RG20), the page cannot
  # read them yet — the call tokens are the portal's to seal, and reach the
  # frame by message —, so it renders a waiting the frame replaces through
  # `resume` once it holds them.
  class CardsController < BaseController
    EXCHANGE = /\A[\w-]+\z/

    def show
      return render(:unavailable) unless carried.framed?

      return if resumed.any?

      wording = wording_for(carried)
      return render(:unavailable) if wording.unavailable?

      @card = card_component(wording, carried:, zone: offered_zone(wording, carried:))
    end

    helper_method def resumed = @resumed ||= params[:echange].to_s.split.grep(EXCHANGE)

    # The card on the exchanges the portal followed.
    def resume
      return refuse_fragment unless carried.framed?

      card = resumed_card(followed_exchanges)
      card ? render_fragment(card) : refuse_fragment
    end
  end
end
