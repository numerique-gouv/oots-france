module Admin
  module FrenchDeclaration
    # A new evidence type is declared from the requirement it meets, in one
    # form on that requirement's page; one already declared is revised on a
    # page of its own, and comes back to the requirement it was opened from.
    class EvidenceTypesController < BaseController
      def create
        form = ::FrenchDeclaration::EvidenceTypeForm.new(evidence_type_params)
        form.requirements = (form.requirements + [requirement.identifier]).uniq
        return render_requirement(opened: :evidence_type, evidence_type_form: form, status: :unprocessable_content) unless form.valid?

        outcome = keep(DeclarationKeeping::DeclareEvidenceType, attributes: form.to_declared)
        kept(outcome, :'admin.french_declaration.evidence_types.create.declared')
      end

      def edit
        @form = ::FrenchDeclaration::EvidenceTypeForm.from(evidence_type)
      end

      def update
        @form = ::FrenchDeclaration::EvidenceTypeForm.new(evidence_type_params.except(:requirements))
        return render :edit, status: :unprocessable_content unless @form.valid?

        outcome = keep(DeclarationKeeping::ReviseEvidenceType, evidence_type:, attributes: @form.to_declared)
        return refused(outcome, to: edit_admin_french_declaration_evidence_type_path(evidence_type, from: origin)) if outcome.failure?

        redirect_to destination, notice: :'admin.french_declaration.evidence_types.update.revised', status: :see_other
      end

      def destroy
        return confirm_withdrawal unless confirmed?

        outcome = keep(DeclarationKeeping::WithdrawEvidenceType, evidence_type:)
        return refused(outcome, to: destination) if outcome.failure?

        redirect_to admin_french_declaration_root_path, notice: :'admin.french_declaration.evidence_types.destroy.withdrawn', status: :see_other
      end

      private

      helper_method :evidence_type, :origin, :destination

      def evidence_type = @evidence_type ||= Declared::EvidenceType.find(params.expect(:id))

      # The requirement page the type was opened from, by its last segment.
      def origin = params[:from].to_s[SemanticRepositoryAsset::UUID]

      def destination = origin ? admin_french_declaration_requirement_path(origin) : admin_french_declaration_root_path

      def confirm_withdrawal
        confirm(title: t('admin.french_declaration.evidence_types.destroy.confirm', name: evidence_type.label), departing: [evidence_type],
          url: admin_french_declaration_evidence_type_path(evidence_type, from: origin), back: destination)
      end

      def evidence_type_params
        params.expect(evidence_type: [:title_en, :title_fr, :description_en, :description_fr, :level_of_assurance,
                                      { formats: [], requirements: [] }])
      end
    end
  end
end
