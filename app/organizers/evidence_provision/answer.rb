module EvidenceProvision
  # The first four steps stand apart from the rest: what they refuse cannot be
  # answered at all — an exception response would have to carry the very value
  # being refused, or one the request never gave — where everything
  # `ChooseAnswer` turns away becomes an exception response that does go back.
  class Answer < ApplicationOrganizer
    organize RejectUnidentifiedRequest, RejectMalformedIdentifiers, RejectUnaddressableRequest,
      RejectUnanswerableRequester, ChooseAnswer, SubmitAnswer, JournalAnswer, ConcludePreview
  end
end
