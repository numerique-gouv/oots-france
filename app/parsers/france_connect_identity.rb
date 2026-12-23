# The ID Token attests the authentication — its level, its provenance, the
# pseudonym — where the UserInfo response carries the attributes the requested
# scopes cover: FranceConnect+ publishes them apart.
class FranceConnectIdentity
  # The ACR values FranceConnect+ maps the eIDAS levels onto, in increasing
  # order. `eidas1` is absent because the portal refuses it.
  # https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-eidas-acr/
  LEVELS_OF_ASSURANCE = { 'eidas2' => 'Substantial', 'eidas3' => 'High' }.freeze

  # **Not documented by FranceConnect+**: « Données d'identité d'un usager
  # européen » names no identifier at all. The name is the `PersonIdentifier`
  # attribute of the eIDAS minimum data set in the snake_case the portal writes
  # its claims in, to be confirmed with the FranceConnect team —
  # `docs/eidas_context.md` carries that check.
  #
  # No real FranceConnect+ sends it, so the nominal path is an identity held
  # without an identifier, which does not meet chapter 2.1 §2.3.1.1. The `sub`
  # never stands in for it: it is a pseudonym of the portal, per service provider.
  PERSON_IDENTIFIER = 'person_identifier'.freeze

  # FranceConnect+ leaves it to the service provider (« il est de la
  # responsabilité du fournisseur de service ») to check the level reached. Total on any pair: an `ArgumentError` raised here would reach the
  # operator as a 500 instead of a reason.
  def self.reaches?(reached, requested)
    order = LEVELS_OF_ASSURANCE.keys
    ranks = [order.index(reached), order.index(requested)]

    ranks.none?(&:nil?) && ranks.first >= ranks.last
  end

  # `france_connect` comes from neither document: the portal says nothing of the
  # name a deployment declares it under.
  def initialize(id_token:, userinfo:, signed_id_token:, france_connect:)
    @id_token = id_token
    @userinfo = userinfo
    @signed_id_token = signed_id_token
    @france_connect = france_connect
  end

  def identity = Demo::UserIdentity.new(france_connect:, **attested, **declared)

  private

  attr_reader :id_token, :userinfo, :signed_id_token, :france_connect

  def attested
    { level_of_assurance: LEVELS_OF_ASSURANCE[id_token['acr']], provenance:,
      subject: id_token['sub'], id_token: signed_id_token }
  end

  def declared
    { given_name: userinfo['given_name'], family_name: userinfo['family_name'],
      birthdate: userinfo['birthdate'], gender: userinfo['gender'],
      place_of_birth: userinfo['birthplace'],
      eidas_identifier: userinfo[PERSON_IDENTIFIER].presence }
  end

  # The claim is an array of strings, and so is what the portal's own sources
  # return, where the page describing the European flow words it as a single
  # value: `Array()` reads both.
  def provenance
    Array(id_token['amr']).find { |method| method == Demo::UserIdentity::EUROPEAN }
  end
end
