# La déclaration française et sa soumission par le LCM

Ce que la France publie à l'Evidence Broker et au Data Service Directory est lu dans ces annuaires, seule source : l'application n'en garde pas de copie. Ce document décrit aussi le `lcm:SubmitObjectsRequest` combiné produit à partir de cette lecture, que l'on peut [valider](#la-validation-du-message) ou [soumettre](#la-soumission). Les mots *LCM*, *déclaration de démarche*, *combinaison* et *déclaration française* sont définis dans le [glossaire](glossaire.md).

> [!IMPORTANT]
> Une soumission remplace tout ce que la France a publié : « *A submission contains a complete, internally consistent set of data. It is not possible to incrementally submit objects using a series of submissions* » ([3.6.3 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). Ce qu'elle ne contient pas disparaît des annuaires au premier succès : voir [la soumission](#la-soumission).

## Ce que la lecture rend

`Directories::FrenchDeclaration` lit ce que les instances de la France de l'Evidence Broker et du Data Service Directory publient pour `FR`, dans l'environnement du déploiement, et le retourne sous forme de `Declaration`. Celle-ci a une collection par sorte d'objet d'une soumission combinée ([3.2.5 §5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946) pour l'Evidence Broker, [3.1.6 §6.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932940) pour le Data Service Directory) :

| Objet | Ce qui le nomme | Ce qu'il contient, et ses liens |
| --- | --- | --- |
| Déclaration de démarche — `ReferenceFramework` | son UUID | intitulés et descriptions par langue, code de démarche, juridiction ; les exigences sur lesquelles elle repose |
| Exigence — `Requirement` | son adresse au Semantic Repository | noms et descriptions par langue |
| Combinaison — `EvidenceTypeList` | son UUID | noms, `MatchType` et sa description, juridiction ; son exigence et ses types |
| Type de justificatif — `EvidenceType` | sa classification | intitulés, descriptions, distributions structurées (format et modèle de données) |
| Service de données — `DataServiceEvidenceType` | son UUID | intitulés, descriptions, distributions (format, langues, modèle de données), niveau de garantie, notes ; son type, son fournisseur, son point d'accès |
| Fournisseur — `EvidenceProvider` | son identifiant et son `schemeID` | noms, adresse, juridiction |
| Point d'accès — `AccessService` | son identifiant et son `schemeID` | noms, versions de l'EDM parlées |

On ne peut pas interroger l'Evidence Broker par pays fournisseur : la lecture parcourt donc le catalogue des exigences une à une, puis demande au Data Service Directory les services de chaque type français. Elle ignore le cache des réponses (`CommonServicesQuery::CACHE_DURATION`), car une soumission construite sur des réponses vieilles d'une heure supprimerait par erreur ce qui a été publié depuis.

`EB:ERR:0001` et `DSD:ERR:0001` veulent dire « rien de publié ici ». Pour tout autre refus, et pour toute panne, la commande s'arrête en nommant l'annuaire et la question, au lieu de rendre une lecture vide qui ferait tout supprimer.

Les objets sont liés entre eux, et appariés d'une lecture à l'autre, par ce qui les nomme dans les annuaires. Les réponses donnent un `id` à chaque objet ([3.2.4 §4.2.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932939), [3.1.4 §4.3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)), mais les TDD ne promettent pas qu'il reste le même d'une requête à l'autre. Le message, lui, génère à chaque construction un `urn:uuid:` neuf par objet, que ses associations reprennent ([3.6.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943), `R-LCM-SUB-S059`).

La lecture n'ajoute rien. Quand la soumission exige ce que les annuaires ne publient pas, la lecture le signale en nommant l'objet, l'élément et la règle :

- un service de données sans `sdg:DistributedAs` (`R-LCM-SUB-S100`) ;
- une distribution structurée sans modèle de données (`R-EB-SUB-C049` ; `R-DSD-SUB_RF-C038`, `C040`, sauf si le service délivre aussi un PDF ou une image) ;
- un modèle qu'un service publie et qui manque à son type, ou qui n'y est pas dans le même format (`R-LCM-SUB-S102`, `S103`) ;
- une déclaration de démarche sans code ou sans juridiction (`R-LCM-SUB-S069`, `S070`).

Ce qui est facultatif, comme le niveau de garantie, reste absent sans être signalé.

> [!WARNING]
> Si un annuaire publie quelque chose qu'une soumission ne peut pas reprendre, la lecture échoue en le nommant, sinon la soumission le supprimerait des annuaires. C'est le cas des classifications de fournisseur (`sdg:EvidenceProviderClassification`), des juridictions additionnelles, d'une description de fournisseur, de plusieurs points d'accès pour un service, de deux intitulés dans la même langue, d'un objet sans identifiant, et du même objet publié différemment par deux réponses. La France n'en publie aucun ; le jour où elle le fera, il faudra adapter la lecture et le message.

> [!WARNING]
> Ce que la France publierait en dehors des questions de la lecture n'est pas lu, et une soumission le supprimerait :
>
> - un type de justificatif qui n'appartient à aucune combinaison française (l'Evidence Broker ne rend un type que dans une combinaison) ;
> - un service de données pour un tel type (on n'interroge le Data Service Directory que par type, et seules les combinaisons disent quels types demander) ;
> - un fournisseur ou un point d'accès sans service de données (le Data Service Directory ne les rend qu'à travers un service).
>
> Ce sont les états intermédiaires de la saisie à la main que décrit [configurer_les_annuaires_via_l_interface.md](configurer_les_annuaires_via_l_interface.md) : soumettre au milieu de cette saisie efface ce qui n'est pas encore relié.

## La validation du message

```sh
docker compose exec web bin/rails "declaration:submission[tmp/soumission.xml]"
```

La commande [lit les annuaires](#ce-que-la-lecture-rend) et écrit le `lcm:SubmitObjectsRequest` combiné de ce qu'ils publient pour `FR`. Le message est le même que celui que `declaration:submit` envoie ([3.6.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943) : « *Combined: DSD + EB + Codelist (optional)* »), sans schéma de classification, dans l'ordre de l'[exemple combiné](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/xml/LCM/Complete%20XML%20Examples/3.6%20-%20Common%20Services%20API%20Specification/3.5%20The%20RegRep%20LCM%20Submit%20Objects.xml) de la Commission.

La commande écrit le fichier même s'il est incomplet, puis liste ce qui manque. Elle n'écrit rien si un annuaire refuse autrement que par « rien de publié » ou ne répond pas, et nomme alors l'annuaire et le motif. Soumettez ensuite le fichier à la main au [validateur en ligne](testing_services.md), sur le type LCM.

`make schematron` vérifie, sur la ligne `2.0.1` seule, un spécimen produit par le même code à partir d'une déclaration écrite à la main (`Oots::DeclarationSpecimen`). Deux fichiers en sortent :

- `combinedSubmission` doit passer `LCM-SUB-S`, `EB-SUB-C` et `DSD-SUB_RF-C` sans `FATAL`, soit trois des cinq jeux de la variante combinée de [3.6.3 §3.7.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943) ;
- `submissionMissingRequirement`, le même sans l'exigence qu'une combinaison seule vise, doit être refusé par `R-LCM-SUB-S042`, `S073` et `S078`, et par elles seules.

## La soumission

```sh
docker compose exec web bin/rails declaration:submit
```

La commande [lit ce que les annuaires publient](#ce-que-la-lecture-rend) pour `FR`, sans le cache. Elle en fait le `lcm:SubmitObjectsRequest` combiné et l'envoie par la passerelle à l'interface LCM des Common Services, sous le service `LifecycleManager` et l'action `SubmitObjectsRequest` ([3.6.3 §3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)).

Rien ne part dans trois cas :

- un annuaire refuse autrement que par « rien de publié », ou ne répond pas : la commande nomme l'annuaire et le motif ;
- la soumission ne contient pas ce que les TDD exigent : la commande nomme chaque manque, avec l'objet, l'élément et la règle ;
- une soumission précédente attend encore sa réponse.

La commande attend ensuite la réponse, que le worker enregistre à son arrivée (il doit donc tourner), et l'affiche :

- **succès** — un `rs:RegistryResponse` en `Success` sous l'action `SubmitObjectsResponse` ([§3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). La commande relit alors les annuaires et dit si ce qu'ils publient correspond à ce qui a été soumis, ou nomme chaque objet qui diffère, apparié par ce qui le nomme ;
- **échec** — un `rs:RegistryResponse` en `Failure` sous `ExceptionResponse` ([§3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)), chaque exception avec son type, son code, son message et son `detail`. Le type `AuthorizationException` veut dire que l'expéditeur n'est pas une partie autorisée ([§3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)) : vérifiez d'abord l'enregistrement du nœud LCM français ;
- **illisible** — toute autre réponse sous `LifecycleManager`, affichée telle que reçue : on ne déduit jamais un succès ;
- **non attribuée** — une réponse qui ne nomme aucune soumission : un échec sans `requestId`, ce que `R-LCM-ERR-003` permet sous `LCM:ERR:0003`, ou un corps illisible. Elle ne compte que si elle vient du point d'accès LCM des Common Services, la partie que `LCM_PARTY` nomme ([chapitre 3.6.3 §3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). S'il n'y a alors qu'une soumission ouverte, cette réponse la clôt, en échec ou illisible. S'il y en a plusieurs, ou aucune, la réponse est gardée et la commande l'affiche tout de suite. Si elle vient d'un autre point d'accès, ou si le déploiement ne déclare pas `LCM_PARTY`, elle est gardée : elle ne clôt aucune soumission et n'interrompt pas l'attente. Le journal applicatif nomme son expéditeur. Une réponse qui nomme un `requestId` inconnu est gardée, et la commande ne l'affiche qu'à l'expiration du délai ;
- **sans réponse** — le délai d'une heure a expiré et une autre soumission peut partir ; une réponse qui arrive plus tard clôt quand même la sienne ;
- **non envoyée** — la passerelle a refusé l'envoi par un fault ou une erreur 4xx, ou n'a pas pu être jointe, et la commande affiche ce qu'elle a répondu. Une autre erreur, un délai dépassé par exemple, ne prouve pas que rien n'a été envoyé : la soumission reste alors en attente de sa réponse jusqu'à l'expiration du délai.

L'application garde de chaque soumission son instant, l'en-tête et le message envoyés, son état et la réponse reçue (`LcmSubmission`, `LcmResponse`), et rien d'autre de ce que la France publie. Ni la soumission ni sa réponse ne sont écrites au [journal des échanges](journal_des_echanges.md) : ce ne sont pas des échanges de justificatifs.

Ce que le déploiement configure, dans `.env.oots` :

| Variable | Rôle |
| --- | --- |
| `LCM_PARTY` | la partie LCM des Common Services telle que le PMode chargé l'écrit, `eb:To` et `finalRecipient` sous le type `urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots` ; le texte l'appelle « `CS-LCM-AP` », et l'UAT et l'acceptation ont chacune la leur : pour changer de destination, modifiez cette valeur. À la réception, une réponse qui ne nomme aucune soumission n'est attribuée que si son `eb:From` porte cette valeur |
| `LCM_AUTHORITY_ID`, `LCM_AUTHORITY_ID_SCHEME` | l'autorité compétente française, `originalSender` de la soumission ; le type est `urn:cef.eu:names:identifier:EAS:` suivi d'un code EAS, ou `urn:oasis:names:tc:ebcore:partyid-type:unregistered:` suivi d'un code pays |

Le démarrage ne vérifie pas ces trois variables, pour ne pas les imposer à un déploiement qui ne publie pas. La commande et le formulaire de la console les lisent à l'envoi, et nomment celle qui manque. Le délai d'une heure est aussi relu à l'affichage d'une soumission partie, sur la page d'attente et sur la liste des exigences.

> [!WARNING]
> Ce que les annuaires ne rendent pas aux questions de la lecture (voir [ce que la lecture rend](#ce-que-la-lecture-rend)) n'est pas resoumis, et **disparaît** des annuaires au premier succès.

## La publication depuis la console

Depuis la [liste des exigences](espace_administration.md) de la console, un administrateur ajoute un justificatif français à une exigence pour laquelle la France ne déclare pas `NoMatch` (en alternative à ce qu'elle publie déjà, s'il y a lieu), ou modifie un justificatif publié sous un seul service de données. Depuis la liste des démarches, il ajoute ou modifie une déclaration de démarche française.

L'enregistrement ouvre une publication et répond tout de suite. Une tâche de fond (`PublishRevisionJob`) suit ensuite les mêmes étapes que la commande :

1. elle relit les annuaires sans le cache ;
2. elle applique ce seul changement (`Declaration::Revision` pour un justificatif, `Declaration::ProcedureRevision` pour une démarche) ;
3. elle soumet l'ensemble ([3.6.3 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)), avec les mêmes refus avant tout envoi, qu'elle enregistre comme résultat de la publication.

Le délai d'une heure (`LcmSubmission::RESPONSE_TIMEOUT`) court à partir de l'enregistrement. Une seule publication, de la console ou de la commande, est en cours à la fois.

Un justificatif ajouté peut être un type que la France publie déjà, choisi parmi ceux de ses combinaisons, sauf celui qui forme déjà seul une combinaison de l'exigence. Le message reçoit alors une seule combinaison de plus : un UUID neuf, la juridiction `FR`, le titre anglais du type relu pour nom, pas de `MatchType`, et une association `ContainsEvidence` vers ce type, que le message contient une fois quel que soit le nombre de combinaisons qui le nomment ([3.2.5 §5.2.2 et §5.3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946)). Le type, ses distributions et ses services sont envoyés tels que lus. Si la relecture ne publie plus le type choisi, ou le publie déjà seul pour l'exigence, rien n'est envoyé et la publication le nomme.

Un justificatif créé reçoit une classification `…/evidencetypeclassifications/FR/<uuid>` au Semantic Repository de l'environnement (`R-EB-SUB-C001`). Il est publié avec un service de données lié au seul fournisseur et au seul point d'accès que la France publie, et avec une combinaison de ce seul type pour l'exigence, nommée en anglais, à côté de celles que la France y publie déjà. Les formats saisis sont des distributions du service, jamais du type ([3.1.6 §6.5.2.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932940)). Un justificatif modifié garde sa classification et l'identifiant de son service ; ses noms et descriptions sont écrits à l'identique sur le type et sur son service ([3.2.5 §5.2.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946)).

Une démarche ajoutée reçoit un UUID neuf (`R-EB-SUB-C015`), la juridiction `FR`, le code et les intitulés saisis. Une démarche modifiée garde son identifiant, ses descriptions et ses intitulés dans une autre langue que l'anglais et le français. Chaque exigence cochée lui est liée par une association `DerivesFromReferenceFramework` ([3.2.5 §5.3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946)) et figure dans le message telle que l'Evidence Broker la publie. Une exigence décochée sort du message quand plus aucune démarche ni combinaison française ne la nomme.

> [!IMPORTANT]
> Deux hypothèses ne peuvent être vérifiées que sur le serveur d'acceptation. D'abord, que le LCM crée un type que le Semantic Repository ne connaît pas encore : le [3.3.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932942) ne promet sa synchronisation que pour l'outil de la Commission. Ensuite, qu'il accepte d'un État membre une exigence du catalogue sur laquelle aucune démarche française ne repose. Un refus s'affiche dans le formulaire, et l'annuaire reste intact.

> [!IMPORTANT]
> Les premiers envois partent vers l'acceptation et non vers l'UAT du LCM, que la [procédure d'accès](https://ec.europa.eu/digital-building-blocks/sites/download/attachments/665092474/OOTS_LCM_%20Interface_submission_procedure.pdf?api=v2) de la Commission demande pourtant en premier : le PMode chargé ne nomme aucune partie LCM de l'UAT. La seule protection est la preuve à blanc : lancez `bin/rails declaration:submit` sur le serveur d'acceptation pour resoumettre tel quel ce que la France y publie, puis vérifiez en relisant les annuaires que rien n'a changé. Avant cela, vérifiez que le nœud LCM français existe dans le *User Management Tool* des Common Services, et que `LCM_PARTY` contient l'identifiant de la partie LCM que nomme le PMode chargé.
