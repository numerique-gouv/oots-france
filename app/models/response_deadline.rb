# The timeout of chapter 4.4.3, which both roles read and neither owns.
#
# « Both Online Procedure Portals, Data Services and Preview Spaces shall
# provide a configurable timeout feature »: configurable by a commit, here, the
# chapter saying neither where nor how the value is set, and no deployment
# needing another. The durations are the « ER side » and « EP side » columns of
# its table, in the unit it asks for — « all timeout intervals within the
# system should be expressed in minutes ».
#
# « If a Data Service implements timeout … return a timeout exception response »
# and « If an Online Procedure Portals implements timeout, then it shall
# generate a timeout error »: two conditionals, one antecedent, `HANDLED`, read
# first everywhere. Taking it away is the behaviour of an absent timeout, not of
# an infinite one: the sweep gives no exchange up and France answers the
# evidence rather than `EDM:ERR:0005`.
#
# A module and not a class, like `ProcedureCode` beside it: there is one
# deployment, and its deadline is a reading of the chapter rather than a thing
# one holds several of.
module ResponseDeadline
  # « The configuration shall control whether timeout handling is provided »:
  # this constant is that configuration, and a commit setting it to `false`
  # takes the timeout away.
  HANDLED = true

  # T1. The requester gives up on an answer that never came, the data service
  # refuses a request that arrived too late, and each side reads its own: the
  # two are not one, and are deliberately not merged. « The timeout interval
  # used by Online Procedure Portals shall be configured to a value that
  # exceeds the timeout interval of the Data Service ».
  REQUESTER = 6.minutes
  PROVIDER = 5.minutes

  # T2: how long the portal may take to confirm a preview, and how long France,
  # providing, waits for the user to reach its preview space and for the second
  # request. Here the provider is the side that waits, one minute longer.
  REQUESTER_REDIRECTION = 15.minutes
  PROVIDER_REDIRECTION = 16.minutes

  # T3, counted from the second request: how long the second response may take,
  # and how long the user has to decide once that request has arrived.
  REQUESTER_DECISION = 41.minutes
  PROVIDER_DECISION = 40.minutes

  def self.handled? = HANDLED

  # Nothing where no timeout is handled: there is then no instant past which an
  # exchange has waited too long.
  def self.for_requester
    REQUESTER.ago if handled?
  end

  def self.for_provider
    PROVIDER.ago if handled?
  end

  # T2 and T3, requester side, which replace T1 once a correspondent has asked
  # for a preview.
  def self.for_redirection
    REQUESTER_REDIRECTION.ago if handled?
  end

  def self.for_second_response
    REQUESTER_DECISION.ago if handled?
  end

  # Whether a request arrived too late for the data service to owe it an answer.
  # Asked of the instant the message was sent: that side holds no `Exchange` to
  # interrogate, only the arrival itself.
  def self.passed?(sent_at)
    handled? && sent_at < for_provider
  end
end
