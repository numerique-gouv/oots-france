module EvidenceRequest
  # Opens the call token a French service provider reads the state of an
  # exchange under: whose it is, and which exchanges it admits. Its failures,
  # and the keys they are refused under, are those of `OpenToken`.
  class OpenCallToken < OpenToken
    private

    def keep(opened)
      context.requester = opened.requester
      context.call = opened
    end

    def token_opener = context.token_opener ||= CallToken.new(clock:)
  end
end
