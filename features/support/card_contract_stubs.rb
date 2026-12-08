require Rails.root.join('spec/support/card_contract_stubs')

# The scenarios of the request card give themselves the contract it calls — the
# resolution, the request, the state of the exchange —, at the HTTP boundary,
# as those of the demonstration do.
World(CardContractStubs)
