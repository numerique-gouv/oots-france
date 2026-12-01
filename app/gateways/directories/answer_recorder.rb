module Directories
  # Keeps every body a `CommonServicesQuery` reads, under the key
  # `RecordedQuery` will look it up by, with the version it answered under.
  #
  # Told before the body is parsed: the refusals the public page states — a
  # `DSD:ERR:0001`, `0002` or `0005` — arrive as signed answers, and the page
  # replays them through the same parser. A query asked again under another
  # version replaces what the first one answered.
  class AnswerRecorder
    Recorded = Data.define(:body, :specification)

    attr_reader :answers

    def initialize
      @answers = {}
    end

    def call(parameters, body, specification)
      @answers[DirectorySnapshot::Answer.key(parameters)] = Recorded.new(body:, specification:)
    end
  end
end
