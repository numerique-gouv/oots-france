module Demonstration
  module Example
    class ApplicationsController < BaseController
      before_action :require_journey

      content_security_policy do |policy|
        policy.script_src :self, ::Demo::CardOrigin.url
        policy.style_src :self, ::Demo::CardOrigin.url
        policy.frame_src ::Demo::CardOrigin.url
      end

      helper_method :requirement_url, :birthdate_shown

      def show
        exchanges = returned_exchanges
        @form = example_form_class.new(exchanges:, diploma_source: (ExampleApplicationForm::RETRIEVE if exchanges))
        render_form
      end

      def create
        @form = example_form_class.new(**application_params, exchanges: returned_exchanges)
        return render_form(status: :unprocessable_content) unless submittable?

        flash[:submitted_application] = @form.summary
        redirect_to demo_path(:submitted_application)
      end

      def submitted
        @application = flash[:submitted_application]
        return redirect_to(demo_path(:application)) unless @application.is_a?(Hash)

        render_page(:submitted)
      end

      private

      def application_params
        params.expect(example_form_class.model_name.param_key => example_form_class.attribute_names - ['exchanges'])
          .to_h.symbolize_keys
      end

      def returned_exchanges = params[:oots_exchange].to_s.presence

      # The fake FranceConnect+ takes a birthdate typed by hand, which only its shape vouches for.
      def birthdate_shown
        I18n.l(Date.iso8601(identity.birthdate), format: :long)
      rescue Date::Error
        identity.birthdate
      end

      def submittable?
        return false unless @form.valid?
        return true unless @form.retrieve?

        @form.retrieved_exchange = delivered_exchange
        @form.retrieved_exchange.present?
      end

      def delivered_exchange
        exchange = ::Demo::FindDeliveredExchange.call(exchange_ids: @form.exchange_ids, journey_id: journey.id,
          requirement_uuid: REQUIREMENT_UUID, requester_id: demo_entrance.requester_id).exchange_id
        @form.not_retrieved! unless exchange
        exchange
      rescue DemoContractError => e
        Rails.logger.error(LogLine.t('controllers.demonstration.example.applications.unreadable', error: e.message))
        @form.retrieval_unavailable!
        nil
      end

      def render_form(status: :ok) = render_page(:show, status:)

      def render_page(template, status: :ok)
        @identity = identity
        render template, status:
      end
    end
  end
end
