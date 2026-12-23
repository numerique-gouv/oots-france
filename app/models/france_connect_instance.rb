class FranceConnectInstance < Data.define(:name, :issuer, :client_id, :client_secret)
  FAKE = 'fake'.freeze

  # Public, since anyone reading this repository runs the same fake.
  # `scripts/check_secrets.sh` reads the secret on its line.
  FAKE_CLIENT_ID = 'oots-france-demarche'.freeze
  FAKE_CLIENT_SECRET = 'faux-france-connect-secret-de-la-demarche'.freeze

  # The issuer arrives **without its trailing slash**, because
  # `FranceConnectClient#under_issuer` refuses a published endpoint by comparing
  # the address it will call to this string as a prefix. A slash left on would
  # break that comparison on the portal's own addresses, and that comparison is
  # what keeps the `client_secret` and the access token from travelling to
  # whoever wrote the discovery document.
  #
  # None of the three may be blank: an empty issuer is an address of nothing,
  # and an empty credential is refused at `/token` — far from the deployment
  # that could correct it.
  def initialize(issuer:, client_id:, client_secret:, **)
    { issuer:, client_id:, client_secret: }.each { |name, value| refuse_missing(name, value) }

    super(issuer: issuer.delete_suffix('/'), client_id:, client_secret:, **)
  end

  private

  def refuse_missing(name, value)
    raise ArgumentError, "FranceConnectInstance sans #{name}" if value.to_s.strip.empty?
  end
end
