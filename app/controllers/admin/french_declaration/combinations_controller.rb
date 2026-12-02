module Admin
  module FrenchDeclaration
    # Combinations of several evidence types meeting one requirement together.
    class CombinationsController < BaseController
      def create
        form = ::FrenchDeclaration::CombinationForm.new(combination_params)
        return render_requirement(opened: :combination, combination_form: form, status: :unprocessable_content) unless form.valid?

        save(form, nil, :'admin.french_declaration.combinations.create.saved')
      end

      def edit = edit_form(::FrenchDeclaration::CombinationForm.from(combination))

      def update
        edit_form(::FrenchDeclaration::CombinationForm.new(combination_params))
        return render :edit, status: :unprocessable_content unless @form.valid?

        departing = DeclarationKeeping::SaveCombination.departing_types(combination, @form.evidence_types)
        return confirm_revision(departing) if departing.any? && !confirmed?

        save(@form, combination, :'admin.french_declaration.combinations.update.saved')
      end

      def destroy
        pruning = Declared::Pruning.new([combination])
        if pruning.departing? && !confirmed?
          return confirm(title: t('admin.french_declaration.combinations.destroy.confirm', name: combination.label),
            departing: pruning.departing_types, url: combination_path)
        end

        outcome = keep(DeclarationKeeping::RemoveCombination, combination:)
        kept(outcome, :'admin.french_declaration.combinations.destroy.removed')
      end

      private

      helper_method :combination

      def combination = @combination ||= requirement.record&.evidence_type_lists&.find(params.expect(:id)) || raise(ActiveRecord::RecordNotFound)

      def combination_path = admin_french_declaration_requirement_combination_path(requirement.uuid, combination)

      def edit_form(form)
        @form = form
        @declared_types = Declared::EvidenceType.order(:id).to_a
      end

      # The revision sent again with its confirmation.
      def confirm_revision(departing)
        confirm(title: t('admin.french_declaration.combinations.update.confirm', name: combination.label), departing:, method: :patch,
          url: combination_path, fields: { 'combination[name_en]' => @form.name_en, 'combination[evidence_type_ids][]' => @form.evidence_type_ids })
      end

      def combination_params = params.expect(combination: [:name_en, { evidence_type_ids: [] }])

      def save(form, combination, notice)
        outcome = keep(DeclarationKeeping::SaveCombination, requirement: requirement.identifier, combination:,
          names: { 'EN' => form.name_en }, evidence_types: form.evidence_types)
        kept(outcome, notice)
      end
    end
  end
end
