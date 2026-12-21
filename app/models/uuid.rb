# A bare UUID, without the `urn:uuid:` prefix. `\h` takes both cases, which
# R-EDM-REQ-C019 and R-EDM-REQ-C026 admit through their `i` flag. Not for the
# UUID closing a Semantic Repository URL, lower case only under R-EDM-REQ-C008
# and C027.
module Uuid
  PATTERN = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/
end
