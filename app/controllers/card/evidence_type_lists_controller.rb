module Card
  # The combination the card names, where its country publishes several —
  # chapter 3.2.2 §2.3. Asks the resolution only; the answers go with the
  # combination they were given on.
  class EvidenceTypeListsController < BaseController
    def update
      return refuse_fragment unless carried.framed?

      answer_with_card carried.with(reponses: nil)
    end
  end
end
