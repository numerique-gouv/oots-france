# Contexte eIDAS — l'identification de l'usager par FranceConnect+

> Ce document explique d'où vient l'identité de l'usager dans un échange OOTS, et comment la France l'obtient : par le nœud eIDAS français, accessible seulement par FranceConnect+. Les autres sujets sont traités ailleurs :
>
> | Pour… | Voir |
> | --- | --- |
> | le contexte métier OOTS, le déroulé d'un échange | [oots_context.md](oots_context.md) |
> | un terme du domaine (bénéficiaire, jeu minimal de données, niveau de garantie…) | [glossaire.md](glossaire.md) |
> | ce qui manque au dépôt sur le chapitre 2 des TDD, et le projet Linear qui le suit | [reste_à_faire.md](reste_à_faire.md) |
> | le texte des TDD sur l'identité : les attributs, le rapprochement, la représentation | [chapitre 2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924), cartographié dans [carte_des_tdd.md](carte_des_tdd.md#chapitre-2--les-sous-chapitres-qui-servent) |
> | la documentation de FranceConnect+ elle-même | [docs.partenaires.franceconnect.gouv.fr](https://docs.partenaires.franceconnect.gouv.fr/fs/) |

## Ce que les TDD attendent, et ce qu'ils laissent à l'État membre

OOTS n'authentifie personne. Le [chapitre 1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932933) place l'authentification **avant** l'échange, sur le portail de démarche : l'usager s'identifie avec le moyen d'identification électronique de son pays, notifié au titre du [règlement eIDAS](https://eur-lex.europa.eu/legal-content/FR/TXT/HTML/?uri=CELEX:32014R0910), à travers le nœud eIDAS du pays où se fait la démarche et « un service national d'authentification » que le texte ne nomme pas. Ce qui en sort, et que le requêteur met dans la requête, est le [jeu minimal de données](glossaire.md#lusager-et-son-identité) du [chapitre 2.1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924), marqué du [niveau de garantie](glossaire.md#lusager-et-son-identité) du moyen utilisé : le [chapitre 2.2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932937) dit que les attributs issus d'une assertion eIDAS ont le niveau de garantie de ce moyen, et aucun autre. Aucun minimum n'est fixé : le fournisseur décide ce qu'il exige, par l'`AuthenticationLevelOfAssurance` qu'il publie au DSD.

Le portail, le service national d'authentification et le nœud sont donc à choisir par l'État membre. En France, la DINUM exploite les trois sous un seul nom : **FranceConnect+**.

## Le nœud eIDAS français s'atteint par FranceConnect+, pas par FranceConnect

FranceConnect et FranceConnect+ sont deux plateformes distinctes, avec le même protocole et des fournisseurs d'identité différents ([différences](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-pilotage/fs-pilotage-differences-fc-fc-plus/)) :

| | FranceConnect | FranceConnect+ |
| --- | --- | --- |
| Niveaux de garantie | faible seulement | substantiel et élevé |
| Fournisseurs d'identité | impots.gouv, Ameli, MSA, La Poste, France Identité | La Poste (substantiel), France Identité (élevé) |
| Jetons | signés | signés **et chiffrés** |
| Usagers d'un autre État membre | non | **oui, sur demande** |

Le [nœud d'interopérabilité eIDAS](https://docs.partenaires.franceconnect.gouv.fr/fs/passerelle-eidas/projet-fonctionnement-noeud-eidas/) est opéré par la DINUM et n'est joignable qu'à travers FranceConnect+ ; il faut en demander l'accès à l'équipe FranceConnect, car il « n'est pas activé par défaut ». Il ne donne que les niveaux **substantiel** et **élevé**, conséquence des schémas notifiés par les autres États membres et non d'un choix français. Le [parcours de l'usager](https://docs.partenaires.franceconnect.gouv.fr/fs/passerelle-eidas/projet-eidas-cinematique-usager/) est celui du chapitre 1 : un bouton dédié à côté de ceux de FranceConnect+, le choix du pays, l'authentification chez le nœud de ce pays, un écran de confirmation des données transmises, le retour au service.

> [!NOTE]
> La [page du bouton d'interopérabilité européenne](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-integration/integration-bouton-eidas/) annonce ses règles d'intégration comme « bientôt publiées » ; en attendant, seul le paramètre d'appel ci-dessous est documenté.

## Ce que FranceConnect+ demande d'un fournisseur de service

Pour devenir fournisseur de service, il faut faire deux demandes successives ([étapes](https://docs.partenaires.franceconnect.gouv.fr/fs/devenir-fs/pilotage-etapes/)) :

1. **Une habilitation**, sur [Datapass](https://docs.partenaires.franceconnect.gouv.fr/fs/devenir-fs/projet-datapass/). Une administration y est éligible de droit ([conditions d'éligibilité](https://docs.partenaires.franceconnect.gouv.fr/fs/devenir-fs/pilotage-eligibilite/)) ; le dossier décrit le service, les données demandées, leur durée de conservation, le cadre juridique et le niveau visé (FranceConnect+ pour eIDAS 2 ou 3). Réponse « en quelques jours dans la majorité des cas ».
2. **La création du fournisseur de service** dans l'environnement voulu, par le [formulaire](https://demarche.numerique.gouv.fr/commencer/demande-creation-fs-fc) de demarche.numerique.gouv.fr ([bac à sable FranceConnect+](https://docs.partenaires.franceconnect.gouv.fr/fs/devenir-fs/projet-bac-a-sable-fcplus/)). Toute modification ultérieure passe par un [second formulaire](https://demarche.numerique.gouv.fr/commencer/demande-modification-fs-fc).

La seconde demande, celle qui concerne ce dépôt, déclare des **adresses**. Un fournisseur de service FranceConnect+ fournit : l'URL du service ; ses URLs de redirection, de connexion et de déconnexion ; ses adresses IP sortantes ; son algorithme de signature ; et, propre à FranceConnect+, **l'URL où il publie ses clés publiques de chiffrement** au format JWK, avec l'algorithme de chiffrement choisi. Une instance de fournisseur de service n'a qu'un domaine et un port : « il n'est pas permis d'enrôler plusieurs environnements sous une même instance ».

> [!IMPORTANT]
> **Le bac à sable FranceConnect+ exige un déploiement accessible depuis Internet.** Les URLs déclarées doivent répondre : FranceConnect+ vient y chercher les clés de chiffrement avant d'émettre un jeton, et y renvoie l'usager après l'authentification. Une pile locale ne suffit pas. Les annuaires centraux ont la même dépendance : la France y reste déclarée sous le point d'accès de test, faute de serveur à indiquer.

### Adresses à déclarer à FranceConnect+

Le dépôt sert quatre chemins sans session : trois par `FranceConnectController` pour la démarche de démonstration, et le quatrième par `PreviewIdentificationsController` pour l'espace de prévisualisation. Pour FranceConnect+, c'est **le même fournisseur de service** : même `client_id`, même habilitation, une adresse de retour de plus. `<domaine>` est celui de ce déploiement, unique : « il n'est pas permis d'enrôler plusieurs environnements sous une même instance de fournisseur de service ».

| Ce que le formulaire demande | Chemin |
| --- | --- |
| Client keys url | `<domaine>/demo/franceconnect/cles_publiques` |
| URL de redirection de connexion | `<domaine>/demo/franceconnect/retour_connexion` |
| URL de redirection de déconnexion | `<domaine>/demo/franceconnect/retour_deconnexion` |
| URL de redirection de connexion, seconde | `<domaine>/previsualisation_franceconnect/retour_connexion` |

Les trois premiers sont sous `/demo`, le nom que la console donne à la démarche de démonstration. Le quatrième, où l'espace de prévisualisation reçoit l'usager qu'il a envoyé s'identifier de nouveau ([chapitre 4.9 §2, étapes 15-17](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935)), est hors de `/previsualisation` et de tout segment de version : une seule adresse sert les deux lignes. Aucun n'est sous `/admin`, que la connexion d'un membre de l'équipe OOTS-France protège : FranceConnect+ lit la première adresse en client anonyme, et ramène l'usager sur les autres avant que cette application sache qui il est. La clé publiée est **propre à la démarche** : `FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64`, distincte de celle du jeton du bénéficiaire que sert `/auth/public_keys`. Son `alg` ne peut valoir que `RSA-OAEP-256` ou `ECDH-ES`, et le démarrage refuse toute autre valeur sans attendre le refus de FranceConnect+.

> [!IMPORTANT]
> **Les trois chemins de `/demo` sont déclarés depuis le 2026-09-17 ; pour les changer, il faut désormais repasser par FranceConnect+**, avec le [second formulaire](https://demarche.numerique.gouv.fr/commencer/demande-modification-fs-fc). Ils ne dépendent pas du FranceConnect+ utilisé : le faux et le vrai ramènent l'usager sur les mêmes adresses de retour et lisent les clés à la même adresse. **Il reste à déclarer le quatrième au vrai FranceConnect+ avec ce même formulaire.** En attendant, un déploiement qui déclare le vrai envoie l'usager de l'espace à un FranceConnect+ qui refuse son `redirect_uri` : l'espace choisit le vrai dès qu'il est déclaré, le faux sinon, sans proposer de choix.

Le retour de connexion de la démarche redirige sans rien afficher : il échange le code, ouvre les jetons et envoie l'usager sur le formulaire de la démarche, ou le renvoie à son accueil avec la raison du refus. Un code d'autorisation est à usage unique, et une page qui en contient un, laissée dans l'historique, permettrait de le rejouer.

Le retour de déconnexion affiche une page : FranceConnect+ y ramène un usager qui n'a plus de session, et qui n'a donc nulle part où aller. Il y a une exception, après le bouton de la carte de l'identité ou celui du fil d'Ariane, qui laissent la console ouverte : le retour, une fois son `state` reconnu, renvoie le membre de l'équipe OOTS-France sur l'accueil de la démarche qu'il jouait, sans nouvelle adresse à déclarer. La page vérifie le `state` de la déconnexion et signale quand il ne correspond à aucune déconnexion demandée depuis ce navigateur.

Le retour de l'espace de prévisualisation redirige vers l'espace une fois le contrôle fait ; il ne répond sur place qu'en cas de panne de FranceConnect+ (une page, en 503) ou d'un retour qu'aucun départ n'explique (du texte, en 400).

Ce sont, avec l'espace de prévisualisation du chapitre 4.9 et son adresse de retour d'identification, les seules pages de ce dépôt qu'un usager final ouvre aujourd'hui ; les décisions sur la démonstration sont dans son [projet Linear](https://linear.app/pole-api/project/oots-france-le-portail-de-demonstration-484068da336c).

## Le protocole : OpenID Connect, chiffré

FranceConnect+ est un fournisseur [OpenID Connect](https://openid.net/specs/openid-connect-core-1_0.html) qui n'implémente que l'*authorization code flow* ([implémentation](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-oidc-fc-plus/)). Il publie sa configuration par *discovery* et ses clés de signature par JWKS, aux adresses de l'environnement ([endpoints](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-endpoints/)) :

| Environnement | Base | Discovery |
| --- | --- | --- |
| Intégration (bac à sable) | `https://auth.integ01.dev-franceconnect.fr/api/v2/` | [`.well-known/openid-configuration`](https://auth.integ01.dev-franceconnect.fr/api/v2/.well-known/openid-configuration) |
| Production | `https://auth.franceconnect.gouv.fr/api/v2/` | `.well-known/openid-configuration`, que la production ne sert pas à un client anonyme |

Les chemins sont `authorize`, `token`, `userinfo`, `session/end` et `jwks` sous cette base.

**Signature et chiffrement** ([détail](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-chiffrement-signature-fcplus/)). L'ID Token et la réponse UserInfo sont signés en `ES256` puis chiffrés pour le fournisseur de service, en `RSA-OAEP-256` + `A256GCM` ou `ECDH-ES` + `A256GCM` : ce sont volontairement les mêmes algorithmes que ceux que `BeneficiaryToken` impose au jeton du bénéficiaire. Le fournisseur de service publie ses clés de chiffrement à l'URL déclarée, et récupère « régulièrement » les clés de signature de FranceConnect+, qui changent.

**Le niveau de garantie** ([ACR](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-eidas-acr/)). Le fournisseur de service le demande par `acr_values`, `eidas2` pour substantiel ou `eidas3` pour élevé ; `eidas1` n'existe que sur FranceConnect. Le paramètre est facultatif sur FranceConnect+ ; absent, « c'est le niveau de garantie le plus élevé supporté par la plateforme qui sera pris en compte ». Le niveau **obtenu** revient dans le claim `acr` de l'ID Token, et « il est de la responsabilité du fournisseur de service de s'assurer que le niveau retourné est au moins égal ou supérieur à celui demandé ». Le chapitre 2.2 attend cette valeur dans la requête OOTS, et non une constante.

**La cinématique européenne** ([lancement](https://docs.partenaires.franceconnect.gouv.fr/fs/passerelle-eidas/technique-eidas-authorize/)). L'appel à `authorize` contient `idp_hint=eidas-bridge`, qui mène l'usager directement au choix du pays, et demande le claim `amr` en `essential`. Au retour, `amr` est un tableau de chaînes (la page de la cinématique européenne le décrit comme une valeur unique, mais le cœur de FranceConnect+ renvoie un tableau), qui contient `fc` pour une identité française et `eidas` pour celle d'un autre État membre. Ce dépôt lit les deux formes sans en privilégier une.

**Les attributs d'un usager européen** ([données](https://docs.partenaires.franceconnect.gouv.fr/fs/passerelle-eidas/technique-eidas-identite-eu/)), selon les [scopes](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-technique/fs-technique-scope-fc/) demandés :

| Claim | Obligatoire | Ce que c'est | Champ de `NaturalPerson` |
| --- | --- | --- | --- |
| `sub` | oui | l'identifiant **propre à FranceConnect** : 64 caractères hexadécimaux suivis de `v1`, soit 66 en tout, « même format qu'une identité française » | aucun — voir l'avertissement |
| `given_name` | oui | prénoms d'usage, texte libre | `given_name` |
| `family_name` | oui | nom d'usage, texte libre, qui peut différer du nom de naissance | `family_name` |
| `birthdate` | oui | `AAAA-MM-JJ` ; les présumés nés ne sont pas gérés | `date_of_birth` |
| `birthplace` | non | format libre, ce n'est pas un code INSEE | `place_of_birth` |
| `gender` | non | `male`, `female` ou `unspecified` | `gender` |

**La démarche demande `gender` et `birthplace` bien qu'ils soient facultatifs** : le [chapitre 2.1 §2.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924) dit que les attributs facultatifs « *may be requested … to increase the success rate of identity and record matching* », et que, reçus, ils peuvent être transmis dans la requête « *in accordance with the national privacy policy* ». Ils aident le fournisseur étranger à rapprocher l'usager de ses enregistrements, et sont transmis dès que FranceConnect+ les fournit : `NaturalPerson` les conserve, et la requête les écrit en `sdg:Gender` et `sdg:PlaceOfBirth`.

> [!WARNING]
> **FranceConnect+ ne documente aucun claim contenant l'identifiant unique eIDAS** de l'usager, le `PersonIdentifier` de la forme `DK/FR/…` que le chapitre 2.1 transmet dans la requête, sauf pour un [pays à identifiant supprimé](glossaire.md#lusager-et-son-identité). Le `sub` est un pseudonyme de FranceConnect, stable par fournisseur de service, sans rapport avec l'identifiant notifié, et ne peut pas le remplacer. Ni le pays d'origine ni la nationalité ne figurent parmi les claims. Ce que la France peut mettre dans `eidas_identifier` pour un usager venu par la passerelle est **à établir avec l'équipe FranceConnect**.
>
> En attendant, la démarche lit un claim nommé **`person_identifier`**, l'attribut `PersonIdentifier` du jeu minimal écrit selon la convention `snake_case` des claims du portail. Le nom est un choix de ce dépôt, il n'est documenté nulle part, et il fait partie de ce qui est **à confirmer** lors de la vérification manuelle sur le bac à sable. Aucun FranceConnect+ réel ne le renvoie aujourd'hui ; le faux de la suite le renvoie pour ses identités de test, et pour une identité saisie avec un identifiant ([test_e2e.md](test_e2e.md#les-identités-de-test)). Le cas normal reste donc l'identité **sans** identifiant, contraire à ce que demande le chapitre 2.1 : « *the received identifier is to be included in the Evidence Request* », sauf pays à identifiant supprimé (§2.3.1.1) ; le §2.3.1.2 ne vise que l'usager authentifié par un moyen d'identification de l'État membre du requêteur. Le lecteur valide ce qui arrive au lieu de le recopier tel quel dans une requête que `R-EDM-REQ-C040` (FATAL) refuserait.

## Le bac à sable

L'[environnement d'intégration](https://docs.partenaires.franceconnect.gouv.fr/fs/fs-integration/env-sandbox-fc-plus/) envoie ses identifiants par courriel une fois la demande acceptée. Il propose trois fournisseurs d'identité de démonstration, `FIP1-HIGH`, `FIP2-HIGH` et `FIP3-HIGH`, dont les identités de test sont publiées sur GitHub et personnalisables à la connexion. « Il est interdit d'utiliser de vraies données personnelles sur l'environnement bac à sable. »

FranceConnect ne fournit aucun mock officiel de FranceConnect+ pour un poste de développement. Interrogée le 2026-09-07, l'équipe renvoie à ses [sources](https://github.com/france-connect/sources), sous [AGPL-3.0](https://github.com/france-connect/sources/blob/main/LICENSE.md), qui contiennent le cœur de FranceConnect+ et de quoi le lancer :

- [`back/instances/core-fcp-high`](https://github.com/france-connect/sources/tree/main/back/instances/core-fcp-high), l'instance FranceConnect+ du cœur, et [`docker/compose/fcp-high`](https://github.com/france-connect/sources/tree/main/docker/compose/fcp-high), la pile qui la lance avec ses dépendances (MongoDB, Redis Sentinel, un broker, un HSM simulé, un mock du RNIPP) et ses mocks : les fournisseurs d'identité `fip1-high` à `fip5-high`, dont les identités de test sont celles du bac à sable, et des fournisseurs de service et de données factices.
- [`docker/compose/eidas`](https://github.com/france-connect/sources/tree/main/docker/compose/eidas), la passerelle : `eidas-bridge`, le nœud français `eidas-fr`, et un nœud et un pays factices `eidas-mock` et `eidas-be`.

Les services applicatifs tournent sur une image `nodejs` du registre privé de FranceConnect, `${FC_DOCKER_REGISTRY}/nodejs:${NODE_VERSION}-dev`, que l'équipe dit remplaçable par une image Node publique. Les nœuds eIDAS sont des images `eidas:2.6` et `eidas-mock:2.4` du même registre, construites sur le logiciel [eIDAS-Node](https://ec.europa.eu/digital-building-blocks/sites/display/DIGITAL/eIDAS-Node+Integration+Package) de la Commission, sans image publique : le cœur FranceConnect+ et ses fournisseurs d'identité de test s'installent donc facilement, la passerelle demande plus d'effort. Décision du 2026-09-07 : ce dépôt ne reprend ni ne lance ce code, et continue de remplacer FranceConnect+ par un bouchon, un fournisseur OpenID Connect factice écrit ici. Les sources servent de **référence de comportement** : quand la documentation partenaires ne dit rien, on y lit ce que le cœur renvoie, refuse et vérifie. Le projet Linear [Le portail de démonstration](https://linear.app/pole-api/project/oots-france-le-portail-de-demonstration-484068da336c) suit ce bouchon.

> [!WARNING]
> **La page du bac à sable ne mentionne pas la passerelle eIDAS.** Les trois fournisseurs de démonstration sont français, et la documentation ne dit pas si l'on peut jouer un usager d'un autre État membre en intégration, ni avec quelle identité de test. À vérifier auprès de FranceConnect avant d'en faire dépendre une démonstration.

## Ce que ce dépôt en fait aujourd'hui

**La démarche de démonstration est la seule à appeler FranceConnect+.** L'accueil propose une carte par FranceConnect+ que le déploiement déclare (le faux du dépôt, le vrai, ou les deux), et le bouton de chaque carte ouvre la cinématique européenne du FranceConnect+ correspondant. Le retour de connexion échange le code, ouvre l'ID Token et la réponse UserInfo, et l'identité obtenue s'affiche, non modifiable, sur la page des justificatifs. La déconnexion d'un membre de l'équipe OOTS-France ferme aussi la session du portail qui avait attesté l'identité ; le bouton « Se déconnecter de FranceConnect+ » de la carte de l'identité, ou celui du fil d'Ariane, ferme seulement cette session, et la console reste ouverte. La suite se prépare dans le [chantier Linear](https://linear.app/pole-api/project/oots-france-le-portail-de-demonstration-484068da336c), et [espace_administration.md](espace_administration.md#la-démarche-de-démonstration) décrit les pages.

**On déclare le vrai FranceConnect+ avec trois variables, et le faux avec une seule** ; rien d'autre ne distingue le faux, le bac à sable et la production. Le vrai se déclare avec `REAL_FRANCE_CONNECT_ISSUER`, `REAL_FRANCE_CONNECT_CLIENT_ID` et `REAL_FRANCE_CONNECT_CLIENT_SECRET` ; le faux avec son adresse `FAKE_FRANCE_CONNECT_ISSUER`, et ses identifiants sont les constantes `FranceConnectInstance::FAKE_CLIENT_ID` et `FAKE_CLIENT_SECRET`, publiques comme lui. L'adresse est chaque fois l'*issuer* dont le document de découverte est déduit. Le vrai renseigné à moitié, ou aucun des deux déclaré, refuse le démarrage en nommant les variables manquantes. `make check-secrets` refuse en plus le vrai déclaré avec `FranceConnectInstance::FAKE_CLIENT_SECRET` pour secret, que le dépôt publie. Le faux renseigné sur un déploiement de production (`COMMON_SERVICES_ENVIRONMENT=prod`, ou une `API_PARTICULIER_URL` autre que le staging) refuse aussi le démarrage : il y laisserait saisir à la main l'identité d'une personne réelle ([deploiement.md](deploiement.md#1-cloner-et-générer-les-fichiers-denvironnement)). Aucune adresse d'endpoint n'est écrite dans le code : toutes se lisent dans la découverte du FranceConnect+ utilisé, appelée, comme chacun des endpoints qu'elle nomme, avec un délai de 10 s à l'ouverture comme à la réponse. Les deux adresses de retour sont construites à partir de `OOTS_FRANCE_URL` et des chemins de `config/routes.rb`, et non de la requête, car FranceConnect+ refuse une `redirect_uri` qu'il n'a pas déclarée.

**L'espace de prévisualisation choisit seul le FranceConnect+** : il envoie l'usager s'identifier de nouveau auprès du vrai FranceConnect+ là où le déploiement le déclare, auprès du faux sinon (`Settings.preview_france_connect_instance`). **Il ré-authentifie par le faux l'usager de la démarche de démonstration, ou de l'une des deux démarches d'exemple, que le faux a identifié**, même là où le vrai est déclaré. Sinon, aucune identité du bac à sable n'étant celle du faux, la demande finirait toujours en `EDM:ERR:0001`, alors que le [chapitre 4.9 §1](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932935) veut que l'usager se ré-authentifie « *using the same electronic identity* » que sur le portail. La route de jeton de la démarche écrit alors `fakeFranceConnect` dans le jeton du bénéficiaire. Le contrat ne le conserve sur l'échange (`exchanges.fake_france_connect`) que sous les quatre inscriptions de `rails demo:register`, et l'espace choisit le faux pour une adresse reçue dans l'`EDM:ERR:0002` d'un échange sortant ainsi marqué (`PreviewFranceConnect`), et jamais d'après ce que nomme la requête reçue, puisqu'un correspondant le choisit. Le contrôle d'usurpation et ses suites restent ceux de toute ré-authentification ([OOTS-438](https://linear.app/pole-api/issue/OOTS-438)). Partout ailleurs, l'espace ré-authentifie par le vrai.

**La même règle s'applique à la [version publique](espace_administration.md#la-version-publique) de la démarche**, jouée sans connexion sous `/demonstration`. Cette version propose, comme la console, les deux FranceConnect+ que le déploiement déclare. Identifié par le vrai, le visiteur est une personne authentifiée par un moyen d'identification notifié, comme le veut le [chapitre 2.1 §2](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932924), et l'espace de prévisualisation le ré-authentifie par le vrai. Identifié par le faux, il agit sous une identité de test ou saisie à la main, et l'espace le ré-authentifie par le faux. La console avait déjà cet écart, qui concerne ici tout visiteur du site ; `Settings::Contract` le limite aux déploiements hors production.

**Pour le type de test « FR - Test with preview, without reauthentication », l'espace ne ré-authentifie pas l'usager** (`…/FR/dc8598fb-b315-41a5-8002-77c4a34e61a9`) : [OOTS-310](https://linear.app/pole-api/issue/OOTS-310) a publié ce type en acceptation pour qu'un requêteur d'un autre État membre joue la prévisualisation de la France sans identité de test française, le bac à sable de FranceConnect+ n'en proposant aucune autre. Le navigateur qui ouvre l'adresse émise pour une requête de ce type est reconnu pour cette adresse seule, quel qu'il soit et quel que soit le FranceConnect+ déclaré, et voit le requêteur, le type, le document et le choix ([OOTS-311](https://linear.app/pole-api/issue/OOTS-311), `ServedEvidenceType.reauthentication_waived?`). Seule l'adresse, unique et imprévisible, protège l'accès, et le document montré est le document de test, qui ne contient de l'usager que ce que la requête en dit. Aucune identité n'étant comparée, le journal n'a aucune ligne `preview_identified`, quel que soit le FranceConnect+ qui a identifié l'usager de la démarche. Les autres types gardent leur ré-authentification.

Ce que la démarche demande et vérifie, règle par règle, est dans [OOTS-179](https://linear.app/pole-api/issue/OOTS-179) ; ce que l'intégration continue en joue est dans [test_e2e.md](test_e2e.md).

**Le requêteur n'appelle pas FranceConnect+.** L'identité lui arrive par le jeton du bénéficiaire qu'un fournisseur de service français chiffre pour lui ([oots_context.md](oots_context.md#côté-evidence-requester-la-france-demande-un-justificatif) le décrit), et le niveau de garantie envoyé dans la requête est celui du jeton : le requêteur écrit ce qu'on lui a transmis, sans valeur par défaut, sinon il annoncerait un niveau qu'aucun service n'a attesté. Obtenir ce niveau de FranceConnect+, par le claim `acr`, revient au portail : c'est ce que fait la démarche de démonstration.

Le scénario retenu pour la démonstration est un étudiant danois, identifié par sa propre identité danoise à travers la passerelle eIDAS de FranceConnect+, qui demande à la France un justificatif pour une démarche **française** de bourse d'études. L'usager est étranger, mais le requêteur et le fournisseur sont tous deux la France, pour garder une boucle maîtrisée de bout en bout. Ce que cela exige de FranceConnect+, dans l'ordre : un déploiement accessible, l'habilitation, l'accès au bac à sable, puis l'activation de la passerelle. **La démarche est déclarée sur le bac à sable** depuis le 2026-09-17, jour où le déploiement `https://oots.infra.data.gouv.fr` a appelé son `/token` avec ses identifiants. Les adresses à déclarer sont déjà en place : voir [ci-dessus](#adresses-à-déclarer-à-franceconnect).

> [!IMPORTANT]
> **La vérification à la main sur le bac à sable reste à faire, et elle seule dira ce que FranceConnect+ renvoie vraiment à un usager européen** : les claims, `acr`, `amr`, et si un claim contient l'identifiant eIDAS. Ce qui tourne aujourd'hui est vérifié contre le faux d'[OOTS-186](https://linear.app/pole-api/issue/OOTS-186), qui reproduit la documentation et les sources, pas le bac à sable. Notez le résultat de cette vérification ici.
