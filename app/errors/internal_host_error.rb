# The address a service provider declared names a host that is internal, so the
# call is not made.
#
# A `Faraday::Error`, because every path that handles « the service provider's
# server does not answer » already rescues one, and refusing to call is one form
# of that. Raised before the request, outside the retry middleware, so it is
# never retried.
class InternalHostError < Faraday::Error
end
