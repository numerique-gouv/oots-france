module DeclarationSubmitting
  # One French evidence type added or changed from the console, and submitted
  # with everything else France publishes; `PublishRevisionJob` runs it.
  class PublishEvidenceType < ApplicationOrganizer
    organize Revise, Submit
  end
end
