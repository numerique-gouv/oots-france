# What the request card carries from one of its requests to the next. The card
# holds no session — its pages are framed by a third party, where a cookie
# would be a third-party one and blocked —, so what the user chose before the
# request travels in the fields of its forms, and is read back here.
#
# `origine` and `page` are what the loader says of the portal's page: the
# origin the card answers and the page the user is brought back to. Both are
# checked against the origins the registrations carrying the procedure
# declare, before any of them is used.
class CardParameters
  LANGUAGES = %w[fr en].freeze

  # What every request of the card carries, whatever the user chose.
  BASE = %i[demarche exigence origine page lang].freeze

  def initialize(params)
    @params = params
  end

  def procedure_code = text(:demarche)

  def requirement_id = text(:exigence).presence

  # The deployment's own country until the user picks another: the portal names
  # none (decision of 2026-12-04, « ça sera toujours la France à priori »).
  def country_code = text(:pays).presence&.upcase || Settings.common_services_country_code

  def combination_id = text(:combinaison).presence

  def origin = text(:origine)

  def page = text(:page)

  def language = LANGUAGES.include?(text(:lang)) ? text(:lang) : LANGUAGES.first

  # The user's answers, by evidence type identifier, then by question
  # identifier — the shape `classificationFournisseur` has on the contract.
  def answers
    given = params[:reponses]
    return {} unless given.respond_to?(:to_unsafe_h)

    given.to_unsafe_h.filter_map { |type, asked| [type, given_answers(asked)] if type.present? }.to_h.compact_blank
  end

  # The same, with what a memory or a choice says instead.
  def with(**overrides)
    self.class.new(ActionController::Parameters.new(params.to_unsafe_h.merge(overrides.stringify_keys)))
  end

  def base = BASE.index_with { |name| text(name).presence }.compact

  # What a form of the card carries beside the field it is about.
  def carried(**chosen) = base.merge(pays: country_code, combinaison: combination_id, **chosen).compact_blank

  # The origins the card may be framed by: those the registrations carrying the
  # procedure declare. Before any token, the procedure is all the card knows of
  # the service provider.
  def framing_origins
    @framing_origins ||= RequesterRegistration.joins(:procedures)
      .where(requester_registration_procedures: { procedure_code: })
      .pluck(:origins).flatten.uniq
  end

  # The page the loader names is one of the origin it names, and that origin
  # one the procedure's registrations declare: the card posts to that origin
  # alone, and brings the user back to that page alone.
  def framed? = procedure_code.present? && framing_origins.include?(origin) && same_origin?(page, origin)

  private

  attr_reader :params

  def text(name)
    value = params[name]
    value.is_a?(String) ? value : ''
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
