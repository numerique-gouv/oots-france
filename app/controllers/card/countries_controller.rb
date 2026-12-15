module Card
  # The member state the card resolves its requirement in, as the user picks
  # it — step 16 of chapter 1 §10.1. Asks the resolution only, and answers with
  # the card alone, which `card_card_controller.js` splices in around the list
  # the user is still on (RGAA 7.4). The combination and the answers are the
  # country's, so choosing another undoes them.
  class CountriesController < BaseController
    before_action :throttle_resolutions

    def update
      return refuse_fragment unless offered_country?(carried.country_code)

      answer_with_card carried.with(evidence_type_list: nil, answers: nil)
    end
  end
end
