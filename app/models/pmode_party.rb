# One party of the PMode the gateway has loaded, as `GET /ext/party` lists it.
class PmodeParty < Data.define(:name, :identifier, :identifier_type, :endpoint)
  # Chapter 4.7 §2.1 names a member state's access point under one of these two
  # schemes. The first ends with a country code — `R-EDM-ebMS-006` admits `oots`
  # for the Commission's own platforms, which names none; the second ends with
  # an EAS code, which names no country either.
  UNREGISTERED = 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:'.freeze
  EAS = 'urn:cef.eu:names:identifier:EAS:'.freeze

  def addressable? = identifier.present? && identifier_type.present?

  def country_code(known, certificate: nil)
    code = if identifier_type.to_s.start_with?(UNREGISTERED)
             identifier_type.delete_prefix(UNREGISTERED)
           elsif identifier_type.to_s.start_with?(EAS)
             certificate&.country_code
           end

    code if known.include?(code)
  end
end
