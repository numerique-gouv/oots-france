require 'rails_helper'

RSpec.describe EvidenceRequestBuilder do
  subject(:request) { described_class.new(**attributes).render }

  let(:attributes) do
    {
      requester: EvidenceRequester.french(id: '00000000000002', name: "Ministère de l'enseignement supérieur"),
      provider: EvidenceProvider.new(
        identifier: EbmsIdentity.new(id: 'DE73524311', type_id: 'urn:cef.eu:names:identifier:EAS:9930'),
        descriptions: { 'EN' => 'Civil Registration Office Berlin I' },
      ),
      beneficiary: NaturalPerson.new(
        level_of_assurance: 'Substantial', eidas_identifier: 'FR/DE/123123123',
        family_name: 'Dupont', given_name: 'Jean', date_of_birth: '1992-10-22',
        place_of_birth: 'Aarhus', gender: 'Male',
      ),
      requirement: Requirement.new(
        id: 'https://sr.oots.tech.ec.europa.eu/requirements/f8a6a284-34e9-42c7-9733-63b5c4f4aa42',
        descriptions: { 'EN' => 'Proof of tertiary education diploma/certificate/degree' },
        details: { 'EN' => 'Proof that the person holds a diploma awarded by a tertiary education institution.' },
      ),
      data_service: DataService.new(
        id: '41170824-15d9-4c16-984e-63b75b937b8c',
        evidence_type_classification:
          'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/DE/ca8afed6-2dc0-422a-a931-d21c3d8d370e',
        distribution_format: 'application/pdf',
        distribution_language: 'EN',
        descriptions: { 'EN' => 'Certificate of Birth' },
        details: { 'EN' => 'Birth certificate issued by the civil registration office.' },
      ),
      procedure_code: ProcedureCode::DIPLOMA_RECOGNITION,
      clock: instance_double(Clock, now: Time.utc(2026, 8, 6, 10)),
      uuid: instance_double(UuidGenerator, next: '1a2b3c4d-0000-4000-8000-000000000000'),
    }
  end

  it 'renders the request as the reference message has it' do
    expect(request).to be_equivalent_xml_to(reference_message('requete'))
  end

  it 'is well-formed XML' do
    expect(Nokogiri::XML(request).errors).to be_empty
  end

  # OOTS-France is not the requester: it relays on its behalf, and the TDD have
  # it declare itself as a second agent so the exchange records who carried it.
  it 'declares OOTS-France alongside the requester, as intermediary platform' do
    classifications = Nokogiri::XML(request)
      .xpath('//sdg:Agent/sdg:Classification', 'sdg' => 'http://data.europa.eu/p4s')
      .map(&:text)

    expect(classifications).to eq(%w[ER IP])
  end

  # An address is required on the requester (R-EDM-REQ-C073); the provider of a
  # request is merely designated, and carries neither address nor
  # classification.
  it 'gives an address to the requester and none to the provider' do
    document = Nokogiri::XML(request)
    namespaces = { 'sdg' => 'http://data.europa.eu/p4s', 'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0' }
    provider = document.at_xpath('//rim:Slot[@name="EvidenceProvider"]', namespaces)

    expect(document.xpath('//sdg:Address', namespaces).size).to eq(1)
    expect(provider.xpath('.//sdg:Address', namespaces)).to be_empty
  end

  # CA5 and CA8 of OOTS-181. The demonstration procedure is a requester like any
  # other, and its entry in `DONNEES_REQUETEURS` is the whole of what the `ER`
  # agent is written from: nothing here is written for it in particular.
  describe 'the demonstration procedure as requester' do
    subject(:agent) do
      Nokogiri::XML(described_class.new(**attributes, requester: demonstration).render)
        .at_xpath('//sdg:Agent', 'sdg' => 'http://data.europa.eu/p4s')
    end

    let(:demonstration) do
      Directories::EvidenceRequesters.new(
        { '00000000000003' => { 'nom' => 'Université de démonstration', 'url' => 'http://oots.test/demo' } },
        demo_ids: ['00000000000003'],
      ).find('00000000000003')
    end

    # `R-EDM-REQ-C109` (FATAL) rend l'attribut `lang` obligatoire, `C108` le
    # tient à la liste `LanguageCode` : la valeur est là, et c'en est une.
    it 'names it in a language it declares' do
      name = agent.at_xpath('sdg:Name', 'sdg' => 'http://data.europa.eu/p4s')

      expect(name.text).to eq('Université de démonstration')
      expect(name['lang']).to eq('FR')
    end

    # `R-EDM-REQ-C012` (FATAL) borne les schémas admis, dont celui-ci ; France
    # publie ses SIRET sous le code EAS `0009`.
    it 'identifies it by its SIRET, under the EAS scheme France publishes' do
      identifier = agent.at_xpath('sdg:Identifier', 'sdg' => 'http://data.europa.eu/p4s')

      expect(identifier.text).to eq('00000000000003')
      expect(identifier['schemeID']).to eq('urn:cef.eu:names:identifier:EAS:0009')
    end

    # `R-EDM-REQ-C073` (FATAL) rend l'adresse et son `AdminUnitLevel1`
    # obligatoires dès que la classification vaut `ER` ; `C015` tient la valeur
    # au codage ISO 3166-1 alpha-2.
    it 'gives it the country its classification requires' do
      namespaces = { 'sdg' => 'http://data.europa.eu/p4s' }

      expect(agent.at_xpath('sdg:Classification', namespaces).text).to eq('ER')
      expect(agent.at_xpath('sdg:Address/sdg:AdminUnitLevel1', namespaces).text).to eq('FR')
    end
  end

  # `R-EDM-REQ-S010` (FATAL) makes the slot mandatory, and this deployment only
  # ever issues a request the user asked for, so it is written as given. That
  # the user did ask is held by the two screens, not here; what is held here is
  # that the slot is there, that it says so, and that `IssueDateTime` is the
  # instant of the build — which chapter 4.5.1 §2.7 ties to the gesture.
  it 'declares the explicit request as given, at the moment of building' do
    namespaces = { 'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0' }
    document = Nokogiri::XML(request)

    expect(document.at_xpath('//rim:Slot[@name="ExplicitRequestGiven"]//rim:Value', namespaces).text).to eq('true')
    expect(document.at_xpath('//rim:Slot[@name="IssueDateTime"]//rim:Value', namespaces).text)
      .to eq(attributes.fetch(:clock).now.utc.iso8601(3))
  end

  describe 'the preview flag' do
    it 'is false by default' do
      expect(request).to include('<rim:Value>false</rim:Value>')
    end

    it 'is true when the caller asked for a preview' do
      rendered = described_class.new(**attributes, preview_possible: true).render
      slot = Nokogiri::XML(rendered).at_xpath(
        '//rim:Slot[@name="PossibilityForPreview"]//rim:Value',
        'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0',
      )

      expect(slot.text).to eq('true')
    end
  end

  # R-EDM-REQ-S038 bounds what a requirement may carry, and R-EDM-REQ-C010 and
  # C094 make the `lang` attribute mandatory on each of the two.
  it 'declares the requirement the Evidence Broker named, in every language it published' do
    multilingual = Requirement.new(
      id: 'https://sr.oots.tech.ec.europa.eu/requirements/f8a6a284-34e9-42c7-9733-63b5c4f4aa42',
      descriptions: { 'FI' => 'Testivaatimus', 'EN' => 'Test requirement' },
      details: { 'EN' => 'What it proves' },
    )
    declared = Nokogiri::XML(described_class.new(**attributes, requirement: multilingual).render)
      .at_xpath('//sdg:Requirement', 'sdg' => 'http://data.europa.eu/p4s')

    expect(declared.element_children.map(&:name)).to eq(%w[Identifier Name Name Description])
    expect(declared.element_children.drop(1).pluck('lang')).to eq(%w[EN FI EN])
  end

  # Same loop as the requirement above, on the other slot the directories feed,
  # and bounded by R-EDM-REQ-S045 — nothing but those five elements.
  it 'names the evidence type in every language the directory published' do
    multilingual = DataService.new(
      id: '41170824-15d9-4c16-984e-63b75b937b8c',
      evidence_type_classification:
        'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/DE/ca8afed6-2dc0-422a-a931-d21c3d8d370e',
      distribution_format: 'application/pdf',
      descriptions: { 'EN' => 'Certificate of Birth', 'DE' => 'Geburtsurkunde', 'FR' => 'Acte de naissance',
                      'NL' => 'Geboorteakte' },
      details: { 'EN' => 'What it proves', 'DE' => 'Was sie belegt', 'FR' => 'Ce qu’il prouve', 'NL' => 'Wat het bewijst' },
    )
    declared = Nokogiri::XML(described_class.new(**attributes, data_service: multilingual).render)
      .at_xpath('//sdg:DataServiceEvidenceType', 'sdg' => 'http://data.europa.eu/p4s')

    expect(declared.element_children.map(&:name))
      .to eq(%w[Identifier EvidenceTypeClassification] + (%w[Title] * 4) + (%w[Description] * 4) + %w[DistributedAs])
    expect(declared.xpath('./sdg:Title | ./sdg:Description', 'sdg' => 'http://data.europa.eu/p4s').pluck('lang'))
      .to eq(%w[DE EN FR NL DE EN FR NL])
  end

  it 'names the provider in the alphabetical order of the language codes, whatever their case' do
    multilingual = EvidenceProvider.new(
      identifier: EbmsIdentity.new(id: 'DE73524311', type_id: 'urn:cef.eu:names:identifier:EAS:9930'),
      descriptions: { 'EN' => 'Office', 'NL' => 'Kantoor', 'fr' => 'Bureau', 'DE' => 'Amt' },
    )
    rendered = Nokogiri::XML(described_class.new(**attributes, provider: multilingual).render)
    namespaces = { 'sdg' => 'http://data.europa.eu/p4s', 'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0' }

    expect(rendered.xpath('//rim:Slot[@name="EvidenceProvider"]//sdg:Name', namespaces).pluck('lang'))
      .to eq(%w[DE EN fr NL])
  end

  # Chapter 4.5.1 makes the language « as selected by the requester from the
  # language distributions defined in the DSD » — so there is nothing to write
  # where the directory published none, and the answer then comes in any
  # available language.
  describe 'the language of the evidence asked for' do
    subject(:distribution) do
      Nokogiri::XML(request).at_xpath('//sdg:DistributedAs', 'sdg' => 'http://data.europa.eu/p4s')
    end

    it 'is the one the Data Service Directory published' do
      expect(distribution.element_children.map(&:name)).to eq(%w[Format Language])
      expect(distribution.at_xpath('./sdg:Language', 'sdg' => 'http://data.europa.eu/p4s').text).to eq('EN')
    end

    context 'when the directory published none' do
      subject(:request) do
        silent = DataService.new(
          id: '41170824-15d9-4c16-984e-63b75b937b8c',
          evidence_type_classification:
            'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/DE/ca8afed6-2dc0-422a-a931-d21c3d8d370e',
          distribution_format: 'application/pdf',
        )

        described_class.new(**attributes, data_service: silent).render
      end

      it 'is left out' do
        expect(distribution.element_children.map(&:name)).to eq(%w[Format])
      end
    end
  end

  # R-EDM-REQ-S016: a Query states one subject or the other, never both. The
  # reference message above covers the natural person; this covers the swap.
  describe 'a request about a legal person' do
    subject(:query) do
      Nokogiri::XML(described_class.new(**attributes, beneficiary: LegalPerson.new(
        legal_name: 'Établissements Dupont & Fils', eidas_identifier: 'FR/DE/A2635542Y',
        identifiers: { 'VAT' => 'FR12345678901' },
      )).render).at_xpath('//query:Query', namespaces)
    end

    let(:namespaces) do
      {
        'query' => 'urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0',
        'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0',
        'sdg' => 'http://data.europa.eu/p4s',
        'xsi' => 'http://www.w3.org/2001/XMLSchema-instance',
      }
    end

    # R-EDM-REQ-S034 types the slot value, and R-EDM-REQ-S047 has it carry an
    # `sdg:LegalPerson` of the p4s namespace.
    it 'carries the legal person and no natural person' do
      slot = query.at_xpath('./rim:Slot[@name="LegalPerson"]', namespaces)

      expect(slot.at_xpath('./rim:SlotValue[@xsi:type="rim:AnyValueType"]', namespaces)).to be_present
      expect(slot.at_xpath('.//sdg:LegalPerson/sdg:LegalName', namespaces).text)
        .to eq('Établissements Dupont & Fils')
      expect(query.at_xpath('./rim:Slot[@name="NaturalPerson"]', namespaces)).to be_nil
    end
  end

  # A subject of a type the query has no slot for would otherwise go out as a
  # request stating nothing about whom it is for. `ConfigurationError` and not
  # the bare `KeyError`: no interactor rescues the latter.
  it 'refuses to build a request about a subject it has no slot for' do
    expect { described_class.new(**attributes, beneficiary: 'Dupont').render }
      .to raise_error(ConfigurationError, /String/)
  end

  # Chapter 4.5.1 has the request carry back the data model the DSD published,
  # so that a correspondent asked for a structured format knows which model to
  # produce it against — R-EDM-REQ-C070 and C071 make its absence a warning
  # there, and R-EDM-REQ-C107 makes its presence fatal elsewhere.
  describe 'the data model asked for' do
    subject(:distribution) do
      Nokogiri::XML(described_class.new(**attributes, data_service: published).render)
        .at_xpath('//sdg:DistributedAs', 'sdg' => 'http://data.europa.eu/p4s')
    end

    let(:model) { 'https://sr.oots.tech.ec.europa.eu/datamodels/1c9a2e1e-1f1a-4b0e-9c2b-2f5e6a3d7c40' }
    let(:published) { build(:data_service, distribution_conforms_to: model, distribution_format: format) }

    context 'when the requested format is structured' do
      let(:format) { 'application/xml' }

      it 'is written after the language, where the schema puts it' do
        expect(distribution.element_children.map(&:name)).to eq(%w[Format Language ConformsTo])
        expect(distribution.at_xpath('./sdg:ConformsTo', 'sdg' => 'http://data.europa.eu/p4s').text).to eq(model)
      end
    end

    # R-EDM-REQ-C107 is FATAL on a data model beside an unstructured format, and
    # chapter 4.5.1 asks for the element to be left out — not for the exchange to
    # be abandoned over a value a conformant directory would never have
    # published there (R-DSD-RESP-C067).
    context 'when the requested format is unstructured' do
      let(:format) { 'application/pdf' }

      it 'is left out, and the request is still built' do
        expect(distribution.element_children.map(&:name)).to eq(%w[Format Language])
      end
    end
  end

  # R-EDM-REQ-C119 closes the list of documents a request may ask for alongside
  # the evidence itself.
  describe 'the associated documents asked for' do
    subject(:requested) do
      Nokogiri::XML(described_class.new(**attributes, associated_documents: asked).render)
        .xpath('//sdg:AssociatedDocumentRequest', 'sdg' => 'http://data.europa.eu/p4s')
    end

    context 'when several are asked for' do
      let(:asked) { [AssociatedDocument::TRANSLATION, AssociatedDocument::ANNEX] }

      it 'writes one element each, in the order they were asked for' do
        expect(requested.map(&:text)).to eq(%w[Translation Annex])
      end

      it 'writes them last in the distribution, where the schema puts them' do
        expect(requested.first.parent.element_children.map(&:name))
          .to eq(%w[Format Language AssociatedDocumentRequest AssociatedDocumentRequest])
      end
    end

    # The element is `0..n`, and every caller but the specimen messages asks for
    # none: an empty one would be a value the rule refuses.
    context 'when none is asked for' do
      let(:asked) { [] }

      it 'writes nothing, rather than an empty element' do
        expect(requested).to be_empty
      end
    end

    # Raised and not written: the values come from this deployment's own code,
    # so an unknown one is a mistake here rather than a message to refuse. At
    # render, where the type builder is constructed — nothing is written by then.
    it 'refuses to render a request asking for a document the rule does not name' do
      expect { described_class.new(**attributes, associated_documents: %w[Résumé]).render }
        .to raise_error(ConfigurationError, /Résumé/)
    end
  end

  # The identifier and the two attributes below are all three omissible, and
  # `sdg:PersonType` fixes where each of them sits. The order is asserted and not
  # merely the presence: a schema sequence is what it is, and a correspondent
  # parsing a permuted document refuses it.
  describe 'the beneficiary the request is about' do
    subject(:person) do
      Nokogiri::XML(request).at_xpath('//sdg:Person', 'sdg' => 'http://data.europa.eu/p4s')
    end

    it 'writes the elements in the order the schema sequences them' do
      expect(person.element_children.map(&:name))
        .to eq(%w[LevelOfAssurance Identifier FamilyName GivenName DateOfBirth PlaceOfBirth Gender])
    end

    # R-EDM-REQ-C036 and C037: present, and one of the three the code list
    # publishes. What the beneficiary carries, never a constant.
    it 'carries the level of assurance the beneficiary was authenticated at' do
      expect(person.at_xpath('./sdg:LevelOfAssurance').text).to eq('Substantial')
    end

    # R-EDM-REQ-C041 requires the attribute, R-EDM-REQ-C042 fixes it to `eidas`
    # and R-EDM-REQ-C040 shapes the value: none is rewritten here, the identifier
    # travelling as the requester received it.
    it 'writes the eIDAS identifier as it was received, under its fixed scheme' do
      identifier = person.at_xpath('./sdg:Identifier')

      expect(identifier.text).to eq('FR/DE/123123123')
      expect(identifier['schemeID']).to eq('eidas')
    end

    it 'writes the place of birth and the sex the token carried' do
      expect(person.at_xpath('./sdg:PlaceOfBirth').text).to eq('Aarhus')
      expect(person.at_xpath('./sdg:Gender').text).to eq('Male')
    end

    # An empty element would assert what was never established. R-EDM-REQ-C038
    # only urges the identifier, in the `WARNING` role; what refuses one present
    # and empty is R-EDM-REQ-C040, which is FATAL and hangs on the element
    # itself, so an empty value matches nothing its regular expression admits.
    it 'omits what the token carried none of' do
      expect(person_carrying({}).element_children.map(&:name))
        .to eq(%w[LevelOfAssurance FamilyName GivenName DateOfBirth])
    end

    # Asserted one at a time, and not only both or neither: a template guarding
    # one element with the other's condition would satisfy every case where the
    # two travel together.
    it 'omits the sex of a beneficiary that carries only a place of birth' do
      expect(person_carrying(place_of_birth: 'Aarhus').element_children.map(&:name))
        .to eq(%w[LevelOfAssurance FamilyName GivenName DateOfBirth PlaceOfBirth])
    end

    it 'omits the place of birth of a beneficiary that carries only a sex' do
      expect(person_carrying(gender: 'Male').element_children.map(&:name))
        .to eq(%w[LevelOfAssurance FamilyName GivenName DateOfBirth Gender])
    end

    def person_carrying(optional)
      beneficiary = NaturalPerson.new(
        level_of_assurance: 'Substantial', family_name: 'Dupont', given_name: 'Jean',
        date_of_birth: '1992-10-22', **optional,
      )

      Nokogiri::XML(described_class.new(**attributes, beneficiary:).render)
        .at_xpath('//sdg:Person', 'sdg' => 'http://data.europa.eu/p4s')
    end
  end

  it 'refuses to build a request for a requester with no usable identity' do
    unusable = EvidenceRequester.new(id: '00000000000002', type_id: '  ')

    expect { described_class.new(**attributes, requester: unusable).render }
      .to raise_error(ConfigurationError, /Le requêteur/)
  end

  # The provider name is read from a directory, and the requester name will one
  # day be read from a message a foreign correspondent sent us.
  it 'escapes a name that would otherwise inject an element' do
    hostile = EvidenceProvider.new(
      identifier: EbmsIdentity.new(id: 'DE73524311', type_id: 'urn:cef.eu:names:identifier:EAS:9930'),
      descriptions: { 'EN' => '</sdg:Name><sdg:Injecté/>' },
    )
    rendered = described_class.new(**attributes, provider: hostile).render

    expect(rendered).not_to include('<sdg:Injecté')
    expect(Nokogiri::XML(rendered).errors).to be_empty
  end

  # The wording of a requirement and the title of an evidence type are written
  # by a foreign directory, and nothing vets what a member state publishes there.
  it 'escapes every wording the directories publish' do
    injection = '</sdg:Name><sdg:Injecté/>'
    rendered = described_class.new(
      **attributes,
      requirement: Requirement.new(**attributes[:requirement].attributes.symbolize_keys,
        descriptions: { 'EN' => injection }, details: { 'EN' => injection }),
      data_service: DataService.new(**attributes[:data_service].attributes.symbolize_keys,
        descriptions: { 'EN' => injection }, details: { 'EN' => injection }),
    ).render

    expect(rendered).not_to include('<sdg:Injecté')
    expect(Nokogiri::XML(rendered).errors).to be_empty
  end

  # The two new elements written at once, which nothing else does: each `describe`
  # above exercises one with the other absent, so their relative order rests on
  # the template alone. The XSD sequences them `Format`, `Language*`,
  # `ConformsTo?`, `AssociatedDocumentRequest*`, and a correspondent's parser is
  # entitled to that order.
  it 'writes the data model before the associated documents, as the schema sequences them' do
    structured = build(:data_service,
      distribution_format: 'application/xml',
      distribution_conforms_to: 'https://sr.oots.tech.ec.europa.eu/datamodels/1c9a2e1e-1f1a-4b0e-9c2b-2f5e6a3d7c40')
    rendered = described_class.new(**attributes, data_service: structured,
      associated_documents: [AssociatedDocument::TRANSLATION, AssociatedDocument::ANNEX]).render
    distribution = Nokogiri::XML(rendered).at_xpath('//sdg:DistributedAs', 'sdg' => 'http://data.europa.eu/p4s')

    expect(distribution.element_children.map(&:name))
      .to eq(%w[Format Language ConformsTo AssociatedDocumentRequest AssociatedDocumentRequest])
  end

  # The acceptance directory returns the French student status JSON first and
  # PDF second; France asks for the PDF alone, on either line.
  describe 'the French student status, as the Data Service Directory returns it' do
    let(:student_status) do
      DataServicesResponseParser.new(common_services_answer('dsd_data_services_fr_1e4a95b7').first).data_services.first
    end

    [EdmSpecification::V1_2, EdmSpecification::V2_0].each do |specification|
      it "requests one PDF distribution without a data model, in #{specification.identifier}" do
        rendered = described_class.new(**attributes, data_service: student_status, specification:).render
        distributions = Nokogiri::XML(rendered).xpath('//sdg:DistributedAs', 'sdg' => 'http://data.europa.eu/p4s')

        expect(distributions.size).to eq(1)
        expect(distributions.first.at_xpath('./sdg:Format', 'sdg' => 'http://data.europa.eu/p4s').text)
          .to eq('application/pdf')
        expect(distributions.first.at_xpath('./sdg:ConformsTo', 'sdg' => 'http://data.europa.eu/p4s')).to be_nil
      end
    end
  end

  # Chapter 4.5.1 §3.5: the distribution is « selected by the Evidence Requester
  # during the DSD query process », among those the data service provides. The
  # portal may name it; the request then asks for that one alone, with the
  # language and data model the directory published beside it, on either line.
  describe 'a distribution the portal named' do
    def distributions_of(service, specification)
      rendered = described_class.new(**attributes, data_service: service, specification:).render

      Nokogiri::XML(rendered).xpath('//sdg:DistributedAs', 'sdg' => 'http://data.europa.eu/p4s')
    end

    def child(distribution, name) = distribution.at_xpath("./sdg:#{name}", 'sdg' => 'http://data.europa.eu/p4s')&.text

    let(:captured) do
      DataServicesResponseParser.new(common_services_answer('dsd_data_services_at_cb10c17a').first).data_services.first
    end

    [EdmSpecification::V1_2, EdmSpecification::V2_0].each do |specification|
      it "asks for the XML of the capture alone, without a data model, in #{specification.identifier}" do
        distributions = distributions_of(captured.requesting('application/xml'), specification)

        expect(distributions.size).to eq(1)
        expect(child(distributions.first, 'Format')).to eq('application/xml')
        expect(child(distributions.first, 'ConformsTo')).to be_nil
      end

      it "asks for the PDF of the capture when the portal named nothing, in #{specification.identifier}" do
        expect(child(distributions_of(captured, specification).first, 'Format')).to eq('application/pdf')
      end
    end

    it 'carries the language and data model published with the format named' do
      model = 'https://sr.oots.tech.ec.europa.eu/datamodels/1c9a2e1e-1f1a-4b0e-9c2b-2f5e6a3d7c40'
      published = build(:data_service, distributions: [
        Distribution.new(format: 'application/pdf', language: 'EN'),
        Distribution.new(format: 'application/xml', language: 'FI', conforms_to: model),
      ])

      distribution = distributions_of(published.requesting('application/xml'), EdmSpecification::V2_0).sole

      expect([child(distribution, 'Format'), child(distribution, 'Language'), child(distribution, 'ConformsTo')])
        .to eq(['application/xml', 'FI', model])
    end

    it 'asks for no readable version beside a structured format published without a data model' do
      published = build(:data_service, distributions: [
        Distribution.new(format: 'application/json'), Distribution.new(format: 'application/pdf'),
      ])

      distribution = distributions_of(published.requesting('application/json'), EdmSpecification::V2_0).sole

      expect(distribution.element_children.map(&:name)).to eq(%w[Format])
      expect(child(distribution, 'Format')).to eq('application/json')
    end
  end

  # CA2 of OOTS-200: what a request written on the 1.2 line owes the 1.2.5
  # rules, and what it must leave out because the 1.2.0 profile has no room for
  # it. The whole message is confronted with those rules by `make schematron`;
  # what is held here is each difference, one by one.
  describe 'a request written on the 1.2 line' do
    subject(:request) do
      described_class.new(**attributes, specification: EdmSpecification::V1_2,
        associated_documents: [AssociatedDocument::TRANSLATION]).render
    end

    let(:document) { Nokogiri::XML(request) }
    let(:namespaces) do
      { 'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0', 'sdg' => 'http://data.europa.eu/p4s' }
    end

    # `R-EDM-REQ-C001` @ 1.2.5, a literal equality on the older value.
    it 'declares the version of its own line' do
      value = document.at_xpath("//rim:Slot[@name='SpecificationIdentifier']//rim:Value", namespaces)

      expect(value.text).to eq('oots-edm:v1.2')
    end

    # `R-EDM-REQ-S022` @ 1.2.5, and `R-EDM-REQ-C003` on the code the localised
    # string carries: 2.0.1 made the same slot a plain `rim:StringValueType`.
    it 'holds the procedure code in a localised string, as the 1.2 rules type it' do
      value = document.at_xpath("//rim:Slot[@name='Procedure']/rim:SlotValue", namespaces)
      localised = value.at_xpath('rim:Value/rim:LocalizedString', namespaces)

      expect(value['xsi:type']).to eq('rim:InternationalStringValueType')
      expect(localised['value']).to eq(ProcedureCode::DIPLOMA_RECOGNITION)
      expect(localised['xml:lang']).to eq('EN')
    end

    # The 1.2.0 profile gives `sdg:DistributedAs` a `Format`, a `ConformsTo` and
    # a `Transformation` and nothing else, so both of these are 2.0 elements a
    # 1.2 provider could not read.
    it 'names neither the language of the distribution nor a document beside it' do
      distribution = document.at_xpath('//sdg:DistributedAs', namespaces)

      expect(distribution.at_xpath('sdg:Language', namespaces)).to be_nil
      expect(distribution.at_xpath('sdg:AssociatedDocumentRequest', namespaces)).to be_nil
      expect(distribution.at_xpath('sdg:Format', namespaces).text).to eq('application/pdf')
    end

    # `R-EDM-REQ-C032` @ 1.2.5 admits one at most, where 2.0.1 requires at least
    # one.
    it 'names one distribution at most' do
      expect(document.xpath('//sdg:DistributedAs', namespaces).size).to eq(1)
    end
  end

  # What the same request carries on the preferred line, and which the two specs
  # above would otherwise only be able to say by absence.
  it 'names the language of the distribution and the documents asked beside it, in 2.0' do
    rendered = described_class.new(**attributes, associated_documents: [AssociatedDocument::TRANSLATION]).render
    namespaces = { 'sdg' => 'http://data.europa.eu/p4s' }
    distribution = Nokogiri::XML(rendered).at_xpath('//sdg:DistributedAs', namespaces)

    expect(distribution.at_xpath('sdg:Language', namespaces).text).to eq('EN')
    expect(distribution.at_xpath('sdg:AssociatedDocumentRequest', namespaces).text)
      .to eq(AssociatedDocument::TRANSLATION)
  end

  # Chapter 4.9 §2 step 12: « For all rim:Slots except IssueDateTime, this
  # evidence request have the same content as the first request », plus the
  # address the correspondent returned and, on 2.0, where to send the user back.
  describe 'the second request of a preview' do
    let(:preview) { 'https://previsualisation.example.si/espace?session=abc&x=<1>' }
    let(:back) { 'https://oots.example.fr/retour/3f2c1a4e-5b6d-4e7f-8a9b-0c1d2e3f4a5b' }
    let(:rim) { { 'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0' } }

    def second(specification: EdmSpecification::V2_0, return_location: back, clock: Time.utc(2026, 8, 6, 10, 5))
      described_class.new(**attributes, preview_possible: true, preview_location: preview, return_location:,
        specification:, clock: instance_double(Clock, now: clock)).render
    end

    def slots(rendered)
      Nokogiri::XML(rendered).xpath('/*/rim:Slot', rim).to_h do |slot|
        [slot['name'], slot.xpath('.//rim:Value', rim).map(&:to_s)]
      end
    end

    # CA4 of OOTS-67, slot by slot and the query's own slots included — which is
    # where the subject sits.
    it 'repeats every slot of the first request but IssueDateTime' do
      first = described_class.new(**attributes, preview_possible: true).render
      repeated = second

      expect(slots(repeated).except('IssueDateTime', 'PreviewLocation', 'ReturnLocation'))
        .to eq(slots(first).except('IssueDateTime'))
      expect(Nokogiri::XML(repeated).at_xpath('//*[local-name()="Query"]').to_s)
        .to eq(Nokogiri::XML(first).at_xpath('//*[local-name()="Query"]').to_s)
      expect(slots(repeated)['IssueDateTime']).not_to eq(slots(first)['IssueDateTime'])
    end

    it 'copies the preview address exactly as the correspondent returned it' do
      value = Nokogiri::XML(second).at_xpath('//rim:Slot[@name="PreviewLocation"]//rim:Value', rim)

      expect(value.text).to eq(preview)
    end

    it 'names where to send the user back, on 2.0' do
      value = Nokogiri::XML(second).at_xpath('//rim:Slot[@name="ReturnLocation"]//rim:Value', rim)

      expect(value.text).to eq(back)
    end

    # Chapter 4.9 §2 step 12: « shall not contain a "PreviewLocationDescription"
    # slot ».
    it 'carries no description of the preview' do
      expect(slots(second).keys).not_to include('PreviewDescription')
    end

    # CA12 of OOTS-67: `R-EDM-REQ-S019` @ 1.2.5 closes the list without
    # `ReturnLocation`, and a request has no `PreviewMethod` on either line.
    it 'names no return address on the 1.2 line, nor any method' do
      names = slots(second(specification: EdmSpecification::V1_2)).keys

      expect(names).to include('PreviewLocation')
      expect(names).not_to include('ReturnLocation', 'PreviewMethod')
    end

    it 'refuses a return address the slot cannot hold' do
      expect { second(return_location: "https://oots.example.fr/#{'a' * 250}") }
        .to raise_error(ConfigurationError, /256/)
    end

    it 'writes neither slot on a first request' do
      expect(slots(request).keys).not_to include('PreviewLocation', 'ReturnLocation')
    end
  end

  # RG11 of OOTS-269, chapter 4.5.1 §3.4.
  describe 'the provider classifications the user answered' do
    subject(:declared) { Nokogiri::XML(described_class.new(**attributes, provider_classifications:).render) }

    let(:question) { build(:evidence_provider_classification) }
    let(:provider_classifications) { [question.answered('TC03')] }
    let(:namespaces) do
      { 'rim' => 'urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0', 'sdg' => 'http://data.europa.eu/p4s',
        'query' => 'urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0' }
    end

    def classifications
      declared.xpath("/query:QueryRequest/rim:Slot[@name='EvidenceProviderClassification']" \
                     '/rim:SlotValue/rim:Element/sdg:EvidenceProviderClassification', namespaces)
    end

    it 'writes one slot, after the provider and before the response option' do
      names = declared.xpath('/query:QueryRequest/*', namespaces).map { |node| node['name'] || node.name }

      expect(names.last(4)).to eq(%w[EvidenceProvider EvidenceProviderClassification ResponseOption Query])
    end

    it 'adopts the structure from the directory and the value from the user' do
      expect(classifications.sole.to_xml.gsub(/\s+/, ' ')).to include(
        %(<sdg:Identifier schemeID="#{question.scheme_id}">#{question.id}</sdg:Identifier>),
        '<sdg:Type>codelist</sdg:Type>', "<sdg:ValueExpression>#{question.value_expression}</sdg:ValueExpression>",
        '<sdg:Description lang="EN">Projectathon test case</sdg:Description>',
        '<sdg:SupportedValue> <sdg:StringValue>TC03</sdg:StringValue> </sdg:SupportedValue>',
      )
    end

    context 'when the directory asked three questions' do
      let(:provider_classifications) do
        [question.answered('TC03'),
         build(:evidence_provider_classification, id: '6e0c0b8a-8c1c-4a8f-9b0e-2f1f6d0f1a01', type: 'boolean',
           scheme_id: nil, value_expression: nil, descriptions: { 'EN' => 'Born abroad?' }).answered('true'),
         build(:evidence_provider_classification, id: '6e0c0b8a-8c1c-4a8f-9b0e-2f1f6d0f1a02', type: 'string',
           scheme_id: nil, value_expression: nil, descriptions: { 'EN' => 'Passport number' }).answered('AB123456')]
      end

      it 'writes one element each, a boolean in a boolean value' do
        values = classifications.map { |found| found.at_xpath('./sdg:SupportedValue/*', namespaces).then { [it.name, it.text] } }

        expect(values).to eq([%w[StringValue TC03], %w[BooleanValue true], %w[StringValue AB123456]])
      end
    end

    # A `string` answer is typed by the user, and travels to a correspondent.
    context 'when the answer carries markup' do
      let(:provider_classifications) do
        [build(:evidence_provider_classification, type: 'string').answered('A&B </sdg:StringValue><x/>')]
      end

      it 'escapes it, the value read back whole' do
        expect(classifications.sole.at_xpath('./sdg:SupportedValue/sdg:StringValue', namespaces).text)
          .to eq('A&B </sdg:StringValue><x/>')
      end
    end

    # `R-EDM-REQ-S045`: the classification the directory placed there stays out.
    it 'leaves the evidence type asked for without a classification' do
      expect(declared.xpath('//sdg:DataServiceEvidenceType/sdg:EvidenceProviderClassification', namespaces)).to be_empty
    end

    context 'when the directory asked nothing' do
      let(:provider_classifications) { [] }

      it 'writes no slot' do
        expect(classifications).to be_empty
        expect(declared.to_xml).not_to include('EvidenceProviderClassification')
      end
    end

    # France reads its own request as a correspondent would, under the
    # seventeen FATAL rules of chapter 4.6 over the slot.
    it 'is a request France would accept as a provider' do
      expect { EvidenceRequestParser.new(declared).validate! }.not_to raise_error
    end
  end
end
