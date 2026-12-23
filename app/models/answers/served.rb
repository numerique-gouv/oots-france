module Answers
  # Chapter 4.8 asks the data service to log the document and the reference the
  # answer made of it, so the pair travels as one `Evidence`.
  Served = Data.define(:envelope, :identifier, :evidence) do
    include Answer

    def initialize(evidence:, **)
      refuse_missing(evidence, 'justificatif')
      super
    end

    def record(trail, **said) = trail.response_sent(**said, evidence:)

    def settle(exchange) = exchange.delivered!
  end
end
