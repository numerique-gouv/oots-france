class Declaration
  # The data services holding one evidence type, with the provider and the
  # access point of each, as the Data Service Directory answers its query
  # (chapter 3.1.4) — where a submission carries the three apart (chapter 3.1.6
  # §6.3), linked by associations.
  class DataServicesParser < ResponseParser
    Reading = Data.define(:data_service, :evidence_provider, :access_service)

    def data_services = @read

    private

    def read = records(DataServicesResponseParser::DATA_SERVICE).map { |found| read_service(found) }

    def read_service(found)
      identifier = required(text(found, './sdg:Identifier'), 'Identifier', owner: 'sdg:DataServiceEvidenceType')
      reject_unheld(found, owner: identifier)

      access = at(found, './sdg:AccessService')
      publisher = access && at(access, './sdg:Publisher')
      raise CommonServicesError, I18n.t('parsers.declaration.data_services.unattached', identifier:) if publisher.nil?

      provider = read_provider(publisher)
      access_service = read_access_service(access)
      Reading.new(read_data_service(found, identifier, provider, access_service), provider, access_service)
    end

    def read_data_service(found, identifier, provider, access_service)
      DataService.new(
        identifier:,
        evidence_type: required(text(found, './sdg:EvidenceTypeClassification'), 'EvidenceTypeClassification', owner: identifier),
        titles: wordings(found, 'Title'),
        descriptions: wordings(found, 'Description'),
        distributions: all(found, './sdg:DistributedAs').map { |distribution| read_distribution(distribution, identifier) },
        level_of_assurance: text(found, './sdg:AuthenticationLevelOfAssurance').presence,
        notes: wordings(found, 'Note'),
        evidence_provider: provider.key,
        access_service: access_service.key,
      )
    end

    def read_distribution(found, owner)
      {
        'format' => required(text(found, './sdg:Format'), 'Format', owner:),
        'languages' => texts(found, 'Language'),
        'conforms_to' => text(found, './sdg:ConformsTo').presence,
      }
    end

    def read_access_service(found)
      identifier, scheme_id = party(found, owner: 'sdg:AccessService')

      AccessService.new(
        identifier:, scheme_id:,
        names: wordings(found, 'Name'),
        conforms_to: texts(found, 'ConformsTo'),
      )
    end

    def read_provider(found)
      identifier, scheme_id = party(found, owner: 'sdg:Publisher')

      EvidenceProvider.new(
        identifier:, scheme_id:,
        names: wordings(found, 'Name'),
        address: read_address(at(found, './sdg:Address')),
        country: country(found),
      )
    end

    def read_address(found)
      return {} if found.nil?

      EvidenceProvider::ADDRESS_LINES.filter_map { |line| [line, text(found, "./sdg:#{line}")] if at(found, "./sdg:#{line}") }.to_h
    end

    # An access point and a provider are named by an identifier and its scheme together.
    def party(found, owner:)
      identifier = at(found, './sdg:Identifier')

      [required(identifier&.text&.strip, 'Identifier', owner:), required(attribute(identifier, 'schemeID'), 'Identifier/@schemeID', owner:)]
    end
  end
end
