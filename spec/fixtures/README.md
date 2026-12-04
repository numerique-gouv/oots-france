# Fixtures de référence

Ces fichiers ont été produits par l'application **Node**, juste avant sa suppression, et constituent le cahier des charges exécutable de la réécriture en Rails. Ils ne sont pas des exemples : ce sont des attendus, que la suite compare.

> [!NOTE]
> La comparaison porte sur le **document**, non sur les octets : ordre, noms, espaces de noms, attributs et texte, en ignorant les blancs entre éléments et en normalisant les UUID par ordre d'apparition. Les octets de référence portent en effet des artefacts de l'interpolation qui les a produits, qu'aucune spécification ne demande. Les charges encodées en base64 sont décodées avant d'être comparées, faute de quoi la comparaison porterait sur leur indentation. Voir `spec/support/xml_matchers.rb`, qui l'explique en détail.

## `reference/` — ce que le code émettait

Produit par le script Node d'origine, et par un script jetable équivalent pour les enveloppes, avec un générateur d'UUID déterministe (`1a2b3c4d-0000-4000-8000-<compteur>`) et une horloge figée au `2026-08-06T10:00:00.000Z`. Les constructeurs Rails doivent rendre **ces documents**, en recevant les mêmes valeurs figées.

| Répertoire | Contenu |
| --- | --- |
| `reference/messages/` | Les sept messages RegRep (`requete`, `reponse`, `reponseDifferee`, `erreur`, `erreurRequeteInvalide`, `erreurCapaciteNonSupportee`, `erreurExpiration`), chacun en corps (`.xml`) et en entête ebMS (`.entete.xml`). Ce sont les documents que les constructeurs Rails doivent rendre ; `scripts/validate_schematron.sh`, lui, refait rendre ses spécimens par le code (`rake oots:messages`) avant de les confronter aux règles des TDD. |
| `reference/soap/` | Les enveloppes soumises au plugin WS : `<message>.soumission.xml` pour les cinq premiers d'entre eux — l'enveloppe ne varie pas d'un code d'erreur à l'autre, et `erreurExpiration` n'en a donc pas —, plus `listeMessagesEnAttente` (avec et sans filtre de conversation) et `recuperationMessage`. Comparées par `spec/builders/submit_envelope_reference_spec.rb` — ce que la passerelle reçoit est l'enveloppe, pas le corps seul. |

> [!NOTE]
> **Sept spécimens n'ont pas de jumeau ici**, pour la même raison : Node ne les a jamais produits, et un attendu que le code du dépôt aurait lui-même écrit ne prouverait rien de plus que son gabarit dit déjà. `erreurSansIdentifiantDeRequete`, la réponse d'erreur dépourvue de `requestId` que `R-EDM-ERR-C025` n'autorise que sous `rs:InvalidRequestExceptionType`, jugée par `scripts/validate_schematron.sh` et `spec/builders/error_response_builder_spec.rb` ; et `requetePersonneMorale`, la requête dont le sujet est une personne morale — `R-EDM-REQ-S016` n'admettant qu'un sujet par requête, elle ne peut pas être le même document que `requete` —, jugée par `scripts/validate_schematron.sh` et par le bloc `a request about a legal person` de `spec/builders/evidence_request_builder_spec.rb`, `spec/builders/legal_person_builder_spec.rb` n'exerçant que le fragment ; et `reponsePersonneMorale`, la réponse à propos d'une personne morale — `sdg:IsAbout` étant un `xs:choice`, elle ne peut pas non plus être le même document que `reponse` —, jugée par `scripts/validate_schematron.sh` et par le bloc `a response about a legal person` de `spec/builders/evidence_response_builder_spec.rb` ; et `requeteClassification` et `requeteTroisClassifications`, la requête portant le slot `EvidenceProviderClassification` qu'une question du Data Service Directory fait écrire — une classification `codelist`, puis les trois types du [3.1.4 §4.4.3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957) —, jugées par `scripts/validate_schematron.sh` et par le bloc `the provider classifications the user answered` de `spec/builders/evidence_request_builder_spec.rb` ; et `reponseStatutEtudiant` et `reponseStatutEtudiantPdf`, la réponse qui sert le statut étudiant en `application/json` puis en attestation `application/pdf`, sa langue dans la distribution et le ministère pour émetteur, jugées par `scripts/validate_schematron.sh` et par `spec/organizers/evidence_provision/student_status_spec.rb`.

