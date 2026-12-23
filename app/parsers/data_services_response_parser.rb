# The data services holding an evidence type in a country, as the Data Service
# Directory returns them (chapter 3.1.4).
#
# OOTS runs no SMP: chapter 4.7 has the ebCore party identifier of
# `sdg:AccessService/sdg:Identifier` matched against a statically configured
# PMode.
class DataServicesResponseParser < CommonServicesResponseParser
  DATA_SERVICE = "./rim:Slot[@name='DataServiceEvidenceType']/rim:SlotValue/sdg:DataServiceEvidenceType".freeze

  ADDRESS_LINES = {
    country: 'AdminUnitLevel1', thoroughfare: 'Thoroughfare',
    post_code: 'PostCode', post_city_name: 'PostCityName',
  }.freeze

  # Chapter 3.1.4 §4.4.3.3: « For each EvidenceProviderClassification of the
  # DSD:ERR:0005 a separate answer must be provided by the user ».
  REQUESTED_CLASSIFICATIONS = "./rim:Slot[@name='UserRequestedClassificationConcepts']/rim:SlotValue/" \
                              'rim:Element/sdg:EvidenceProviderClassification'.freeze

  def providers = @read

  attr_reader :data_services

  private

  # Only `DSD:ERR:0005` asks any, in the order the exception writes them: the
  # chapter fixes none.
  def requested_classifications(exception)
    return [] unless attribute(exception, 'code') == ProviderClassificationRequired::CODE

    all(exception, REQUESTED_CLASSIFICATIONS).map { |classification| build_classification(classification) }
  end

  # Asked by the directory, or published with the value a service matched
  # (chapter 3.1.4 §4.3.2).
  def build_classification(classification)
    identifier = at(classification, './sdg:Identifier')

    EvidenceProviderClassification.new(
      id: identifier&.text&.strip,
      scheme_id: attribute(identifier, 'schemeID'),
      type: text(classification, './sdg:Type'),
      value_expression: text(classification, './sdg:ValueExpression'),
      descriptions: by_language(all(classification, './sdg:Description')),
      supported_value: supported_value(classification),
    )
  end

  def supported_value(classification)
    text(classification, './sdg:SupportedValue/sdg:StringValue') ||
      text(classification, './sdg:SupportedValue/sdg:BooleanValue')
  end

  # The providers are what `@read` holds, so that an answer whose records carry
  # no access service is rejected as unreadable: `R-DSD-RESP-S014` makes
  # `sdg:AccessService` mandatory.
  def read
    @data_services = records(DATA_SERVICE).map { |declared| build_service(declared) }
    @data_services.flat_map(&:providers)
  end

  def build_service(declared)
    DataService.new(
      id: text(declared, './sdg:Identifier'),
      evidence_type_classification: text(declared, './sdg:EvidenceTypeClassification'),
      **distributed_as(declared),
      level_of_assurance: text(declared, './sdg:AuthenticationLevelOfAssurance'),
      descriptions: by_language(all(declared, './sdg:Title')),
      details: by_language(all(declared, './sdg:Description')),
      providers: all(declared, './sdg:AccessService').map { |service| build(service) },
      classifications: all(declared, './sdg:EvidenceProviderClassification').map { |found| build_classification(found) },
    )
  end

  # Read from the one distribution `DataService.requested_format` picks: chapter
  # 4.5.1 §3.5 has only « distributions which the data service is able to
  # provide » requested, and a path anchored higher would take the format of one
  # and the data model of another.
  #
  # R-DSD-RESP-S027 makes the element mandatory, so its absence is stated apart
  # from a value left empty, which `text` answers nil for alike.
  def distributed_as(declared)
    distributions = all(declared, './sdg:DistributedAs').map { |published| build_distribution(published) }
    return { distribution_published: false } if distributions.empty?

    requested = DataService.requested_format(distributions.filter_map(&:format))
    chosen = distributions.find { |distribution| distribution.format == requested }

    {
      distribution_published: true, distributions:,
      distribution_format: requested,
      distribution_language: chosen.language,
      distribution_conforms_to: chosen.conforms_to,
    }
  end

  def build_distribution(published)
    Distribution.new(
      format: text(published, './sdg:Format'),
      language: text(published, './sdg:Language'),
      conforms_to: text(published, './sdg:ConformsTo'),
    )
  end

  def build(service)
    publisher = at(service, './sdg:Publisher')

    EvidenceProvider.new(
      identifier: identity(publisher, :announced_provider_identity),
      access_point: access_point(service),
      descriptions: by_language(all(publisher || service, './sdg:Name')),
      address: address(publisher),
    ).validate!(:announced_provider, error: CommonServicesError)
  end

  def identity(scope, subject)
    identifier = scope && at(scope, './sdg:Identifier')

    EbmsIdentity.new(id: identifier&.text&.strip, type_id: attribute(identifier, 'schemeID'))
      .validate!(subject, error: CommonServicesError)
  end

  def access_point(service)
    identifier = at(service, './sdg:Identifier')

    AccessPoint.new(
      id: identifier&.text&.strip,
      type_id: attribute(identifier, 'schemeID'),
      descriptions: by_language(all(service, './sdg:Name')),
      conforms_to: all(service, './sdg:ConformsTo').map { |version| version.text.strip },
    ).validate!(:announced_access_point, error: CommonServicesError)
  end

  # Read and validated rather than left to its default, which is France: the
  # provider this describes is a foreign one.
  def address(publisher)
    found = publisher && at(publisher, './sdg:Address')
    written = ADDRESS_LINES.transform_values { |element| found && text(found, "./sdg:#{element}") }

    Address.new(**written)
      .validate!(:announced_provider_address, error: CommonServicesError)
  end
end
