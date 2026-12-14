# This file should ensure the existence of records required to run the application in every environment (production,
# development, test). The code here should be idempotent so that it can be executed at any point in every environment.
# The data can then be loaded with the bin/rails db:seed command (or created alongside the database with db:setup).

# The agent the « Se connecter sans ProConnect (Dev) » button signs in, named
# administrator so that the journal and the jobs open on a development machine
# as soon as `make setup` is done. Nobody is named in production: the first
# administrator of a deployment is named in a console — docs/espace_administration.md
# says how. Said rather than passed over in silence: without it, nothing
# distinguishes a seed that deliberately skipped from one that died before here.
if Rails.env.production?
  puts "Aucun administrateur n'est nommé en production : nommez le premier en console, voir docs/espace_administration.md"
elsif Rails.env.development?
  administrator = Administrator.appoint(Agent.demonstration.email)

  puts "Administrateur nommé : #{administrator.email}"
end

# One exchange per state of `Exchange::STATUSES`, so that the administration
# space has its badges, its filters and its detail page to show. Nothing here
# ever happened: no message was built, no gateway was called, and their
# identifiers say so — a real one is a UUID that `UuidGenerator` drew, never a
# run of zeroes. An operator who meets one of these while looking into an
# incident must be able to see at a glance that there is nothing to look into.
#
# `development?` and not merely "outside production": a test database is never looked at, and rows in it that no example asked for
# make the suite red on a developer's machine while the CI, whose database is
# never seeded, stays green. Five examples fail that way — the filter's paging
# and its no-criterion case, and the uniqueness matcher on `Exchange`.
#
# Keyed on their identifier rather than created outright, so replaying the seed
# does not pile up a second set.
if Rails.env.development?
  person = NaturalPerson.new(
    level_of_assurance: 'Substantial', family_name: 'Dupont', given_name: 'Sophie',
    date_of_birth: '1965-11-25', place_of_birth: 'Nantes', gender: 'Female',
  )

  # Le jeu minimal, et rien de plus : le chapitre 2.1 §2.4 laisse le sexe et le
  # lieu de naissance facultatifs, et un correspondant qui n'en envoie pas est
  # le cas ordinaire. Sans lui, la console montrerait deux attributs facultatifs
  # remplis partout, et elle se lirait comme s'ils étaient dus.
  minimal_person = NaturalPerson.new(
    level_of_assurance: 'Low', family_name: 'Janssens', given_name: 'Marie', date_of_birth: '1988-03-04',
  )

  # Le second sujet que le chapitre 4.5.1 autorise. Il donne à la console sa
  # ligne dont la clé canonique est de la forme morale — `legal|` suivi de
  # l'identifiant eIDAS —, donc la seule que le second formulaire de la
  # recherche par sujet retrouve, et qu'une démonstration n'affichant que des
  # personnes physiques laisserait croire introuvable.
  organisation = LegalPerson.new(
    eidas_identifier: 'FR/DE/A2635542Y',
    legal_name: 'Établissements Dupont & Fils',
    identifiers: { 'VAT' => 'FR12345678901' },
  )

  # One outgoing exchange per state France can reach, two received ones, and
  # between them every one of the eight event types — so that no page of the
  # console stands empty and none shows only its easy case.
  #
  # The codes are ones the directories actually publish: `00` is the OOTS system
  # check, the rest are procedures of the TDD. A demonstration wearing a code
  # nobody declares would link to a page with nothing on it.
  #
  # `country_code` is the correspondent's either way: the country France asks,
  # and the country asking France. Appended to, never inserted into: the rank of
  # an entry is its identifier, so a new one slipped in the middle renames every
  # one after it and a replay collides with the rows it wrote last time.
  #
  # `conversation` gathers several exchanges under one user's session, as
  # chapter 4.4 allows: the first two are Sophie Dupont asking for two
  # different pieces of evidence in a row, so the console has a conversation
  # worth following from one exchange to the other.
  #
  # `specification` est écrite là où le code de production l'écrit, et tue là où
  # il la tait : `IncomingMessage::OpenExchange` la lit du message reçu, donc
  # tout échange reçu la porte ; `EvidenceRequest::ChooseSpecification` l'arrête
  # avant que rien parte, donc un échange émis la porte dès qu'il a émis quelque
  # chose. Restent les deux que le choix n'a pas arrêtée — `PT`, ouvert et rien
  # de plus, et `SK`, abandonné faute d'une version commune —, qui la laissent
  # vide : c'est ce qu'un échange conduit dans aucune version montre à la
  # console.
  # Ce qu'une exception `EDM:ERR:0002` décrit de l'espace où elle envoie
  # l'usager, et que `IncomingMessage::SettleExchange` garde pour le portail.
  preview_descriptions = [
    { 'language' => 'EN', 'text' => 'Check the document before it is sent to the procedure.' },
    { 'language' => 'FR', 'text' => 'Vérifiez le document avant son envoi à la démarche.' },
  ].freeze

  # Ce qu'`IncomingMessage::Process#abandon_exchange` inscrit sur l'échange
  # quand `RejectUnaddressableRequest` refuse : la raison du refus, composée
  # par les clés mêmes du code.
  unaddressable_reason = lambda do |problem, property|
    I18n.t("interactors.evidence_provision.reject_unaddressable_request.#{problem}", property:)
  end
  unaddressable = lambda do |problem, property|
    I18n.t('interactors.abandons_exchange.abandoned',
      reason: I18n.t('interactors.abandons_exchange.unreadable'),
      error: unaddressable_reason.call(problem, property))
  end

  scenarios = [
    { status: 'delivered', country_code: 'FI', procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      conversation: 1, events: %w[request_sent response_received evidence_delivered] },
    # La réponse d'erreur que ce correspondant a émise ne porte pas le slot
    # `ErrorProvider` que `R-EDM-ERR-S011` exige. La règle est consignée dans le
    # `detail`, à côté du message que l'exception porte — les deux dans la même
    # colonne, comme `AuditTrail#received_error` les y compose — et rien n'est
    # refusé pour autant : l'échange se règle en échec sur le code reçu, comme
    # il l'aurait fait d'une réponse conforme.
    #
    # Le message est celui que la liste de codes fixe, et la phrase est composée
    # par le chemin qui l'écrit en production : recopier l'un ou l'autre à la
    # main laisserait la démonstration mentir sur ce que le code produit.
    { status: 'failed', country_code: 'DE', procedure_code: ProcedureCode::DIPLOMA_RECOGNITION,
      edm_error_code: 'EDM:ERR:0004',
      error_description: "Le fournisseur n'a pas trouvé de justificatif correspondant.",
      error_detail: [
        EdmException::OBJECT_NOT_FOUND.message,
        BusinessRuleViolation.new(
          rule: 'R-EDM-ERR-S011',
          description: I18n.t('parsers.error_response.slot_required', name: 'ErrorProvider'),
        ).sentence,
      ].join(' '),
      specification: EdmSpecification::V2_0,
      conversation: 1, events: %w[request_sent error_received] },
    # `preview_required!` ne pose pas de code sur l'échange — il n'y en a pas à
    # poser, la prévisualisation n'étant pas un échec —, mais l'erreur reçue en
    # portait un, et `AuditTrail#received_error` l'inscrit sur l'événement.
    { status: 'preview_required', country_code: 'SI', procedure_code: 'S1',
      preview_location: 'https://previsualisation.example.si/consentement',
      preview_descriptions: preview_descriptions,
      message_error_code: EdmException::AUTHORIZATION.code,
      specification: EdmSpecification::V2_0,
      events: %w[request_sent error_received] },
    { status: 'sent', country_code: 'NL', procedure_code: 'S1',
      specification: EdmSpecification::V2_0, events: %w[request_sent] },
    # La démarche de démonstration, qui est un requêteur comme un autre : elle
    # appelle `POST /api/v1/demandes` sous son propre SIRET, et
    # l'échange qu'elle ouvre se relit au journal sous celui-là. Le pays
    # sollicité est `FR` — la démonstration fait discuter la France avec la
    # France.
    #
    # Arrêté au départ de la requête, et non parce que la démarche s'y arrête :
    # elle mène désormais jusqu'au justificatif remis. Mais ce qu'elle en garde
    # vit dans `demo_requests`, une ligne par clic, que la zone de la carte
    # correspondante ne retrouve que par le parcours en session et l'UUID de son
    # exigence — aucune graine ne pose de parcours, donc aucune ne rendrait ces
    # zones visibles. Le parcours complet se joue, il ne se sème pas :
    # docs/espace_administration.md dit comment.
    { status: 'sent', country_code: 'FR', procedure_code: ProcedureCode::STUDY_FINANCING,
      specification: EdmSpecification::V2_0,
      evidence_requester_id: '00000000000003', events: %w[request_sent] },
    # La même démarche jouée depuis le site public, sous le SIRET du requêteur
    # qui lui est propre : le filtre du journal par requêteur l'isole de celle
    # de la console.
    { status: 'sent', country_code: 'FR', procedure_code: ProcedureCode::STUDY_FINANCING,
      specification: EdmSpecification::V2_0,
      evidence_requester_id: '00000000000004', events: %w[request_sent] },
    # Ouvert et rien de plus : `EvidenceRequest::ChooseSpecification` n'a pas
    # encore choisi, donc aucune version n'est arrêtée et la console n'en donne
    # aucune.
    { status: 'pending', country_code: 'PT', procedure_code: 'U2',
      specification: nil, events: [] },
    # Le seul échange de la ligne 1.2 : un correspondant resté en 1.2 a demandé,
    # la France a répondu dans sa version. C'est donc le seul dont l'identifiant
    # n'a circulé dans aucun message — la console l'y marque « Factice ».
    { incoming: true, status: 'delivered', country_code: 'BE',
      procedure_code: ProcedureCode::SYSTEM_CHECK, subject: minimal_person,
      specification: EdmSpecification::V1_2,
      events: %w[request_received response_sent] },
    { incoming: true, status: 'failed', country_code: 'IT',
      procedure_code: ProcedureCode::DIPLOMA_RECOGNITION,
      specification: EdmSpecification::V2_0,
      edm_error_code: 'EDM:ERR:0004',
      error_description: 'La France ne détient pas ce justificatif.',
      events: %w[request_received error_sent] },
    { status: 'deferred', country_code: 'ES', procedure_code: ProcedureCode::BIRTH_REGISTRATION,
      specification: EdmSpecification::V2_0,
      response_available_at: 8.days.from_now,
      events: %w[request_sent response_received] },
    # France answered and the gateway did not take the answer: the exchange
    # fails with no EDM code, as `IncomingMessage::Process` leaves it, and the
    # answer that never went out gets its line just below.
    { incoming: true, status: 'failed', country_code: 'PL',
      procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      error_description: "L'échange a échoué : 503 Service Unavailable",
      events: %w[request_received] },
    # Une requête dont l'identifiant même enfreint `R-EDM-REQ-S004`. La France
    # refuse en `EDM:ERR:0003` et sa réponse ne porte aucun `requestId` — la
    # seule omission que `R-EDM-ERR-C025` autorise. Le journal n'en garde donc
    # pas d'identifiant de requête, ni sur l'arrivée ni sur le refus : ce que
    # `AuditTrail` n'a pas su lire, il laisse vide. Le corps conservé, lui,
    # porte l'identifiant tel qu'il a circulé, faute de quoi la fiche ne dirait
    # pas ce qui a été refusé.
    { incoming: true, status: 'failed', country_code: 'HU',
      procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      edm_error_code: EdmException::INVALID_REQUEST.code,
      error_description: EdmException::INVALID_REQUEST.message,
      error_detail: 'R-EDM-REQ-S004',
      request_id: nil, request_id_as_sent: 'pas-un-uuid',
      events: %w[request_received error_sent] },
    # Le sujet du justificatif est une personne morale, ce que
    # `R-EDM-REQ-S016` autorise autant qu'une personne physique.
    { incoming: true, status: 'delivered', country_code: 'AT',
      procedure_code: ProcedureCode::SYSTEM_CHECK, subject: organisation,
      specification: EdmSpecification::V2_0,
      events: %w[request_received response_sent] },
    # Une réponse qu'un correspondant a émise en annonçant `oots-edm:v1.0` :
    # `R-EDM-RESP-C002` est enfreinte, et `EvidenceResponseParser#violations` la
    # relève. Rien n'est refusé pour autant — le chapitre 4.6 n'attribue le
    # devoir de valider à personne et aucun chemin d'erreur ne remonte vers un
    # fournisseur —, donc l'échange se règle et le justificatif est remis. Le
    # `detail` de `response_received` est la seule trace que l'écart a été vu.
    #
    # La phrase est composée par le chemin qui l'écrit en production, et non
    # recopiée : reformuler la clé i18n laisserait sinon la démonstration
    # mentir sur ce que le code produit, et une console qui ment se lit comme
    # une documentation.
    { status: 'delivered', country_code: 'CZ', procedure_code: ProcedureCode::BIRTH_REGISTRATION,
      specification: EdmSpecification::V2_0,
      confirmed_without: %w[date_of_birth],
      response_detail: BusinessRuleViolation.new(
        rule: 'R-EDM-RESP-C002',
        description: I18n.t('parsers.evidence_response.unexpected_specification',
          announced: 'oots-edm:v1.0', expected: EdmSpecification.preferred.identifier),
      ).sentence,
      events: %w[request_sent response_received evidence_delivered] },
    # Un point d'accès qui n'annonce que des versions dont la France ne parle
    # aucune : `EvidenceRequest::ChooseSpecification` refuse avant toute
    # soumission. Rien n'a donc circulé — aucun événement d'échange, et la seule
    # ligne du journal est le refus, ajouté plus bas.
    #
    # Aucun code EDM, comme le refus lui-même n'en pose aucun : les huit
    # exceptions du chapitre 4.5.3 décrivent un serveur traitant une requête, et
    # aucune un émetteur qui renonce à émettre.
    #
    # La phrase est composée par la clé que l'interactor interpole, et non
    # recopiée — même raison qu'au-dessus : une console qui ment sur ce que le
    # code produit se lit ensuite comme une documentation.
    { status: 'failed', country_code: 'SK', procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: nil,
      error_description: I18n.t('interactors.evidence_request.choose_specification.unsupported',
        access_point: 'AP_SK_01',
        announced: ['oots-edm:v1.0', 'oots-edm:v1.1'].join(', '),
        spoken: EdmSpecification.identifiers.join(', ')),
      events: [] },
    # Une requête reçue à laquelle le worker est mort avant de répondre :
    # `ExpireExchangesJob` la clôt passé le délai, sur l'horodatage que la
    # passerelle émettrice avait apposé. Rien n'a été émis, donc rien de plus
    # que l'arrivée au journal — le chapitre 4.8 journalise des messages, et
    # une clôture muette n'en est pas un.
    #
    # `EDM:ERR:0005` et la présomption sont ce qu'`Exchange#expire!` écrit, et
    # la phrase est composée par la clé qu'il interpole plutôt que recopiée :
    # une console qui ment sur ce que le code produit se lit ensuite comme une
    # documentation.
    { incoming: true, status: 'failed', country_code: 'LU',
      procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      edm_error_code: EdmException::TIMEOUT.code,
      error_description: I18n.t('models.exchange.expired.incoming'),
      presumed: true,
      events: %w[request_received] },
    # Une requête pour le statut étudiant qui demande la prévisualisation
    # (chapitre 4.9) : la France le lit chez API Particulier, répond
    # `EDM:ERR:0002` avec l'adresse de son espace, l'usager l'ouvre, s'y
    # identifie de nouveau sous l'identité de la requête, la rouvre et
    # accepte, et la seconde requête reçoit le justificatif, en JSON.
    # L'échange garde l'adresse que `preview_required!` y a inscrite. Aucune
    # `PreviewSession` n'est semée : elle vit au plus T2 + T3, et une graine
    # serait morte avant qu'on l'ouvre.
    { incoming: true, status: 'delivered', country_code: 'SE',
      procedure_code: ProcedureCode::STUDY_FINANCING,
      specification: EdmSpecification::V2_0,
      message_error_code: EdmException::AUTHORIZATION.code,
      preview_location: PreviewSession.location_for('9b2f6c1e-3d4a-4f8b-a1c2-5e6d7f8a9b0c', EdmSpecification::V2_0),
      decision: PreviewSession::ACCEPTED, student_status: true,
      events: %w[request_received error_sent preview_visited preview_identified preview_visited preview_decided
                 response_sent] },
    # La même, pour « FR - Test without evidence match (TC18) » : l'usager
    # reconnu lit qu'aucun document ne lui correspond, ce que le journal dit
    # d'un `preview_decided` de détail `unmatched`, et la seconde requête
    # reçoit une liste vide (chapitre 4.9 §1) ; l'échange est `unmatched`,
    # comme le règle `Answers::EmptyList`.
    { incoming: true, status: 'unmatched', country_code: 'MT',
      procedure_code: ProcedureCode::STUDY_FINANCING,
      specification: EdmSpecification::V2_0,
      message_error_code: EdmException::AUTHORIZATION.code,
      preview_location: PreviewSession.location_for('3c8e1f2a-7b4d-4e6f-9a1b-2c3d4e5f6a7b', EdmSpecification::V2_0),
      decision: PreviewSession::UNMATCHED,
      events: %w[request_received error_sent preview_visited preview_identified preview_visited preview_decided
                 response_sent] },
    # Le chapitre 4.9 du côté qui demande : le correspondant envoie l'usager à
    # son espace, le portail confirme, la seconde requête part sous l'adresse de
    # retour de la France, l'usager revient par elle, et la réponse remet le
    # justificatif. Deux `request_sent`, donc : la seconde porte le lien
    # présenté à l'usager, qui en 2.0 est l'adresse reçue.
    { status: 'delivered', country_code: 'EE', procedure_code: ProcedureCode::STUDY_FINANCING,
      specification: EdmSpecification::V2_0,
      preview_location: 'https://previsualisation.example.ee/espace/4b7d2e9a',
      preview_descriptions: preview_descriptions,
      message_error_code: EdmException::AUTHORIZATION.code,
      previewed: true,
      events: %w[request_sent error_received request_sent return_to_procedure response_received evidence_delivered] },
    # La même, où l'usager n'a rien accepté : la seconde réponse porte une liste
    # vide (chapitre 4.9 §1), rien n'est remis, et l'échange est `declined`.
    { status: 'declined', country_code: 'LV', procedure_code: ProcedureCode::DIPLOMA_RECOGNITION,
      specification: EdmSpecification::V2_0,
      preview_location: 'https://previsualisation.example.lv/espace/8c1f5a3d',
      preview_descriptions: preview_descriptions,
      message_error_code: EdmException::AUTHORIZATION.code,
      previewed: true,
      events: %w[request_sent error_received request_sent return_to_procedure response_received] },
    # Le fournisseur ne trouve aucun justificatif et le dit dès la première
    # réponse, par une liste vide (chapitre 4.9 §2, étape 4) : rien n'est remis,
    # l'échange est `unmatched`, et le journal ne nomme ni justificatif ni sujet.
    { status: 'unmatched', country_code: 'HR', procedure_code: ProcedureCode::BIRTH_REGISTRATION,
      specification: EdmSpecification::V2_0,
      events: %w[request_sent response_received] },
    # Une requête que le point d'accès du correspondant a refusée, son PMode ne
    # connaissant pas la France : `Exchange#refused_by_access_point!` clôt
    # l'échange sans code EDM et en présomption, la passerelle rejouant encore.
    # La raison est composée par le chemin qui l'écrit, et le code ebMS est
    # celui que la passerelle consigne.
    { status: 'failed', country_code: 'CZ', procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      error_description: I18n.t('models.exchange.undelivered.refused',
        error: DeliveryError.new(code: 'EBMS_0003', detail: 'No matching party found').summary),
      presumed: true,
      events: %w[request_sent] },
    # Deux requêtes dont l'en-tête laisse la réponse sans adresse : toute
    # réponse recopie, inversés, l'originalSender et le finalRecipient de
    # l'en-tête reçu, et `RejectUnaddressableRequest` refuse sans rien renvoyer.
    # L'arrivée est journalisée, l'échange ouvert, puis abandonné par
    # `IncomingMessage::Process` sous la raison du refus ; le refus a sa ligne
    # plus bas. L'en-tête de l'arrivée porte ce que la requête portait : pas
    # d'originalSender pour l'un, un finalRecipient sans type pour l'autre.
    { incoming: true, status: 'failed', country_code: 'DK',
      procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      error_description: unaddressable.call(:missing_value, 'originalSender'),
      arrival_corners: "\n      " \
                       '<eb:Property name="finalRecipient" type="urn:cef.eu:names:identifier:EAS:0009">00000000000001</eb:Property>',
      events: %w[request_received] },
    { incoming: true, status: 'failed', country_code: 'IE',
      procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      error_description: unaddressable.call(:missing_type, 'finalRecipient'),
      arrival_corners: "\n      " \
                       '<eb:Property name="originalSender" type="urn:cef.eu:names:identifier:EAS:0208">0671516647</eb:Property>' \
                       "\n      " + '<eb:Property name="finalRecipient">00000000000001</eb:Property>',
      events: %w[request_received] },
    # Une requête que la passerelle de la France a refusé de prendre, le point
    # d'accès que le Data Service Directory publie manquant à son PMode : rien
    # n'a circulé, l'échange est clos sans code EDM, et sa seule ligne au
    # journal est le refus, ajouté plus bas. La raison est la cause du fault que
    # `DomibusClient#submit` compose, par la clé même du code.
    { status: 'failed', country_code: 'DE', procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      error_description: I18n.t('clients.domibus_client.submission_refused', code: 'EBMS:0003',
        message: 'ValueInconsistent detail: Receiver party could not be found for the value ' \
                 'eu.domibus.api.model.PartyId@25429047[value=AP_DE_IP_DEV,' \
                 'type=urn:oasis:names:tc:ebcore:partyid-type:unregistered:DE]'),
      events: [] },
    # Un fournisseur de service sans adresse de réception, qui n'a pas retiré
    # le justificatif gardé : `EraseHeldEvidencesJob` l'a effacé au terme de
    # `HeldEvidence::RETENTION`, et la ligne `evidence_erased` tient la place de
    # la remise. L'échange reste `delivered`, et garde le terme qu'il portait.
    { status: 'delivered', country_code: 'FI', procedure_code: ProcedureCode::SYSTEM_CHECK,
      specification: EdmSpecification::V2_0,
      events: %w[request_sent response_received evidence_erased] },
    # La France refuse en `EDM:ERR:0004` un justificatif qu'elle ne détient
    # pas, et la passerelle ne répond pas à temps : la requête est partie, rien
    # ne dit si elle a pris le refus. L'échange échoue sans code EDM, comme
    # `IncomingMessage::Process` le laisse, et la réponse a sa ligne plus bas.
    { incoming: true, status: 'failed', country_code: 'RO',
      procedure_code: ProcedureCode::DIPLOMA_RECOGNITION,
      specification: EdmSpecification::V2_0,
      error_description: "L'échange a échoué : Net::ReadTimeout with #<TCPSocket:(closed)>",
      events: %w[request_received] },
  ]

  # Ce que `EvidenceRequest::OpenExchange` garde de tout échange émis, pour une
  # seconde requête éventuelle : ce que les annuaires ont résolu. Le point
  # d'accès porte le pays sollicité, comme celui que l'annuaire aurait nommé.
  demonstration_basis = lambda do |country_code|
    access_point = AccessPoint.new(id: "AP_#{country_code}_01",
      type_id: 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots',
      conforms_to: [EdmSpecification.preferred.identifier])

    RequestBasis.new(
      requirement: Requirement.new(
        id: 'https://sr.oots.tech.ec.europa.eu/requirements/f8a6a284-34e9-42c7-9733-63b5c4f4aa42',
        descriptions: { 'EN' => 'Proof of tertiary education diploma/certificate/degree' },
      ),
      provider: EvidenceProvider.new(
        identifier: EbmsIdentity.new(id: "#{country_code}0000000001", type_id: 'urn:cef.eu:names:identifier:EAS:9930'),
        descriptions: { 'EN' => "Evidence provider (#{country_code})" }, address: Address.new(country: country_code),
        access_point:,
      ),
      recipient: access_point,
      data_service: DataService.new(
        id: '41170824-15d9-4c16-984e-63b75b937b8c',
        evidence_type_classification:
          "https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/#{country_code}/ca8afed6-2dc0-422a-a931-d21c3d8d370e",
        distribution_format: EvidenceType::PDF, descriptions: { 'EN' => 'Certificate of enrolment' },
      ),
      evidence_type: EvidenceType.new(
        id: 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/6f9619ff-8b86-d011-b42d-00c04fc964ff',
      ),
      preview_possible: false,
    )
  end

  # Le sujet tel qu'une réponse le confirme. Le chapitre 4.5.2 fait porter à
  # `sdg:IsAbout` le *Minimum Data Set* du sujet demandé « to confirm identity
  # matching » : le fournisseur confirme, et peut compléter. L'écart démontré
  # est donc un identifiant eIDAS que la requête ne portait pas, et non un nom
  # divergent — le triplet ne bouge pas, donc la clé canonique non plus, et les
  # deux lignes se retrouvent ensemble à la recherche par sujet, là où un nom
  # différent aurait fait croire la recherche cassée.
  #
  # `R-EDM-REQ-C040` donne à l'identifiant d'une personne physique la forme
  # `XX/YY/Z…Z` : le pays qui affirme l'identité, puis celui à qui elle est
  # affirmée. Le second est donc celui du correspondant, et non une constante.
  # C'est bien la règle de la requête — la réponse ne fait qu'en renvoyer le
  # *Minimum Data Set* —, et celle de la personne physique : `R-EDM-REQ-C051`,
  # que cite `LegalPerson`, porte le même format pour la personne morale.
  #
  # `confirmed_without` retire un champ à ce que la réponse confirme : le
  # chapitre 4.6 n'attribue à personne le devoir de valider un sujet reçu, et
  # `EvidenceResponseParser#evidence_subject` consigne sans valider, si bien
  # qu'un correspondant qui répond court d'un champ écrit une ligne **sans clé
  # canonique**. C'est le seul cas qui en reste, et donc la seule fiche où le
  # bouton listant les autres événements du même sujet est absent — ce que
  # docs/journal_des_echanges.md décrit et qu'aucune autre ligne ne montrerait.
  # `R-EDM-RESP-S041` ferme la liste de ce qu'une réponse porte du sujet :
  # l'identifiant, le nom, le prénom, la date et le lieu de naissance — ni
  # niveau de garantie, ni sexe. `EvidenceResponseParser#natural_subject` ne les
  # lit donc pas, et les montrer ici ferait dire à la console qu'un
  # correspondant confirme des attributs qu'il n'a aucun moyen de renvoyer.
  absent_from_a_response = %w[level_of_assurance gender].freeze

  matched_person = lambda do |exchange, scenario|
    NaturalPerson.new(
      person.attributes
        .merge('eidas_identifier' => format('FR/%s/123123123', exchange.country_code))
        .except(*absent_from_a_response, *scenario.fetch(:confirmed_without, [])),
    )
  end

  # Les réponses qui ne portent aucun justificatif, donc ni métadonnée ni
  # sujet : une différée, une liste vide après prévisualisation, une liste vide
  # dès la première réponse.
  answered_without_evidence = %w[deferred declined unmatched].freeze

  # Les deux sujets que le journal garde d'un même échange : celui que la
  # requête demande, et celui que la réponse confirme. Une réponse différée
  # n'annonce aucune métadonnée, donc aucun sujet — comme le code, qui n'en lit
  # pas. Et la réponse française n'en porte pas non plus : `AuditTrail#response_sent`
  # n'en écrit aucun, le sujet lu de la requête reçue ayant déjà sa ligne.
  demonstration_subject = lambda do |event_type, scenario, exchange|
    return AuditEvent.subject(scenario.fetch(:subject, person)) if event_type.start_with?('request')
    return {} unless event_type == 'response_received' && !exchange.status.in?(answered_without_evidence)

    AuditEvent.subject(matched_person.call(exchange, scenario))
  end

  # What `detail` holds, type by type, as `AuditTrail` writes it: the rule the
  # refused request broke where France turns one away, the wording the code list
  # fixes where the exchange keeps it, and the rules of chapter 4.6 an arriving
  # response breaks — those refuse nothing, and the answer is handled all the
  # same.
  demonstration_detail = lambda do |event_type, scenario, exchange|
    return scenario[:error_detail] || exchange.error_description if event_type.start_with?('error')
    return scenario[:decision] if event_type == 'preview_decided'
    return PreviewSession::CONFIRMED if event_type == 'preview_identified'

    scenario[:response_detail] if event_type == 'response_received'
  end

  # What each type of event actually carries, as `AuditTrail` writes it: every
  # one names a country — the exchange gives it where France asks, the agent's
  # address where a message arrives. The other three are narrower, and a
  # demonstration that filled them all would teach the console to lie: a
  # received request names its procedure but not the requester, whom
  # `AuditTrail` records as a requesting authority instead; and only what
  # travelled through the gateway names a message.
  carries_procedure = %w[request_sent request_refused evidence_delivered evidence_erased request_received
                         return_to_procedure].freeze
  carries_requester = %w[request_sent request_refused evidence_delivered evidence_erased return_to_procedure].freeze
  carries_message = (AuditEvent::SENT_BY_FRANCE + AuditEvent::RECEIVED_BY_FRANCE).freeze

  # The ebMS action, which every message names and nothing else does: what
  # circulated is one of the three the TDD define, and `AuditTrail` writes it
  # from the constant where France speaks and from the header where it listens.
  ebms_actions = {
    'request_sent' => EbmsAction::EXECUTE_QUERY_REQUEST,
    'request_received' => EbmsAction::EXECUTE_QUERY_REQUEST,
    'response_sent' => EbmsAction::EXECUTE_QUERY_RESPONSE,
    'response_received' => EbmsAction::EXECUTE_QUERY_RESPONSE,
    'error_sent' => EbmsAction::EXCEPTION_RESPONSE,
    'error_received' => EbmsAction::EXCEPTION_RESPONSE,
  }.freeze

  # The response identifier, which a shorter list carries than the request one:
  # every message of an exchange names the request it belongs to — that shared
  # value is the whole of what correlating means — where a request names no
  # answer, and a received error carries no response identifier of its own, its
  # reader taking the code and the request it answers and no identifier beyond.
  carries_response_id = %w[response_sent response_received error_sent].freeze

  # One shape per message the TDD define: a request, an answer, and an answer
  # that refuses — the last being a `QueryResponse` carrying an `rs:Exception`,
  # and not a document of its own.
  #
  # L'identifiant est celui de l'échange démontré, et non un tiré au sort : un
  # corps dont le `requestId` ne correspond à rien apprendrait à lire la fiche
  # sans la croire. Là où il manque, l'attribut est omis et non laissé vide —
  # `R-EDM-ERR-C025` n'autorise cette omission que sous
  # `rs:InvalidRequestExceptionType`, et c'est la seule réponse qui en use.
  demonstration_body = lambda do |event_type, sent: nil, echoed: nil, code: nil, preview: nil|
    request_id_attribute = %( requestId="#{echoed}") if echoed.present?
    # Le slot que `R-EDM-ERR-C022` attache à la sévérité `PreviewRequired`, et
    # d'où `AuditTrail#received_error` tire sa colonne : le corps conservé doit
    # porter ce dont la colonne d'à côté prétend venir.
    # Décalé exprès : le résultat est interpolé à la colonne 2 du corps, donc
    # c'est ce décalage-là qui le fait sortir droit. Redresser la source ici
    # tordrait le XML que la fiche affiche.
    exception_element =
      if preview.present?
        format(<<~XML.chomp, code:, preview:)
          <rs:Exception code="%<code>s">
              <rim:Slot name="PreviewLocation">
                <rim:SlotValue><rim:Value>%<preview>s</rim:Value></rim:SlotValue>
              </rim:Slot>
            </rs:Exception>
        XML
      else
        format('<rs:Exception code="%<code>s"/>', code:)
      end

    # La seconde requête d'une prévisualisation porte le slot dont la colonne
    # `preview_location` de sa ligne est la copie, en 2.0.
    preview_slot =
      if preview.present?
        format(<<~XML.chomp, preview:)
          <rim:Slot name="PreviewLocation">
              <rim:SlotValue><rim:Value>%<preview>s</rim:Value></rim:SlotValue>
            </rim:Slot>
            
        XML
      end

    case event_type
    when 'request_sent', 'request_received'
      format(<<~XML, id: sent, preview: preview_slot)
        <?xml version="1.0" encoding="UTF-8"?>
        <query:QueryRequest xmlns:query="urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0"
                            xmlns:rim="urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0"
                            id="%<id>s">
          %<preview>s<!-- Corps de démonstration : voir docs/journal_des_echanges.md -->
        </query:QueryRequest>
      XML
    when 'error_sent', 'error_received'
      format(<<~XML, request_id: request_id_attribute, exception: exception_element)
        <?xml version="1.0" encoding="UTF-8"?>
        <query:QueryResponse xmlns:query="urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0"
                             xmlns:rim="urn:oasis:names:tc:ebxml-regrep:xsd:rim:4.0"
                             xmlns:rs="urn:oasis:names:tc:ebxml-regrep:xsd:rs:4.0"%<request_id>s
                             status="urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Failure">
          %<exception>s
          <!-- Corps de démonstration : voir docs/journal_des_echanges.md -->
        </query:QueryResponse>
      XML
    else
      format(<<~XML, request_id: request_id_attribute)
        <?xml version="1.0" encoding="UTF-8"?>
        <query:QueryResponse xmlns:query="urn:oasis:names:tc:ebxml-regrep:xsd:query:4.0"%<request_id>s
                             status="urn:oasis:names:tc:ebxml-regrep:ResponseStatusType:Success">
          <!-- Corps de démonstration : voir docs/journal_des_echanges.md -->
        </query:QueryResponse>
      XML
    end
  end

  # What the evidence leaves in the journal, where `AuditTrail#evidence_fingerprint`
  # writes it: the two answers that carry a document, and the handover to the
  # French requester. A deferred answer announces a date and carries nothing, so
  # it gets neither column — as the code leaves both empty there.
  carries_evidence = %w[response_sent response_received evidence_delivered evidence_erased].freeze

  # Le type de justificatif que le document servi nomme. Aucune colonne du
  # journal ne le porte — le chapitre 4.8 ne le demande pas —, donc les données
  # de démonstration le donnent, comme une requête l'aurait donné.
  demonstration_evidence_type = EvidenceType.new(
    id: 'https://sr.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/6f9619ff-8b86-d011-b42d-00c04fc964ff',
    descriptions: { 'FR' => "Attestation d'inscription", 'EN' => 'Certificate of enrolment' },
    distribution_formats: [EvidenceType::PDF],
  )

  # L'empreinte d'une ligne d'un échange **entrant**, celle d'un document que la
  # France a servi : elle est recalculée par le moyen même qu'emploie le code, à
  # partir de ce que la ligne porte déjà — son sujet, son instant, l'identifiant
  # qu'elle donne au justificatif. La procédure que décrit
  # `journal_des_echanges.md` pour trancher un litige se marche donc sur les
  # données de démonstration au lieu de seulement se lire.
  served_digest = lambda do |scenario, evidence_id, occurred_at|
    Digest::SHA256.hexdigest(
      EvidenceDocumentBuilder.new(
        evidence_id:, instant: occurred_at, evidence_type: demonstration_evidence_type,
        beneficiary: scenario.fetch(:subject, person),
      ).render,
    )
  end

  # Celle du statut étudiant qu'API Particulier aurait rendu pour le sujet, et
  # que la France sert en JSON : l'objet `data`, une admission fictive.
  student_status_digest = lambda do |scenario|
    subject = scenario.fetch(:subject, person)

    Digest::SHA256.hexdigest(JSON.generate(
      'identite' => { 'nom_naissance' => subject.family_name, 'prenom' => subject.given_name,
                      'date_naissance' => subject.date_of_birth },
      'admissions' => [{ 'date_debut' => '2026-09-01', 'date_fin' => '2027-08-31', 'est_inscrit' => true,
                         'regime_formation' => { 'libelle' => 'formation initiale', 'code' => 'RF1' },
                         'code_cog_insee_commune' => '44109',
                         'etablissement_etudes' => { 'uai' => '0440984F', 'nom' => 'Nantes Université' } }],
    ))
  end

  # Celle d'un échange **sortant**, où le document vient d'un fournisseur
  # étranger : ni le moyen français, qui dirait que la France l'a fabriqué, ni un
  # fichier du dépôt, qui donnerait la même à tous. Des octets composés ici, donc,
  # que rien ne conserve — le journal ne garde jamais que l'empreinte.
  foreign_document = lambda do |exchange, evidence_id|
    format("%%PDF-1.4\n%% Justificatif remis par %s pour l'échange %s\n", exchange.country_code, evidence_id)
  end

  foreign_digest = ->(exchange, evidence_id) { Digest::SHA256.hexdigest(foreign_document.call(exchange, evidence_id)) }

  # The `cid:` of the part that carried the document, which chapter 4.8 has the
  # response flow log beside its type: it is what ties the attachment to the
  # `rim:RepositoryItemRef` naming it. Minted where the answer was — France's own
  # suffix where France answered, the correspondent's where it received.
  evidence_content_id = lambda do |exchange|
    # `ChooseAnswer#served` mints the French one under this suffix; a
    # correspondent's is its own, so a demonstration wearing ours both ways would
    # teach the console that France attached what it received.
    suffix = exchange.incoming? ? 'pdf.oots.fr' : "pdf.oots.#{exchange.country_code.downcase}"

    format('cid:%s@%s', SecureRandom.uuid, suffix)
  end

  evidence_fingerprint = lambda do |event_type, exchange, scenario, evidence_id, content_id, occurred_at|
    return {} unless event_type.in?(carries_evidence) && !exchange.status.in?(answered_without_evidence)

    if scenario[:student_status]
      return { evidence_digest: student_status_digest.call(scenario), evidence_mime_type: StudentStatus::DATA.format,
               evidence_content_id: content_id }
    end

    digest = if exchange.incoming?
               served_digest.call(scenario, evidence_id, occurred_at)
             else
               foreign_digest.call(exchange, evidence_id)
             end

    { evidence_digest: digest,
      evidence_mime_type: EvidenceType::PDF,
      evidence_content_id: content_id }
  end

  # The identifier the provider gave the document, which chapter 4.8 has both
  # ends of a response log. A shorter list than the fingerprint's: the handover
  # to the French requester leaves no line naming it, `AuditTrail` recording
  # there only what the exchange and the document itself say.
  names_evidence = %w[response_sent response_received].freeze

  evidence_identifier = lambda do |event_type, exchange, evidence_id|
    return {} unless event_type.in?(names_evidence) && !exchange.status.in?(answered_without_evidence)

    { evidence_identifier: evidence_id }
  end

  # The first MIME part travels with the message, so the events that carry one
  # carry it — and each carries the shape its own message would have. A stand-in
  # and not a real message: the console page has to be readable by hand, and
  # nothing here is evidence of anything.
  #
  # The shape matters all the same. A demonstration answering a request with the
  # body of a request would teach the console, and whoever reads it, that the two
  # look alike — where the whole point of keeping the body is to show what each
  # message actually said.
  #
  # Belgium sends its requests on a single line, from the declaration to the
  # closing tag; the Belgian request received is written so, for the event page
  # to show one it indents.
  regrep_body = lambda do |event_type, sent:, echoed:, code:, preview:, single_line: false|
    return {} unless event_type.in?(carries_message)

    body = demonstration_body.call(event_type, sent:, echoed:, code:, preview:)
    { regrep_mime_type: EbmsHeaderBuilder::REGREP_MIME_TYPE,
      regrep_body: single_line ? body.gsub(/>\s+</, '><').gsub(/\s*\n\s*/, ' ') : body }
  end

  # The ebMS header travels with every message that carries a first part, and
  # `AuditTrail` keeps it beside the body: on the same events, and naming what
  # the line's own columns name — the action, the message, the two identifiers
  # of chapter 4.4 —, so that the page never shows a header contradicting the
  # row above it. A stand-in like the body, in the shape of `ebms_header.xml.erb`.
  #
  # On the 1.2 line the header names no exchange: the one the line carries is
  # France's own, minted for it, and the caller passes nil.
  demonstration_header = lambda do |action:, message_id:, conversation_id:, exchange_id:, occurred_at:, corners: nil|
    if exchange_id
      exchange_property = <<~XML.chomp.indent(4).prepend("\n")
        <eb:MessageProperties>#{corners}
          <eb:Property name="ExchangeId">#{exchange_id}</eb:Property>
        </eb:MessageProperties>
      XML
    end

    values = { action:, message_id: message_id || "#{SecureRandom.uuid}@#{EbmsHeaderBuilder::IDENTIFIER_SUFFIX}",
               conversation_id:, timestamp: occurred_at.utc.iso8601(3), exchange_property:,
               regrep: EbmsHeaderBuilder::REGREP_MIME_TYPE }

    format(<<~XML, **values)
      <eb:Messaging xmlns:eb="http://docs.oasis-open.org/ebxml-msg/ebms/v3.0/ns/core/200704/">
        <eb:UserMessage>
          <eb:MessageInfo>
            <eb:Timestamp>%<timestamp>s</eb:Timestamp>
            <eb:MessageId>%<message_id>s</eb:MessageId>
          </eb:MessageInfo>
          <eb:CollaborationInfo>
            <eb:Service type="urn:oasis:names:tc:ebcore:ebrs:ebms:binding:1.0">QueryManager</eb:Service>
            <eb:Action>%<action>s</eb:Action>
            <eb:ConversationId>%<conversation_id>s</eb:ConversationId>
          </eb:CollaborationInfo>%<exchange_property>s
          <eb:PayloadInfo>
            <eb:PartInfo href="cid:message@oots.eu">
              <eb:PartProperties>
                <eb:Property name="MimeType">%<regrep>s</eb:Property>
              </eb:PartProperties>
            </eb:PartInfo>
          </eb:PayloadInfo>
        </eb:UserMessage>
      </eb:Messaging>
    XML
  end

  demonstrations = scenarios.each_with_index.map do |scenario, rank|
    events = scenario[:events]
    incoming = scenario.fetch(:incoming, false)
    opened = rank.days.ago

    # One conversation of its own unless the scenario joins another: the two
    # identifiers are distinct, and the demonstration would teach otherwise if
    # they were derived from one another.
    conversation_id = format('00000000-0000-0000-0001-%012d', scenario.fetch(:conversation, rank + 1))

    # Drawn once per exchange, so that the events of one exchange name the same
    # request and the same answer — the correlation an auditor follows.
    #
    # Each in the form its own message carries, which are not the same:
    # `R-EDM-REQ-S004` prefixes a request identifier `urn:uuid:`, where the
    # `EvidenceResponseIdentifier` slot holds the bare UUID a builder drew.
    # Nul quand le correspondant en a envoyé un que rien ne pouvait lire ; le
    # corps, lui, garde ce qui a circulé, ce que la colonne ne peut pas faire.
    request_id = scenario.fetch(:request_id, format('urn:uuid:%s', SecureRandom.uuid))
    circulated_id = scenario.fetch(:request_id_as_sent, request_id)
    response_id = SecureRandom.uuid
    # La seconde requête d'une prévisualisation a son propre identifiant — le
    # chapitre 4.4 §4.1 interdit d'en resservir un —, et c'est lui que la
    # réponse renvoie et que l'échange garde.
    second_request_id = (format('urn:uuid:%s', SecureRandom.uuid) if scenario[:previewed])

    # Le code que le message d'erreur portait, que les deux écrivains
    # d'`AuditTrail` lisent du message et non de l'échange : le plus souvent le
    # même, sauf là où l'échange n'en garde aucun.
    message_error_code = scenario[:message_error_code] || scenario[:edm_error_code]

    # The direction is in the lookup and not in the update: `incoming` is
    # read-only once the row is written, and a demonstration replayed finds its
    # own row rather than turning it round.
    exchange = Exchange.find_or_initialize_by(
      exchange_id: format('00000000-0000-0000-0000-%012d', rank + 1),
      incoming:,
    )

    exchange.update!(
      scenario.except(:events, :incoming, :conversation, :error_detail, :response_detail,
        :request_id, :request_id_as_sent, :message_error_code, :subject,
        :confirmed_without, :presumed, :decision, :previewed, :student_status, :arrival_corners).merge(
          conversation_id:,
          # `SendToGateway` l'écrit au moment de soumettre, et
          # `IncomingMessage::OpenExchange` à l'ouverture : un échange que rien
          # n'a encore quitté n'en porte pas, un échange reçu le porte toujours
          # — c'est par lui qu'un message de la ligne 1.2 retrouve le sien.
          request_id: (second_request_id || request_id if incoming || scenario[:status] != 'pending'),
          request_basis: (demonstration_basis.call(scenario[:country_code]) unless incoming),
          # Ce que `Exchange#confirm_preview!` écrit quand le portail confirme :
          # l'adresse de retour de la France, et celle du portail où elle mène.
          **(if scenario[:previewed]
               { preview_confirmed_at: opened + 14.minutes,
                 return_token: format('00000000-0000-4000-8000-%012d', rank + 1),
                 resume_location: 'https://demarche.example.fr/reprise' }
             else
               {}
             end),
          # Le requêteur du scénario quand il en nomme un — la démarche de
          # démonstration, sous ses deux entrées, est la seule à en nommer —, et sinon celui que le sens
          # de l'échange désigne.
          evidence_requester_id: scenario[:evidence_requester_id] ||
            (incoming ? '00000000000009' : '00000000000002'),
          created_at: opened,
          # L'horodatage que la passerelle émettrice appose, et que
          # `IncomingMessage::OpenExchange` seul inscrit : là où la France
          # demande, c'est elle qui émet et il n'y a rien à recopier d'un
          # en-tête.
          ebms_sent_at: (opened if incoming),
          settled_at: (opened unless scenario[:status].in?(Exchange::IN_PROGRESS)),
          # Ce que `Exchange#expire!` écrit et qu'aucune réponse n'a réfuté :
          # l'échange est réglé par un renoncement de notre côté et non par ce
          # qu'un correspondant a dit. Au même instant que le règlement, comme
          # le fait la transition.
          presumed_at: (opened if scenario[:presumed]),
          # Ce que `Exchange#hold_evidence!` écrit à l'arrivée de tout
          # justificatif qu'un correspondant envoie à la France, poussé ou non,
          # et qui survit à son effacement.
          evidence_held_until: (opened + HeldEvidence::RETENTION if !incoming && scenario[:status] == 'delivered'),
        ),
    )

    # Drawn once per exchange, like the two identifiers above: the answer and the
    # handover name the same attachment, which is the correlation an auditor
    # follows from the body's `rim:RepositoryItemRef`.
    content_id = evidence_content_id.call(exchange)

    # De même, et pour la même raison : c'est l'identifiant que le fournisseur a
    # donné au document, et l'empreinte d'un échange entrant se recalcule depuis
    # lui.
    evidence_id = SecureRandom.uuid

    events.each_with_index do |event_type, step|
      # Compté et non seulement cherché : une prévisualisation émet deux
      # `request_sent`, et le second doit s'écrire au premier passage comme au
      # rejeu ne rien ajouter.
      written = AuditEvent.where(exchange_id: exchange.exchange_id, event_type:).count
      next if written >= events.first(step + 1).count(event_type)

      # À partir de la seconde requête, tout ce qui circule nomme celle-là.
      second = event_type == 'request_sent' && events.first(step).include?('request_sent')
      after_second = events.first(step + 1).count('request_sent') > 1
      answered_request = after_second && second_request_id ? second_request_id : request_id

      occurred_at = opened + (step * 7).minutes

      # L'adresse de prévisualisation, là où `AuditTrail` l'inscrit : celle que
      # le correspondant a déclarée sur l'erreur reçue, celle que la France a
      # émise sur l'erreur envoyée, et celle que l'usager a visitée. Le corps
      # conservé porte le slot d'où elle vient, sans quoi la fiche montrerait
      # une colonne que le message d'à côté ne dit pas.
      #
      # Du côté qui demande, la seconde requête porte le lien présenté à
      # l'usager — l'adresse reçue, en 2.0 —, et le retour l'adresse de retour
      # visitée (`AuditTrail#return_to_procedure`).
      declared_preview =
        if event_type.in?(%w[error_received error_sent preview_visited]) || second
          exchange.preview_location
        elsif event_type == 'return_to_procedure'
          exchange.return_location
        end

      message_id = (format('%s@domibus.eu', SecureRandom.uuid) if event_type.in?(carries_message))
      header = if event_type.in?(carries_message)
                 { ebms_header: demonstration_header.call(action: ebms_actions[event_type], message_id:,
                   conversation_id: exchange.conversation_id,
                   exchange_id: (exchange.exchange_id unless exchange.minted_identifier?), occurred_at:,
                   corners: (scenario[:arrival_corners] if event_type == 'request_received')) }
               else
                 {}
               end

      AuditEvent.create!(
        event_type:,
        occurred_at:,
        exchange_id: exchange.exchange_id,
        conversation_id: exchange.conversation_id,
        procedure_code: (exchange.procedure_code if event_type.in?(carries_procedure)),
        country_code: exchange.country_code,
        evidence_requester_id: (exchange.evidence_requester_id if event_type.in?(carries_requester)),
        message_id:,
        ebms_action: ebms_actions[event_type],
        request_id: (answered_request if event_type.in?(carries_message)),
        response_id: (response_id if event_type.in?(carries_response_id)),
        edm_error_code: (message_error_code if event_type.start_with?('error')),
        detail: demonstration_detail.call(event_type, scenario, exchange),
        **demonstration_subject.call(event_type, scenario, exchange),
        preview_location: declared_preview,
        **regrep_body.call(event_type, sent: (second ? second_request_id : circulated_id), echoed: answered_request,
          code: message_error_code, preview: declared_preview,
          single_line: event_type == 'request_received' && exchange.country_code == 'BE'),
        **evidence_fingerprint.call(event_type, exchange, scenario, evidence_id, content_id, occurred_at),
        **evidence_identifier.call(event_type, exchange, evidence_id),
        **header,
      )
    end

    # Le justificatif que la France garde encore, son terme à venir : les
    # octets dont le journal porte l'empreinte, parvenu au requêteur là où le
    # journal dit `evidence_delivered`. Écrit une fois, comme le journal : un
    # rejeu tirerait un autre `evidence_id`, que l'empreinte déjà écrite démentirait.
    if exchange.evidence_held_until&.future? && exchange.held_evidence.nil?
      HeldEvidence.hold!(exchange,
        MimePart.new(mime_type: EvidenceType::PDF, content_id:, content: foreign_document.call(exchange, evidence_id)),
        reached_requester_at: (opened if events.include?('evidence_delivered')))
    end

    # Ce que la passerelle a appelé la dernière requête émise, que
    # `EvidenceRequest::SendToGateway` écrit sur l'échange en même temps qu'au
    # journal : la seconde d'une prévisualisation remplace la première.
    unless incoming
      exchange.update!(request_message_id: AuditEvent.where(exchange_id: exchange.exchange_id,
        event_type: 'request_sent').order(:occurred_at).last&.message_id)
    end

    exchange
  end

  # The eighth type, here in the form no exchange carries: a caller turned away
  # before anything was opened. It is what the journal holds and the exchange
  # list, by construction, cannot. The other form — a refusal pronounced once the
  # exchange exists — has its own line further down.
  unless AuditEvent.exists?(event_type: 'request_refused')
    AuditEvent.create!(
      event_type: 'request_refused', occurred_at: 1.hour.ago,
      procedure_code: 'U4', country_code: 'ES', evidence_requester_id: '00000000000002',
      detail: 'Le bénéficiaire doit être renseigné',
    )
  end

  # The three that say nothing else happened. Each carries exactly what its
  # writer in `AuditTrail` can fill, and a demonstration filling more would
  # teach the console to lie: an envelope the parser refused leaves only what
  # the gateway called it, since there is no header to read anything else from;
  # an action no handler claims leaves that action and the identifiers the
  # header did carry, but no country, which is only ever read from an agent's
  # address in the body.
  unless AuditEvent.exists?(event_type: 'message_unreadable')
    AuditEvent.create!(
      event_type: 'message_unreadable', occurred_at: 2.hours.ago,
      message_id: format('%s@domibus.eu', SecureRandom.uuid),
      detail: 'Enveloppe illisible',
    )
  end

  unless AuditEvent.exists?(event_type: 'message_unhandled')
    unhandled = { ebms_action: 'SomethingElse', conversation_id: '00000000-0000-0000-0001-000000000010',
                  exchange_id: '00000000-0000-0000-0000-000000000010', occurred_at: 3.hours.ago,
                  message_id: format('%s@domibus.eu', SecureRandom.uuid) }

    AuditEvent.create!(
      event_type: 'message_unhandled', **unhandled,
      ebms_header: demonstration_header.call(action: unhandled[:ebms_action], **unhandled.except(:ebms_action)),
      detail: I18n.t('lib.audit_trail.unhandled_action', action: 'SomethingElse'),
      # The body of a request, because that is what an unknown action arrives
      # carrying: `first_part` reads by position, so a correspondent who names
      # its action wrongly still hands over a well-formed RegRep document.
      # Leaving the pair empty would teach the console that this type never has
      # a body, where the code writes one whenever the part reads.
      regrep_mime_type: EbmsHeaderBuilder::REGREP_MIME_TYPE,
      regrep_body: demonstration_body.call('request_received',
        sent: format('urn:uuid:%s', SecureRandom.uuid)),
    )
  end

  # The answer France built for the exchange above, kept because nothing else
  # holds it: the gateway never took it, so there is no message identifier and
  # no evidence digest — that digest says whether a document is the one that
  # went through, and none did.
  # Désigné par son pays et non par sa place dans la liste : les scénarios
  # s'ajoutent en fin, et `last` suivrait le dernier venu.
  refused_by_gateway = demonstrations.find { |one| one.incoming? && one.country_code == 'PL' }

  unless AuditEvent.exists?(event_type: 'answer_not_sent')
    # The request identifier is read back from the arrival rather than drawn
    # again: this line answers that request, and an answer naming a request
    # nobody made would teach the console that the two never correlate. The
    # response identifier is its own — France minted one, and it never left.
    answered_request = AuditEvent.find_by(exchange_id: refused_by_gateway.exchange_id,
      event_type: 'request_received')

    AuditEvent.create!(
      event_type: 'answer_not_sent', occurred_at: refused_by_gateway.created_at + 7.minutes,
      ebms_action: EbmsAction::EXECUTE_QUERY_RESPONSE,
      conversation_id: refused_by_gateway.conversation_id,
      exchange_id: refused_by_gateway.exchange_id,
      country_code: refused_by_gateway.country_code,
      request_id: answered_request&.request_id,
      response_id: SecureRandom.uuid,
      detail: '503 Service Unavailable',
      regrep_mime_type: EbmsHeaderBuilder::REGREP_MIME_TYPE,
      regrep_body: demonstration_body.call('response_sent', echoed: answered_request&.request_id),
      # France drew a message identifier when it built the header, and the
      # gateway never took the message: the header names one, the line none.
      ebms_header: demonstration_header.call(action: EbmsAction::EXECUTE_QUERY_RESPONSE, message_id: nil,
        conversation_id: refused_by_gateway.conversation_id, exchange_id: refused_by_gateway.exchange_id,
        occurred_at: refused_by_gateway.created_at + 7.minutes),
    )
  end

  # The refusal France built for the exchange above, kept whole as the answer
  # the gateway did not take is: the request left and the gateway answered too
  # late, so nothing says whether it went out — no message identifier, no
  # evidence digest, the line saying exactly that much.
  # Désigné par son pays, comme les précédents : les scénarios s'ajoutent en fin.
  unknown_outcome = demonstrations.find { |one| one.incoming? && one.country_code == 'RO' }

  unless AuditEvent.exists?(event_type: 'answer_outcome_unknown')
    answered_request = AuditEvent.find_by(exchange_id: unknown_outcome.exchange_id, event_type: 'request_received')

    AuditEvent.create!(
      event_type: 'answer_outcome_unknown', occurred_at: unknown_outcome.created_at + 2.minutes,
      ebms_action: EbmsAction::EXCEPTION_RESPONSE,
      edm_error_code: EdmException::OBJECT_NOT_FOUND.code,
      conversation_id: unknown_outcome.conversation_id,
      exchange_id: unknown_outcome.exchange_id,
      country_code: unknown_outcome.country_code,
      request_id: answered_request&.request_id,
      response_id: SecureRandom.uuid,
      detail: 'Net::ReadTimeout with #<TCPSocket:(closed)>',
      regrep_mime_type: EbmsHeaderBuilder::REGREP_MIME_TYPE,
      regrep_body: demonstration_body.call('error_sent', echoed: answered_request&.request_id,
        code: EdmException::OBJECT_NOT_FOUND.code),
      ebms_header: demonstration_header.call(action: EbmsAction::EXCEPTION_RESPONSE, message_id: nil,
        conversation_id: unknown_outcome.conversation_id, exchange_id: unknown_outcome.exchange_id,
        occurred_at: unknown_outcome.created_at + 2.minutes),
    )
  end

  # Le refus de version, qui est l'autre forme du huitième type : l'échange
  # existe, donc la ligne le nomme. Écrit ici et non par la boucle des
  # scénarios, qui suppose un message circulé — il n'y en a pas eu.
  #
  # Désigné par son pays, comme le précédent : les scénarios s'ajoutent en fin.
  refused_version = demonstrations.find { |one| !one.incoming? && one.country_code == 'SK' }

  unless AuditEvent.exists?(exchange_id: refused_version.exchange_id, event_type: 'request_refused')
    # Exactement ce qu'`AuditTrail#request_refused` écrit, et rien de plus : ni
    # action ebMS, ni identifiant de message, ni corps RegRep — rien n'a
    # circulé. `detail` reprend la description portée par l'échange, comme le
    # contrôleur passe au journal la raison qu'il vient de rendre au requêteur.
    AuditEvent.create!(
      event_type: 'request_refused', occurred_at: refused_version.created_at,
      conversation_id: refused_version.conversation_id,
      exchange_id: refused_version.exchange_id,
      evidence_requester_id: '00000000000002',
      procedure_code: refused_version.procedure_code,
      country_code: refused_version.country_code,
      detail: refused_version.error_description,
    )
  end

  # Le refus de la passerelle, sur l'échange qu'elle n'a pas pris : la ligne
  # reprend la raison que l'échange porte, comme le contrôleur passe au journal
  # celle qu'il rend au requêteur.
  refused_submission = demonstrations.find { |one| !one.incoming? && one.country_code == 'DE' && one.edm_error_code.nil? }

  unless AuditEvent.exists?(exchange_id: refused_submission.exchange_id, event_type: 'request_refused')
    AuditEvent.create!(
      event_type: 'request_refused', occurred_at: refused_submission.created_at,
      conversation_id: refused_submission.conversation_id,
      exchange_id: refused_submission.exchange_id,
      evidence_requester_id: refused_submission.evidence_requester_id,
      procedure_code: refused_submission.procedure_code,
      country_code: refused_submission.country_code,
      detail: refused_submission.error_description,
    )
  end

  # Le refus de `RejectUnaddressableRequest`, sur les deux échanges ouverts
  # pour lui : exactement ce qu'`AuditTrail#request_refused` écrit, les champs
  # lus sur l'échange.
  { 'DK' => [:missing_value, 'originalSender'], 'IE' => [:missing_type, 'finalRecipient'] }
    .each do |country, (problem, property)|
    refused = demonstrations.find { |one| one.incoming? && one.country_code == country }
    next if AuditEvent.exists?(exchange_id: refused.exchange_id, event_type: 'request_refused')

    AuditEvent.create!(
      event_type: 'request_refused', occurred_at: refused.created_at + 1.second,
      conversation_id: refused.conversation_id,
      exchange_id: refused.exchange_id,
      evidence_requester_id: refused.evidence_requester_id,
      procedure_code: refused.procedure_code,
      country_code: refused.country_code,
      detail: unaddressable_reason.call(problem, property),
    )
  end

  puts "#{demonstrations.count { |one| !one.incoming? }} échanges émis — chaque état au moins une fois —, " \
       "#{demonstrations.count(&:incoming?)} reçus, " \
       "sur #{demonstrations.map(&:conversation_id).uniq.count} conversations."
  puts "#{AuditEvent.count} événements de journal, dont un refus sans échange " \
       "et trois arrivées ou départs qui ne laissent rien d'autre."
