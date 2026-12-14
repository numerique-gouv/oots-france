module PortalResolution
  # What the directories answer, before any request, for one evidence type in
  # one country: whom a request would address and in which formats, the
  # questions the Data Service Directory asks first, or why nobody is named.
  #
  # `values` holds, by question identifier, the codes a `codelist` question
  # admits, `[[name, code], …]` — nil for a list that could not be read.
  Outcome = Data.define(:status, :provider, :formats, :questions, :values) do
    def self.requestable(provider, formats) = new(status: :requestable, provider:, formats:)

    def self.line_not_spoken(provider, formats) = new(status: :line_not_spoken, provider:, formats:)

    def self.unannounced_specification(provider, formats)
      new(status: :unannounced_specification, provider:, formats:)
    end

    def self.classification_required(questions, values) = new(status: :classification_required, questions:, values:)

    def self.no_provider = new(status: :no_provider)

    def self.directory_unanswered = new(status: :directory_unanswered)

    def initialize(status:, provider: nil, formats: [], questions: [], values: {})
      super
    end

    def line_not_spoken? = status == :line_not_spoken

    def unannounced_specification? = status == :unannounced_specification

    def classification_required? = status == :classification_required
  end
end
