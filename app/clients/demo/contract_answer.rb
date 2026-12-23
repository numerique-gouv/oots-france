module Demo
  class ContractAnswer
    ACCEPTED = 202

    READABLE = 200
    UNREACHED = 0

    def self.unreached(error: nil) = new(status: UNREACHED, payload: { 'error' => error }.compact)

    attr_reader :status, :payload

    def self.from(status:, body:, path:)
      new(status:, payload: parsed_hash(status, body, path))
    end

    def self.parsed_hash(status, body, path)
      parsed = JSON.parse(body.to_s)

      parsed.is_a?(Hash) ? parsed : {}
    rescue JSON::ParserError => e
      Rails.logger.warn(LogLine.t('clients.demo.contract_answer.unreadable', path:, status:, error: e.message))

      {}
    end
    private_class_method :parsed_hash

    def initialize(status:, payload: {})
      @status = status
      @payload = payload.is_a?(Hash) ? payload : {}
    end

    # The status **and** the two identifiers: an acceptance missing either is a
    # body that did not arrive whole, and taking it for a success would file a
    # register row the procedure could never place a delivery against, both
    # identifiers being what it correlates on.
    def accepted? = status == ACCEPTED && exchange_id.present? && conversation_id.present?

    def readable? = status == READABLE

    def exchange_id = payload['exchange']

    def conversation_id = payload['conversation']

    def error = payload['error']

    def exchange_status = payload['status']

    def edm_error_code = payload['edmErrorCode']

    # Chapter 4.4 §3.3.2 has the Data Service give it « optionally », so none
    # is no fault.
    def available_at
      announced = payload['responseAvailableAt']
      return if announced.blank?

      Time.iso8601(announced)
    rescue ArgumentError => e
      Rails.logger.warn(LogLine.t('clients.demo.contract_answer.unreadable_date',
        exchange_id:, date: announced, error: e.message))

      nil
    end

    def preview_location = payload['previewLocation']

    def preview_method = payload['previewMethod']

    def preview_body = payload['previewBody']

    def preview_descriptions = Array(payload['previewDescriptions']).grep(Hash)

    def preview_required? = exchange_status == 'preview_required'

    def confirmed? = status == ACCEPTED && preview_location.present?
  end
end
