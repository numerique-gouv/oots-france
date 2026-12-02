module Admin
  module FrenchDeclaration
    # The pages of France's declaration: every admitted agent reads them, the
    # administrators alone write — the pages a writer alone reaches are
    # closed with the actions they lead to.
    class BaseController < Admin::BaseController
      READING = %w[index show].freeze

      # A condition rather than `except:`, every controller here not having
      # both reading actions.
      before_action :require_named_administrator, unless: -> { action_name.in?(READING) }

      helper_method :comparison, :catalogue_failure

      private

      def comparison = defined?(@comparison) ? @comparison : (@comparison = DeclarationComparison.current)

      def catalogue = @catalogue ||= Directories::RequirementCatalogue.new

      # The catalogue's requirements, or nil when the Evidence Broker could
      # not say them; `catalogue_failure` keeps why.
      def catalogue_requirements
        return @catalogue_requirements if defined?(@catalogue_requirements)

        @catalogue_requirements = catalogue.requirements
      rescue CommonServicesError, ConfigurationError => e
        @catalogue_failure = e
        @catalogue_requirements = nil
      end

      attr_reader :catalogue_failure

      # The requirements the forms offer: the catalogue's, or the
      # declaration's own when the catalogue is unread — never typed.
      def offered_requirements = DeclaredRequirement.listing(catalogue_requirements, DeclaredRequirement.records)

      # A requirement page is addressed by the last segment of its
      # identifier, as the directory pages are (`SemanticRepositoryAsset`).
      def requirement
        @requirement ||= begin
          uuid = params[:requirement_uuid] || params[:uuid]
          raise ActiveRecord::RecordNotFound unless uuid.to_s.match?(SemanticRepositoryAsset::UUID)

          DeclaredRequirement.listing(catalogue_requirements, DeclaredRequirement.records).find { |found| found.uuid == uuid } ||
            raise(ActiveRecord::RecordNotFound)
        end
      end

      def keep(gesture, **)
        gesture.call(catalogue:, **)
      end

      def confirmed? = params[:confirmed].present?

      def back_to_requirement(notice, uuid: requirement.uuid)
        redirect_to admin_french_declaration_requirement_path(uuid), notice:, status: :see_other
      end

      # Back to the requirement, with the notice of a gesture done or the
      # refusal of one that was not.
      def kept(outcome, notice)
        outcome.failure? ? refused(outcome) : back_to_requirement(notice)
      end

      def refused(outcome, to: admin_french_declaration_requirement_path(requirement.uuid))
        flash[:details] = outcome.error[:errors]
        redirect_to to, alert: :"interactors.failures.#{outcome.error[:key]}", status: :see_other
      end

      # The removal asked again, naming what leaves the declaration with it:
      # judged on the base as it is when asked, not as it was displayed.
      # `fields` are sent again with the confirmation, for a revision that
      # removes something.
      def confirm(title:, url:, departing: [], back: nil, method: :delete, fields: {})
        back ||= admin_french_declaration_requirement_path(requirement.uuid)
        render 'admin/french_declaration/confirmation', locals: { title:, departing:, url:, back:, method:, fields: }
      end

      # The requirement's page, rendered again on a refused form, that form
      # open with what was typed.
      def render_requirement(opened: nil, evidence_type_form: nil, combination_form: nil, status: :ok)
        @opened = opened
        @evidence_type_form = evidence_type_form || ::FrenchDeclaration::EvidenceTypeForm.new(requirements: [requirement.identifier])
        @combination_form = combination_form || ::FrenchDeclaration::CombinationForm.new
        @offered = offered_requirements.reject(&:no_match?)
        @declared_types = Declared::EvidenceType.includes(:data_service).order(:id).to_a
        render 'admin/french_declaration/requirements/show', status:
      end
    end
  end
end
