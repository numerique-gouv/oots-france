module PortalResolution
  # What the directories publish before any request: chapter 1 §2, requirements
  # 24, 26 and 27. Nothing is opened, nothing sent.
  class Resolve < ApplicationOrganizer
    organize FetchRequirements, FetchCombinations, ResolveEvidenceTypes
  end
end
