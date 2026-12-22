# What the request card carries from one of its requests to the next. The card
# holds no session — its pages are framed by a third party, where a cookie
# would be a third-party one and blocked —, so what the user chose before the
# request travels in the fields of its forms, and is read back here.
#
# `origin` and `page` are what the loader says of the portal's page: the
# origin the card answers and the page the user is brought back to. Both are
# checked against the origins the registrations carrying the procedure
# declare, before any of them is used.
class CardParameters
  LANGUAGES = %w[fr en].freeze

  # The `OOTS_Country` code list, which chapter 3.2.4 §4.3 names as the source
  # of the optional parameters, without `EU`: not a state a card opens on or a user designates.
  OFFERED_COUNTRIES = (IdentifierScheme::OOTS_COUNTRIES - ['EU']).freeze

  # What every request of the card carries, whatever the user chose.
  # `specification` and `requirementOutsideProcedure` are set by the demonstration
  # alone, as on the contract, which describes neither. `defaultCountry` is the
  # country the portal names; the user's choice, `country`, is not carried here,
  # so that a reload opens the card on the portal's again.
  BASE = %i[procedure requirement origin page lang defaultCountry specification requirementOutsideProcedure].freeze

  # The texts of what the button carries, of the requirement and of each type.
  NAMED_TEXTS = %w[requirement label language evidence_type_list].freeze
  TYPE_TEXTS = %w[id label language provider provider_language].freeze

  def initialize(params)
    @params = params
  end

  def procedure_code = text(:procedure)

  def requirement_id = text(:requirement).presence

  # The user's choice, or the country the portal opens the card on, or the
  # deployment's own (OOTS-493 RG3, RG5).
  def country_code = text(:country).presence&.upcase || default_country || Declaration::COUNTRY

  # The country the portal names when the card does not offer it, for the log
  # (OOTS-493 RG6).
  def refused_default_country
    text(:defaultCountry).presence if default_country.nil?
  end

  def combination_id = text(:evidence_type_list).presence

  def origin = text(:origin)

  # The line the journey plays, or none: the contract then resolves each
  # provider in the line it announces.
  def specification = EdmSpecification.find(text(:specification))

  def outside_procedure? = text(:requirementOutsideProcedure).present?

  def page = text(:page)

  def language = LANGUAGES.include?(text(:lang)) ? text(:lang) : LANGUAGES.first

  # The user's answers, by evidence type identifier, then by question
  # identifier — the shape `providerClassification` has on the contract.
  def answers
    given = params[:answers]
    return {} unless given.respond_to?(:to_unsafe_h)

    given.to_unsafe_h.filter_map { |type, asked| [type, given_answers(asked)] if type.present? }.to_h.compact_blank
  end

  # The same, with what a memory or a choice says instead.
  def with(**overrides)
    self.class.new(ActionController::Parameters.new(params.to_unsafe_h.merge(overrides.stringify_keys)))
  end

  def base = BASE.index_with { |name| text(name).presence }.compact

  # The exchanges a zone follows, which its reload resumes on.
  def exchanges = text(:exchange).presence

  # What a form of the card carries beside the field it is about.
  def carried(**chosen) = base.merge(country: country_code, evidence_type_list: combination_id, **chosen).compact_blank

  # What the button carries of what the card showed — the requirement, its
  # combination and each type with its provider —, as `BuildsRequestCards#named`
  # wrote it. Kept to that one shape, texts and types with an identifier,
  # whatever arrived: the memory stores it, and every later reading renders it.
  def named
    @named ||= begin
      parsed = JSON.parse(text(:lines))
      parsed.is_a?(Hash) ? named_shape(parsed) : {}
    rescue JSON::ParserError
      {}
    end
  end

  def evidence_type_uuid = text(:type)

  # The type the click asks for, among those the card showed.
  def evidence_type
    @evidence_type ||= named_types.find { |type| EvidenceType.new(id: type['id']).uuid == evidence_type_uuid }
  end

  # Its rank in the combination.
  def position = named_types.index(evidence_type).to_i + 1

  # The origins the card may be framed by: those the registrations carrying the
  # procedure declare. Before any token, the procedure is all the card knows of
  # the service provider.
  def framing_origins
    @framing_origins ||= RequesterRegistration.framing_origins(procedure_code)
  end

  # The page the loader names is one of the origin it names, and that origin
  # one the procedure's registrations declare: the card posts to that origin
  # alone, and brings the user back to that page alone.
  def framed? = unframed_reason.nil?

  # Why the page is not framed, for the log: nothing when it is.
  def unframed_reason
    if procedure_code.blank? then :no_procedure
    elsif framing_origins.exclude?(origin) then :origin_not_registered
    elsif !same_origin?(page, origin) then :page_outside_origin
    end
  end

  private

  attr_reader :params

  # The country the portal names, when it is one the card offers (OOTS-493 RG2).
  def default_country
    code = text(:defaultCountry).upcase
    code if OFFERED_COUNTRIES.include?(code)
  end

  def text(name)
    value = params[name]
    value.is_a?(String) ? value : ''
  end

  def named_types = named.fetch('types', [])

  def named_shape(parsed)
    types = Array(parsed['types']).grep(Hash).map { |type| texts(type, TYPE_TEXTS) }.select { |type| type['id'] }
    texts(parsed, NAMED_TEXTS).merge('types' => types)
  end

  # Strings alone, of text PostgreSQL can store.
  def texts(hash, names)
    hash.slice(*names).select { |_, value| value.is_a?(String) && value.valid_encoding? && value.exclude?("\0") }
  end

  def given_answers(asked)
    return {} unless asked.is_a?(Hash)

    asked.select { |id, value| id.present? && value.is_a?(String) && value.present? }
  end

  def same_origin?(address, origin)
    uri = URI.parse(address)
    uri.is_a?(URI::HTTP) && "#{uri.scheme}://#{uri.host}#{":#{uri.port}" unless uri.port == uri.default_port}" == origin
  rescue URI::InvalidURIError
    false
  end
end
