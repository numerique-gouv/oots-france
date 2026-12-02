# La déclaration française et sa soumission par le LCM

Ce que la France publie à l'Evidence Broker et au Data Service Directory, tenu dans la base de l'application ; le `lcm:SubmitObjectsRequest` combiné qu'on en produit ; et l'écart entre cette base et ce que les annuaires publient. La [soumission](#la-soumission), elle, part de ce que les annuaires publient, relu à chaque fois, et non de la base. Les mots *LCM*, *déclaration de démarche*, *combinaison* et *déclaration française* sont définis dans le [glossaire](glossaire.md).

> [!IMPORTANT]
> Une soumission **remplace tout** ce que la France a publié : « *A submission contains a complete, internally consistent set of data. It is not possible to incrementally submit objects using a series of submissions* » ([3.6.3 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). Ce que la soumission ne porte pas disparaît des annuaires au premier succès : voir [la soumission](#la-soumission).

## Ce que la base garde

Sept tables `declared_*`, une par sorte d'objet que porte une soumission combinée ([3.2.5 §5.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946) pour l'Evidence Broker, [3.1.6 §6.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932940) pour le Data Service Directory) :

| Objet | Ce qui le nomme | Ce qu'il porte, et ses liens |
| --- | --- | --- |
| Déclaration de démarche — `ReferenceFramework` | son UUID | intitulés et descriptions par langue, code de démarche, juridiction ; les exigences sur lesquelles elle repose |
| Exigence — `Requirement` | son adresse au Semantic Repository | noms et descriptions par langue |
| Combinaison — `EvidenceTypeList` | son UUID | noms, `MatchType` et sa description, juridiction ; son exigence et ses types |
| Type de justificatif — `EvidenceType` | sa classification | intitulés, descriptions, distributions structurées (format et modèle de données) |
| Service de données — `DataServiceEvidenceType` | son UUID | intitulés, descriptions, distributions (format, langues, modèle de données), niveau de garantie, notes ; son type, son fournisseur, son point d'accès |
| Fournisseur — `EvidenceProvider` | son identifiant et son `schemeID` | noms, adresse, juridiction |
| Point d'accès — `AccessService` | son identifiant et son `schemeID` | noms, versions de l'EDM parlées |

Chaque objet reçoit de la base, une fois pour toutes, un `registry_object_id`, que le message ne porte pas : il tire à chaque construction du message un `urn:uuid:` neuf par objet, que ses associations nomment ([3.6.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943), `R-LCM-SUB-S059`). Les réponses des annuaires donnent bien un `id` à chaque objet ([3.2.4 §4.2.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932939), [3.1.4 §4.3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)), mais les TDD ne promettent rien de sa stabilité d'une requête à l'autre. Les liens, eux, passent par ce qui nomme chaque objet dans les annuaires, et c'est ce qui rend la base comparable à ce qu'ils publient.

Le code : `Declaration` est la valeur que l'application lit et écrit, `Declared::*` les tables qui la stockent, `Directories::FrenchDeclaration` la lecture des annuaires.

## L'initialisation

```sh
docker compose exec web bin/rails declaration:initialize
```

La commande lit ce que les instances de la France de l'Evidence Broker et du Data Service Directory publient pour `FR`, dans l'environnement du déploiement et quel que soit `PAYS_SERVICES_COMMUNS`, et l'écrit en base. L'Evidence Broker ne se questionne pas par pays fournisseur : elle balaie donc le catalogue des exigences une à une, puis demande au Data Service Directory les services de chaque type français. `EB:ERR:0001` et `DSD:ERR:0001` disent « rien de publié ici » ; tout autre refus, et toute panne, arrête la commande en nommant l'annuaire et la question.

Elle refuse de tourner sur une base qui porte déjà une déclaration : la base devient la source, et une relecture des annuaires ne doit pas l'effacer par mégarde.

Elle n'invente rien. Ce que la soumission exige et que les annuaires ne publient pas est **nommé** dans ce qu'elle rend, objet, élément et règle — un service de données sans `sdg:DistributedAs` (`R-LCM-SUB-S100`), une distribution structurée sans modèle de données (`R-EB-SUB-C049` ; `R-DSD-SUB_RF-C038`, `C040`, sauf si le service délivre aussi un PDF ou une image), un modèle qu'un service publie et que son type ne porte pas, ou pas dans le même format (`R-LCM-SUB-S102`, `S103`), une déclaration de démarche sans code ou sans juridiction (`R-LCM-SUB-S069`, `S070`). Ce qui est facultatif, comme le niveau de garantie, reste absent sans être signalé.

> [!WARNING]
> Ce que publie un annuaire et que la base ne sait pas tenir fait **échouer** l'initialisation en le nommant, plutôt que de se perdre : les classifications de fournisseur (`sdg:EvidenceProviderClassification`), les juridictions additionnelles, une description de fournisseur, plusieurs points d'accès pour un service, deux intitulés d'une même langue, un objet sans identifiant, le même objet publié différemment par deux réponses. La France n'en publie aucun ; le jour où elle le fera, la table concernée gagnera une colonne.

> [!WARNING]
> Ce que la France publierait hors du chemin des questions **n'est pas lu**, et une soumission le retirerait sans que l'écart l'ait montré : un type de justificatif hors de toute combinaison française (l'Evidence Broker ne rend un type que dans une combinaison), un service de données pour un tel type (le Data Service Directory ne se questionne que par type, et seules les combinaisons disent quels types demander), un fournisseur ou un point d'accès sans service de données (le Data Service Directory ne les rend qu'à travers un service). Ce sont les états intermédiaires de la saisie à la main que décrit [configurer_les_annuaires_via_l_interface.md](configurer_les_annuaires_via_l_interface.md) : initialiser à mi-chemin garde une base sans eux, et comparer à mi-chemin rend un écart vide qui n'en est pas un.

