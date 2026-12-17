# Configurer les annuaires via l'interface d'administration

> Ce document décrit, écran par écran, ce que la France publie à la main aux Common Services d'acceptation dans le *Common Services Administration Tool* (la console de la Commission, intitulée « OOTS Common Services Admin Tool ») : un type de justificatif, la combinaison qui le rattache à une exigence, puis le service de données qui permet de le demander. Il explique aussi comment guider pas à pas la personne qui utilise la console, et comment vérifier chaque publication. Il se limite à ce qui a été constaté à l'écran ; ce qui ne l'a pas été est listé dans [Non constaté](#non-constaté).
>
> | Pour… | Voir |
> | --- | --- |
> | les adresses de la console, le cycle `Draft` → `In Review` → `Published` → `Archived`, les rôles, l'*Access Service* approuvé | [testing_services.md](testing_services.md#trois-environnements-à-ne-pas-confondre) |
> | ce que sont l'Evidence Broker, le Data Service Directory, le Semantic Repository, une combinaison | [glossaire.md](glossaire.md#les-annuaires-centraux) |
> | la forme d'une requête de vérification aux annuaires | [test_e2e.md](test_e2e.md#les-annuaires-centraux-sont-les-vrais) |

Constaté le 2026-11-12 sur l'acceptation avec un compte *MS Administrator*, en publiant le type « `FR - Test without evidence match (TC18)` » d'[OOTS-286](https://linear.app/pole-api/issue/OOTS-286), le type « `FR - Student status (MESRI)` » d'[OOTS-290](https://linear.app/pole-api/issue/OOTS-290), en deux langues et deux distributions, et la combinaison d'[OOTS-277](https://linear.app/pole-api/issue/OOTS-277). La console change sans préavis : si un écran ne ressemble plus à cette description, notez d'abord ce que vous voyez, puis corrigez ce document.

## L'accueil et ses boutons

L'accueil présente ses boutons en deux rangées numérotées ; le menu du haut propose `Home`, `Dashboard`, `Requirements`, `For Requesters` et `For Providers`.

| Rangée | Bouton | Ce qu'il publie | Annuaire |
| --- | --- | --- | --- |
| *Work on the Requester side* | STEP 1 — `Add Member State procedure` | une déclaration de démarche (`ReferenceFramework`) | Evidence Broker |
| | STEP 2 — `Link a procedure to requirement(s)` | le rattachement d'une exigence à cette déclaration | Evidence Broker |
| *Work on the Provider side* | STEP 1 — `Add evidence type` | un type de justificatif, sous une classification `…/evidencetypeclassifications/<pays>/<uuid>` | Semantic Repository |
| | STEP 2 — `Link a requirement to evidence type(s)` | une combinaison (`EvidenceTypeList`) d'un ou plusieurs types, pour une exigence, dans la juridiction du compte | Evidence Broker |
| | STEP 3 — `Add evidence provider`, et le lien `Create Access Service` | un fournisseur ; un point d'accès | Data Service Directory |
| | STEP 4 — `Link an evidence provider to an evidence type` | un service de données (`DataServiceEvidenceType`) : ce fournisseur délivre ce type, sous ces contraintes | Data Service Directory |

Côté fournisseur, l'ordre des étapes est celui des dépendances : la combinaison nomme un type qui existe, et le service de données aussi ([3.2.5 §5.2.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932946) — « *for every DataServiceEvidenceType a corresponding EvidenceType MUST exist* »). La France a déjà son fournisseur, « `FR - Test Evidence Provider` », et son point d'accès `AP_FR_01` : pour publier un nouveau type, suivez les étapes 1, 2 et 4 ; la 3 est inutile.

## Publier un type de justificatif — `Add evidence type`

Le parcours est sous `/flow/evidence-type` et comprend trois sous-étapes.

**1. *General information*.** `Planned go-live date` est prérempli du jour ; `Name (in English)` est obligatoire ; `Description (in English)` est facultative ; `Add other language for name and description` ouvre une fenêtre avec `Language` (une liste, obligatoire), `Name of the evidence type` (obligatoire) et `Description`, que `Add language` valide et `Discard` abandonne. Ajoutez-y le nom dans la langue dans laquelle un portail le lira : le français pour un type que la démarche de démonstration affiche.

L'outil attribue l'URL de la classification dès cette sous-étape, avant toute publication : quand on revient sur l'écran, le champ `Classification` affiche `https://sr.acc.oots.tech.ec.europa.eu/evidencetypeclassifications/<pays>/<uuid>`. Relevez-la et reportez-la sur le ticket ; avant la publication, le Semantic Repository y répond `404` et `SR:ERR:0004` (« *Asset not found* »), constaté le 2026-11-12.

> [!IMPORTANT]
> **La description est limitée à 512 caractères** : au-delà, l'outil refuse avec « *The description must be at least 2 characters long and no more than 512 characters.* » Mesurez un texte rédigé d'avance dans un ticket avant de le coller, et reportez sur le ticket la version publiée si elle diffère.

**2. *Evidence Provider's classification concepts*.** Facultative, comme l'écran l'indique : « *You can skip this step if not needed* ». Un concept assigné ici est une question que le Data Service Directory posera au requêteur avant de désigner le fournisseur : il répond d'abord `DSD:ERR:0005` en demandant l'attribut manquant ([testing_services.md](testing_services.md), composant 11, « Les schémas de classification propres à un État membre »). La France n'ayant qu'un fournisseur par type, elle n'en assigne aucun.

**3. *Domains*.** Sept domaines au choix (`Education`, `Vehicles`, `Population`, `Professional Qualifications`, `Social Security`, `Income`…). **Aucun n'est obligatoire** : l'outil publie avec zéro domaine. Un domaine coché apparaît au récapitulatif, sous `Domains` (« *1 domains* » pour `Education`). La fiche publique du type au Semantic Repository n'en affiche aucun : les domaines restent internes à la console.

**Final check.** Un récapitulatif propose `No, go back to editing`, `Save as draft`, `Submit for review` et `Publish`. Seul `Publish` rend l'objet visible des requêtes ; un *MS Administrator* publie directement.

Une traduction ajoutée par `Add other language` se publie à côté de l'anglais : le Semantic Repository la publie en `sr:title xml:lang="fr"`, le Data Service Directory en `sdg:Title lang="FR"` sur le service de données du type.

La page de détail qui suit affiche le statut `Published` et l'URL de la classification sous `Classification`, c'est-à-dire l'identifiant du type que les autres objets référencent. Elle propose trois boutons : `Move to draft`, `Create draft version` et `Archive`. Ses onglets sont `Evidence type information`, `Evidence Provider's classification concepts`, `Evidence providers linked` et `Requirements linked`.

## Rattacher un type à une exigence — `Link a requirement to evidence type(s)`

Le parcours est sous `/flow/req-ets` et comprend deux sous-étapes.

**1. *Requirement*.** La liste des exigences (54 le 2026-11-12) se filtre par `Search by name or desc` ; cochez-en une.

> [!IMPORTANT]
> Ne confondez pas « `(TEST) Test Requirement` » et « `(TEST) Test Requirement 2` », deux exigences distinctes et voisines dans la liste : `00000000-0000-0000-0000-000000000000` et `ffffffff-ffff-ffff-ffff-ffffffffffff`. La seconde se reconnaît à sa description, « *This requirement MUST only be linked with an MS Test Procedure* ». Le libellé choisi s'affiche sous `Requirement` dans la frise ; relisez-le avant de continuer.

**2. *Evidence type(s) and jurisdiction*.** `Name of the evidence type list` est obligatoire : c'est le `sdg:Name` de la combinaison, que la démarche de démonstration affiche. Pour une combinaison d'un seul type, la France lui donne le nom du type. La recherche ne liste que les types en `Draft` ou `Published` ; les types cochés apparaissent sous `Selected evidence types`.

Une combinaison réunit des types qui satisfont l'exigence **ensemble** ; deux combinaisons sont des alternatives, comme le rappelle l'écran et comme le prévoit le [3.2.2 §2.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932944). Un type qui suffit seul a donc sa propre combinaison, publiée en repassant par ce parcours, et les combinaisons existantes ne changent pas. La frise nomme la sous-étape « *and jurisdiction* », mais la session n'a vu aucun champ de juridiction : chaque combinaison publiée le 2026-11-12 l'a été sous `FR`, ce que l'Evidence Broker a confirmé, sans qu'on l'ait choisie à l'écran. Elle est sans doute déduite du pays du compte, mais cette hypothèse n'est pas vérifiée.

## Rendre un type disponible aux requêtes — `Link an evidence provider to an evidence type`

Le parcours est sous `/flow/ep-et` et comprend deux sous-étapes.

**1. *Select evidence provider and evidence type*.** Deux listes à cocher : les fournisseurs (`ETs` y compte leurs types) et les types (`EPs` y compte leurs fournisseurs, 0 pour un type neuf).

**2. *Evidence service constraints*.**

| Champ | Ce qu'on y met | Pourquoi |
| --- | --- | --- |
| `Minimum level of assurance` (obligatoire) | le niveau des types que la France sert, `Substantial` | le niveau de garantie que le DSD publie ([3.1.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932957)) |
| `Distribution format 1` (obligatoire), avec `Standard name`, `Supported languages`, `Link to standard` | `PDF` ; `Standard name` reste à `Not applicable` | pas de `ConformsTo` sur un PDF ([`R-DSD-RESP-C067`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/DSD-RESP-C.sch), FATAL) |
| `Add new format` | une distribution de plus, quand le type en a plusieurs : l'écran ajoute `Distribution format 2 *`, obligatoire, avec un lien `Remove format` | — |
| `Additional information (in English)` | vide | rien ne la lit |
| `Evidence service identifier` | **vide** | l'outil attribue lui-même l'UUID du service ; inutile de le saisir |

Pour une distribution `JSON`, `Standard name` devient une liste active, dont la seule entrée est son propre texte d'invite, « *Standard name* » : la fermer sans rien choisir laisse `N/A` au récapitulatif, et le DSD publie la distribution sans `ConformsTo`, ce que [`R-DSD-RESP-C041`](https://code.europa.eu/oots/tdd/tdd_chapters/-/blob/2.0.1/OOTS-EDM/sch/DSD-RESP-C.sch) (FATAL) n'admet que si une distribution PDF ou image existe à côté. `Supported languages` est une liste à cocher, propre à chaque format : ne la remplissez que sur une décision écrite au ticket.

> [!IMPORTANT]
> **Le DSD ne publie pas les formats dans l'ordre de saisie.** Le 2026-11-12, un service saisi avec `PDF` en format 1 et `JSON` en format 2 (`1e4a95b7-…`, type « `FR - Student status (MESRI)` ») a été publié par le DSD avec `application/json` **avant** `application/pdf`, en `oots-edm:v1.2` comme en `v2.0`. Rien ne garantit l'ordre des `DistributedAs` : un lecteur qui prend « la première distribution » lit donc le choix de l'annuaire. Après publication, relisez l'ordre au DSD et reportez-le sur le ticket.

Ce parcours ne demande pas de point d'accès : le service publié reprend celui que le fournisseur utilise déjà, par le lien `UsesAccessService` entre « `FR - Test Evidence Provider` » et `AP_FR_01`. Le DSD le publie sous `urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR`, avec les versions qu'`AP_FR_01` déclare.

Le récapitulatif `Final check` propose les mêmes quatre boutons que pour un type ; `Publish` publie.

## Vérifier chaque publication par une requête

L'écran indique qu'un objet est publié ; seule une requête montre ce qu'un correspondant en lira. Après chaque `Publish`, interrogez l'annuaire concerné, toujours avec `Accept-Version: oots-cs:v2.0` : [test_e2e.md](test_e2e.md#les-annuaires-centraux-sont-les-vrais) donne la forme de la commande et dit pourquoi l'en-tête est indispensable.

| Après… | Interroger | Ce qu'on doit lire |
| --- | --- | --- |
| `Add evidence type` | l'URL de la classification elle-même, au Semantic Repository | `EVIDENCE_TYPE`, `provenanceCountry` du pays, `PUBLISHED`, le titre et la description publiés |
| `Link a requirement to evidence type(s)` | l'Evidence Broker, `queryId=urn:fdc:oots:eb:ebxml-regrep:queries:evidence-types-by-requirement-and-jurisdiction`, `requirement-id=<l'exigence>`, `country-code=FR` | la combinaison nouvelle, son identifiant, ses types, juridiction `FR` ; les combinaisons existantes inchangées |
| `Link an evidence provider to an evidence type` | le Data Service Directory, `https://query.cs.acc.oots.tech.ec.europa.eu/dsd/rest/search`, `queryId=urn:fdc:oots:dsd:ebxml-regrep:queries:dataservices-by-evidencetype-and-jurisdiction`, `evidence-type-classification=<la classification>`, `country-code=FR`, **une fois en `specification=oots-edm:v1.2` et une fois en `specification=oots-edm:v2.0`** | l'identifiant du service, le format, le niveau de garantie, le fournisseur et `AP_FR_01`, sous chacune des deux versions |

Les identifiants attribués par l'outil (classification, combinaison, service) ne sont lisibles de façon sûre qu'ici : reportez-les sur le ticket au fur et à mesure. Le ticket de code suivant les reprend dans `app/` et dans [test_e2e.md](test_e2e.md).

> [!IMPORTANT]
> **La démarche de démonstration peut mettre jusqu'à une heure à afficher une publication** : OOTS-France met en cache les réponses des annuaires pendant une heure (`CommonServicesQuery::CACHE_DURATION`). Une carte affichée avant la publication montre l'ancien état jusqu'à expiration du cache ; la requête directe montre le nouvel état dans la minute. Constaté le 2026-11-12 sur la combinaison d'OOTS-277.

## Archiver une déclaration de démarche — `For Requesters` → `MS Procedures`

Le menu `For Requesters` propose `MS Procedures` (les déclarations de l'État membre) et `SDG Procedures` (le catalogue de la Commission, `T1`, `00`…, à ne pas modifier). La liste des `MS Procedures` se filtre par pays ; la fiche d'une déclaration affiche son statut, ses onglets `Member State procedure Information` (dont le `SDG procedure ID` qu'elle implémente), `Jurisdictions` et `Requirements linked`, et les boutons `Move to draft` et `Archive`. L'URL de la fiche contient un identifiant interne à l'outil, différent de celui que publie l'Evidence Broker : reconnaissez la déclaration à son nom, à sa démarche et à ses exigences liées, et non à cet identifiant.

`Archive` demande confirmation (« *You are going to change the status of the procedure from "Published" to "Archived"* ») et enlève la déclaration, avec ses liens aux exigences, des réponses de l'Evidence Broker — vérifié par la requête `requirements-by-procedure-and-jurisdiction` le 2026-11-12 ([OOTS-276](https://linear.app/pole-api/issue/OOTS-276)). Une fois l'objet archivé, l'outil propose `Delete Member State procedure` : ce bouton ne change rien aux requêtes et efface la trace de l'objet archivé. Ne l'utilisez pas, l'archivage suffit.

## Guider une personne dans la console

Une personne utilise la console, car son compte est nominatif ; l'agent la guide sans y toucher.

- Demandez une capture par écran, avant chaque `Continue` et chaque `Publish`, et ne faites valider que ce que vous avez vu. Les captures arrivent dans le dossier de captures que le poste partage avec la VM de l'agent. Lisez la plus récente en vérifiant sa date : si une capture a échoué, la précédente reste en tête ; redemandez-la alors au lieu de relire l'ancienne.
- Une infobulle ⓘ se ferme dès que l'outil de capture prend la main : demandez à la personne d'en recopier le texte, ou décidez sans elle.
- Donnez les valeurs à saisir en bloc de code, prêtes à coller, et mesurez d'avance un texte long par rapport à la limite du champ.
- Après chaque `Publish`, vérifiez par une requête (section précédente) avant de passer à l'écran suivant, et notez sur le ticket ce qui a été publié.

## Non constaté

La session du 2026-11-12 n'a pas couvert, et ce document ne décrit donc pas encore : la création côté *Requester* (`Add Member State procedure`, `Link a procedure to requirement(s)`) ; `Add evidence provider` et `Create Access Service` ; ce que font `Move to draft` et `Create draft version`, et `Archive` sur un autre objet qu'une déclaration de démarche ; le `Dashboard` et les menus `Requirements` et `For Providers` ; le choix de la juridiction d'une combinaison, si l'écran en offre un.
