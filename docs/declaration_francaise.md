# La déclaration française et sa soumission par le LCM

Ce que la France publie à l'Evidence Broker et au Data Service Directory, lu de ces annuaires, qui en sont la seule source : l'application n'en garde aucune copie ; et le `lcm:SubmitObjectsRequest` combiné qu'on produit de cette lecture, pour le [valider](#la-validation-du-message) ou le [soumettre](#la-soumission). Les mots *LCM*, *déclaration de démarche*, *combinaison* et *déclaration française* sont définis dans le [glossaire](glossaire.md).

> [!IMPORTANT]
> Une soumission **remplace tout** ce que la France a publié : « *A submission contains a complete, internally consistent set of data. It is not possible to incrementally submit objects using a series of submissions* » ([3.6.3 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). Ce que la soumission ne porte pas disparaît des annuaires au premier succès : voir [la soumission](#la-soumission).

## Ce que la lecture rend

`Directories::FrenchDeclaration` lit ce que les instances de la France de l'Evidence Broker et du Data Service Directory publient pour `FR`, dans l'environnement du déploiement, et le rend en une `Declaration` : une collection par sorte d'objet que porte une soumission combinée ([3.2.5 §5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946) pour l'Evidence Broker, [3.1.6 §6.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932940) pour le Data Service Directory) :

| Objet | Ce qui le nomme | Ce qu'il porte, et ses liens |
| --- | --- | --- |
| Déclaration de démarche — `ReferenceFramework` | son UUID | intitulés et descriptions par langue, code de démarche, juridiction ; les exigences sur lesquelles elle repose |
| Exigence — `Requirement` | son adresse au Semantic Repository | noms et descriptions par langue |
| Combinaison — `EvidenceTypeList` | son UUID | noms, `MatchType` et sa description, juridiction ; son exigence et ses types |
| Type de justificatif — `EvidenceType` | sa classification | intitulés, descriptions, distributions structurées (format et modèle de données) |
| Service de données — `DataServiceEvidenceType` | son UUID | intitulés, descriptions, distributions (format, langues, modèle de données), niveau de garantie, notes ; son type, son fournisseur, son point d'accès |
| Fournisseur — `EvidenceProvider` | son identifiant et son `schemeID` | noms, adresse, juridiction |
| Point d'accès — `AccessService` | son identifiant et son `schemeID` | noms, versions de l'EDM parlées |

L'Evidence Broker ne se questionne pas par pays fournisseur : la lecture balaie donc le catalogue des exigences une à une, puis demande au Data Service Directory les services de chaque type français. Elle passe **outre le cache** des réponses (`CommonServicesQuery::CACHE_DURATION`) : une soumission bâtie sur des réponses vieilles d'une heure retirerait à l'aveugle ce qui a été publié depuis. `EB:ERR:0001` et `DSD:ERR:0001` disent « rien de publié ici » ; tout autre refus, et toute panne, arrête la commande en nommant l'annuaire et la question, plutôt que de rendre une lecture crue vide qui ferait tout retirer.

Les objets sont liés entre eux, et appariés d'une lecture à l'autre, par ce qui les nomme dans les annuaires. Les réponses donnent bien un `id` à chaque objet ([3.2.4 §4.2.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932939), [3.1.4 §4.3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)), mais les TDD ne promettent rien de sa stabilité d'une requête à l'autre. Le message, lui, tire à chaque construction un `urn:uuid:` neuf par objet, que ses associations nomment ([3.6.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943), `R-LCM-SUB-S059`).

La lecture n'invente rien. Ce que la soumission exige et que les annuaires ne publient pas est **nommé**, objet, élément et règle — un service de données sans `sdg:DistributedAs` (`R-LCM-SUB-S100`), une distribution structurée sans modèle de données (`R-EB-SUB-C049` ; `R-DSD-SUB_RF-C038`, `C040`, sauf si le service délivre aussi un PDF ou une image), un modèle qu'un service publie et que son type ne porte pas, ou pas dans le même format (`R-LCM-SUB-S102`, `S103`), une déclaration de démarche sans code ou sans juridiction (`R-LCM-SUB-S069`, `S070`). Ce qui est facultatif, comme le niveau de garantie, reste absent sans être signalé.

> [!WARNING]
> Ce que publie un annuaire et qu'une soumission ne saurait reprendre fait **échouer** la lecture en le nommant, plutôt que de se perdre — une soumission qui l'omettrait le retirerait des annuaires : les classifications de fournisseur (`sdg:EvidenceProviderClassification`), les juridictions additionnelles, une description de fournisseur, plusieurs points d'accès pour un service, deux intitulés d'une même langue, un objet sans identifiant, le même objet publié différemment par deux réponses. La France n'en publie aucun ; le jour où elle le fera, la lecture et le message apprendront à le porter.

> [!WARNING]
> Ce que la France publierait hors du chemin des questions **n'est pas lu**, et une soumission le retirerait : un type de justificatif hors de toute combinaison française (l'Evidence Broker ne rend un type que dans une combinaison), un service de données pour un tel type (le Data Service Directory ne se questionne que par type, et seules les combinaisons disent quels types demander), un fournisseur ou un point d'accès sans service de données (le Data Service Directory ne les rend qu'à travers un service). Ce sont les états intermédiaires de la saisie à la main que décrit [configurer_les_annuaires_via_l_interface.md](configurer_les_annuaires_via_l_interface.md) : soumettre à mi-chemin efface ce qui n'est pas encore relié.

