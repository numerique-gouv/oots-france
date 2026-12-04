module EvidenceProvision
  # Answers the second request of a preview later than it arrived: once the
  # user has decided (chapter 4.9 §3), or once T3 has run out on them (§2, step
  # 14).
  #
  # Nothing above it settles the exchange when the gateway refuses the answer,
  # as `IncomingMessage::Process` does on arrival: done here, then re-raised so
  # the job records it. The session no longer holds the row out of the T1
  # sweep, and what it kept of the user goes.
  class AnswerAfterPreview < ApplicationOrganizer
    include AbandonsExchange

    organize RecallSecondRequest, Answer

    def call
      super
    rescue *FAMILIES => e
      context.preview_session&.conclude!
      abandon_exchange(context.exchange, e) if context.exchange&.incoming?
      raise
    end
  end
end
