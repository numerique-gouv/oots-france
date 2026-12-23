# The service provider anyone may play outside production, unregistered: a
# developer tries the request card and the API from a workstation, under the
# test procedure `00` alone, with the identifier and the signing key
# `/developpeurs` publishes. No delivery address — its server withdraws the
# evidence — and no exemption from the preview.
#
# `R-EDM-REQ-C003`: « For testing purposes the code '00' can be used. »
module TestRequester
  # Fourteen digits whose Luhn sum is wrong, so the SIRET of no establishment.
  ID = '00000000000500'.freeze
  NAME = "Fournisseur de service de test d'OOTS-France".freeze

  # Published on `/developpeurs`, by the user's decision of 2026-12-22: it
  # opens acceptance alone. `kits/node/examples/test-requester.env` carries the
  # same key, which `spec/models/test_requester_spec.rb` keeps identical.
  SIGNING_KEY = {
    'kty' => 'EC', 'crv' => 'P-256',
    'x' => 'lL6D_1pkSHTdU5gGJtF4JcyvtmhCek4bAcl2qGsyY2Q',
    'y' => 'DalUpwHF1Ubw1IwFhkEdDPhWrqz9-z-riHjk9oAIE5Y',
    'd' => 'ywOVb8SQta0IwOV2cxw1b-EMKHeP54N509ZI2AcBQfc',
  }.freeze

  # A page served by the workstation itself, whatever its port.
  LOCAL_ORIGIN = %r{\Ahttp://(localhost|127\.0\.0\.1)(:\d{1,5})?\z}
  LOCAL_SOURCES = %w[http://localhost:* http://127.0.0.1:*].freeze

  def self.available? = !Settings.production?

  def self.find(id)
    return unless id == ID && available?

    EvidenceRequester.french(id: ID, name: NAME, jwks_url: nil, delivery_url: nil,
      procedure_codes: [ProcedureCode::SYSTEM_CHECK], preview_exemptions: [], key_set:)
  end

  # The public part alone, under the `kid` the kit gives its tokens: the
  # RFC 7638 thumbprint.
  def self.key_set = PublicKeySet.new(SIGNING_KEY, use: PublicKeySet::SIGNATURE).to_h

  # The card may be framed by a page of the workstation under `00`, whoever
  # generates the tokens: before any token, the card knows the procedure alone.
  def self.framing_sources(procedure_code) = frames_locally?(procedure_code) ? LOCAL_SOURCES : []

  def self.frames?(procedure_code, origin) = frames_locally?(procedure_code) && LOCAL_ORIGIN.match?(origin)

  def self.frames_locally?(procedure_code) = procedure_code == ProcedureCode::SYSTEM_CHECK && available?
  private_class_method :frames_locally?
end
