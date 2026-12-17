module DeclarationSubmitting
  # One French procedure added or changed from the console, and submitted with
  # everything else France publishes; `PublishRevisionJob` runs it.
  class PublishProcedure < ApplicationOrganizer
    organize ReviseProcedure, Submit
  end
end
