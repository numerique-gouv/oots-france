# The deadline is checked before each address and at each chunk, since an
# adapter's timeout bounds a silent wait, not a body sent drop by drop. Every
# address one instance calls, redirections included, shares its deadline.
#
# The block must raise: were it to return, the reading would go on.
class BoundedReading
  def initialize(limit:, timeout:, clock:, successes_only: false, &abandon)
    @limit = limit
    @timeout = timeout
    @clock = clock
    @successes_only = successes_only
    @abandon = abandon
    @deadline = clock.call + timeout
  end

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
