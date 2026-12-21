# The key set an address serves was larger, or took longer to arrive, than
# `JwksFetcher` reads, so its reading was abandoned.
#
# A `Faraday::Error`, because every path that handles « the server that
# publishes the keys does not answer » already rescues one, and a body never
# read to its end is one form of that.
class AbandonedReadingError < Faraday::Error
end
