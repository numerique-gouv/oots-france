# The value comes from an ebMS agent's address, a French provider's JSON body,
# or an operator's form, none of which agree on a case. Both filters of the
# console upcase what they are asked, so a `fr` written as such would answer no
# search by country — on the journal article 17 requires to be readable back.
# Upcasing loses nothing, where refusing would lose the line itself.
module NormalisesCountryCode
  extend ActiveSupport::Concern

  included do
    before_validation { self.country_code = country_code.presence&.upcase }
  end
end
