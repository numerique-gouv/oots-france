# Chapter 4.4.3: « Both Online Procedure Portals, Data Services and Preview
# Spaces shall provide a configurable timeout feature », the chapter saying
# neither where nor how the value is set. The durations are the « ER side » and
# « EP side » columns of its table, in the unit it asks for — « all timeout
# intervals within the system should be expressed in minutes ».
#
# « If a Data Service implements timeout … return a timeout exception response »
# and « If an Online Procedure Portals implements timeout, then it shall
# generate a timeout error »: two conditionals, one antecedent, `HANDLED`, read
# first everywhere. Taking it away is the behaviour of an absent timeout, not of
# an infinite one: the sweep gives no exchange up and France answers the
# evidence rather than `EDM:ERR:0005`.
module ResponseDeadline
  # « The configuration shall control whether timeout handling is provided »:
  # this constant is that configuration, and a commit setting it to `false`
  # takes the timeout away.
  HANDLED = true

  # T1, each side reading its own, deliberately not merged: « The timeout
  # interval used by Online Procedure Portals shall be configured to a value that
  # exceeds the timeout interval of the Data Service ».
  REQUESTER = 6.minutes
  PROVIDER = 5.minutes

  # T2. Here the provider is the side that waits, one minute longer: France,
  # providing, waits for the user to reach its preview space and for the second
  # request.
  REQUESTER_REDIRECTION = 15.minutes
  PROVIDER_REDIRECTION = 16.minutes

  # T3, counted from the second request.
  REQUESTER_DECISION = 41.minutes
  PROVIDER_DECISION = 40.minutes

  def self.handled? = HANDLED

  def self.for_requester
    REQUESTER.ago if handled?
  end

  def self.for_provider
    PROVIDER.ago if handled?
  end

  # T2 and T3, which replace T1 once a correspondent has asked for a preview.
  def self.for_redirection
    REQUESTER_REDIRECTION.ago if handled?
  end

  def self.for_second_response
    REQUESTER_DECISION.ago if handled?
  end

  def self.passed?(sent_at)
    handled? && sent_at < for_provider
  end
end