> [!IMPORTANT]
> **La requête, elle, a été refaite depuis.** `messages/requete.xml` et `soap/requete.soumission.xml` ne sont plus ce que Node émettait : le bouchon 7 y écrivait une exigence et un identifiant de service en dur, là où le dépôt écrit désormais ce que les annuaires publient. Ces deux fichiers disent donc ce que les TDD exigent, et non ce qu'un code antérieur produisait ; les règles Schematron du chapitre 4.5.1 en sont le juge. Le reste du corpus garde sa provenance, sous la réserve ci-dessous.

> [!IMPORTANT]
> **L'identité du point d'accès français, elle, suit la configuration et non l'histoire.** Les entêtes ebMS et les enveloppes de soumission disent `AP_FR_01` de type `urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR`, là où Node émettait `…unregistered:oots` — et, sur `erreurExpiration`, `blue_gw`. C'est celle que déclare [le PMode](../../docs/domibus_context.md#le-pmode-dexemple) : un corpus qui garderait l'ancienne apprendrait un identifiant qui n'existe nulle part. `AP_DE_01`, correspondant fictif, garde la sienne — le type d'une partie est choisi par l'État membre qui la déclare.

> [!IMPORTANT]
> **Le suffixe des identifiants suit lui aussi la configuration.** Le `cid:` du justificatif de `reponse` dit `@oots.eu`, comme celui du corps RegRep qui l'accompagne, là où Node composait `@pdf.oots.fr` : le suffixe est celui que `SUFFIXE_IDENTIFIANTS_DOMIBUS` donne au déploiement, et une enveloppe dont les deux charges porteraient deux suffixes apprendrait qu'il y en a deux. Les enveloppes capturées de `incoming/reel/`, elles, gardent le `@pdf.oots.fr` qu'elles portaient.

> [!IMPORTANT]
> Ces fichiers portent deux bizarreries du code d'origine, que la version Rails ne reproduit **pas** : le contenu base64 d'une pièce jointe y est entouré de parenthèses littérales (`<value>(…)</value>`), ce qui n'est pas du base64 et ne passait que parce qu'un décodeur MIME ignore les caractères hors alphabet ; et les titres d'un type de justificatif au-delà du premier y sont joints par une virgule. Le test de bout en bout, qui traverse une vraie passerelle, juge cet écart et le valide.

## `incoming/reel/` — ce que la passerelle envoie vraiment

**C'est le modèle sur lequel écrire les XPath.** Ces sept enveloppes ont été capturées sur un vrai Domibus 5.2.1, pendant le dernier passage du test de bout en bout Node, en interceptant les réponses du plugin WS. Elles sont bien formées, et elles seules disent la vérité sur les espaces de noms.

Elles précèdent le renommage de la partie et disent donc encore `blue_gw` : c'est ce que la passerelle a émis à l'instant de la capture, et le réécrire ferait mentir une observation. Aucun test n'y lit l'identité de la passerelle — ces enveloppes servent aux XPath et aux préfixes d'espaces de noms.

| Fichier | Contenu |
| --- | --- |
| `requete.xml` | `ExecuteQueryRequest` entrante, démarche `00` |
| `requete.demarcheInconnue.xml` | idem, démarche `T3` |
| `reponseAvecPieceJointe.xml` | `ExecuteQueryResponse` portant le PDF |
| `erreurObjetIntrouvable.xml` | `ExceptionResponse`, `EDM:ERR:0004` |
| `listeMessagesEnAttente.xml`, `listeMessagesEnAttente.vide.xml` | `listPendingMessagesResponse`, avec et sans message |
| `soumissionMessage.xml` | `submitResponse` |

> [!IMPORTANT]
> **Les préfixes d'espace de noms changent d'une réponse à l'autre** : le même espace de noms ebMS est `ns3:` dans une réponse et `ns5:` dans une autre, selon ce que le générateur de Domibus a produit. Un analyseur qui reconnaît `ns5:Action` fonctionne par accident et cassera au premier message qui arrive autrement. Les XPath doivent lier les **URI**, jamais les préfixes.
>
> À noter aussi : le `submitResponse` réel porte un `messageEntityID` que les enveloppes écrites à la main ignoraient.

## `incoming/` — ce que les tests fabriquaient

Produit par les constructeurs de `test/constructeurs/`. C'est un corpus de **non-régression** qui couvre des cas que la passerelle n'a pas produits ici — une requête amputée d'un slot, une erreur `EDM:ERR:0002` avec sa prévisualisation, un attribut `code` manquant. Ce n'est pas une référence de fidélité : ces enveloppes sont écrites à la main, non observées sur le fil.

| Fichier | Ce qu'il éprouve |
| --- | --- |
| `requete.xml` | Une `ExecuteQueryRequest` complète, démarche `00` |
| `requete.demarcheInconnue.xml` | Démarche `T3`, à laquelle la réponse est `EDM:ERR:0004` |
| `requete.sansProcedure.xml` | Le slot `Procedure` absent, qui vaut un `EDM:ERR:0003` nommant `R-EDM-REQ-S007` |
| `requete.sansRequeteur.xml` | Le slot `EvidenceRequester` absent, que `R-EDM-REQ-S012` refuse **sans réponse** : sans requêteur, il n'y a ni agent à nommer dans l'exception ni `finalRecipient` à adresser |
| `reponseAvecPieceJointe.xml` | Une `ExecuteQueryResponse` portant un justificatif |
| `reponseDifferee.xml` | Une `ExecuteQueryResponse` de statut `Unavailable` : elle annonce une date et **ne porte aucune charge PDF**, ce qu'aucune altération de `reponseAvecPieceJointe` ne sait produire |
| `erreurAutorisationRequise.xml` | `EDM:ERR:0002` avec son slot `PreviewLocation` et sa sévérité `PreviewRequired` |
| `erreurObjetIntrouvable.xml` | `EDM:ERR:0004` |
| `erreurSansCode.xml` | L'attribut `code` omis, que `R-EDM-ERR-C026` impose pourtant : la lecture doit s'en passer plutôt que buter dessus |

> [!NOTE]
> **Quatre de ces huit fichiers n'étaient pas du XML bien formé, et ont été réparés** au moment de porter les analyseurs. Trois défauts distincts, tous invisibles pour `fast-xml-parser` qui effaçait les préfixes avant de lire :
>
> - l'entête employait `ns5:` **et** `eb:` pour le même espace de noms ebMS, sans en déclarer aucun ;
> - le corps encodé employait `xsi:type` sans déclarer `xsi` ;
> - la déclaration `<?xml …?>` des requêtes était précédée d'un saut de ligne, ce qu'un analyseur strict refuse.
>
> La réparation ne change que les déclarations d'espaces de noms et cette ligne blanche : le contenu, lui, est celui que les constructeurs produisaient. Ces fichiers restent un corpus de non-régression, pas un modèle — c'est `incoming/reel/` qui tient ce rôle.

## `correspondent/` — ce qu'un correspondant envoie, pour la validation croisée

Écrits pour la [validation croisée](../../README.md#la-validation-croisée) de `make schematron`, une version par ligne (`v2.0/`, `v1.2/`) : rendus une fois par les constructeurs du dépôt depuis un script jetable, retouchés à la main là où un correspondant diffère de la France — l'agent intermédiaire retiré, l'adresse du requêteur allemand —, puis figés. Ils ne sont plus rendus par le code, qu'ils servent à juger : rendus par lui, ils en partageraient les défauts. Ce ne sont pas des captures ; leur seule garantie est que `scripts/validate_schematron.sh` les juge, seuls et contre leur entête, conformes aux règles d'un message de leur nature.

| Fichier | Ce qu'il porte |
| --- | --- |
| `requete.xml`, `requete.entete.xml` | La requête d'un requêteur allemand (`ER`, `AP_DE_01` → `AP_FR_01`) pour « FR - Test Evidence Type » en PDF, sans prévisualisation ni document associé, qui nomme un fournisseur français **autre** que celui de la configuration — un identifiant fictif sous le schéma `EAS:0002` : ce que la France y répond doit l'annoncer |
| `erreurPrevisualisationRequise.xml`, `.entete.xml` | L'exception `EDM:ERR:0002` de sévérité `PreviewRequired` qu'un fournisseur allemand renvoie au requêteur français des spécimens, sur la conversation et l'échange de ceux-ci, avec l'adresse de prévisualisation que reprend la seconde requête |

## `incoming/domibus/` — ce que la passerelle dit d'une remise qui échoue

`erreursRemise.refusDistant.xml` est capturée sur le serveur d'acceptation. Les autres sont écrites à la main le 2026-10-05, d'après le schéma du plugin WS de Domibus au tag [`5.2-JEE10`](https://code.europa.eu/edelivery/domibus/-/tree/5.2-JEE10) — `BackendService.xsd` pour la notification, `WebServicePlugin.wsdl` et `webservicePlugin-body.xsd` pour la réponse —, la pile locale bouclant sur une seule passerelle, qui remet toujours, et ne produisant ni `WAITING_FOR_RETRY` ni `SEND_FAILURE`. Elles valent ce que vaut le schéma, et pas davantage : le jour où une passerelle réelle en émet, la capture remplace l'enveloppe écrite.

| Fichier | Contenu |
| --- | --- |
| `changementStatut.xml` | `messageStatusChange` en `WAITING_FOR_RETRY`, dans l'espace de noms `eu.domibus` que déclare `BackendService.xsd` |
| `erreursRemise.xml` | `getMessageErrorsResponse` portant deux tentatives, la dernière en tête — le schéma ne promet aucun ordre : `EBMS_0005` puis `EBMS_0003` « *No matching party found* », le code sous la forme de l'énumération du plugin, un souligné là où la norme ebMS écrit un deux-points. Toutes deux sous le rôle `SENDING` : l'`EBMS_0003` comme Domibus consigne un refus que le point d'accès distant renvoie dans un signal plutôt que dans une faute SOAP (levé par `ResponseHandler#getResponseStatus`, consigné par `ReliabilityChecker#handleEbms3Exception`), l'`EBMS_0005` comme la passerelle consigne son propre échec à joindre le distant |
| `erreursRemise.vide.xml` | la même réponse, sans aucune erreur consignée |
| `erreursRemise.refusDistant.xml` | Capturée telle quelle le 2026-10-06 sur le serveur d'acceptation : la réponse de `getMessageErrors` pour la requête `c2e490e0-9591-47dd-9e16-be9c8ea59daa@oots.eu`, que le point d'accès lituanien refuse dans une faute SOAP à chacune des cinq tentatives. Chaque tentative laisse deux entrées, qui portent ici le même horodatage à la seconde : `EBMS_0003` « *Sender party could not be found…* » sous le rôle `RECEIVING`, le `eb:Error` reçu que `FaultOutHandler#handleFault` consigne ; puis `EBMS_0005` « *Error dispatching message to …* » sous `SENDING`, que `MSHDispatcher#dispatch` lève et que `ReliabilityChecker#handleEbms3Exception` consigne. Les deux horodatages viennent de deux horloges, celle du signal distant et celle de la passerelle : ils ne départagent pas les rôles |
| `erreursRemise.connexion.xml` | la réponse d'`erreursRemise.xml`, portant une seule tentative en `EBMS_0005` « *Connection refused* », rôle `SENDING` |
| `statutAcquitte.xml`, `statutAcquitteAvecAvertissement.xml`, `statutEchec.xml`, `statutInconnu.xml`, `statutEnFile.xml` | `getStatusResponse` en `ACKNOWLEDGED`, `ACKNOWLEDGED_WITH_WARNING`, `SEND_FAILURE`, `NOT_FOUND` et `SEND_ENQUEUED` : un statut nu, élément de type `messageStatus` de `webservicePlugin-body.xsd`. Écrites à la main elles aussi — `ACKNOWLEDGED` compris |
| `soumissionRefusee.xml` | **capturée** le 2026-10-06 sur la pile locale (`5.2-JEE10`), en soumettant le message de test vers une partie que le PMode ne déclare pas : la faute SOAP 1.2 du plugin, dont le `FaultDetail` porte `EBMS:0003` — déjà sous la forme de la norme, `WebServiceImpl.generateFaultDetail` écrivant `getErrorCodeName()` — et « *ValueInconsistent detail: Receiver party could not be found…* ». L'adresse mémoire que Domibus imprime dans le message (`PartyId@…`) est celle du jour |
| `parties.json` | ce que `GET /ext/party` rend, écrit d'après `PartyDTO` : douze parties, plus que les dix d'une page par défaut — `AP_FR_01`, `AP_EL_01`, la plateforme `ec_support_acc` sous `…:unregistered:oots` et `AP_NL_01`, dont l'identifiant `00000001805544434000` est sous un schéma `EAS` et diffère donc du nom, comme dans le PMode du Technical Support Dashboard. La pile locale n'en déclare qu'une |
| `truststore_entries.json` | ce que `GET /ext/truststore/entries` rend, écrit d'après `TrustStoreDTO` de Domibus `5.2-JEE10` : `ap_fr_01`, de sujet `CN=AP_FR_01` comme le certificat de `scripts/generate_certificates.sh` ; `ap_el_01`, dont le sujet dit `C=FR` quand son schéma dit la Grèce ; `ec_support_acc`, plateforme de la Commission dont le sujet dit `C=BE`, comme le truststore du serveur d'acceptation relevé le 2026-10-13 ([OOTS-262](https://linear.app/pole-api/issue/OOTS-262)) ; `ap_nl_01`, dont le `C=NL` donne son pays à la partie `AP_NL_01`, déclarée sous un schéma `EAS`. Les alias sont en minuscules, comme la passerelle les range |

## `common_services/` — ce que les annuaires centraux répondent vraiment

Des réponses capturées sur l'**environnement d'acceptation** des Common Services, qui est public — de l'instance de la Commission et de l'instance italienne —, et trois de l'instance de **production** — deux de l'instance italienne, une de celle de la Commission —, chacune accompagnée d'un fichier `.headers` portant ses deux en-têtes de signature (`digest` et `oots-response-sig`), et une liste de codes que l'une d'elles adresse. Elles font foi au même titre qu'`incoming/reel/` : c'est sur elles que se lisent la forme réelle des réponses RegRep des annuaires et le mécanisme de signature du chapitre 3.6.2.

| Fichier | Contenu |
| --- | --- |
| `eb_requirements_fr` | Evidence Broker, exigences de la démarche `00` pour la France, telles qu'elles étaient à la capture : **une** seule |
| `eb_requirements_deux_fr` | la même requête, recapturée depuis : la démarche en porte désormais **deux**, `ffffffff-…` puis `00000000-…`. C'est le cas conjonctif du [3.2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932958), et la seule fixture qui le donne |
| `eb_requirements_t1_fr` | Evidence Broker, exigences de la démarche `T1` pour la France — celle de la démarche de démonstration. Deux exigences, et **deux** déclarations `sdg:ReferenceFramework` de la France sous deux intitulés différents : c'est la seule capture qui porte un titre national, dont l'accueil de la démonstration fait le sien |
| `eb_requirements_catalogue` | la même requête **sans aucun paramètre**, tous facultatifs : le catalogue entier, 53 exigences et 687 déclarations de démarche sur 27 pays. C'est ce que lit `Directories::Catalogue` |
| `eb_requirements_vides` | la même requête pour `T3`, à laquelle la France ne répond rien : `EB:ERR:0001` |
| `eb_evidence_types_fr`, `eb_evidence_types_fi` | Evidence Broker, types de justificatif satisfaisant l'exigence de test, pour la France et pour la Finlande |
| `eb_evidence_types_deux_fr` | les types que `ffffffff-…`, celle des deux exigences ci-dessus qui publie encore, rend pour la France. Sa jumelle `00000000-…` ne rend plus rien : son refus est `eb_requirements_vides`, le même `EB:ERR:0001` |
| `eb_evidence_types_at` | Evidence Broker, types de justificatif satisfaisant l'exigence de test `00000000-…` pour l'Autriche, capturés le 2026-10-13 : **deux** `sdg:EvidenceTypeList` d'un type chacune, « *Test Evidence Austria (AT)* » (`cb10c17a-…`) puis « *Austrian Test Evidence Type without Reauthentication* » (`198ab7cc-…`), dans cet ordre à la capture — l'acceptation les a rendus dans l'ordre inverse le même jour. C'est la seule capture où un pays offre un choix de type |
| `dsd_data_services_at_cb10c17a`, `dsd_data_services_at_198ab7cc` | Data Service Directory, le service autrichien de chacun des deux types ci-dessus, capturés le même jour : même fournisseur, « *Test Evidence Provider Austria (AT)* », publié sous `AuthenticationLevelOfAssurance` `High` pour le premier et `Low` pour le second, et un point d'accès qui n'annonce que `oots-edm:v1.0` et `oots-edm:v1.2` |
| `dsd_data_services_fr_1e4a95b7` | Data Service Directory, le service français du statut étudiant (« *FR - Student status (MESRI)* », `1e4a95b7-…`), capturé le 2026-11-16 pour `evidence-type-classification=https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/FR/4daaf228-43fd-43fc-9148-a416c9a22464` et `country-code=FR` : deux `sdg:DistributedAs` sans `sdg:ConformsTo`, `application/json` **puis** `application/pdf`, à l'inverse de l'ordre saisi ([constat](../../docs/configurer_les_annuaires_via_l_interface.md)). C'est la capture sur laquelle se prouve que la France demande le PDF où qu'il soit |
| `dsd_data_services_fi` | Data Service Directory, le service finlandais qui déclare `oots-edm:v2.0` |
| `dsd_aucun_service_fr` | la même requête pour la France, qui n'a aucun service inscrit : `DSD:ERR:0001` |
| `eb_evidence_types_el` | Evidence Broker, types de justificatif satisfaisant l'exigence de test `00000000-…` pour la Grèce, capturés le 2026-10-14 : deux types, `8b3b6a31-…`, « *Projectathon test evidence* », et `8b0aeabd-…`, « *Simple test evidence* », en **trois** `sdg:EvidenceTypeList` — une par type, puis « *Compound test evidence* » qui réunit les deux sous son `sdg:Name`. C'est la seule capture d'une combinaison de plusieurs types ([3.2.2 §2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932944)) |
| `dsd_classification_requise_el_8b3b6a31` | Data Service Directory, le même jour, pour ce type en Grèce : `DSD:ERR:0005`, la seule capture d'une question posée à l'usager — un concept `1254f10f-…` de type `codelist`, « *Projectathon test case* », dont la `sdg:ValueExpression` adresse la liste ci-dessous |
| `dsd_data_services_el_8b3b6a31_tc03` | la même requête augmentée de `1254f10f-406e-4f28-b1ba-d107b93fa264=TC03` ([3.1.4 §4.4.3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)) : un service, `AP_EL_02`, dont le `sdg:DataServiceEvidenceType` porte la classification et la valeur `TC03` |
| `dsd_data_services_el_8b0aeabd` | Data Service Directory, le même jour, pour « *Simple test evidence* » en Grèce : un service, `AP_EL_02`, de « *Ministry of Digital Governance* », sans question — l'autre type de « *Compound test evidence* » |
| `eb_refus_version_it`, `dsd_refus_version_it` | l'Evidence Broker et le Data Service Directory **italiens** d'acceptation (`pre.servizisdg.gov.it`, que désignent `it.eb.v1.cs.acc.*` et `it.dsd.v1.cs.acc.*`), capturés le 2026-11-30 sous `Accept-Version: oots-cs:v2.0` : un `400` dont le corps est un refus RegRep, `EB:ERR:0003` et `DSD:ERR:0003`, « *TDD2.0 version is not currently supported* », sans slot `SpecificationIdentifier`, en `application/xml`. Signés en `EdDSA` (Ed25519, sans `crv`), digest `SHA-512=`, par le certificat auto-signé de `config/certificats/services_communs_it_acc.pem` |
| `eb_evidence_types_it_v12` | l'Evidence Broker italien d'acceptation, capturé le 2026-11-30 sous `Accept-Version: oots-cs:v1.2`, pour l'exigence de test `00000000-…` et `country-code=IT` : un `200` dont le slot `SpecificationIdentifier` vaut `oots-cs:v1.2`, une seule `sdg:EvidenceTypeList` **sans** `sdg:Jurisdiction` ni `sdg:MatchType`, et son unique type, `IT/e048a958-…` (« *Certificate of citizenship of parent* »), qui porte la juridiction `IT` à la forme 1.2. Signé comme les refus ci-dessus |
| `dsd_data_services_it_v12` | le Data Service Directory italien, le même jour sous `oots-cs:v1.2`, pour ce type et `country-code=IT` : un service, fournisseur `agid` (« *Agenzia per L'Italia Digitale* ») dont l'adresse porte un `sdg:AdminUnitLevel2`, point d'accès `apsdgit` qui annonce `oots-edm:v1.0` et `oots-edm:v1.2`, huit `sdg:DistributedAs` sans `sdg:Language` |
| `dsd_parametres_v12_it` | le même Data Service Directory sous `oots-cs:v1.2`, sans paramètre obligatoire : un `400`, `DSD:ERR:0003` « *Bad Query Parameters.* », slot `oots-cs:v1.2`. C'est le refus que la requête reposée reçoit quand le premier `ERR:0003` disait autre chose que la version |
| `dsd_aucun_service_it_v12` | le même sous `oots-cs:v1.2`, pour un type que l'Italie ne publie pas : un `200`, `DSD:ERR:0001`, slot `oots-cs:v1.2` |
| `eb_aucun_type_it_v12` | l'Evidence Broker italien sous `oots-cs:v1.2`, pour une exigence sur laquelle il ne publie rien : un `200`, `EB:ERR:0001`, slot `oots-cs:v1.2` |
| `eb_requirements_it_v12` | l'Evidence Broker italien d'acceptation, capturé le 2026-12-01 sous `oots-cs:v1.2`, requête « exigences » avec `country-code=IT` : 62 exigences sous 60 identifiants et 59 UUID, 93 déclarations toutes italiennes sur onze codes de démarche. Toutes les exigences sont écrites sous l'hôte de production du Semantic Repository, sauf l'exigence de test `00000000-…`, rendue trois fois sous l'hôte d'acceptation et une fois sous celui de production ; c'est la seule que l'instance de la Commission (`eb_requirements_catalogue`) publie aussi |
| `eb_evidence_types_it_prod_v12` | le même jour, la requête « types » pour l'exigence de test sous l'hôte de **production** et `country-code=IT` : un type, `f569b1dc-…`, autre que celui que rend l'identifiant d'acceptation (`eb_evidence_types_it_v12`) |
| `eb_evidence_types_it_005a80c1_v12` | le même jour, la requête « types » pour `005a80c1-…` (« *Proof of birth of child* »), une exigence que seule l'instance italienne publie, et `country-code=IT` : un type, `d161d464-…` |
| `eb_refus_version_it_prod` | l'Evidence Broker italien de **production** (`servizisdg.gov.it`, que désigne `it.eb.v1.cs.prod.*`), capturé le 2026-12-01 sous `Accept-Version: oots-cs:v2.0`, requête « exigences » avec `country-code=IT` : un `400`, `EB:ERR:0003`, « *TDD2.0 version is not currently supported* ». Signé en `EdDSA`, digest `SHA-512=`, par le certificat auto-signé de `config/certificats/services_communs_it_prod.pem` |
| `eb_requirements_it_prod_v12` | la même requête le même jour sous `oots-cs:v1.2` : un `200`, 59 exigences et 90 déclarations italiennes, signé par le même certificat. Les specs de la copie des annuaires de production ne la rejouent pas — elles construisent dans `spec/support/directory_snapshots.rb` une réponse italienne de deux exigences — ; elle prouve la signature de production. Aucune réponse du Data Service Directory italien de production n'est capturée : les specs rejouent sous une signature doublée celle d'acceptation, `dsd_data_services_it_v12` |
| `eb_requirements_t3_ro_prod` | l'Evidence Broker de **production** de la Commission (`query.cs.oots.tech.ec.europa.eu`), capturé le 2026-12-04 sous `oots-cs:v2.0`, exigences de la démarche `T3` pour la Roumanie : une exigence. Signé en `ES256` par `C=BE, OU=OOTS, O=European Commission, CN=EC-OOTS-CS`, émis par `CommisSign - 2` sous la racine de `config/certificats/services_communs_prod.pem` |
| `liste_classification_el_projectathon.gc` | la liste de codes à l'adresse de cette `sdg:ValueExpression`, servie en `text/plain` et non signée : huit codes, aucun déprécié, colonnes `code`, `name-Value`, `deprecated` et `name-EL`, que ses valeurs désignent par leur `Id` (`uuid_…`) et non par leur `ShortName` |

> [!IMPORTANT]
> **Recapturer, jamais retoucher.** Ce que l'acceptation répond bouge — `eb_requirements_fr` et `eb_requirements_deux_fr` sont la même requête à deux dates —, et une capture fraîche apporte sa propre signature. En éditer une, en revanche, la casse.

> [!IMPORTANT]
> **Ne pas retoucher ces fichiers.** Leur signature couvre les octets du corps : changer un caractère la casse, et `spec/clients/common_services_signature_spec.rb` — qui vérifie la vraie signature de la Commission — vire au rouge. Un cas de figure qui demande un corps différent se fabrique dans la spec, à partir de la fixture, jamais en éditant la fixture.

> [!NOTE]
> Le test de bout en bout n'emploie pas ces captures : il interroge les annuaires en direct. Les deux suites vérifient donc la même chaîne de confiance, sur des réponses obtenues autrement — figées ici, fraîches là-bas. Voir [test_e2e.md](../../docs/test_e2e.md#les-annuaires-centraux-sont-les-vrais).
