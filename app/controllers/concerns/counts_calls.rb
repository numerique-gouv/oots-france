# How many calls one client address may make to a route in a minute: the
# resolutions of the requester contract, and the request card's calls, which
# it counts browser by browser — the contract leaves the card's own calls
# uncounted, the card calling it from inside the process for every user.
module CountsCalls
  extend ActiveSupport::Concern

  WINDOW = 1.minute
  LIMIT = 60

  private

  # One count per `bucket` and client address, over the window.
  def calls_exceeded?(bucket, limit = LIMIT)
    count = Rails.cache.increment("rate-limit:#{bucket}:#{request.remote_ip}", 1, expires_in: WINDOW)
    count.to_i > limit
  end

  # RFC 6585 §4. `Retry-After` is the whole window: the store does not report
  # how long the key has left.
  def announce_retry = response.set_header('Retry-After', WINDOW.to_i.to_s)
end
