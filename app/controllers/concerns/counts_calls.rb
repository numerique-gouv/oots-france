module CountsCalls
  extend ActiveSupport::Concern

  WINDOW = 1.minute
  LIMIT = 60

  private

  def calls_exceeded?(bucket, limit = LIMIT)
    count = Rails.cache.increment("rate-limit:#{bucket}:#{request.remote_ip}", 1, expires_in: WINDOW)
    count.to_i > limit
  end

  # RFC 6585 §4. `Retry-After` is the whole window: the store does not report
  # how long the key has left.
  def announce_retry = response.set_header('Retry-After', WINDOW.to_i.to_s)
end
