module Demonstration
  module Example
    # The diploma the card retrieved, opened from the page of the submitted
    # application (`Demo::RetrieveVisitorEvidence`). OOTS-France holds the
    # evidence twenty-four hours: the portal keeps nothing, and past that term
    # the link answers `404` (RG25).
    class DiplomasController < BaseController
      # What a browser may show in place: the type comes from the
      # correspondent's message, and any other — HTML, SVG — would run on the
      # origin of this site. The rest is downloaded.
      INLINE_TYPES = %w[application/pdf image/png image/jpeg].freeze

      before_action :require_journey

      def show
        evidence = retrieved
        return head(:not_found) unless evidence

        response.headers['Cache-Control'] = 'no-store'
        send_evidence(evidence)
      rescue DemoContractError => e
        Rails.logger.error(LogLine.t('controllers.demonstration.example.diplomas.unavailable', error: e.message))
        head :service_unavailable
      end

      private

      def retrieved
        ::Demo::RetrieveVisitorEvidence.call(exchange_id: params[:exchange], journey_id: journey.id,
          requirement_uuid: REQUIREMENT_UUID, requester_id: demo_entrance.requester_id).evidence
      end

      def send_evidence(evidence)
        type = evidence.media_type || 'application/octet-stream'

        send_data evidence.bytes, type:, disposition: INLINE_TYPES.include?(type) ? :inline : :attachment,
          filename: t('controllers.demonstration.example.diplomas.filename', extension: Mime::Type.lookup(type).symbol || 'bin')
      end
    end
  end
end
