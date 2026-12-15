module Card
  # The page the loader frames: the card of one requirement of the procedure,
  # in the deployment's own country until the user picks another. Nothing is
  # asked of the directories but through the resolution of the contract, and
  # nothing is opened (OOTS-351 RG15).
  #
  # Reloaded on exchanges the portal names (`exchange`, OOTS-351 RG20), the page cannot
  # read them yet — the call tokens are the portal's to seal, and reach the
  # frame by message —, so it renders a waiting the frame replaces through
  # `resume` once it holds them.
  class CardsController < BaseController
    before_action :throttle_resolutions

    def show
      return if resumed.any?

      wording = wording_for(carried)
      return render(:unavailable) if wording.unavailable?

      @card = card_component(wording, carried:, zone: offered_zone(wording, carried:))
    end

    helper_method def resumed = @resumed ||= params[:exchange].to_s.split.grep(Card::Request::EXCHANGE_ID)

    # The card on the exchanges the portal followed.
    def resume
      card = resumed_card(followed_exchanges)
      card ? render_fragment(card) : refuse_fragment
    end
  end
end
