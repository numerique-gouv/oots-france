module EvidenceRequest
  class OpenCallToken < OpenToken
    private

    def keep(opened)
      context.requester = opened.requester
      context.call = opened
    end

    def token_opener = context.token_opener ||= CallToken.new(clock:)
  end
end
