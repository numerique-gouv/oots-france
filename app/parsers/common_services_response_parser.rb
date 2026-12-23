# The envelope every Common Services answer shares (chapter 3.6.2). Success and
# refusal both arrive as HTTP 200, and the specification requires the body to be
# read whatever the code: `query:QueryResponse/@status` decides.
#
# The Rails cache stores serialise the parser with `Marshal`, which refuses a
# Nokogiri node: the document is dropped once read.
class CommonServicesResponseParser
  include SlotReading

  # Part of the cache key. Raise it when a parser, or a model it builds, changes
  # what it holds: a file store keeps the previous shape across a deployment.
  READING_FORMAT = 1

  SUCCESS = 'urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Success'.freeze

  # Both Evidence Broker queries of chapter 3.2.4 echo this slot.
  REQUIREMENT = "./rim:Slot[@name='Requirement']/rim:SlotValue/sdg:Requirement".freeze

  # Chapter 3.6.2 §2.5 has a RegRep refusal read whatever the HTTP status it came
  # with.
  def self.refusal?(body)
    response = Nokogiri::XML(body.to_s).at_xpath('/query:QueryResponse', OotsNamespaces::NAMESPACES)
    response.present? && response['status'] != SUCCESS
  end

  def initialize(body, specification: CommonServicesSpecification::IDENTIFIER)
    @specification = specification
    @response = at(Nokogiri::XML(body), '/query:QueryResponse')
    raise CommonServicesError, I18n.t('parsers.common_services_response.not_a_query_response') if @response.nil?

    reject_unless_expected_version
    reject_unless_successful
    @read = read
    reject_unless_read_something
    remove_instance_variable(:@response)
  end

  private

  # A subclass needing state of its own sets it *before* `super`: this runs from
  # the parent constructor, and with `super` first it would read nil.
  def read = nil

  # Chapter 3.6.2 has the service echo the version it answered in, and answer in
  # the v1.0 shape, which carries no such slot, when no `Accept-Version` reaches
  # it. Unchecked, such an answer reads as a success whose slots are all missing,
  # reported as « this country has no such evidence » rather than « we did not
  # speak ».
  #
  # A refusal announcing no version is read by its code: §2.6 does not say what
  # version a refusal of the versions asked for announces, and Italy's announces
  # none.
  def reject_unless_expected_version
    announced = text(response, "./rim:Slot[@name='SpecificationIdentifier']/rim:SlotValue/rim:Value")
    return if announced == @specification
    return if announced.blank? && attribute(response, 'status') != SUCCESS

    raise CommonServicesError,
      I18n.t('parsers.common_services_response.unexpected_version',
        announced: announced.presence || I18n.t('parsers.common_services_response.unnamed_version'),
        expected: @specification)
  end

  attr_reader :response, :specification

  def reject_unless_successful
    return if attribute(response, 'status') == SUCCESS

    exception = at(response, './rs:Exception')
    raise CommonServicesError, I18n.t('parsers.common_services_response.refused_without_reason') if exception.nil?

    code = attribute(exception, 'code').presence

    raise CommonServicesError.new(refusal(exception, code), code:, classifications: requested_classifications(exception))
  end

  def requested_classifications(_exception) = []

  # Both chapters make `message` mandatory (R-DSD-ERR-C020, R-EB-ERR-013) and
  # only the Evidence Broker makes `code` optional: the fallback is for a
  # directory not honouring its own schema.
  def refusal(exception, code)
    said = [code, attribute(exception, 'message')].compact_blank.join(' : ')

    said.presence || I18n.t('parsers.common_services_response.refused', detail: exception.to_xml.squish)
  end

  def registry_objects = all(response, './rim:RegistryObjectList/rim:RegistryObject')

  def records(path) = registry_objects.filter_map { |object| at(object, path) }

  def reject_unless_read_something
    return unless nothing_readable?

    raise CommonServicesError,
      I18n.t('parsers.common_services_response.nothing_readable', count: registry_objects.size)
  end

  # A directory with no information to give refuses by `EB:ERR:0001` or
  # `DSD:ERR:0001`, so a success that yields nothing is an answer we failed to
  # read, not « this country has nothing ».
  #
  # Chapter 3.2.4 has the Evidence Broker answer an explicitly empty
  # `sdg:EvidenceTypeList`, which a subclass admits by narrowing this.
  #
  # A record that publishes no access service breaks `R-DSD-RESP-S014`, so an
  # answer made only of those is reported as unreadable rather than as a country
  # without a provider: a correspondent is not obliged to honour the rule.
  def nothing_readable? = @read.is_a?(Enumerable) && @read.none?

  # What the directories publish is indented.
  def text(scope, path) = text_at(scope, path)&.strip

  # `lang` is an attribute of the SDG profile, not `xml:lang`, so it is read
  # without a namespace.
  def by_language(nodes)
    nodes.to_h { |node| [attribute(node, 'lang'), node.text.strip] }
  end
end