end

# Un test de connectivité par issue réglée — l'échec deux fois, avec et sans
# code —, sur des parties dont le nom dit
# qu'elles sont semées : aucun PMode ne les déclare, et la page les montre donc
# absentes du PMode chargé. « jamais testé » se lit sur `AP_FR_01` de la pile
# locale, et « en cours » ne se sème pas, `ReadConnectivityVerdictsJob` le
# réglant au premier passage. Les identifiants de message sont en zéros, comme
# ceux des échanges semés : aucun message de test n'est jamais parti.
#
# Chaque champ est celui que le chemin de production remplit pour cette issue,
# et rien de plus : un test non parti n'a pas d'identifiant de message.
if Rails.env.development?
  semee = 'urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots'
  demandee = Time.zone.parse('2026-10-06 09:30')
  identifiant = '00000000-0000-4000-8000-0000000000%02d@domibus.eu'

  [
    ['AP_SEMEE_ACQUITTEE', ConnectivityTest::ACKNOWLEDGED, {}],
    ['AP_SEMEE_REFUSEE', ConnectivityTest::REFUSED_FOR_CONFIGURATION,
     { error_code: 'EBMS:0003', error_detail: 'No matching party found' }],
    ['AP_SEMEE_ECHEC_CODE', ConnectivityTest::FAILED, { error_code: 'EBMS:0005', error_detail: 'Connection refused' }],
    ['AP_SEMEE_ECHEC_SANS_CODE', ConnectivityTest::FAILED, {}],
    ['AP_SEMEE_SANS_VERDICT', ConnectivityTest::NO_VERDICT, {}],
    # La faute que la passerelle rend vraiment (`soumissionRefusee.xml`).
    ['AP_SEMEE_NON_PARTIE', ConnectivityTest::NOT_SUBMITTED,
     { error_code: 'EBMS:0003', error_detail: 'ValueInconsistent detail: Receiver party could not be found for the value ' \
                                              'eu.domibus.api.model.PartyId@25429047[value=AP_SEMEE_NON_PARTIE,type=' \
                                              'urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots]' }],
  ].each.with_index(1) do |(nom, issue, details), rang|
    depart = issue == ConnectivityTest::NOT_SUBMITTED ? {} : { message_id: format(identifiant, rang) }

    ConnectivityTest.find_or_initialize_by(party_name: nom).update!(
      party_identifier: nom, party_identifier_type: semee, outcome: issue, requested_at: demandee,
      verdict_read_at: demandee + 1.minute, **depart, **details
    )
  end

  puts "#{ConnectivityTest.count} tests de connectivité, un par issue réglée, l'échec avec et sans code."