## La validation du message

```sh
docker compose exec web bin/rails "declaration:submission[tmp/soumission.xml]"
```

La commande refuse une base sans déclaration ; elle écrit le `lcm:SubmitObjectsRequest` combiné de la déclaration en base ([3.6.3 §3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943) : « *Combined: DSD + EB + Codelist (optional)* »), sans schéma de classification, dans l'ordre de l'[exemple combiné](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/xml/LCM/Complete%20XML%20Examples/3.6%20-%20Common%20Services%20API%20Specification/3.5%20The%20RegRep%20LCM%20Submit%20Objects.xml) de la Commission. Elle liste ensuite ce qui manque encore à la soumission. Le fichier se soumet à la main au [validateur en ligne](testing_services.md), sur le type LCM.

`make schematron` juge, sur la ligne `2.0.1` seule, un spécimen rendu par le même code d'après une déclaration écrite à la main (`Oots::DeclarationSpecimen`) : `soumissionCombinee` doit passer `LCM-SUB-S`, `EB-SUB-C` et `DSD-SUB_RF-C` sans `FATAL` — trois des cinq jeux de la variante combinée de [3.6.3 §3.7.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943) —, et `soumissionExigenceManquante`, le même privé de l'exigence que seule une combinaison vise, doit être refusé par `R-LCM-SUB-S042`, `S073` et `S078`, et par elles seules.

## La lecture de l'écart

```sh
docker compose exec web bin/rails declaration:compare
```

Rend, objet par objet, ce qu'une soumission de la base changerait à ce que les annuaires publient pour `FR`, en trois groupes : ce qu'elle **ajouterait** (en base, pas dans les annuaires), ce qu'elle **modifierait** (chaque élément avec la valeur publiée puis la valeur déclarée), ce qu'elle **retirerait** (publié, absent de la base). Les objets sont appariés par ce qui les nomme, jamais par leur `registry_object_id`. Une déclaration tout juste initialisée rend trois groupes vides ; une base sans déclaration est refusée, plutôt que de rendre tout ce qui est publié comme retiré.

Les annuaires sont lus **sans le cache** des réponses (`DUREE_CACHE_SERVICES_COMMUNS`) : un écart calculé sur des réponses vieilles d'une heure ferait soumettre à l'aveugle. Pour la même raison, un annuaire qui refuse autrement que par « rien de publié », ou qui ne répond pas, fait échouer la commande avec son motif, sans rendre aucun écart, pas même vide.

D'ici la page de la console qui la remplacera, la déclaration ne se modifie qu'à la console Rails de l'exploitant.

## La soumission

```sh
docker compose exec web bin/rails declaration:submit
```

