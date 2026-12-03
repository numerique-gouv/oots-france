# The combined `lcm:SubmitObjectsRequest` of chapter 3.6.3 §3.2 — « Combined:
# DSD + EB + Codelist (optional) » —, rendered from France's declaration: the
# objects of the Evidence Broker (chapter 3.2.5 §5.2) and those of the Data
# Service Directory (chapter 3.1.6 §6.3), each classified, then the
# associations linking them (§5.3 and §6.4), in the order of the Commission's
# combined example. No classification scheme: France publishes none.
#
# The `id` of the request and those of the objects, which the associations
# name, are drawn once per builder, never taken from an answer of the
# directories; those of the classifications and the associations at each
# rendering. §3.2 asks for a UUID v4 `urn:uuid:` (`R-LCM-SUB-S059`).
class SubmitObjectsRequestBuilder < ApplicationBuilder
  SPECIFICATION_IDENTIFIER = 'oots-cs:v2.0'.freeze

  ASSOCIATION_TYPE = 'urn:oasis:names:tc:ebxml-regrep:AssociationType:'.freeze

  Association = Data.define(:type, :source, :target)

  attr_reader :declaration

  def initialize(declaration:, uuid: UuidGenerator.new)
    @declaration = declaration
    @uuid = uuid
  end

  def drawn_id = "urn:uuid:#{@uuid.next}"

  # The `id` of the request, which the response of §3.3 names as its
  # `requestId`: drawn once, so that whoever keeps the submission keeps the
  # value the message carries.
  def request_id = "urn:uuid:#{request_uuid}"

  def request_uuid = @request_uuid ||= @uuid.next

  # Raises on a link to an object the declaration does not hold: R-LCM-SUB-S042
  # refuses an association whose end is missing from the message.
  def id(kind, key) = object_ids.fetch(kind).fetch(key)

  def associations = [*containments, *fulfilments, *derivations, *provided_access_services, *provisions]

  # The lines of `sdg:Address`, in the order of the SDG schema.
  def address_lines(provider) = provider.address.slice(*Declaration::EvidenceProvider::ADDRESS_LINES)

  protected

  def template_name = 'submit_objects_request.xml.erb'

  private

  def object_ids
    @object_ids ||= Declaration::KINDS.index_with do |kind|
      declaration.public_send(kind).to_h { |entry| [entry.key, drawn_id] }
    end
  end

  def association(type, source, target) = Association.new("#{ASSOCIATION_TYPE}#{type}", source, target)

  def containments
    declaration.evidence_type_lists.flat_map do |list|
      list.evidence_types.map { |type| association('ContainsEvidence', id(:evidence_type_lists, list.key), id(:evidence_types, type)) }
    end
  end

  def fulfilments
    declaration.evidence_type_lists.map do |list|
      association('FulfillsRequirement', id(:evidence_type_lists, list.key), id(:requirements, list.requirement))
    end
  end

  def derivations
    declaration.reference_frameworks.flat_map do |framework|
      framework.requirements.map do |requirement|
        association('DerivesFromReferenceFramework', id(:requirements, requirement), id(:reference_frameworks, framework.key))
      end
    end
  end

  def provisions
    declaration.data_services.map do |service|
      association('ProvidesEvidenceType', id(:evidence_providers, service.evidence_provider), id(:data_services, service.key))
    end
  end

  # Chapter 3.1.6 §6.4 links the access point to the provider, where the
  # declaration holds it per data service: one association per pair.
  def provided_access_services
    declaration.data_services.uniq { |service| [service.evidence_provider, service.access_service] }.map do |service|
      association('UsesAccessService', id(:evidence_providers, service.evidence_provider), id(:access_services, service.access_service))
    end
  end
end
