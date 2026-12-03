module Demo
  # A delivery reaching the demonstration procedure: authenticated first, then
  # filed — nothing of an unauthenticated one is kept.
  class ReceiveDelivery < ApplicationOrganizer
    organize AuthenticateDelivery, ReceiveEvidence
  end
end
