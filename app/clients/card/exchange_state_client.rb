module Card
  # The request card reading the state of an exchange under the call token the
  # portal sealed for it, and under no other: the card holds no key, so the
  # token it presents is the one the portal's token route returned.
  class ExchangeStateClient
    PATH = Demo::EvidenceRequestClient::PATH

    def initialize(connection: Faraday.new)
      @connection = connection
    end

    def fetch(exchange_id, token:)
      response = connection.get("#{Settings.oots_france_url}#{PATH}/#{CGI.escape(exchange_id.to_s)}", nil,
        'Authorization' => "Bearer #{token}")

      Demo::ContractAnswer.from(response, path: PATH)
    rescue Faraday::Error => e
      raise DemoContractError, I18n.t('clients.demo.exchange_state_client.unreachable', error: e.message)
    end

    private

    attr_reader :connection
  end
end
