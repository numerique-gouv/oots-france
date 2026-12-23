# The TDD give `schemeID` five unrelated senses, which share the XML attribute
# and nothing else — no rule of one governs another.
#
# French organisations are identified by their SIRET, which is EAS code 0009.
module IdentifierScheme
  EAS_PREFIX = 'urn:cef.eu:names:identifier:EAS:'.freeze
  UNREGISTERED_PREFIX = 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:'.freeze

  FRENCH = "#{EAS_PREFIX}0009".freeze
  FRENCH_FALLBACK = "#{UNREGISTERED_PREFIX}FR".freeze

  # The `IdentifierSchemes` code list published with the TDD, which R-EDM-REQ-C055
  # compares to exactly. It designates the *subject* of an evidence, where the
  # two schemes above designate a corner of the exchange: writing the SIRET into
  # an `sdg:LegalPerson` produces a message that rule refuses as fatal.
  LEGAL_PERSON = %w[VAT TAX BusinessCode LEI EORI SEED SIC].freeze

  # The `EAS` code list — Electronic Address Scheme — published with the TDD.
  EAS_CODES = %w[
    0002 0007 0009 0037 0060 0088 0096 0097 0106 0130 0135 0142 0147 0151 0154 0158 0170 0177 0183
    0184 0188 0190 0191 0192 0193 0194 0195 0196 0198 0199 0200 0201 0202 0203 0204 0205 0208 0209
    0210 0211 0212 0213 0215 0216 0217 0218 0221 0225 0230 0235 0240 0244 9910 9913 9914 9915 9918
    9919 9920 9922 9923 9924 9925 9926 9927 9928 9929 9930 9931 9932 9933 9934 9935 9936 9937 9938
    9939 9940 9941 9942 9943 9944 9945 9946 9947 9948 9949 9950 9951 9952 9953 9957 9959 AN AQ AS AU
    EM
  ].freeze

  # The `OOTS_Country-CodeList`, a far shorter list than
  # `CountryIdentificationCode`, and no `oots`: `R-EDM-REQ-C098` compares the
  # country segment of a classification's `schemeID` to this list alone.
  OOTS_COUNTRIES = %w[
    AT BE BG HR CY CZ DK EE FI FR DE EL HU IS IE IT LV LI LT LU MT NL NO PL PT RO SK SI ES SE EU
  ].freeze

  # The same list plus the literal `oots`, which the rules on an agent's
  # identifier admit « for testing purposes » alongside the country codes — where
  # `C098` does not.
  UNREGISTERED_CODES = (OOTS_COUNTRIES + ['oots']).freeze

  # The one value the chapter admits as the `schemeID` of a person's identifier,
  # subject or representative: `R-EDM-REQ-C042`, `C053`, `C063` and `C087` all
  # assert it and admit nothing else. The message of the first and the third
  # adds that `eidas2` « can be used for testing purposes until confirmation of
  # provision of a suitable legal basis », which their assertions do not: the
  # assertion is what plays, and refusing `eidas2` is what leaves the whole
  # `C121`–`C127` branch unreachable.
  EIDAS = 'eidas'.freeze

  # `R-EDM-REQ-C040`, `C051`, `C061` and `C085`, one assertion published four
  # times, over the two subjects and the two representatives. It carries no `^`
  # and does carry a `$`, so anything may precede the identifier and nothing may
  # follow it. The 1.2 line compares to `EEA_Country` instead, which publishes
  # these very thirty-one codes under another name.
  #
  # The `i` flag is the assertion's: `es/at/02635542Y` is conformant, and
  # `R-EDM-RESP-C028` and `C035` carry the flag too, so echoing it back keeps
  # the answer conformant.
  #
  # `.source` and not the `Regexp` itself: interpolating a `Regexp` wraps it in
  # `(?-mix:…)`, which re-asserts its own flags and so defeats any the outer
  # expression carries.
  EIDAS_IDENTIFIER = %r{(?:(?:#{Regexp.union(OOTS_COUNTRIES).source})/){2}\S{6,256}\z}i

  # The head `R-EDM-REQ-C098` cuts a classification's `schemeID` at. The rule
  # never matches the URL's shape, which `R-EDM-REQ-C097` alone judges: refusing
  # that shape here would refuse what this rule admits.
  CODELIST_PREFIX = 'oots.tech.ec.europa.eu/codelists/'.freeze

  # The TDD assert this scheme word for word in seven places, one per agent each
  # kind of message carries: `R-EDM-REQ-C012` on the requesting agent and `C018`
  # on the provider of a request; `R-EDM-RESP-C013`, `C007` and `C039` on the
  # requester, the provider and the issuing authority of a response;
  # `R-EDM-ERR-C010` and `C004` on the requester and the error provider.
  def self.agent_scheme?(scheme)
    EAS_CODES.include?(substring_after(scheme, EAS_PREFIX)) ||
      UNREGISTERED_CODES.include?(substring_after(scheme, UNREGISTERED_PREFIX))
  end

  # XPath's `substring-after`, which the assertion uses: it finds the prefix
  # wherever it sits and yields the empty string when there is none. Anchoring
  # at the head instead would refuse `xxurn:cef.eu:names:identifier:EAS:0009`,
  # which the rule accepts — and what France accepts it echoes back into a
  # response the same assertion then judges, so accepting it stays conformant.
  def self.substring_after(value, prefix) = value.to_s.partition(prefix).last
  private_class_method :substring_after

  # XPath's `substring-before`, which `C098` applies after `substring-after`:
  # it yields the **empty string** when the separator is absent, where
  # `String#partition(…).first` yields the whole string. The difference decides
  # a case: a `schemeID` ending at `…/codelists/FR`, with no `ShortName` after
  # it, has no country segment to the rule and is refused — `partition` would
  # hand back `FR` and serve it.
  def self.substring_before(value, separator)
    head, found, = value.to_s.partition(separator)

    found.empty? ? '' : head
  end
  private_class_method :substring_before

  # Read as `R-EDM-REQ-C098` reads it. The environment midfix of an acceptance
  # URL — `sr.acc.oots…` — crosses `substring-after` unseen, the prefix being
  # sought wherever it sits.
  def self.oots_country?(scheme) = OOTS_COUNTRIES.include?(codelist_country(scheme))

  # `C098` binds this very expression to `$countryCode` in a `sch:let`.
  def self.codelist_country(scheme) = substring_before(substring_after(scheme, CODELIST_PREFIX), '/')
  private_class_method :codelist_country
end
