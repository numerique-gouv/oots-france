module DeclarationSubmitting
  # One French evidence type added or changed from the console, and submitted at
  # once with everything else France publishes.
  class PublishEvidenceType < ApplicationOrganizer
    organize Revise, Submit
  end
end
