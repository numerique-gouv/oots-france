module Card
  # The answers to the questions the Data Service Directory asks before it can name the provider
  # (chapter 3.1.4 §4.4.3.3).
  class ProviderClassificationsController < BaseController
    def update
      answer_with_card carried
    end
  end
end
