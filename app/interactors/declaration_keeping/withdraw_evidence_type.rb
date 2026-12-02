module DeclarationKeeping
  # An evidence type leaving the declaration, its data service and its
  # combinations of it alone with it. Refused while a combination of several
  # holds it: that combination would no longer say what it says.
  class WithdrawEvidenceType < Gesture
    private

    def keep
      evidence_type = context.evidence_type
      compound = evidence_type.evidence_type_lists.select(&:compound?)
      fail_with_error(:evidence_type_in_compound, errors: compound.map(&:label)) if compound.any?

      Declared::Pruning.new(evidence_type.evidence_type_lists.to_a).prune!
      evidence_type.withdraw! unless evidence_type.destroyed?
    end
  end
end
