# La déclaration française et sa soumission par le LCM

Ce que la France publie à l'Evidence Broker et au Data Service Directory, tenu dans la base de l'application ; le `lcm:SubmitObjectsRequest` combiné qu'on en produit ; et l'écart entre cette base et ce que les annuaires publient. Rien de ce document ne part encore vers la passerelle : l'envoi au point d'accès LCM, la lecture de sa réponse et l'acceptation sont l'affaire de **OOTS-280 — Soumettre depuis la console, par le LCM, la déclaration française à l'environnement du déploiement, lire la réponse et relire les annuaires** ([OOTS-280](https://linear.app/pole-api/issue/OOTS-280)). Les mots *LCM*, *déclaration de démarche*, *combinaison* et *déclaration française* sont définis dans le [glossaire](glossaire.md).

> [!IMPORTANT]
> Une soumission **remplace tout** ce que la France a publié : « *A submission contains a complete, internally consistent set of data. It is not possible to incrementally submit objects using a series of submissions* » ([3.6.3 §3.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932943)). Ce qui manque à la base disparaîtrait des annuaires : on lit l'écart avant de soumettre, toujours.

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

Chaque objet reçoit de la base, une fois pour toutes, l'`id` en `urn:uuid:` qu'il porte dans le message (`registry_object_id`) : les réponses des annuaires donnent bien un `id` à chaque objet ([3.2.4 §4.2.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932939), [3.1.4 §4.3.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)), mais les TDD ne promettent rien de sa stabilité d'une requête à l'autre. Les liens, eux, passent par ce qui nomme chaque objet dans les annuaires, et c'est ce qui rend la base comparable à ce qu'ils publient.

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

La même lecture se lance depuis la console d'opérateur, par « Lire l'écart », en job de fond (`CompareDeclarationJob`, un seul à la fois) : `DeclarationKeeping::KeepComparison` garde en table `declaration_comparisons` la dernière, ou le refus qui l'a arrêtée, avec son heure — de chaque objet qu'une soumission ajouterait, modifierait ou retirerait, son groupe, sa sorte et ce qui le nomme, sans les éléments que la commande détaille. Les pages de la déclaration l'affichent jusqu'à la lecture suivante, sans jamais la relancer ([espace_administration.md](espace_administration.md#la-déclaration-française)).

La déclaration se modifie depuis la console d'opérateur, sous `/admin/declaration`, par un administrateur nommé ([espace_administration.md](espace_administration.md#la-déclaration-française)) ; chaque geste laisse la base cohérente, sans exigence que rien ne nomme ni justificatif hors de toute combinaison.
