module DeclarationKeeping
  # An evidence type already declared meeting one more requirement alone:
  # only the combination of that type is born.
  class AnswerAlone < Gesture
    private

    def keep
      requirement = requirement!(context.requirement)
      refuse_answered(requirement)
      return if requirement.evidence_type_lists.any? { |list| list.single? && list.evidence_types.include?(context.evidence_type) }

      single_list(requirement, context.evidence_type)
    end
  end
end
