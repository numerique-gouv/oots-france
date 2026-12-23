# `/token` motivates an error with a JSON object carrying `error`, and
# optionally `error_description` and `error_uri` (RFC 6749 §5.2); `/userinfo`
# answers a call it cannot read the same way — « 400 — document JSON décrivant
# l'origine de l'erreur de format ». Those three fields are the first thing the
# support of FranceConnect asks for, and the message the HTTP client raises
# with — « the server responded with status 400 for POST …/token » — carries
# none of them.
# https://datatracker.ietf.org/doc/html/rfc6749#section-5.2
# https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-endpoints/
# https://docs.partenaires.franceconnect.gouv.fr/fs/fs-integration/integration-erreurs/
class FranceConnectRefusal
  def initialize(error, url)
    @error = error
    @url = url
  end

  def reason
    return if announced.nil?

    I18n.t("clients.france_connect_refusal.#{shape}",
      url: @url, status: @error.response_status, error: announced, **motivation)
  end

  private

  def shape
    return :refused_fully if motivation.key?(:description) && motivation.key?(:uri)
    return :refused_described if motivation.key?(:description)
    return :refused_documented if motivation.key?(:uri)

    :refused
  end

  def motivation = @motivation ||= { description:, uri: }.compact

  def announced = text('error')

  def description = text('error_description')

  def uri = text('error_uri')

  # RFC 6749 §5.2 makes each of the three a string.
  def text(name)
    value = body[name]

    value.presence if value.is_a?(String)
  end

  def body
    @body ||= parsed.is_a?(Hash) ? parsed : {}
  end

  def parsed
    JSON.parse(@error.response_body.to_s)
  rescue JSON::ParserError
    nil
  end
end
