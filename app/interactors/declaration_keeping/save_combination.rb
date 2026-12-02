module DeclarationKeeping
  # A combination of several evidence types that meet one requirement together
  # (chapter 3.2.5 §5.3, « all included Evidence Types »), new or revised.
  # A type dropped from it that no other combination holds leaves the
  # declaration with its data service.
  class SaveCombination < Gesture
    def self.departing_types(combination, evidence_types)
      return [] if combination.nil?

      (combination.evidence_types - evidence_types).select { |type| type.evidence_type_lists.map(&:id) == [combination.id] }
    end

    private

    def keep
      departing = self.class.departing_types(context.combination, context.evidence_types)
      combination = context.combination || new_combination
      combination.update!(names: revised_names(combination), evidence_types: context.evidence_types)
      departing.each(&:withdraw!)
    end

    def revised_names(combination) = combination.names.merge(context.names).compact_blank

    def new_combination
      requirement = requirement!(context.requirement)
      refuse_answered(requirement)
      Declared::EvidenceTypeList.new(identifier: uuid.next, country: Declaration::COUNTRY, requirement:)
    end
  end
end
