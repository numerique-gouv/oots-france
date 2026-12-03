# A name no schema bounds — the EDM leaves `FamilyName` and `GivenName` without
# a length facet — and long enough that its encrypted key outgrows what a btree
# entry holds. Random characters, because a repeated one would compress below
# the bound and prove nothing.
module LongNames
  UNINDEXABLE_LENGTH = 5_000

  def unindexable_name = SecureRandom.alphanumeric(UNINDEXABLE_LENGTH)
end
