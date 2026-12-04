module Card
  # The answers the card gives to the questions the Data Service Directory
  # asks before it can name the provider — chapter 3.1.4 §4.4.3.3. Every line's
  # answers arrive together, and the resolution is asked again on them.
  class ProviderClassificationsController < BaseController
    def update
      return refuse_fragment unless carried.framed?

      answer_with_card carried
    end
  end
end
