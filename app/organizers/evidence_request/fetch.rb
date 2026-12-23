module EvidenceRequest
  class Fetch < ApplicationOrganizer
    organize CheckRegistration,
      ResolveEvidenceType,
      ResolveProvider,
      OpenExchange,
      ChooseSpecification,
      SendToGateway
  end
end
