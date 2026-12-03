module PortalResolution
  # What the directories publish for a procedure in a country, before any
  # request: its requirements, the combinations of evidence types meeting each
  # there, and for each type its provider or the questions asked first —
  # chapter 1 §2, requirements 24, 26 and 27. Nothing is opened, nothing sent.
  class Resolve < ApplicationOrganizer
    organize FetchRequirements, FetchCombinations, ResolveEvidenceTypes
  end
end
