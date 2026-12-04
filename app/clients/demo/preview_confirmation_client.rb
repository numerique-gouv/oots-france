module Demo
  # The demonstration procedure confirming the preview a correspondent asked for,
  # over HTTP and through the published contract —
  # `POST /api/v1/demandes/:exchange_id/previsualisation`, the second call
  # `docs/openapi.yml` describes for a French service provider.
  #
  # A fresh beneficiary token goes, the exchange never having kept the subject
  # and a token serving once, and the address the user is to be brought back
  # to: chapter 4.9 §5 has the portal
  # « Recognize, in the first flow, evidence error response messages … that
  # contain a "PreviewLocation" slot », and France then sends the second request
  # and answers the link to present.
  class PreviewConfirmationClient
    PATH = "#{EvidenceRequestClient::PATH}/%<exchange_id>s/previsualisation".freeze

    def initialize(connection: Faraday.new)
      @connection = connection
    end

    def confirm(exchange_id:, token:, resume_location:, provider_classifications: {})
      path = format(PATH, exchange_id: CGI.escape(exchange_id.to_s))
      response = connection.post("#{Settings.oots_france_url}#{path}",
        { adresseRetour: resume_location, classificationFournisseur: provider_classifications.presence }.compact.to_json,
        ContractHeaders.call(token))

      ContractAnswer.from(response, path:)
    rescue Faraday::Error => e
      raise DemoContractError, I18n.t('clients.demo.preview_confirmation_client.unreachable', error: e.message)
    end

    private

    attr_reader :connection
  end
end
