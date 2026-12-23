module Directories
  # Told before the body is parsed: the refusals the public page states — a
  # `DSD:ERR:0001`, `0002` or `0005` — arrive as signed answers, and the page
  # replays them through the same parser.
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
