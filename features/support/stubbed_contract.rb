require Rails.root.join('spec/support/stubbed_contract')

# The end-to-end scenarios play the real contract, WebMock being off their path.
Before('@bout_en_bout') { RequesterContract.target = nil }
Before('not @bout_en_bout') { RequesterContract.target = StubbedContract.new }
