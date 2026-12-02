module DeclarationKeeping
  # An evidence type no longer meeting one requirement alone: its combination
  # there goes, and the type with it if no other combination holds it.
  class DetachEvidenceType < Gesture
    private

    def keep
      lists = declared_requirement.evidence_type_lists.select { |list| list.single? && list.evidence_types.include?(context.evidence_type) }
      Declared::Pruning.new(lists).prune!
    end
  end
end
