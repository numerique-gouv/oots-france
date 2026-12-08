module Card
  # The request card reading `GET /api/v1/resolution` over HTTP, as the server
  # of a French service provider would: the card is a client of the contract
  # and of nothing else (OOTS-351, decision D1), so what it names comes from there and
  # never from the directories themselves.
  class ResolutionClient
    PATH = '/api/v1/resolution'.freeze

    def initialize(connection: Faraday.new)
      @connection = connection
    end

    # `answers` by evidence type identifier, then by question identifier: the
    # shape `classificationFournisseur` takes on this route.
    def fetch(procedure_code:, country_code:, requirement_id: nil, answers: {})
      response = connection.get("#{Settings.oots_france_url}#{PATH}", {
        codeDemarche: procedure_code, codePays: country_code, idExigence: requirement_id,
        classificationFournisseur: answers.presence,
      }.compact, ResolutionVoucher::HEADER => ResolutionVoucher.issue)

      Demo::ContractAnswer.from(response, path: PATH)
    rescue Faraday::Error => e
      raise DemoContractError, I18n.t('clients.card.resolution_client.unreachable', error: e.message)
    end

    private

    attr_reader :connection
  end
end
