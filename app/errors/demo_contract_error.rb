# The requester contract unreachable, as the request card and the
# demonstration procedure see it: what any French service provider's server
# would see of it. `RequesterContract` raises it for an exception the contract
# raised rather than answered, and `Demo::PlaceExchange` for a state it answered
# with a refusal the procedure has no use for.
class DemoContractError < StandardError; end
