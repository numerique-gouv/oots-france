module Directories
  # Answers as `CommonServicesQuery` does, from a copy of the directories and
  # never from them, each body read under the version it was answered under.
  #
  # A question the copy holds no answer to raises `ActiveRecord::RecordNotFound`
  # — unless it names a country whose instance could not be read when the copy
  # was taken: it then raises what made that reading fail, as the sweep met it,
  # so that a `Federation` sets that country aside exactly as the sweep did.
  class RecordedQuery
    def initialize(snapshot)
      @snapshot = snapshot
    end

    def search(parameters, parser:)
      answer = @snapshot.answer(DirectorySnapshot::Answer.key(parameters))
      parser.new(answer.body, specification: answer.specification)
    rescue ActiveRecord::RecordNotFound
      absence = @snapshot.absence(parameters.stringify_keys['country-code'])
      raise unless absence

      raise absence.error
    end
  end
end
