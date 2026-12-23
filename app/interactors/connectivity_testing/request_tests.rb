module ConnectivityTesting
  class RequestTests < ApplicationInteractor
    def call
      chosen.each do |party|
        test = ConnectivityTest.request(party)
        SubmitConnectivityTestJob.perform_later(test.id, test.requested_at) if test
      end
    end

    private

    def chosen
      parties = context.parties.select(&:addressable?)

      context.party.present? ? parties.select { |party| party.name == context.party } : parties
    end
  end
end
