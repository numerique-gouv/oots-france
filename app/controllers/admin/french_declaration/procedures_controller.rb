module Admin
  module FrenchDeclaration
    class ProceduresController < BaseController
      def index
        @procedures = Declared::ReferenceFramework.includes(:requirements).order(:procedure_code, :id).to_a
      end

      def new
        @form = ::FrenchDeclaration::ProcedureForm.new(procedure_code: ::FrenchDeclaration::ProcedureForm::TEST_CODE)
        prepare_form
      end

      def edit
        @form = ::FrenchDeclaration::ProcedureForm.from(procedure)
        prepare_form
      end

      def create = save(nil, :new)

      def update = save(procedure, :edit)

      def destroy
        unless confirmed?
          return confirm(title: t('admin.french_declaration.procedures.destroy.confirm', name: procedure.label),
            url: admin_french_declaration_procedure_path(procedure), back: admin_french_declaration_procedures_path)
        end

        outcome = keep(DeclarationKeeping::RemoveProcedure, procedure:)
        return refused(outcome, to: admin_french_declaration_procedures_path) if outcome.failure?

        redirect_to admin_french_declaration_procedures_path, notice: :'admin.french_declaration.procedures.destroy.removed', status: :see_other
      end

      private

      helper_method :procedure, :procedure_names

      def procedure = @procedure ||= Declared::ReferenceFramework.find(params.expect(:id))

      def procedure_names = @procedure_names ||= CodeListClient.new.procedure_names(lang: I18n.locale)

      # The code list's procedures, the test code, and the one the procedure
      # holds, whatever the list says of it today.
      def codes = [::FrenchDeclaration::ProcedureForm::TEST_CODE, *procedure_names.keys, *@procedure&.procedure_code].compact.uniq

      def prepare_form
        @form.codes = codes
        @offered = offered_requirements
      end

      def render_refusal(outcome, view)
        flash.now[:alert] = :"interactors.failures.#{outcome.error[:key]}"
        flash.now[:details] = outcome.error[:errors]
        render view, status: :unprocessable_content
      end

      def save(procedure, failed_view)
        @form = ::FrenchDeclaration::ProcedureForm.new(params.expect(procedure: [:procedure_code, :title_en, :title_fr, { requirements: [] }]))
        prepare_form
        return render failed_view, status: :unprocessable_content unless @form.valid?

        outcome = keep(DeclarationKeeping::SaveProcedure, procedure:, attributes: @form.to_declared)
        return render_refusal(outcome, failed_view) if outcome.failure?

        redirect_to admin_french_declaration_procedures_path, notice: :'admin.french_declaration.procedures.save.saved', status: :see_other
      end
    end
  end
end
