module Card
  class CardsController < BaseController
    def show
      log_refused_default_country
      return if resumed.any?

      wording = wording_for(carried)
      return render_unavailable(:resolution_refused) if wording.unavailable?

      @card = card_component(wording, carried:, zone: offered_zone(wording, carried:))
    end

    helper_method def resumed = @resumed ||= params[:exchange].to_s.split.grep(Card::Request::EXCHANGE_ID)

    def resume
      card = resumed_card(followed_exchanges)
      card ? render_fragment(card) : refuse_fragment
    end

    private

    # Quoted and cut short: these values come from the query string of anyone.
    def log_refused_default_country
      return unless (country = carried.refused_default_country)

      Rails.logger.warn(LogLine.t('controllers.card.cards.unknown_country',
        procedure: carried.procedure_code.truncate(20).inspect, origin: carried.origin.truncate(200).inspect,
        country: country.truncate(20).inspect))
    end
  end
end
