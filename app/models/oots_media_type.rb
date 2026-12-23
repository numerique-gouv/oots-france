# The `OOTSMediaTypes` code list published with the TDD, which
# `R-EDM-REQ-C033` (FATAL) holds the `sdg:Format` of a requested distribution
# to.
#
# Copied here rather than read through `CodeListClient`, and compared exactly:
# that client answers `{}` on any failure, deliberately, and a list that
# empties itself would make every value conformant — the opposite of what a
# FATAL rule asks.
#
# A format of this list in which France has no document is refused under
# `EDM:ERR:0007` instead, which says « unsupported capability » where this
# rule says the correspondent asked for something the specification does not
# publish at all: the two refusals must not be merged.
module OotsMediaType
  EXTENSIONS = {
    'image/jpeg' => 'jpg', 'application/json' => 'json', 'image/png' => 'png',
    'application/pdf' => 'pdf', 'application/xml' => 'xml', 'image/svg+xml' => 'svg',
  }.freeze

  CODES = EXTENSIONS.keys.freeze

  def self.valid?(code) = CODES.include?(code)
end
