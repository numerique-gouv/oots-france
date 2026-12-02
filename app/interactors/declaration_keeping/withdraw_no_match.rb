module DeclarationKeeping
  class WithdrawNoMatch < Gesture
    private

    def keep = declared_requirement.evidence_type_lists.no_match.destroy_all
  end
end
