module EvidenceRequest
  # Who is calling, and for whom: the token opened, then spent. The first thing
  # both calls that carry one do, before any parameter is checked — a caller
  # nobody registered learns nothing of what its request would have been refused.
  class Authenticate < ApplicationOrganizer
    organize OpenToken, ConsumeToken
  end
end
