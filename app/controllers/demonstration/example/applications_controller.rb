module Demonstration
  module Example
    # The form of the example procedure and the page of the application it
    # submitted. The diploma is a file the visitor names, or the evidence the
    # request card retrieved: the card is placed as any portal places it, and
    # brings the visitor back here with `oots_exchange`, which the loader also
    # adds to the form around it (OOTS-408 RG19, RG22).
    #
    # The application is kept nowhere: it travels in the
    # flash to the page that shows it, which a reload sends back to the form
    # (RG25).
    class ApplicationsController < BaseController
      before_action :require_journey

      # The card's origin beside the page's own, under the three directives a
      # portal opens to it (OOTS-395 RG2).
      content_security_policy do |policy|
        policy.script_src :self, ::Demo::CardOrigin.url
        policy.style_src :self, ::Demo::CardOrigin.url
        policy.frame_src ::Demo::CardOrigin.url
      end

      helper_method :requirement_url, :birthdate_shown

      def show
        exchanges = returned_exchanges
        @form = ExampleApplicationForm.new(exchanges:, diploma_source: (ExampleApplicationForm::RETRIEVE if exchanges))
        render_form
      end

      def create
        @form = ExampleApplicationForm.new(**application_params, exchanges: returned_exchanges)
        return render_form(status: :unprocessable_content) unless submittable?

        flash[:submitted_application] = @form.summary
        redirect_to demonstration_example_submitted_application_path
      end

      def submitted
        @application = flash[:submitted_application]
        return redirect_to(demonstration_example_application_path) unless @application.is_a?(Hash)

        render_page(:submitted)
      end

      private

      def application_params
        params.expect(example_application_form: ExampleApplicationForm.attribute_names - ['exchanges'])
          .to_h.symbolize_keys
      end

      def returned_exchanges = params[:oots_exchange].to_s.presence

      # The fake FranceConnect+ takes a birthdate typed by hand, which only its
      # shape vouches for: one that is no valid date is shown as it was typed.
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

      # The contract asked in the process, as the token route asks it (RG36).
      # An outage is not the visitor's to fix by changing their answer: the
      # form says to come back, not that nothing was retrieved.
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
