module EvidenceRequest
  # Before any parameter is checked: a caller nobody registered learns nothing
  # of what its request would have been refused.
  class Authenticate < ApplicationOrganizer
    organize OpenToken, ConsumeToken
  end
end
