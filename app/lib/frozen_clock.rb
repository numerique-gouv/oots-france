class FrozenClock
  def initialize(instant)
    @instant = instant
  end

  def now = @instant
end