end

# Une publication aux annuaires restée sans réponse au-delà de son terme, pour
# que la liste des exigences porte l'avertissement qui le dit. L'en-tête et le
# message sont ceux que le canal rend, sur la déclaration écrite à la main de
# `Oots::DeclarationSpecimen` ; les identifiants sont en zéros, comme ceux des
# échanges semés : rien n'est jamais parti. Aucune réponse : le terme passé
# sans elle est précisément ce que la page doit dire. La destination et
# l'autorité sont celles que `.env.oots.template` donne à un poste de
# développement, écrites ici pour qu'un poste qui ne règle pas le LCM sème
# quand même.
if Rails.env.development?
  uuids = Oots::SequentialUuids.new(prefix: '00000000-0000-4000-8000')
  requete = SubmitObjectsRequestBuilder.new(declaration: Oots::DeclarationSpecimen.new.declaration, uuid: uuids)
  depart = Time.zone.parse('2026-12-01 09:30')

  LcmSubmission.find_or_initialize_by(request_id: requete.request_id).update!(
    state: LcmSubmission::PENDING, opened_at: depart, sent_at: depart, message: requete.render,
    message_id: '00000000-0000-4000-8000-000000000999@domibus.eu',
    header: LcmHeaderBuilder.new(payload_id: OutgoingEnvelopeBuilder.payload_reference(requete.request_uuid),
      conversation_id: requete.request_id, recipient: 'CS-LCM-AP',
      original_sender: { id: '00000000000001', type_id: 'urn:cef.eu:names:identifier:EAS:0009' },
      clock: Struct.new(:now).new(depart), uuid: uuids).render
  )

  puts "#{LcmSubmission.count} publication aux annuaires, restée sans réponse."
