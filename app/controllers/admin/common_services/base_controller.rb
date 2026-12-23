module Admin
  module CommonServices
    class BaseController < Admin::BaseController
      rescue_from CommonServicesError, with: :render_refusal

      helper_method :requirement, :country_names, :wording, :procedure_names, :interface_of,
        :shown, :instance_failures, :asked_of, :asked_swept, :asked_about_requirement

      private

      def listing_asked? = params[:listing].present?

      # The header, not the status, tells `deferred_controller.js` that the body is ours to splice
      # into the page: nginx writes a `502` of its own when nothing answers behind it.
      def render_fragment(partial, status: :ok, locals: {})
        response.set_header('Deferred-Fragment', '1')

        render partial:, status:, locals:
      end

      def code_lists = @code_lists ||= CodeListClient.new

      def country_names = @country_names ||= code_lists.country_names(lang: I18n.locale)

      def wording
        @wording ||= DirectoryWording.new(names: country_names, procedures: procedure_names,
          articles: code_lists.country_articles)
      end

      def catalogue
        @catalogue ||= Directories::Federation.new(evidence_broker:, country_codes: -> { country_names.keys })
      end

      def scope_to_country(code)
        @country_catalogue = catalogue.catalogue_of(code)
      end

      def shown = @country_catalogue ? [@country_catalogue] : catalogue.catalogues

      def instance_failures = @country_catalogue ? {} : catalogue.failures

      def asked_of(extra: {}) = shown.map { |read| asked_block(read, extra) }

      def asked_swept(counts)
        shown.map { |read| asked_block(read, 'requirement-id' => t('admin.common_services.swept', count: counts[read])) }
      end

      def asked_about_requirement = @asked_about.map { |read, id| asked_block(read, 'requirement-id' => id) }

      def asked_block(read, extra)
        DirectoryQueryComponent::Asked.new(address: read.address, accept_version: read.interface,
          parameters: read.parameters.merge(extra))
      end

      def evidence_broker = @evidence_broker ||= EvidenceBrokerClient.new

      def data_service_directory = @data_service_directory ||= DataServiceDirectoryClient.new

      def interface_of(query, country_code = nil)
        client = query == :data_services ? data_service_directory : evidence_broker
        client.interface(country_code:)
      end

      def procedure_names = @procedure_names ||= code_lists.procedure_names(lang: I18n.locale)

      def read_declarations
        @country = params[:country_code]
        scope_to_country(@country)
        @procedure = found!(@country_catalogue.procedure(params[:procedure_code]))
        @requirements = @procedure.declared_requirements(@country)
      end

      def requirement = @requirement ||= found!(catalogue.requirement(params[:requirement_id]))

      # `RecordNotFound` is what Rails maps to a 404, though the entry never was a record.
      def found!(entry)
        raise ActiveRecord::RecordNotFound if entry.nil?

        entry
      end

      # `listing:` is named by the action that rescued, never derived from `params`: `rescue_from`
      # binds this to every page of the section, and `?listing=1` appended to any other address
      # would get a fragment nothing has made room for.
      def render_refusal(error, listing: false)
        @error = error
        status = error.outage? ? :bad_gateway : :ok
        refusal = 'admin/common_services/refusal'

        return render_fragment(refusal, status:) if listing

        render refusal, status:
      end
    end
  end
end
