# The address a service provider declared answered a redirection, which is not
# followed.
#
# A `Faraday::Error`, because every path that handles « the service provider's
# server does not answer » already rescues one, and a redirection is one form of
# that: RFC 9110 §15.4 says « further action needs to be taken » for the request
# to be fulfilled, so it was not.
class RedirectionError < Faraday::Error
end
