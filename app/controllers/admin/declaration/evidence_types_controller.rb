module Admin
  module Declaration
    # A job submits everything France publishes with this one change (chapter 3.6.3 §3.1).
    class EvidenceTypesController < Admin::CommonServices::BaseController
      include ShowsSubmissionStatus
      include PublishesRevision

      before_action :require_named_administrator

      def new
        refuse_no_match
        @form = drafted(published: [], offered:) || EvidenceTypeForm.new(offered:, choice: (EvidenceTypeForm::REUSE if offered.any?))
      end

      def edit
        @form = drafted(published: data_service.distributions) || EvidenceTypeForm.from(evidence_type, data_service)
      end

      def create
        refuse_no_match
        @form = EvidenceTypeForm.new(offered:, **form_params)
        target = { requirement_id: requirement.id, reused: @form.reused_type, reused_name: @form.reused_name }.compact
        publish(:new, target:) do |submission|
          new_admin_declaration_requirement_evidence_type_path(requirement.uuid, brouillon: submission.id)
        end
      end

      def update
        @form = EvidenceTypeForm.new(published: data_service.distributions, **form_params)
        publish(:edit, target: { classification: evidence_type.key }) do |submission|
          edit_admin_declaration_requirement_evidence_type_path(requirement.uuid, params[:id], brouillon: submission.id)
        end
      end

      private

      helper_method :evidence_type, :offered_types, :unoffered_types

      def origin = LcmSubmission::EVIDENCE_TYPE

      def french = @french ||= Directories::FrenchDeclaration.new(fresh: false)

      def declared = @declared ||= french.declared_for(requirement.id)

      def refuse_no_match
        raise ActiveRecord::RecordNotFound if declared&.evidence_type_lists&.any? { |list| list.evidence_types.empty? }
      end

      def evidence_type
        @evidence_type ||= found!(declared&.evidence_types&.find { |type| type.key.split('/').last == params[:id] })
      end

      def data_service
        @data_service ||= begin
          services = french.services_of(evidence_type.key)
          raise ActiveRecord::RecordNotFound unless services.one?

          services.sole
        end
      end

      def french_lists
        @french_lists ||= scope_to_country(::Declaration::COUNTRY).declared_by(::Declaration::COUNTRY)
      end

      def requirement_lists = french_lists.find { |found, _| found.uuid == requirement.uuid }&.last || []

      def offered_types
        @offered_types ||= ::EvidenceTypeList.reusable(french_lists.flat_map(&:last), beside: requirement_lists)
      end

      def unoffered_types = @unoffered_types ||= ::EvidenceTypeList.alone_in(requirement_lists)

      def offered = @offered ||= offered_types.to_h { |type| [type.id, type.display_name] }

      def form_params
        params.expect(evidence_type: [:title_en, :title_fr, :description_en, :description_fr, :level_of_assurance, :choice, :reused,
                                      { formats: [] }])
          .to_h.symbolize_keys
      end

      def drafted(**)
        attributes = drafted_attributes
        attributes && EvidenceTypeForm.new(**, **attributes)
      end
    end
  end
end
