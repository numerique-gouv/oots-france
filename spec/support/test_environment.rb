# The message builders read the gateway identity from the environment, as the
# application does at runtime. The suite gives them fixed values so no spec has
# to arrange them, and so that a developer running `bundle exec rspec` on a
# machine with no `.env` still gets a green suite.
#
# `||=` rather than plain assignment: a value already set — by the CI, or by a
# developer pointing the suite at a real configuration — wins.
# Assigned at load time rather than from a `before(:suite)` hook: a spec that
# manipulates the environment restores it in an `ensure`, and a hook leaves a
# window where the order of two files decides whether the value is there.
ENV['SUFFIXE_IDENTIFIANTS_DOMIBUS'] ||= 'oots.eu'
ENV['IDENTIFIANT_EXPEDITEUR_DOMIBUS'] ||= 'AP_FR_01'
ENV['TYPE_IDENTIFIANT_EXPEDITEUR_DOMIBUS'] ||= 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR'
ENV['IDENTIFIANT_FOURNISSEUR_FRANCAIS'] ||= '00000000000001'
ENV['TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS'] ||= 'urn:cef.eu:names:identifier:EAS:0009'
ENV['IDENTIFIANT_REQUETEUR_DEMARCHE'] ||= '00000000000003'
ENV['IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE'] ||= '00000000000004'
ENV['NOM_FOURNISSEUR_FRANCAIS'] ||= 'Direction interministérielle du numérique'
ENV['URL_OOTS_FRANCE'] ||= 'http://localhost:3000'
# API Particulier, which no example reaches: `ApiParticulierStubs` answers
# for it. Its staging, which keeps the suite outside production for
# `Settings::Contract`, the fake FranceConnect+ being declared below.
ENV['URL_API_PARTICULIER'] ||= 'https://staging.particulier.api.gouv.fr'
ENV['JETON_API_PARTICULIER'] ||= 'jeton-api-particulier'
ENV['SIRET_DESTINATAIRE_API_PARTICULIER'] ||= '13002526500013'
# The fake FranceConnect+, as a development machine declares it. Only
# `Settings` reads these: what an example sees of the declarations is what
# `FranceConnectStubs` pins on it, so that the number of cards a page offers
# never depends on the `.env.oots` of the machine.
ENV['URL_FAUX_FRANCE_CONNECT'] ||= 'http://franceconnect.test/api/v2'
ENV['IDENTIFIANT_CLIENT_FAUX_FRANCE_CONNECT'] ||= 'oots-france-demarche'
ENV['SECRET_CLIENT_FAUX_FRANCE_CONNECT'] ||= 'secret-de-la-demarche'
# The domain a development machine admits. Which ProConnect is declared, the
# examples say for themselves through `ProConnectStubs`.
ENV['DOMAINES_AGENTS_PROCONNECT'] ||= 'numerique.gouv.fr'
ENV['ENVIRONNEMENT_SERVICES_COMMUNS'] ||= 'acc'
ENV['PAYS_SERVICES_COMMUNS'] ||= 'FR'
ENV['DUREE_CACHE_SERVICES_COMMUNS'] ||= '3600'
ENV['DELAI_MAX_SERVICES_COMMUNS'] ||= '10000'
ENV['DELAI_MAX_ATTENTE_DOMIBUS'] ||= '30000'
ENV['DEBIT_MAX_RESOLUTION_PAR_MINUTE'] ||= '60'
ENV['CLE_CHIFFREMENT_JOURNAL'] ||= 'journal_cle_de_chiffrement_pour_la_suite_de_tests'
ENV['CLE_CHIFFREMENT_DETERMINISTE_JOURNAL'] ||= 'journal_cle_deterministe_pour_la_suite_de_tests'
ENV['SEL_DERIVATION_CLES_JOURNAL'] ||= 'journal_sel_de_derivation_pour_la_suite_de_tests'
ENV['DUREE_RETENTION_JOURNAL_MOIS'] ||= '12'
ENV['DELAI_EXPIRATION_REQUETEUR_MINUTES'] ||= '6'
ENV['DELAI_EXPIRATION_FOURNISSEUR_MINUTES'] ||= '5'
ENV['DELAI_RESERVATION_REMISE_MINUTES'] ||= '6'
ENV['DELAI_REDIRECTION_FOURNISSEUR_MINUTES'] ||= '16'
ENV['DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES'] ||= '40'
ENV['DELAI_REDIRECTION_REQUETEUR_MINUTES'] ||= '15'
ENV['DELAI_PREVISUALISATION_REQUETEUR_MINUTES'] ||= '41'

# The two keys this deployment signs with: the beneficiary token the
# demonstration procedure emits, and the delivery of the evidence. Drawn rather
# than pinned, and EC ones: both sign in ES256, and a curve is cheap enough to
# generate that no spec has to arrange it.
Settings::SIGNING_KEYS.each do |name|
  ENV[name] ||= Base64.strict_encode64(
    JWT::JWK.new(OpenSSL::PKey::EC.generate('prime256v1')).export(include_private: true).to_json,
  )
end

# The three keys of the exchange log are read while the framework boots, which
# happened before this file was loaded: the values just posted would otherwise
# never reach the encryption Active Record has already configured — from
# nothing.
ActiveRecord::Encryption.configure(**Settings.audit_trail_encryption)

# Pinned rather than defaulted, unlike everything above. The suite answers the
# directory clients from responses captured on the acceptance environment, and
# verifies their signatures for real: it needs the root that signed them, and
# needs the NAPTR path the doubled resolver stands in for. A `.env.oots` naming
# an instance directly — a caching proxy is the case the two variables exist for
# — would skip that path and make the suite red for a reason no code in it
# caused.
ENV['CERTIFICATS_SERVICES_COMMUNS'] = Rails.root.join('config/certificats/services_communs_acc.pem').to_s
Settings::COMMON_SERVICES_BASE_URLS.each_value { |name| ENV.delete(name) }
