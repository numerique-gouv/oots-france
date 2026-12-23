module EvidenceRequest
  # The second request of chapter 4.9 §2 step 12. The subject comes from the
  # token the portal gives again, everything else from what the first request
  # was built from — the exchange keeps nothing personal between the two.
  class ConfirmPreview < ApplicationOrganizer
    organize RecallFirstRequest,
      ConfirmExchange,
      SendToGateway
  end
end