La commande lit ce que les annuaires publient pour `FR`, comme l'initialisation et sans le cache, mais sans rien écrire dans les tables `declared_*` ni les lire ; elle en fait le `lcm:SubmitObjectsRequest` combiné et l'envoie par la passerelle à l'interface LCM des Common Services, sous le service `LifecycleManager` et l'action `SubmitObjectsRequest` ([3.6.3 §3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). Rien ne part quand un annuaire refuse autrement que par « rien de publié » ou ne répond pas — la commande nomme l'annuaire et son motif —, quand la soumission manque de ce que les TDD exigent — elle nomme chaque manque, objet, élément et règle, comme l'initialisation —, ni quand une soumission précédente attend encore sa réponse.

Elle attend ensuite la réponse, que le worker range à son arrivée — il doit donc tourner — et la rend :

- **succès** — un `rs:RegistryResponse` en `Success` sous l'action `SubmitObjectsResponse` ([§3.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)) ; la commande relit alors les annuaires et dit si ce qu'ils publient est ce qui a été soumis, ou nomme chaque objet qui diffère ;
- **échec** — un `rs:RegistryResponse` en `Failure` sous `ExceptionResponse` ([§3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)), chaque exception avec son type, son code, son message et son `detail` ; un type `AuthorizationException` dit que l'expéditeur n'est pas une partie autorisée ([§3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)) : l'enregistrement du nœud LCM français est le premier constat à refaire ;
- **illisible** — toute autre réponse sous `LifecycleManager`, rendue telle que reçue ; un succès ne se déduit jamais ;
- **non attribuée** — une réponse qui ne nomme aucune soumission (un échec sans `requestId`, ce que `R-LCM-ERR-003` permet sous `LCM:ERR:0003`, ou un corps illisible) clôt la seule soumission ouverte, rendue alors en échec ou illisible ; quand il y en a plusieurs, ou aucune, elle est gardée et la commande la rend aussitôt ; une réponse qui nomme un `requestId` inconnu est gardée, et la commande ne la rend qu'au terme ;
- **sans réponse** — au terme réglé, une autre soumission peut partir ; une réponse plus tardive clôt quand même la sienne ;
- **non partie** — la passerelle a refusé l'envoi par un fault ou une erreur 4xx, ou n'a pas pu être jointe, et la commande rend ce qu'elle a dit ; une autre erreur, un délai dépassé par exemple, ne prouve pas que rien n'est parti : la soumission reste alors en attente de sa réponse, jusqu'à son terme.

L'application garde de chaque soumission son instant, l'en-tête et le message envoyés, son état et la réponse reçue (`LcmSubmission`, `LcmResponse`), et rien d'autre de ce que la France publie. Ni la soumission ni sa réponse ne s'écrivent au [journal des échanges](journal_des_echanges.md) : ce ne sont pas des échanges de justificatifs.

Ce que le déploiement règle, dans `.env.oots` :

| Variable | Ce qu'elle porte |
| --- | --- |
| `IDENTIFIANT_PARTIE_LCM` | la partie LCM des Common Services telle que le PMode chargé l'écrit, `eb:To` et `finalRecipient` sous le type `urn:oasis:names:tc:ebcore:partyid-type:unregistered:oots` ; le texte la dit « `CS-LCM-AP` », et l'UAT et l'acceptation ont chacune la leur : changer de destination, c'est changer cette valeur |
| `IDENTIFIANT_AUTORITE_LCM`, `TYPE_IDENTIFIANT_AUTORITE_LCM` | l'autorité compétente française, `originalSender` de la soumission ; le type est `urn:cef.eu:names:identifier:EAS:` suivi d'un code EAS, ou `urn:oasis:names:tc:ebcore:partyid-type:unregistered:` suivi d'un code pays |
| `DELAI_REPONSE_LCM_MINUTES` | le terme de l'attente : le chapitre ne promet aucun délai |

Les quatre ne sont lues que par la commande, qui les nomme quand elles manquent.

> [!IMPORTANT]
> Les premiers envois partent vers l'**UAT du LCM**, avant l'acceptation : la [procédure d'accès](https://ec.europa.eu/digital-building-blocks/sites/download/attachments/665092474/OOTS_LCM_%20Interface_submission_procedure.pdf?api=v2) de la Commission le demande (« *Member States are requested to first use the UAT environment for LCM submissions* »). Avant le premier envoi, trois constats : le nœud LCM français existe dans le *User Management Tool* des Common Services ; les parties LCM que le PMode chargé nomme, avec l'identifiant de chacune ; la destination réglée, l'UAT d'abord. Vers l'UAT, seule la réponse se juge : la relecture lit les annuaires de l'environnement du déploiement, que rien ne dit nourris par l'UAT.

> [!WARNING]
> Ce que les annuaires ne rendent pas aux questions de la lecture — les objets hors du chemin des questions, voir l'avertissement de [l'initialisation](#linitialisation) — n'est pas resoumis, et **disparaît** des annuaires au premier succès.
