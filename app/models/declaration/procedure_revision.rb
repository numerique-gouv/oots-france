class Declaration
  # One French procedure added or changed, applied to what the directories
  # publish for France: a submission replaces all of it (chapter 3.6.3 §3.1),
  # so the change travels inside everything else, as read.
  #
  # A procedure is a `ReferenceFramework` resting on requirements, each linked
  # to it by a `DerivesFromReferenceFramework` association that the message
  # draws from `requirements` (chapter 3.2.5 §5.3.3). What it no longer rests
  # on leaves the message once nothing French names it, a procedure or a
  # combination: the reading holds no other requirement, and a requirement
  # France publishes nothing for has no place in what it submits.
  class ProcedureRevision
    # `wording` is `{ procedure_code:, titles:, … }`, the titles by language, a
    # blank one removing it; its requirements come to `add` and `change` read.
    def initialize(wording:, uuid:)
      @procedure_code, @titles = wording.values_at(:procedure_code, :titles)
      @uuid = uuid
    end

    # A new procedure declaration of France, under a fresh UUID
    # (`R-EB-SUB-C015`), with its jurisdiction (`R-LCM-SUB-S070`).
    # `requirements` are the `Declaration::Requirement`s it rests on, as the
    # Evidence Broker publishes them.
    def add(declaration, requirements)
      framework = ReferenceFramework.new(identifier: @uuid.next, titles: Revision.worded({}, @titles), descriptions: {},
        procedure_code: @procedure_code, country: Declaration::COUNTRY, requirements: requirements.map(&:key))

      settled(declaration.with(reference_frameworks: [*declaration.reference_frameworks, framework]), requirements)
    end

    # The procedure declaration `identifier` names, which keeps it, and its
    # descriptions and titles in other languages, as read.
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
