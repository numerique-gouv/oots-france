module Card
  # Step 16 of chapter 1 §10.1. Answers with the card alone, spliced in around the list the user
  # is still on (RGAA 7.4).
  class CountriesController < BaseController
    def update
      return refuse_fragment unless offered_country?(carried.country_code)

      answer_with_card carried.with(evidence_type_list: nil, answers: nil)
    end
  end
end
