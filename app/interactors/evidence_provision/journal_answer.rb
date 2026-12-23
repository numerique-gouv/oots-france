module EvidenceProvision
  class JournalAnswer < ApplicationInteractor
    include Answered

    def call
      answer = context.answer
      return if answer.withheld?

      answer.record(audit_trail, **answered(context.answer_message_id))
      settle(answer)
    end

    private

    def settle(answer)
      return unknown_exchange if exchange.nil?

      answer.settle(exchange)
    end

    # Nothing in the code compels the exchange to exist, and an answer gone out
    # with its exchange unsettled would leave a pending state nothing would ever
    # contradict.
    def unknown_exchange
      Rails.logger.warn(
        LogLine.t('interactors.evidence_provision.journal_answer.unknown_exchange',
          id: context.message.conversation_id),
      )
    end

    # None where the correlation landed on a row of the other direction, which
    # it matches on the identifier alone.
    def exchange
      found = context.exchange

      found if found&.incoming?
    end
  end
end
