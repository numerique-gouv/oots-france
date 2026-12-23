module Admin
  module Declaration
    # A job submits everything France publishes with this one change (chapter 3.6.3 §3.1).
    class ProceduresController < Admin::CommonServices::BaseController
      include ShowsSubmissionStatus
      include PublishesRevision
      include ReadsFrenchDeclaration

      before_action :require_named_administrator, except: :index

      helper_method :code_options, :code_titles, :offered_requirements, :procedure, :named_code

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

      def origin = LcmSubmission::PROCEDURE

      def french = @french ||= scope_to_country(country)

      def declared = @declared ||= french.declarations_by_id(country)

      def procedure = @procedure ||= found!(declared[params[:id]])

      def codes
        @codes ||= [ProcedureForm::TEST_CODE, (procedure.first.procedure_code if params[:id]),
                    *procedure_names.keys.sort_by { |code| Procedure.order(code) }].compact.uniq
      end

      # The `Procedures` list does not carry `00`.
      def named_code(code) = procedure_names.key?(code) ? wording.named_procedure(code) : code

      def code_options
        codes.map do |code|
          name = code == ProcedureForm::TEST_CODE ? t('admin.declaration.procedures.form.test_name') : procedure_names[code]
          ComboboxComponent::Option.new(value: code, code:, name:, label: name ? ProcedureComponent.label(code, name, limit: nil) : code)
        end
      end

      def code_titles
        @code_titles ||= begin
          english = code_lists.procedure_names(lang: :en)
          french = code_lists.procedure_names(lang: :fr)
          (english.keys | french.keys).index_with { |code| { en: english[code], fr: french[code] }.compact }
        end
      end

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
