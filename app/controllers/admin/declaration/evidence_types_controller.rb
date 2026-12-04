module Admin
  module Declaration
    # The form of one French evidence type: added to a requirement France does
    # not declare `NoMatch` for, or changed where it is published under one data
    # service. Saving submits at once everything France publishes with this one
    # change (chapter 3.6.3 §3.1), then sends the administrator to wait for the
    # answer.
    #
    # The form is filled from what the directories publish, read through the
    # cache; the submission reads them again past it.
    class EvidenceTypesController < Admin::CommonServices::BaseController
      include ShowsSubmissionStatus

      before_action :require_named_administrator, :require_french_deployment

      def new
        refuse_no_match
        @form = drafted(published: []) || EvidenceTypeForm.new
      end

      def edit
        @form = drafted(published: data_service.distributions) || EvidenceTypeForm.from(evidence_type, data_service)
      end

      def create
        refuse_no_match
        @form = EvidenceTypeForm.new(**form_params)
        publish(:new, requirement_id: requirement.id) do |submission|
          new_admin_declaration_requirement_evidence_type_path(requirement.uuid, brouillon: submission.id)
        end
      end

      def update
        @form = EvidenceTypeForm.new(published: data_service.distributions, **form_params)
        publish(:edit, classification: evidence_type.key) do |submission|
          edit_admin_declaration_requirement_evidence_type_path(requirement.uuid, params[:id], brouillon: submission.id)
        end
      end

      private

      helper_method :evidence_type

      # The list reads the country the deployment queries by default; the
      # submission always speaks for France.
      def require_french_deployment
        raise ActionController::RoutingError, 'Not Found' unless Settings.common_services_country_code == ::Declaration::COUNTRY
      end

      def french = @french ||= Directories::FrenchDeclaration.new(fresh: false)

      def declared = @declared ||= french.declared_for(requirement.id)

      # Adding is offered wherever France does not declare `NoMatch`: a new type
      # stands beside what it already publishes, as an alternative.
      def refuse_no_match
        raise ActiveRecord::RecordNotFound if declared&.evidence_type_lists&.any? { |list| list.evidence_types.empty? }
      end

      def evidence_type
        @evidence_type ||= found!(declared&.evidence_types&.find { |type| type.key.split('/').last == params[:id] })
      end

      # The form holds a type and its service as one: a type under several
      # services, or none, is not changed from here.
      def data_service
        @data_service ||= begin
          services = french.services_of(evidence_type.key)
          raise ActiveRecord::RecordNotFound unless services.one?

          services.sole
        end
      end

      def form_params
        params.expect(evidence_type: [:title_en, :title_fr, :description_en, :description_fr, :level_of_assurance, { formats: [] }])
          .to_h.symbolize_keys
      end

      # What was typed before a refusal brought the administrator back.
      def drafted(published:)
        submission = params[:brouillon].presence && LcmSubmission.find_by(id: params[:brouillon])
        draft = submission && EvidenceTypeDraft.find(submission)
        draft && EvidenceTypeForm.new(published:, **draft.attributes.symbolize_keys)
      end

      def publish(template, **target, &)
        return render(template, status: :unprocessable_content) unless @form.valid?

        outcome = DeclarationSubmitting::PublishEvidenceType.call(wording: @form.wording, **target)
        return refuse(template, :"interactors.failures.#{outcome.error[:key]}", outcome.error[:errors]) if outcome.failure?

        await(template, outcome.submission, &)
      end

      # When the gateway refuses the message, nothing was sent, so there is no
      # answer to wait for.
      def await(template, submission)
        return refuse(template, :'admin.declaration.evidence_types.not_sent', [submission.refusal]) if submission.not_sent?

        EvidenceTypeDraft.keep(submission, path: yield(submission), attributes: @form.attributes)
        redirect_to admin_declaration_submission_path(submission), status: :see_other
      end

      def refuse(template, title, details)
        flash.now[:alert] = title
        flash.now[:details] = details
        render template, status: :unprocessable_content
      end
    end
  end
end
