class Declaration
  # A submission replaces all France publishes (chapter 3.6.3 §3.1), so a
  # revision travels inside everything else, as read.
  #
  # A procedure is a `ReferenceFramework` resting on requirements, each linked
  # to it by a `DerivesFromReferenceFramework` association that the message
  # draws from `requirements` (chapter 3.2.5 §5.3.3). A requirement leaves the
  # message once nothing French names it, a procedure or a combination: one
  # France publishes nothing for has no place in what it submits.
  class ProcedureRevision
    def initialize(wording:, uuid:)
      @procedure_code, @titles = wording.values_at(:procedure_code, :titles)
      @uuid = uuid
    end

    # A fresh UUID (`R-EB-SUB-C015`), and the jurisdiction (`R-LCM-SUB-S070`).
    def add(declaration, requirements)
      framework = ReferenceFramework.new(identifier: @uuid.next, titles: Revision.worded({}, @titles), descriptions: {},
        procedure_code: @procedure_code, country: Declaration::COUNTRY, requirements: requirements.map(&:key))

      settled(declaration.with(reference_frameworks: [*declaration.reference_frameworks, framework]), requirements)
    end

    def change(declaration, identifier, requirements)
      changed = published(declaration, identifier).then do |framework|
        framework.with(titles: Revision.worded(framework.titles, @titles), procedure_code: @procedure_code,
          requirements: requirements.map(&:key))
      end
      frameworks = declaration.reference_frameworks.map { |found| found.key == identifier ? changed : found }

      settled(declaration.with(reference_frameworks: frameworks), requirements)
    end

    private

    def published(declaration, identifier)
      framework = declaration.reference_frameworks.find { |found| found.key == identifier }
      raise Revision::Refusal.new(:procedure_unpublished, [identifier]) if framework.nil?

      framework
    end

    def settled(declaration, requirements)
      named = declaration.reference_frameworks.flat_map(&:requirements) | declaration.evidence_type_lists.map(&:requirement)
      held = (declaration.requirements + requirements).uniq(&:key)

      declaration.with(requirements: held.select { |requirement| requirement.key.in?(named) })
    end
  end
end
