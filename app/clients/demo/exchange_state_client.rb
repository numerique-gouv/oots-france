module Demo
  # The demonstration procedure reading back the state of the exchange it opened,
  # over HTTP and through the published contract — `GET /api/v1/evidence_requests/:exchange_id`,
  # the address `docs/openapi.yml` describes for a French service provider.
  #
  # Over HTTP for the reason `EvidenceRequestClient` is: the procedure holds no
  # privilege over the deployment it calls, and reading the `exchanges` table it
  # sits next to would prove nothing an integrator could reproduce. What it knows
  # of its exchange is what the contract says of it.
  #
  # It reads and never writes. Chapter 4.4 §4.1 is why the zone of the documents
  # page may refresh as often as it likes: « to return more references to the
  # Online Procedure Portal, even if it is for the same user in the same session,
  # for the same evidency type and data service, a new unique request MUST be
  # issued » — so consulting is one call, and asking again is another journey.
  # What a reading may lead to is the caller's: a `preview_required` read is
  # confirmed, by `PreviewConfirmationClient`, until a confirmation succeeds.
  class ExchangeStateClient
    PATH = EvidenceRequestClient::PATH

    def initialize(connection: Faraday.new, token_writer: CallTokenWriter.new)
      @connection = connection
      @token_writer = token_writer
    end

    # Under a call token of the entrance that opened the exchange: the contract
    # answers the state to that requester alone.
    def fetch(exchange_id, requester_id:) = read(exchange_id, token: token_writer.call(exchange_id, requester_id:))

    # Under a call token sealed elsewhere: the request card holds no key, and
    # presents the one the portal's token route returned.
    def read(exchange_id, token:)
      response = connection.get("#{Settings.oots_france_url}#{PATH}/#{CGI.escape(exchange_id.to_s)}", nil,
        'Authorization' => "Bearer #{token}")

      ContractAnswer.from(response, path: PATH)
    rescue Faraday::Error => e
      raise DemoContractError, I18n.t('clients.demo.exchange_state_client.unreachable', error: e.message)
    end

    private

    attr_reader :connection, :token_writer
  end
end
