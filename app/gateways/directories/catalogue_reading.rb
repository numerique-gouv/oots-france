module Directories
  # What the console reads of a set of requirements and of the evidence type
  # lists published for them, whether one instance of the Evidence Broker
  # answered them or several: `Catalogue` reads one, `Federation` joins them.
  # The includer answers `requirements` and `evidence_type_lists(requirement)`.
  module CatalogueReading
    def requirement(uuid) = requirements.find { |found| found.uuid == uuid }

    def declarations = requirements.flat_map(&:reference_frameworks)

    def procedures = @procedures ||= Procedure.group(declarations)

    def procedure(code) = procedures.find { |found| found.code == code }

    def countries = declarations.filter_map { |declared| declared.country.presence }.uniq.sort

    def procedures_in(country_code) = Procedure.group(declarations_in(country_code))

    def declarations_in(country_code) = declarations.select { |declared| declared.country == country_code }

    # The directory nests a declaration in every requirement it rests on, under
    # one identifier: each identifier of a country's declarations, with one copy
    # per requirement, in the order of their procedure codes.
    def declarations_by_id(country_code)
      procedures_in(country_code)
        .flat_map { |procedure| procedure.declarations.group_by(&:id).values }
        .index_by { |same| same.first.id }
    end

    # What a country publishes as a provider. One entry per UUID: an instance
    # may give one requirement under several identifiers, each asked apart.
    def published_in(country_code)
      requirements.group_by(&:uuid).values.filter_map do |same|
        published = same.flat_map { |requirement| evidence_type_lists(requirement) }
          .select { |list| list.country == country_code }

        [same.first, published] if published.any?
      end
    end

    # The other way round: the countries publishing for one requirement. Sorted
    # here rather than in the page, a listing of jurisdictions having no order
    # of its own to read.
    def publishing_countries(requirement)
      evidence_type_lists(requirement).filter_map { |list| list.country.presence }.uniq.sort
    end
  end
end
