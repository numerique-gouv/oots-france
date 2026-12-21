# A clock that never moves, for an instant fixed beforehand: the date a served
# evidence carries, the same on every rendering of it, and the specimen
# messages, which two runs must produce byte for byte. Holds a `Time`, as
# `Clock` does.
class FrozenClock
  def initialize(instant)
    @instant = instant
  end

  def now = @instant
end
