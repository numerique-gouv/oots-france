# The envelope every Common Services answer shares (chapter 3.6.2).
#
# The HTTP status says nothing: success and refusal both arrive as 200, and the
# specification requires the body to be read whatever the code. What decides is
# `query:QueryResponse/@status`, and a refusal names itself in the `code` of
# its `rs:Exception` — `EB:ERR:0001`, `DSD:ERR:0005`…
#
# `CommonServicesQuery` caches the parser itself, which the Rails stores
# serialise with `Marshal`. The document is dropped once read: `Marshal`
# refuses a Nokogiri node, and everything a caller reads is read at
# construction.
class CommonServicesResponseParser
  include SlotReading

  # Part of the cache key. Raise it when a parser, or a model it builds,
  # changes what it holds, so that an entry of the previous shape, which a file
  # store keeps across a deployment, is not read back for up to an hour.
  READING_FORMAT = 1

  SUCCESS = 'urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Success'.freeze

  # Both Evidence Broker queries of chapter 3.2.4 echo the same slot: one
  # answers the requirements of a procedure, the other the evidence types that
  # satisfy one of them, and each wraps its record in a `sdg:Requirement`.
  REQUIREMENT = "./rim:Slot[@name='Requirement']/rim:SlotValue/sdg:Requirement".freeze

  # Whether a body is a RegRep refusal, which chapter 3.6.2 §2.5 has read
  # whatever the HTTP status it came with.
  def self.refusal?(body)
    response = Nokogiri::XML(body.to_s).at_xpath('/query:QueryResponse', OotsNamespaces::NAMESPACES)
    response.present? && response['status'] != SUCCESS
  end

  # `specification` is the version the query was asked under, which the answer
  # must announce.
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

  # What each subclass makes of the records. Read at construction, and not when
  # the caller first asks: an answer whose envelope is sound but whose records
  # are not is then rejected by the constructor like any other, which is what
  # lets a caller cache what it read on the strength of having built it.
  #
  # A subclass needing state of its own must set it *before* `super`, this
  # running from the parent constructor — the natural order, `super` first,
  # would read it while it is still nil.
  def read = nil

  # Chapter 3.6.2 has the service echo the version it answered in. It answers
  # in the v1.0 shape — which carries no such slot — when **no `Accept-Version`
  # reaches it**, and refuses with an invalid-request exception when it supports
  # none of the versions asked for. This client always sends the header, so what
  # is guarded here is anything that strips or ignores it on the way, and a
  # directory answering off-contract: unchecked, such an answer reads as a
  # success whose slots are all missing, which every parser below would report
  # as « this country has no such evidence » rather than « we did not speak ».
  #
  # A refusal announcing no version is let through to be read by its code: §2.6
  # does not say what version a refusal of the versions asked for announces,
  # and Italy's announces none. One announcing another version is not ours to
  # read. A v1.0 refusal from behind something stripping `Accept-Version` looks
  # the same, and is read by its code too.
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

  # What a refusal asks of the user before the query can be answered, which only
  # the Data Service Directory does.
  def requested_classifications(_exception) = []

  # Both chapters make `message` mandatory (R-DSD-ERR-C020, R-EB-ERR-013) and
  # only the Evidence Broker makes `code` optional. The fallback is therefore
  # for a directory not honouring its own schema, which no rule forbids it
  # from doing, and without which such a refusal would carry an empty message.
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

  # A success that yields nothing is, by default, an answer we failed to read,
  # whatever the depth at which reading gave out — saying so is what keeps « we
  # could not read this » from reaching the caller as « this country has
  # nothing ». A directory with no information to give refuses instead, by
  # `EB:ERR:0001` or `DSD:ERR:0001`, which is rejected above.
  #
  # A directory can nonetheless publish an emptiness on purpose, and a subclass
  # then says so by narrowing this — chapter 3.2.4 has the Evidence Broker
  # answer an explicitly empty `sdg:EvidenceTypeList`.
  #
  # The rule bears on the answer as a whole, which is the level the codes above
  # describe. Two limits follow, both deliberate. A record that publishes no
  # access service breaks `R-DSD-RESP-S014`, which makes `sdg:AccessService`
  # mandatory, so an answer made only of those is reported here as unreadable
  # rather than as a country without a provider — a correspondent is not
  # obliged to honour the rule, and no captured response shows one. And a
  # record that yields nothing while its neighbours yield something is absorbed
  # by the whole, which no rule of the TDD forbids.
  def nothing_readable? = @read.is_a?(Enumerable) && @read.none?

  # What the directories publish is indented, so every reading of an element's
  # text is followed by the same strip.
  def text(scope, path) = text_at(scope, path)&.strip

  # `lang` is an attribute of the SDG profile, not `xml:lang`, so it is read
  # without a namespace.
  def by_language(nodes)
    nodes.to_h { |node| [attribute(node, 'lang'), node.text.strip] }
  end
end