## La validation du message

```sh
docker compose exec web bin/rails "declaration:submission[tmp/soumission.xml]"
```

La commande [lit les annuaires](#ce-que-la-lecture-rend) et écrit le `lcm:SubmitObjectsRequest` combiné de ce qu'ils publient pour `FR`, rendu comme `declaration:submit` le rend ([3.6.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943) : « *Combined: DSD + EB + Codelist (optional)* »), sans schéma de classification, dans l'ordre de l'[exemple combiné](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/xml/LCM/Complete%20XML%20Examples/3.6%20-%20Common%20Services%20API%20Specification/3.5%20The%20RegRep%20LCM%20Submit%20Objects.xml) de la Commission. Elle écrit le fichier même incomplet, puis liste ce qui lui manque ; elle n'écrit rien quand un annuaire refuse autrement que par « rien de publié » ou ne répond pas, et nomme l'annuaire et son motif. Le fichier se soumet à la main au [validateur en ligne](testing_services.md), sur le type LCM.

`make schematron` juge, sur la ligne `2.0.1` seule, un spécimen rendu par le même code d'après une déclaration écrite à la main (`Oots::DeclarationSpecimen`) : `combinedSubmission` doit passer `LCM-SUB-S`, `EB-SUB-C` et `DSD-SUB_RF-C` sans `FATAL` — trois des cinq jeux de la variante combinée de [3.6.3 §3.7.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943) —, et `submissionMissingRequirement`, le même privé de l'exigence que seule une combinaison vise, doit être refusé par `R-LCM-SUB-S042`, `S073` et `S078`, et par elles seules.

## La soumission

```sh
docker compose exec web bin/rails declaration:submit
```

La commande [lit ce que les annuaires publient](#ce-que-la-lecture-rend) pour `FR`, sans le cache ; elle en fait le `lcm:SubmitObjectsRequest` combiné et l'envoie par la passerelle à l'interface LCM des Common Services, sous le service `LifecycleManager` et l'action `SubmitObjectsRequest` ([3.6.3 §3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). Rien ne part quand un annuaire refuse autrement que par « rien de publié » ou ne répond pas — la commande nomme l'annuaire et son motif —, quand la soumission manque de ce que les TDD exigent — elle nomme chaque manque, objet, élément et règle —, ni quand une soumission précédente attend encore sa réponse.

Elle attend ensuite la réponse, que le worker range à son arrivée — il doit donc tourner — et la rend :

- **succès** — un `rs:RegistryResponse` en `Success` sous l'action `SubmitObjectsResponse` ([§3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)) ; la commande relit alors les annuaires et dit si ce qu'ils publient est ce qui a été soumis, ou nomme chaque objet qui diffère, apparié par ce qui le nomme ;
- **échec** — un `rs:RegistryResponse` en `Failure` sous `ExceptionResponse` ([§3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)), chaque exception avec son type, son code, son message et son `detail` ; un type `AuthorizationException` dit que l'expéditeur n'est pas une partie autorisée ([§3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)) : l'enregistrement du nœud LCM français est le premier constat à refaire ;
- **illisible** — toute autre réponse sous `LifecycleManager`, rendue telle que reçue ; un succès ne se déduit jamais ;
- **non attribuée** — une réponse qui ne nomme aucune soumission (un échec sans `requestId`, ce que `R-LCM-ERR-003` permet sous `LCM:ERR:0003`, ou un corps illisible) clôt la seule soumission ouverte, rendue alors en échec ou illisible ; quand il y en a plusieurs, ou aucune, elle est gardée et la commande la rend aussitôt ; une réponse qui nomme un `requestId` inconnu est gardée, et la commande ne la rend qu'au terme ;
- **sans réponse** — au terme réglé, une autre soumission peut partir ; une réponse plus tardive clôt quand même la sienne ;
- **non partie** — la passerelle a refusé l'envoi par un fault ou une erreur 4xx, ou n'a pas pu être jointe, et la commande rend ce qu'elle a dit ; une autre erreur, un délai dépassé par exemple, ne prouve pas que rien n'est parti : la soumission reste alors en attente de sa réponse, jusqu'à son terme.

L'application garde de chaque soumission son instant, l'en-tête et le message envoyés, son état et la réponse reçue (`LcmSubmission`, `LcmResponse`), et rien d'autre de ce que la France publie. Ni la soumission ni sa réponse ne s'écrivent au [journal des échanges](journal_des_echanges.md) : ce ne sont pas des échanges de justificatifs.

Ce que le déploiement règle, dans `.env.oots` :

| Variable | Ce qu'elle porte |
| --- | --- |
| `LCM_PARTY` | la partie LCM des Common Services telle que le PMode chargé l'écrit, `eb:To` et `finalRecipient` sous le type `urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots` ; le texte la dit « `CS-LCM-AP` », et l'UAT et l'acceptation ont chacune la leur : changer de destination, c'est changer cette valeur |
| `LCM_AUTHORITY_ID`, `LCM_AUTHORITY_ID_SCHEME` | l'autorité compétente française, `originalSender` de la soumission ; le type est `urn:cef.eu:names:identifier:EAS:` suivi d'un code EAS, ou `urn:oasis:names:tc:ebcore:partyid-type:unregistered:` suivi d'un code pays |

Les quatre restent hors de ce que le démarrage vérifie, pour ne pas les imposer à un déploiement qui ne publie pas : la commande et le formulaire de la console les lisent à l'envoi, et nomment celle qui manque ; le terme se relit aussi à l'affichage d'une soumission partie, sur la page d'attente et sur la liste des exigences.

## La publication depuis la console

Un administrateur ajoute un justificatif français à une exigence pour laquelle la France ne déclare pas `NoMatch` — en alternative à ce qu'elle publie déjà, s'il y a lieu —, ou modifie un justificatif publié sous un seul service de données, depuis la [liste des exigences](espace_administration.md) de la console ; il ajoute ou modifie une déclaration de démarche française depuis la liste des démarches. Enregistrer ouvre une publication et répond aussitôt ; une tâche de fond (`PublishRevisionJob`) suit ensuite les mêmes étapes que la commande : elle relit les annuaires sans le cache, applique ce seul changement (`Declaration::Revision` pour un justificatif, `Declaration::ProcedureRevision` pour une démarche), soumet l'ensemble ([3.6.3 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)) et oppose les mêmes refus avant tout envoi, qu'elle enregistre comme l'issue de la publication. Le terme d'une heure (`LcmSubmission::RESPONSE_TIMEOUT`) se compte depuis l'enregistrement, et une seule publication — de la console ou de la commande — est en cours à la fois. Un justificatif ajouté naît sous une classification `…/evidencetypeclassifications/FR/<uuid>` au Semantic Repository de l'environnement (`R-EB-SUB-C001`), avec un service de données lié au seul fournisseur et au seul point d'accès que la France publie, et une combinaison de ce seul type, à son nom anglais, pour l'exigence, à côté de celles que la France y publie déjà ; les formats saisis sont des distributions du service, jamais du type ([3.1.6 §6.5.2.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932940)). Un justificatif modifié garde sa classification et l'identifiant de son service ; noms et descriptions s'écrivent à l'identique sur le type et son service ([3.2.5 §5.2.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946)). Une démarche ajoutée reçoit un UUID neuf (`R-EB-SUB-C015`), de juridiction `FR`, avec le code et les intitulés saisis ; modifiée, elle garde son identifiant, ses descriptions et ses intitulés d'une autre langue que l'anglais et le français. Chaque exigence cochée lui est liée par une association `DerivesFromReferenceFramework` ([3.2.5 §5.3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946)) et figure dans le message telle que l'Evidence Broker la publie ; une exigence décochée en sort quand plus aucune démarche ni combinaison française ne la nomme.

> [!IMPORTANT]
> Deux paris ne se tranchent qu'au serveur d'acceptation : que le LCM crée un type que le Semantic Repository ne connaît pas encore, le [3.3.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932942) ne promettant sa synchronisation que pour l'outil de la Commission ; et qu'il accepte d'un État membre une exigence du catalogue sur laquelle aucune démarche française ne repose. Un refus s'affiche au formulaire, et l'annuaire reste intact.

> [!IMPORTANT]
> Les premiers envois partent vers l'**acceptation**, et non vers l'UAT du LCM que la [procédure d'accès](https://ec.europa.eu/digital-building-blocks/sites/download/attachments/665092474/OOTS_LCM_%20Interface_submission_procedure.pdf?api=v2) de la Commission demande d'abord : le PMode chargé ne nomme aucune partie LCM de l'UAT. Leur seule garde est la **preuve à blanc** : lancer `bin/rails declaration:submit` sur le serveur d'acceptation pour resoumettre tel quel ce que la France y publie, et constater à la relecture des annuaires que rien n'a changé. Avant, deux constats : le nœud LCM français existe dans le *User Management Tool* des Common Services ; la partie LCM que le PMode chargé nomme, et son identifiant dans `LCM_PARTY`.

> [!WARNING]
> Ce que les annuaires ne rendent pas aux questions de la lecture — les objets hors du chemin des questions, voir [ce que la lecture rend](#ce-que-la-lecture-rend) — n'est pas resoumis, et **disparaît** des annuaires au premier succès.
