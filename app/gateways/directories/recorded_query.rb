module Directories
  # A question naming a country whose instance could not be read when the copy
  # was taken raises what made that reading fail, so that a `Federation` sets
  # that country aside exactly as the sweep did.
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
