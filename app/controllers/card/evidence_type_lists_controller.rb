module Card
  # The combination the card names, where its country publishes several (chapter 3.2.2 §2.3).
  class EvidenceTypeListsController < BaseController
    def update
      answer_with_card carried.with(answers: nil)
    end
  end
end
