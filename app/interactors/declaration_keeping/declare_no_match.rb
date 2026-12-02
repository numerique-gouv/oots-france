module DeclarationKeeping
  # France saying it knows no evidence of its own meets a requirement: a
  # combination with no evidence type, R-EB-SUB-C043 (FATAL) fixing its
  # `MatchType` to `NoMatch`. It says something only alone, so it is refused
  # beside any other combination.
  class DeclareNoMatch < Gesture
    private

    def keep
      requirement = requirement!(context.requirement)
      fail_with_error(:requirement_already_answered) if requirement.evidence_type_lists.exists?

      Declared::EvidenceTypeList.create!(
        identifier: uuid.next, match_type: Declared::EvidenceTypeList::NO_MATCH, country: Declaration::COUNTRY, requirement:,
      )
    end
  end
end
