# One reading of a body received chunk by chunk, abandoned at the first check
# once `timeout` has elapsed since the reading was created, or once more than
# `limit` bytes of one body have arrived. One instance is one reading: every
# address it calls — those of one host, the redirections it follows — shares
# its deadline, checked before each address and at each chunk, since an
# adapter's timeout bounds a silent wait, not a body sent drop by drop.
#
# An abandonment calls the block with `:too_long, timeout` or
# `:too_large, limit`, and the block must raise what its caller makes of it:
# were it to return, the reading would go on.
# `successes_only` neither keeps nor counts the body of an answer whose status
# is not a success, its deadline still checked.
class BoundedReading
  def initialize(limit:, timeout:, clock:, successes_only: false, &abandon)
    @limit = limit
    @timeout = timeout
    @clock = clock
    @successes_only = successes_only
    @abandon = abandon
    @deadline = clock.call + timeout
  end

  # `[response, body]`, the body empty where `successes_only` skipped it.
  def read(connection, path)
    ensure_within_deadline
    received = +''
    response = connection.get(path) { |request| request.options.on_data = receiver(received) }
    [response, received]
  end

  private

  def receiver(received)
    proc do |chunk, size, env|
      ensure_within_deadline
      next if @successes_only && !env.status.between?(200, 299)

      @abandon.call(:too_large, @limit) if size > @limit
      received << chunk
    end
  end

  def ensure_within_deadline
    @abandon.call(:too_long, @timeout) if @clock.call > @deadline
  end
end
