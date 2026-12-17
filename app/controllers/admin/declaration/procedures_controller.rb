module Admin
  module Declaration
    # France's procedure declarations, one card each, read where France
    # publishes, and the form of one added or changed. Saving opens a
    # submission, as the form of an evidence type does; a job submits
    # everything France publishes with this one change (chapter 3.6.3 §3.1).
    #
    # The list and the forms read one answer, the requirements query of the
    # Evidence Broker, through the cache — past it with `relue`, where the end
    # of a submission sends the administrator.
    class ProceduresController < Admin::CommonServices::BaseController
      include ShowsSubmissionStatus
      include PublishesRevision

      before_action :require_named_administrator, except: :index

      helper_method :editable?, :submission_status, :code_options, :offered_requirements, :procedure, :named_code

      def index
        @declared = declared
      end

      def new
        @form = drafted || ProcedureForm.new(codes:, offered:)
      end

      def edit
        @form = drafted || ProcedureForm.from(procedure, codes:, offered:)
      end

      def create
        @form = ProcedureForm.new(codes:, offered:, **form_params)
        publish(:new, target: {}) do |submission|
          new_admin_declaration_procedure_path(brouillon: submission.id)
        end
      end

      def update
        @form = ProcedureForm.new(codes:, offered:, **form_params)
        publish(:edit, target: { procedure_id: procedure.first.id }) do |submission|
          edit_admin_declaration_procedure_path(params[:id], brouillon: submission.id)
        end
      end

      private

      def country = ::Declaration::COUNTRY

      def origin = LcmSubmission::PROCEDURE

      def editable? = named_administrator?

      def submission_status = @submission_status ||= LcmSubmissionStatus.latest

      def evidence_broker
        @evidence_broker ||= EvidenceBrokerClient.new(query: CommonServicesQuery.new(CommonServicesInstance::EVIDENCE_BROKER,
          fresh: params[:relue].present?))
      end

      def french = @french ||= scope_to_country(country)

      # Each French declaration with the requirements it rests on: the
      # directory nests a declaration in every requirement it rests on, under
      # one identifier. In the order of their codes, as the list of procedures.
      def declared
        @declared ||= Procedure.group(french.declarations_in(country))
          .flat_map { |procedure| procedure.declarations.group_by(&:id).values }
          .index_by { |same| same.first.id }
      end

      def procedure = @procedure ||= found!(declared[params[:id]])

      # Those of the `Procedures` list, `00` first, and the code the declaration
      # changed carries: when the list cannot be read, `00` and that one alone.
      def codes
        @codes ||= [ProcedureForm::TEST_CODE, (procedure.first.procedure_code if params[:id]),
                    *procedure_names.keys.sort_by { |code| Procedure.order(code) }].compact.uniq
      end

      # The code with its name in the `Procedures` list, the code alone where
      # the list names none — `00` above all, which it does not carry.
      def named_code(code) = procedure_names.key?(code) ? wording.named_procedure(code) : code

      def code_options
        codes.map { |code| [code == ProcedureForm::TEST_CODE ? t('admin.declaration.procedures.form.test_code') : named_code(code), code] }
      end

      # The requirements of the catalogue, by name.
      def offered_requirements = @offered_requirements ||= french.requirements.uniq(&:id).sort_by { |found| found.display_name.to_s }

      def offered = offered_requirements.map(&:id)

      def form_params
        params.expect(procedure: [:procedure_code, :title_en, :title_fr, { requirements: [] }]).to_h.symbolize_keys
      end

      def drafted
        attributes = drafted_attributes
        attributes && ProcedureForm.new(codes:, offered:, **attributes)
      end
    end
  end
end