end

# The two entrances of the demonstration procedure, registered as every
# deployment registers them (`rails demo:register`), the test database aside.
unless Rails.env.test?
  Demo::Registrations.register!.each do |registration|
    puts "Démarche de démonstration inscrite sous #{registration.siret} : #{registration.name}"
  end
end

# The service provider whose space `ProviderAgent.demonstration` opens, which
# names that agent: its keys and its delivery on the addresses of the
# demonstration procedure, under the `<URL_OOTS_FRANCE>/demo` it declares, its
# origin the deployment's, no exemption.
if Rails.env.development?
  agent = ProviderAgent.demonstration
  demo_address = "#{Settings.oots_france_url}/demo"
  provider = RequesterRegistration.find_or_initialize_by(siret: agent.siret)
  provider.update!(
    name: 'Fournisseur de service de démonstration', jwks_url: "#{demo_address}/auth/cles_publiques",
    delivery_url: "#{demo_address}/oots/document", origins: [Settings.oots_france_url], agent_emails: [agent.email],
  )
  provider.replace_procedures!('T1' => nil, 'T3' => nil)

  puts "Fournisseur de service inscrit sous #{provider.siret}, qui nomme #{agent.email} : " \
       "#{Settings.oots_france_url}/espace-fournisseur"
end

# The service provider of the fake procedure portal, which places the request
# card from another origin than the deployment's: the loop address where
# `URL_OOTS_FRANCE` says `localhost`, the same machine for the network and
# another origin for the browser. It signs its tokens with the key of the
# demonstration procedure, whose route it names, and receives the evidence on
# its own route. No row of the card's memory: only a request writes one.
if Rails.env.development?
  # The address the demonstration registers, the one the worker reaches the
  # stack by.
  demo_address = Demo::Registrations.address
  portal = RequesterRegistration.find_or_initialize_by(siret: FakePortalController::SIRET)
  portal.update!(
    name: 'Faux portail de démarche', jwks_url: "#{demo_address}#{Demo::Registrations::KEYS_PATH}",
    delivery_url: "#{demo_address}/faux_portail/document",
    origins: [Settings.oots_france_url.sub('//localhost', '//127.0.0.1')],
  )
  portal.replace_procedures!(ProcedureCode::ADMITTED.index_with(nil))

  puts "Faux portail inscrit sous #{portal.siret}, origine #{portal.origins.join(', ')} : " \
       "#{Settings.oots_france_url.sub('//localhost', '//127.0.0.1')}/faux_portail"
end
