module DirectoryLookup
  # A procedure is ours, where the evidence types satisfying it belong to the
  # country being asked: getting those two the wrong way round is a mistake no
  # answer reveals.
  class FetchRequirements < ApplicationInteractor
    include Refusing

    def call
      context.requirements = published
      context.requirement = chosen
    rescue CommonServicesError => e
      refuse(e)
    end

    private

    def published
      context.evidence_broker.requirements(
        procedure_code: context.procedure_code, country_code: ::Declaration::COUNTRY,
      )
    end

    # A request takes the first requirement that publishes types instead, which
    # this step cannot know: it has not asked for any yet. So the two part
    # company on a procedure whose leading requirement publishes nothing.
    def chosen
      context.requirements.find { |found| found.uuid == context.requirement_id } || context.requirements.first
    end
  end
end
