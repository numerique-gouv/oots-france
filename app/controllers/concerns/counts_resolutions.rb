# How many resolutions one client address may ask for in a minute: those of
# the requester contract, and those the request card asks on behalf of a
# browser — the contract leaves the card's own calls uncounted, its server
# asking for every user at once, and the card counts each browser itself.
module CountsResolutions
  extend ActiveSupport::Concern

  WINDOW = 1.minute
  LIMIT = 60

  private

  # One count per `bucket` and client address, over the window.
  def resolutions_exceeded?(bucket)
    count = Rails.cache.increment("rate-limit:#{bucket}:#{request.remote_ip}", 1, expires_in: WINDOW)
    count.to_i > LIMIT
  end

  # RFC 6585 §4. `Retry-After` is the whole window: the store does not report
  # how long the key has left.
  def announce_retry = response.set_header('Retry-After', WINDOW.to_i.to_s)
end
