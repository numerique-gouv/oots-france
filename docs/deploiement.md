# Déployer OOTS-France sur un serveur

> Ce document décrit **comment installer l'application sur un serveur de test ou de démonstration**, avec la composition Docker du dépôt : le gabarit de la machine, l'ordre des opérations et ce qui les rend irréversibles, ce qu'il faut exposer et ce qu'il faut cacher, comment mettre à jour, revenir en arrière, sauvegarder et restaurer. Il ne redit pas ce qui est écrit ailleurs :
>
> | Pour… | Voir |
> | --- | --- |
> | installer la pile sur un poste de développement, et ce que `make setup` fait pas à pas | [README](../README.md#installer-et-lancer) |
> | ce qu'est Domibus, comment l'application s'en sert, ses journaux | [domibus_context.md](domibus_context.md) |
> | reprendre à la main une étape de la configuration de la passerelle, sécuriser ses comptes | [configurer_domibus_via_l_interface.md](configurer_domibus_via_l_interface.md) |
> | l'habilitation FranceConnect+ et les adresses à lui déclarer | [eidas_context.md](eidas_context.md) |
> | ProConnect, qui ouvre l'espace d'administration, et ce qu'on lui déclare | [espace_administration.md](espace_administration.md#déclarer-proconnect) |
> | les clés qui chiffrent le journal des échanges | [journal_des_echanges.md](journal_des_echanges.md#le-chiffrement-au-repos-en-détail) |
> | le profil TLS des connexions sortantes | [securite_transport.md](securite_transport.md) |

> [!IMPORTANT]
> **Ce déploiement n'est pas la production française**, dont la configuration (Ansible, durcissement système, passerelle raccordée à la PKI eDelivery) vit hors de ce dépôt. Le système n'est pas homologué : `EVIDENCE_REQUEST_ENABLED` ne s'ouvre que sur un serveur de test, et jamais sur des données réelles.

## Ce qu'un serveur fait, et ce qu'il ne fait pas encore

La composition livrée installe tout sur une seule machine : l'application (`web`), son worker (`worker`), PostgreSQL, la passerelle Domibus et sa base MySQL, et `nginx` en frontal HTTPS. Une fois en place, le serveur interroge les **vrais annuaires** de la Commission (l'acceptation, voir [README](../README.md#les-annuaires-centraux)), répond sur `https://<domaine>` et offre l'espace d'administration.

Trois choses restent hors de sa portée, chacune documentée ailleurs :

- **Le vrai FranceConnect+.** La démarche de démonstration s'identifie sur le faux FranceConnect+ du dépôt, que ce serveur lance avec la pile, en HTTP, sur des identités de test — de quoi montrer la démarche, rien de plus. Le faux se déclare par sa seule adresse, `FAKE_FRANCE_CONNECT_ISSUER`, ses identifiants étant des constantes du code ; le vrai se déclare **à côté** de lui, par ses trois variables à lui (`REAL_FRANCE_CONNECT_ISSUER`, `REAL_FRANCE_CONNECT_CLIENT_ID`, `REAL_FRANCE_CONNECT_CLIENT_SECRET`) : l'accueil de la démarche offre alors une carte par FranceConnect+ déclaré, et montrer le parcours sur des identités de test puis l'éprouver contre le bac à sable ne demande pas de reconfigurer le serveur entre les deux. [eidas_context.md](eidas_context.md#les-adresses-que-ce-dépôt-déclarera) dit quoi déclarer auprès de FranceConnect+.
- **Un autre État membre.** Tant que [le raccordement à l'acceptation](#raccorder-la-passerelle-à-lacceptation) n'a pas été joué, la passerelle dialogue avec elle-même : certificats auto-signés, PMode à une seule partie sur `localhost` (voir [domibus_context.md](domibus_context.md#le-pmode-dexemple)). Et il faut un `nginx` qui mandate `/domibus/services/msh` — le [gabarit](../nginx.template/conf/nginx.conf) ne mandate que `web`.
- **Être trouvé.** La France est inscrite à l'Evidence Broker et au Data Service Directory de l'acceptation sous `AP_FR_01`, mais ce point d'accès est la passerelle de démonstration : [reste_à_faire.md](reste_à_faire.md) tient l'état de ce raccordement.

## Le serveur

Mesuré sur la pile complète à vide, en septembre 2026, sur une machine à 2 vCPU et 8 Gio :

| Conteneur | RAM | Image |
| --- | --- | --- |
| `domibus` | 900 Mio | 2,3 Go |
| `mysql` | 440 Mio | 0,9 Go |
| `web` | 130 Mio | 0,8 Go (partagée avec `worker`) |
| `worker` | 130 Mio | |
| `postgres` | 40 Mio | 0,4 Go |
| `nginx` | | 0,1 Go |
| **Total** | **~1,6 Gio** | **~4,5 Go** |

Le CPU n'est jamais le goulot : le trafic est machine à machine, et le seul pic est le déploiement de la webapp Domibus, quelques minutes sur un cœur à chaque démarrage de la passerelle.

L'image de l'application est celle de l'étape `production` du `Dockerfile`, mesurée en décembre 2026 : ni navigateur ni compilateur, et ses processus tournent sous le compte de l'hôte, jamais en root. `make setup` et `make update` la choisissent d'eux-mêmes dès que `.env.oots` porte `RAILS_ENV=production` ; un `docker compose up` nu qui construirait faute d'image prendrait l'étape d'un poste, Chromium compris — moins durcie, rien de cassé.

- **Minimum** : 2 vCPU, 4 Gio de RAM, 20 Go de disque. La pile tourne, sans marge pour construire l'image pendant qu'elle tourne.
- **Recommandé** : 2 vCPU, 8 Gio, 40 Go. De quoi reconstruire l'image et migrer pendant que la pile tourne, sans pression mémoire.

> [!NOTE]
> La JVM de Domibus n'a pas de `-Xmx` : elle prend par défaut un quart de la mémoire visible comme tas maximal, soit 1 Gio sur une machine à 4 Gio. Suffisant à vide, sans marge. Pour la borner, ajouter `-Xmx` à `SERVER_INIT_PROPERTIES` dans `docker-compose.yml`, que l'image injecte dans `JAVA_OPTS`.

Prérequis sur la machine : Git, `make` et Docker avec [Compose v2](https://docs.docker.com/compose/releases/migrate/) — 2.24 au moins —, rien d'autre ; [la section suivante](#installer-les-outils-sur-une-machine-nue) les installe. Sur le réseau : un nom de domaine qui pointe sur le serveur, les ports 80 et 443 ouverts en entrée et les autres fermés par le pare-feu de l'hébergeur — la pile ne publie les siens que sur la boucle locale, voir [plus bas](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre) —, et en sortie l'accès à `code.europa.eu:4567` (les images Domibus et MySQL), à `query.cs.acc.oots.tech.ec.europa.eu` en HTTPS, à Let's Encrypt, et une **résolution DNS qui rend les enregistrements NAPTR** — sans elle, toute demande de justificatif échoue en `502`.

### Installer les outils sur une machine nue

Sur Debian — Ubuntu ne diffère que par le segment `debian` de l'adresse du dépôt —, Docker s'installe depuis [son propre dépôt apt](https://docs.docker.com/engine/install/debian/), qui livre Compose v2 en plugin à une version que les paquets de la distribution n'atteignent pas :

```sh
apt-get update && apt-get install -y acl ca-certificates curl git make
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
printf 'deb [arch=amd64 signed-by=/etc/apt/keyrings/docker.asc] %s %s stable\n' \
  https://download.docker.com/linux/debian "$(. /etc/os-release && echo "$VERSION_CODENAME")" \
  > /etc/apt/sources.list.d/docker.list
apt-get update && apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
systemctl enable --now docker
usermod -aG docker <utilisateur>
```

Puis, une fois reconnecté avec cet utilisateur, `docker compose version` doit répondre 2.24 ou plus, et `docker run --rm hello-world` passer sans `sudo`. Tout ce qui suit se fait avec cet utilisateur et jamais en root : un `make setup` lancé en root laisse `./domibus` et les `.env*` à son nom.

> [!WARNING]
> C'est `docker-compose-plugin`, la commande `docker compose`, et non le paquet `docker-compose` de la distribution, l'ancien binaire v1 que les scripts du dépôt n'appellent pas. Ne pas installer `docker.io` à côté : les deux se marchent dessus. Et l'entrée du dépôt apt tient sur **une** ligne — un terminal qui replie une ligne collée trop longue la coupe en deux, et `apt-get update` répond `Malformed entry`.

Les journaux de `web` et `worker` vont sur la sortie standard, donc dans `docker logs` : borner leur taille avant de monter la pile, pour qu'ils ne remplissent pas le disque.

```sh
printf '{ "log-driver": "json-file", "log-opts": { "max-size": "50m", "max-file": "5" } }\n' > /etc/docker/daemon.json
systemctl restart docker
```

## L'ordre des opérations

`make setup` fige certaines valeurs là où on ne les change plus sans tout refaire : le mot de passe de chaque base dans son volume, le mot de passe du keystore et du truststore dans les certificats, le compte d'accès et les identifiants de notification dans la passerelle. **Les fichiers d'environnement se remplissent donc avant `make setup`**, et non après.

### 1. Cloner, et engendrer les fichiers d'environnement

```sh
$ git clone https://github.com/numerique-gouv/oots-france.git && cd oots-france
$ OOTS_FRANCE_URL=https://<domaine> scripts/setup_server.sh
```

Le script écrit `.env` et `.env.oots`, et ne demande presque rien : il **engendre lui-même chaque secret qui s'engendre**, pose `RAILS_ENV=production` avec le `SECRET_KEY_BASE` qui va avec, engendre les quatre clés JWK, et prend partout ailleurs la valeur que le template porte. Il exige `OOTS_FRANCE_URL`, faute de pouvoir le deviner : un `http://localhost:3000` rendrait injoignables les trois adresses que la démarche déclare à FranceConnect+, et rien ne le dirait avant la première authentification d'un usager. Il exige aussi le jeton d'API Particulier quand le déploiement joint une autre adresse que le staging ([§ 2](#2-ce-quon-lui-passe-en-plus)).

> [!IMPORTANT]
> **Une installation de production passe vide l'adresse du faux FranceConnect+, `FAKE_FRANCE_CONNECT_ISSUER`**, sans quoi le script refuse de s'exécuter avant d'écrire quoi que ce soit — et l'application refuserait de démarrer. Est de production le déploiement qui passe `COMMON_SERVICES_ENVIRONMENT=prod`, ou une `API_PARTICULIER_URL` autre que le staging : le faux y laisserait un visiteur saisir à la main l'identité d'une personne réelle. Le vrai FranceConnect+ s'y déclare sur la même ligne de commande :
>
> ```sh
> $ OOTS_FRANCE_URL=https://<domaine> COMMON_SERVICES_ENVIRONMENT=prod \
>     FAKE_FRANCE_CONNECT_ISSUER= \
>     REAL_FRANCE_CONNECT_ISSUER=… REAL_FRANCE_CONNECT_CLIENT_ID=… REAL_FRANCE_CONNECT_CLIENT_SECRET=… \
>     scripts/setup_server.sh
> ```

Les secrets qu'il engendre sont ceux que [`scripts/secret_variables`](../scripts/secret_variables) nomme, le jeton d'API Particulier (`fourni`) excepté, chacun au format que son destinataire exige — et deux d'entre eux sont refusés si ce format ne l'est pas : le compte d'accès, par Domibus au moment de `make setup`, et les clés du journal, par l'application à son démarrage. Aucun générateur ne produit de guillemet, de `$`, de `#` ni d'espace, que Compose réinterpréterait dans un `env_file` :

| Secret | Format | Générateur |
| --- | --- | --- |
| `DOMIBUS_PASSWORD` | 16 à 32 caractères, avec majuscule, minuscule, chiffre et caractère spécial — ce que Domibus exige d'un compte créé par son API REST | `echo "$(openssl rand -hex 6)Aa1!$(openssl rand -hex 6)"` |
| `AUDIT_TRAIL_PRIMARY_KEY`, `AUDIT_TRAIL_DETERMINISTIC_KEY`, `AUDIT_TRAIL_KEY_DERIVATION_SALT` | 32 caractères au moins | `openssl rand -hex 32` |
| `SECRET_KEY_BASE` | long, sans autre règle | `openssl rand -hex 64` |
| `KEYSTORE_TRUSTSTORE_PASSWORD` | sans espace | `openssl rand -hex 16` |
| les autres mots de passe (bases — dont `DATABASE_PASSWORD`, celui du propriétaire de la base de l'application, sur sa seule ligne de `.env` —, rôle applicatif, et la notification, qui n'est qu'une propriété du plugin) | libres | `openssl rand -hex 16` |

Le mot de passe de la console Domibus n'y est pas : il ne vit pas dans un `.env*`, et se change à la main dans la console une fois la passerelle montée — [étape 3](#3-installer). Sa règle est celle de la première ligne.

Il finit par `make check-secrets`, qui confronte ce qu'il vient d'écrire aux valeurs de développement que les templates portent : elles sont versionnées dans ce dépôt, et un déploiement qui en garderait une répondrait exactement comme un déploiement correct. Il refuse aussi un secret **vide** — pire encore, et qu'aucune comparaison n'attrape — et une installation où un `.env*` manque, dont il n'aurait rien pu dire. Cette commande se rejoue à tout moment, et après toute édition à la main d'un `.env*`.

### 2. Ce qu'on lui passe en plus

Tout ce que le script n'engendre pas prend la valeur que son template porte — celle d'un poste de développement. Ce qui doit en différer se passe sur la même ligne de commande, une variable par valeur, et le [template](../.env.oots.template) dit ce que chacune attend :

| Variable | Ce qu'elle vaut sur un serveur |
| --- | --- |
| `FRENCH_PROVIDER_ID`, `FRENCH_PROVIDER_ID_SCHEME`, `FRENCH_PROVIDER_NAME` | l'identifiant, son schéma et le nom du fournisseur que la France publie au Data Service Directory — sur le serveur d'acceptation `00000000-0000-0000-0000-000000000000`, `urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR` et « FR - Test Evidence Provider ». La réponse d'erreur les annonce, les justificatifs de test les nomment comme autorité émettrice, et la ligne `request_received` du journal les consigne ; une réponse de justificatif annonce le fournisseur que la requête nomme, et ces valeurs font concorder `request_received` et `response_sent` d'un même échange quand le requêteur désigne le fournisseur que la France publie |
| `FAKE_FRANCE_CONNECT_ISSUER` — `https://<sous-domaine>/api/v2` derrière le frontal, ou `http://<domaine>:<PORT_FAKE_FRANCE_CONNECT>/api/v2` sans lui | l'émetteur du faux doit être une seule adresse pour le navigateur de l'usager comme pour `web`, et `localhost` ne vaut que sur un poste. Derrière un frontal, le faux écoute `PORT_FAKE_FRANCE_CONNECT` et annonce l'adresse publique : le port reste fermé. Vidée avec ses deux identifiants, l'accueil de la démarche n'offre pas sa carte. **Vidée obligatoirement sur un déploiement de production** ([§ 1](#1-cloner-et-engendrer-les-fichiers-denvironnement)) : le démarrage et `make check-secrets` refusent le faux à côté de `COMMON_SERVICES_ENVIRONMENT=prod` ou d'une autre API Particulier que le staging |
| `REAL_FRANCE_CONNECT_ISSUER`, `REAL_FRANCE_CONNECT_CLIENT_ID`, `REAL_FRANCE_CONNECT_CLIENT_SECRET` | l'*issuer* et les identifiants que FranceConnect+ a délivrés à ce déploiement, bac à sable ou production. Les trois ou aucune : un jeu à trous refuse le démarrage. `make check-secrets` refuse par ailleurs le vrai déclaré avec le secret que `.env.oots.template` publie pour le faux, celui-là étant public dans le dépôt |
| `PROCONNECT_ISSUER`, `PROCONNECT_CLIENT_ID`, `PROCONNECT_CLIENT_SECRET` | l'*issuer* et les identifiants que ProConnect a délivrés à ce déploiement, intégration ou production ([espace_administration.md](espace_administration.md#déclarer-proconnect)). Les trois ou aucune ; aucune, ce que le template porte, l'application démarre et l'espace d'administration reste fermé |
| `API_PARTICULIER_URL`, `API_PARTICULIER_TOKEN` | rien sur le serveur d'acceptation, qui joint comme un poste le staging d'[API Particulier](https://particulier.api.gouv.fr/developpeurs) avec son jeton public : c'est le seul environnement qui rend l'attestation PDF du statut étudiant, la production ignorant l'en-tête qui la demande tant qu'[apistration #671](https://github.com/datagouv/apistration/pull/671) n'est pas fusionnée. Le script n'exige alors pas le jeton, et `make check-secrets` admet le jeton public à côté de l'adresse du staging, et nulle part ailleurs. Un déploiement qui joindrait une autre adresse lui passe le jeton que DataPass lui a délivré, sans lequel le script refuse de s'exécuter ; une autre adresse fait aussi le déploiement de production, où le faux FranceConnect+ est refusé ([§ 1](#1-cloner-et-engendrer-les-fichiers-denvironnement)) |
| `PROCONNECT_AGENT_DOMAINS` | les domaines d'adresse des agents admis dans l'espace d'administration, `numerique.gouv.fr` par défaut |

Les noms des bases et de leurs comptes ne se choisissent pas : `oots_france` pour le propriétaire et la base de l'application, `domibus` pour la base de la passerelle et le compte dont elle s'y joint, écrits dans `docker-compose.yml`, et les mêmes sur tout déploiement. Seuls leurs mots de passe sont propres au déploiement, engendrés par le script, et celui de la base de l'application s'écrit **une seule fois**, sous `DATABASE_PASSWORD` dans `.env`, que `docker-compose.yml` donne à l'image qui crée le compte et à l'application qui s'y connecte : il n'y a rien à tenir en phase d'un fichier à l'autre.

> [!IMPORTANT]
> **`RAILS_ENV=production` change ce que `make setup` fait**, et pas seulement ce que le serveur sert : c'est lui qui retient `db/seeds.rb` de poser les quinze échanges de démonstration. Posé après coup, le serveur les a déjà dans sa base — d'où sa place ici, avant `make setup`. Et **ne le déclarez jamais vide** : un `RAILS_ENV=` sans valeur n'est pas absent pour Ruby, et les suites de tests, qui ne posent `test` que si la variable manque, tourneraient alors en `development`. C'est pourquoi `.env.oots.template` ne le déclare pas, et pourquoi `scripts/setup_server.sh` est seul à l'écrire.
>
> Sans `SECRET_KEY_BASE`, Rails refuse de démarrer en production — `Missing secret_key_base for 'production' environment`. En production, l'application ne lit rien dans ses *credentials* — seul l'environnement `development` en lit, les identifiants ProConnect d'un poste ([README](../README.md#les-identifiants-proconnect-du-poste)) : cette variable suffit, et `config/master.key` n'a pas à exister sur le serveur.

### 3. Installer

```sh
$ mkdir domibus && setfacl -m u:"$(id -un)":rwX domibus && setfacl -d -m u:"$(id -un)":rwX domibus
$ make setup
```

> [!IMPORTANT]
> **Sans les deux `setfacl`, l'utilisateur du serveur perd l'accès à `./domibus` au premier démarrage de la passerelle, et à chacun des suivants.** L'image `domibus-tomcat10` tourne sous `edelivery`, uid 1000, et son point d'entrée rend tout le répertoire monté à cet utilisateur à chaque démarrage — `resetOwnership` dans `/data/domInstall/scripts/entrypoint.sh`, un `sudo chown -R edelivery:edelivery` —, puis Tomcat y écrit sous un `umask` de 0027. Un groupe commun ne tient donc pas : le `chown` suivant le retire. Une entrée d'ACL nommée, elle, survit à `chown`, et l'ACL par défaut s'applique à tout ce qui se crée ensuite dans le répertoire. Le propriétaire du répertoire la pose sans `sudo`, d'où le `mkdir` avant que la passerelle ne se l'approprie. Sur un serveur installé sans elle : `sudo setfacl -R -m u:<utilisateur>:rwX domibus && sudo setfacl -R -d -m u:<utilisateur>:rwX domibus`. Un `./domibus` recréé les perd, et se crée de la même façon.

Le script trouve les deux fichiers, les garde tels quels et vérifie seulement qu'aucune variable déclarée par un template ne leur manque — rien ne se passe plus par l'environnement à partir d'ici, il lit ce qu'ils disent. Il monte MySQL, la passerelle, PostgreSQL, construit l'image, configure la passerelle avec les identifiants lus dans les fichiers, la redémarre, applique le schéma et pose le rôle applicatif. Comptez plusieurs minutes.

Ensuite, dans la console Domibus — joignable sur le port `PORT_DOMIBUS` de la machine, donc par un tunnel SSH plutôt qu'en l'exposant —, changer le mot de passe du compte `admin` et créer un second compte d'administration : [configurer_domibus_via_l_interface.md](configurer_domibus_via_l_interface.md#sécuriser-les-comptes-dadministration). Toute reprise ultérieure de `scripts/configure_domibus.sh` reçoit alors le nouveau mot de passe par `DOMIBUS_ADMIN_PASSWORD`.

### 4. Le frontal HTTPS

Voir avec Jo.

Ce que la pile attend du frontal, quel qu'il soit : il termine TLS, mandate `web` sur `PORT_OOTS_FRANCE` **en transmettant l'en-tête `Host`** — la production refuse en `403` un hôte qui n'est ni celui d'`OOTS_FRANCE_URL` ni `web`, le nom sous lequel la passerelle la notifie ; le gabarit le transmet (`$http_host`) —, et Rails le suppose (`config.assume_ssl`, `config.force_ssl`) — ce qui vaut aussi pour la passerelle, qui notifie `web` en HTTP sur le réseau docker sans que rien ne redirige cet appel-là. Le `nginx` de `docker-compose.yml` et son [gabarit](../nginx.template/conf/nginx.conf) sont une façon de le faire, pas la seule. Un frontal qui tourne hors du compose vise l'adresse sur laquelle est publié le port qu'il mandate, `127.0.0.1` tant que les variables d'interface gardent leur défaut ([Ce qui est exposé, et ce qui ne doit pas l'être](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre)). Pas `[::1]`, ni `localhost` qui peut s'y résoudre : rien n'y écoute, et le frontal répond `502`.

> [!IMPORTANT]
> **Le frontal doit accepter des entêtes plus grandes que ses défauts, en réponse comme en requête.** L'application garde dans le navigateur plusieurs cookies chiffrés, que Rails laisse aller chacun jusqu'à 4 Ko : la session, l'identité que la démarche de démonstration a obtenue de FranceConnect+ et son ID Token — deux paires quand un même navigateur joue la démarche sur la console et sur le site public, ce qui peut dépasser à lui seul les 8 Ko par défaut —, l'ID Token ProConnect, le départ de l'identification de l'espace de prévisualisation et ses verdicts. En réponse, le tampon d'entêtes de nginx fait 4 Ko pour le bloc entier : les deux limites se croisent dès que la démarche identifie un usager, et la page revient en `502` — avec `upstream sent too big header` dans le journal d'erreur du frontal, sur une page que Rails avait pourtant rendue. En requête, l'en-tête `Cookie` qui les renvoie tous doit tenir dans un tampon de [`large_client_header_buffers`](https://nginx.org/en/docs/http/ngx_http_core_module.html#large_client_header_buffers), 8 Ko par défaut, faute de quoi nginx répond `400`. Le gabarit du dépôt porte les `proxy_buffer_size`, `proxy_buffers`, `proxy_busy_buffers_size` et `large_client_header_buffers` qu'il faut ; un frontal qui tourne hors du compose, comme celui de la machine d'acceptation, ou un autre frontal, a son réglage équivalent à poser à la main.

> [!IMPORTANT]
> **`make assets` n'est pas facultatif, et se rejoue à chaque mise à jour.** Propshaft ne sert rien en production — son réglage `config.assets.server` ne vaut qu'en développement et en test — et sans cette compilation, les pages arrivent sans style ni icône. Les fichiers atterrissent dans `public/assets`, dans le dépôt déployé, que la composition monte par-dessus l'image : les compiler à la construction de l'image ne servirait à rien.

```sh
$ make assets
$ docker compose up -d web worker fake-france-connect
```

Les trois services de `make up`, mais détachés : celui-là reste au premier plan, pour un poste de développement. Les bases et la passerelle suivent par dépendance ; `make logs` suit `web` et `worker`, `make down` arrête tout en gardant les volumes.

Seul `nginx` est déclaré `restart: unless-stopped` dans `docker-compose.yml` : après un redémarrage de la machine, le reste ne revient pas de lui-même. Le poser sur les cinq autres services dans le `docker-compose.override.yml`, que Compose charge de lui-même — avec le démon activé par `systemctl enable`, la pile survit alors à un reboot :

```yaml
services:
  web: { restart: unless-stopped }
  worker: { restart: unless-stopped }
  fake-france-connect: { restart: unless-stopped }
  postgres: { restart: unless-stopped }
  domibus: { restart: unless-stopped }
  mysql: { restart: unless-stopped }
```

### 5. L'espace d'administration

Il s'ouvre par ProConnect, et par lui seul : déclarer ce déploiement sur l'[espace partenaires](https://partenaires.proconnect.gouv.fr/docs/fournisseur-service), avec ses deux adresses de retour et un algorithme asymétrique, puis renseigner les trois variables dans `.env.oots` et redémarrer `web` — [espace_administration.md](espace_administration.md#déclarer-proconnect) dit quoi déclarer. Tant qu'aucun n'est déclaré, la page de connexion le dit et n'offre aucun bouton ; le reste de l'application tourne.

Tout agent admis lit alors les annuaires ; le journal, les jobs et les points d'accès attendent qu'on **nomme le premier administrateur**, en console — le seed ne nomme personne en production :

```sh
make console
> Administrator.appoint('prenom.nom@numerique.gouv.fr')
```

[espace_administration.md](espace_administration.md#nommer-les-administrateurs) dit comment en nommer d'autres et les retirer, et [comment inviter](espace_administration.md#inviter-une-adresse-hors-domaine) une adresse hors des domaines admis.

### 6. Vérifier

```sh
$ curl -s https://<domaine>/up                                                     # 200
$ curl -s -X POST https://<domaine>/api/v1/evidence_requests -H 'Content-Type: application/json' -d '{}'
{"code":"invalid_token","error":"Le jeton doit être porté dans l'en-tête Authorization: Bearer."}
```

Le `401` prouve que le serveur écoute ; il ne dit rien de la passerelle. Dans la console Domibus, « Connection Monitoring » doit montrer `AP_FR_01` en vert, et `https://<domaine>/admin` doit s'ouvrir par ProConnect à une adresse d'un domaine admis — ou dire qu'aucun ProConnect n'est déclaré. Les pages « Common Services » de l'espace confirment que les annuaires répondent depuis ce réseau.

## Ce qui est exposé, et ce qui ne doit pas l'être

`docker-compose.yml` publie les ports que `.env` nomme — `PORT_DOMIBUS` (la console de la passerelle), `PORT_POSTGRES` (la base), `PORT_OOTS_FRANCE` et `PORT_FAKE_FRANCE_CONNECT` sur `web` — **sur la boucle locale de la machine**, et seuls les 80 et 443 de `nginx` sur toutes ses interfaces. Deux réglages de `.env` nomment l'interface de ces publications, et valent `127.0.0.1` absents ou vides : `PUBLISH_INTERFACE` pour les trois premiers, `PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT` pour le dernier. Le navigateur de l'usager est renvoyé au faux FranceConnect+ par la démarche : donner à celui-ci un sous-domaine que le frontal mandate vers `PORT_FAKE_FRANCE_CONNECT` le sert en HTTPS sans rien ouvrir de plus — le faux ne parle pas TLS, et n'a pas à le faire. À défaut de sous-domaine, ce port doit alors être joignable, en clair : `PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT=0.0.0.0` l'ouvre, lui seul ; il ne sert que des identités de test.

> [!WARNING]
> Le pare-feu de l'hébergeur reste dû devant tout ce qui n'est pas 80 et 443 : la boucle locale protège de ce que la pile publie, pas de ce qu'un autre service de la machine écoute. Un `iptables` posé à la main n'y suffit pas pour ce que Docker publie, Docker insérant ses propres règles avant celles de l'hôte.

La passerelle, elle, a une adresse publique par nature : `/domibus/services/msh`, où un correspondant envoie ses messages. Le frontal mandate ce chemin **et lui seul** : sous le même `/domibus/` vivent la console d'administration, son API `/domibus/rest/` et le plugin WS `/domibus/services/wsplugin` par lequel `web` soumet ses messages, qu'un mot de passe serait alors seul à garder. L'exploitant atteint la console par un tunnel SSH sur `PORT_DOMIBUS`, `web` le plugin par le réseau docker.

Les annuaires centraux sont interrogés en direct, sans cache mandataire. Le [chapitre 3.4 § 4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) en recommande fortement un, pour la charge, la latence et la tenue pendant une panne de l'annuaire ; le cache de l'application (une heure, `CommonServicesQuery::CACHE_DURATION`) répond aux deux premières, et servir du périmé pendant une panne de l'annuaire d'acceptation n'a pas de valeur sur ce serveur. Un mandataire se brancherait sans code, par `EVIDENCE_BROKER_BASE_URL` et `DATA_SERVICE_DIRECTORY_BASE_URL` ; la question se repose pour la production.

Les journaux de `web` et `worker` vont dans `docker logs`, bornés par la rotation posée [à l'installation](#installer-les-outils-sur-une-machine-nue). Ceux de Domibus restent dans son conteneur, où `make logs-domibus` les suit.

## Ce qu'il faut sauvegarder

```sh
$ make backup
```

[`scripts/backup_server.sh`](../scripts/backup_server.sh) écrit sous `sauvegardes/<date UTC>/`, à la racine du dépôt — que `.gitignore` et `.dockerignore` tiennent hors du dépôt et de l'image —, tout ce que le dépôt ne reconstruit pas :

- `application.sql` — la base de l'application, volume `postgres_data` : l'état des échanges, le journal des échanges que l'article 17 impose de garder douze mois, la file des jobs. Exportée par `pg_dump`, sans propriétaire ni droits : la restauration les repose par `rails db:privileges` ;
- `passerelle.sql` — la base de Domibus, volume `shared_db_file_system`, où vivent le PMode, le compte d'accès, les filtres de message et les messages échangés ;
- `domibus.tgz` — le répertoire `./domibus`, **fichiers cachés compris** : le keystore et le truststore que la passerelle relit à chaque démarrage, sous `keystores/`, le PMode et le truststore que le Technical Support Dashboard a publiés et leurs `*.precedent`, et les règles de notification que `configure_domibus.sh` a écrites — sans `.configured`, l'image rejoue son initialisation au démarrage suivant et écrase ces règles et ces stores ;
- `nginx.tgz`, s'il existe, le répertoire `./nginx` du gabarit : la configuration éditée du frontal, le compte Let's Encrypt et les certificats, dont le renouvellement forcé compte dans les limites de l'autorité ; et `docker-compose.override.yml` s'il existe.

Chaque export se vérifie avant que la sauvegarde ne prenne son nom — la ligne de fin de chaque dump, la lecture de chaque archive — ; un export incomplet fait sortir la commande en erreur, sans laisser de répertoire. Les archives se font dans un conteneur de l'image de l'application, en `root` : `./domibus` appartient à l'utilisateur de l'image de la passerelle, et se lit sans les ACL de [l'installation](#3-installer). La machine garde les sept dernières, celles de `make backup` comme celles que `make update` prend, et jamais ne retire celle qu'a prise la dernière mise à jour. L'heure à laquelle on la lance est celle de l'exploitant : rien ne la planifie.

> [!IMPORTANT]
> **Une sauvegarde ne suffit pas à rendre le serveur : il faut les fichiers `.env*`, qu'elle ne contient jamais.** Ils portent les secrets qui déchiffrent le journal — en perdre un le rend définitivement illisible, [journal_des_echanges.md](journal_des_echanges.md) — et le mot de passe du keystore que `./domibus` porte : ils ne voyagent pas avec ce qu'ils protègent. Se gardent aussi à part le keystore de nos clés privées, `oots_acceptance_keystore.jks`, là où [`scripts/pki/`](../scripts/pki/) l'a créé, son *keystore password* et le *keypair password* de chaque clé, et la configuration d'un frontal qui tourne hors de la composition.

> [!WARNING]
> **Une sauvegarde porte, sans les chiffrer, les clés privées de la passerelle et du frontal** — `keystores/gateway_keystore.p12` dans `domibus.tgz`, les clés Let's Encrypt dans `nginx.tgz` — et une copie du journal que la purge nocturne n'atteint plus. Le répertoire n'est lisible que de l'exploitant (`umask 077`) ; où une copie part hors de la machine, et sous quelle protection, n'est pas encore écrit.

### Restaurer

```sh
$ make restore BACKUP=<date> OVERWRITE="application passerelle"   # tout
$ make restore BACKUP=<date> ONLY=application OVERWRITE=application   # la base de l'application seule
```

[`scripts/restore_server.sh`](../scripts/restore_server.sh) refuse, avant d'arrêter quoi que ce soit, une sauvegarde dont un export est tronqué ou une archive illisible, et d'écraser ce qu'`OVERWRITE` ne nomme pas : la base de l'application dès qu'elle porte une table, la base et le répertoire de la passerelle dans tous les cas — l'image de la passerelle initialise sa base dès son premier démarrage, et une base qui paraît vide ne prouve rien. Puis il arrête `web`, `worker` et `fake-france-connect` — et la passerelle pour une restauration entière —, recrée la base de l'application depuis l'export, en une seule transaction, et rejoue `rails db:privileges` sur les tables que la sauvegarde contient ; pour une restauration entière, il remplace la base de la passerelle par son export, vide `./domibus` et y désarchive le sien. `./nginx` et `docker-compose.override.yml` ne reviennent que s'ils manquent : la configuration d'un frontal qui tourne n'est pas écrasée. Les bases qu'il a dû démarrer restent démarrées. Parmi `web`, `worker`, `fake-france-connect` et la passerelle, il redémarre ce qui tournait avant lui, et rien d'autre — sauf quand la base remise précède la version de l'arbre, qui attend encore des migrations sur elle : `web`, `worker` et `fake-france-connect` restent alors arrêtés, et c'est `make rollback` qui les démarre, sur la version que la dernière mise à jour a consignée — sans elle, `make rollback` n'a rien à ramener, et c'est à l'exploitant de remettre l'arbre à une version qui ne les attend pas. De même quand elle porte des migrations que l'arbre ne connaît pas — une sauvegarde prise sur une version plus récente, restaurée après un retour : ils restent arrêtés, et `make update` ramène la version qui les porte. Une fois restauré il le dit, puis redémarre ce qui tournait, et sort en erreur si `/up` ne répond pas ou si un service redémarré ne tourne pas.

**La restauration se rejoue à blanc** sur une pile jetable, par exemple un worktree (`scripts/worktree.sh`, puis `make setup`) qui reçoit les mêmes `.env*` et la sauvegarde sous `sauvegardes/` :

```sh
$ make backup
$ docker compose down --volumes
$ make restore BACKUP=<date> OVERWRITE="application passerelle"
$ docker compose up --detach --no-deps postgres web worker
```

Le journal se relit alors dans `/admin/journal`, la fiche d'un événement affichant son sujet déchiffré : la preuve que les secrets et la sauvegarde vont ensemble.

## Mettre à jour

```sh
$ make update
```

[`scripts/update_server.sh`](../scripts/update_server.sh) enchaîne, dans cet ordre, et s'arrête au premier pas qui échoue :

1. `git pull --ff-only` — puis il se relance lui-même depuis la copie tirée, pour ne pas jouer la moitié d'une version et la moitié de la suivante. Un arbre qui ne s'avance pas en *fast-forward* a été édité sur place, et le script s'y arrête ;
2. si l'arbre a changé depuis la version que la dernière mise à jour ou le dernier retour a laissée — tiré par ce `git pull` ou à la main —, il consigne dans `sauvegardes/.mise-a-jour` cette version et garde l'image de l'application sous le tag `precedente`, ce dont `make rollback` a besoin. Une mise à jour arrêtée en chemin puis rejouée, sans `make rollback` entre les deux, ne réécrit ni l'un ni l'autre : le retour mène toujours à la dernière version qui a réussi ;
3. `make check-env` et `make check-secrets` — avant de rien construire, pour qu'une variable gagnée par un template soit nommée ici et non par un `web` qui refuse de démarrer une fois l'ancien conteneur parti. `make check-env` nomme les variables à ajouter aux `.env*`, et en avertissement celles qu'un template ne déclare plus, dont la ligne se supprime de son fichier ; les templates disent ce qu'attendent les premières, et la valeur qu'elles prennent sur un poste de développement — à ne pas recopier telle quelle, ce que `make check-secrets` vérifie pour celles qui sont des secrets ;
4. `docker compose build web`, l'étape `production` du `Dockerfile` puisque `.env.oots` porte `RAILS_ENV=production` ;
5. quand l'arbre tiré nomme pour `postgres` une version majeure plus récente que celle de la base, la montée de cette base, sauvegarde d'abord ([plus bas](#monter-la-base-de-lapplication-dune-version-majeure-de-postgresql)) ; une version plus ancienne l'arrête avant même la construction de l'image, rien n'étant arrêté ni recréé ;
6. les migrations en attente, lues par `rails db:migrate:status` sur la nouvelle image :
   - **aucune** : `rails db:prepare` pendant que l'ancienne version sert encore, jusqu'au redémarrage — sauf après une montée de PostgreSQL, qui l'a déjà arrêtée ;
   - **au moins une** : `web`, `worker` et `fake-france-connect` s'arrêtent, `make backup` prend une sauvegarde — rien ne s'écrit entre elle et la première migration —, puis `rails db:prepare` les joue. Le dépôt s'autorise une migration sans fenêtre de compatibilité ([CLAUDE.md](../CLAUDE.md#architecture-rules)) : l'ancien code ne saurait pas forcément lire le schéma qu'elle pose, et le service est coupé le temps qu'elles passent. Une sauvegarde qui échoue arrête tout, aucune migration jouée ; une migration qui échoue aussi, et la sortie nomme celles qui ont passé, celle qui a échoué, puis les deux commandes du retour, dans l'ordre — `make restore BACKUP=<celle d'avant> ONLY=application OVERWRITE=application`, puis `make rollback`. Quand cette mise à jour n'a consigné aucun départ — l'arbre n'ayant pas changé depuis la version qui tourne —, seule la restauration est proposée : il n'y a pas de version d'avant où revenir. Dans les deux cas l'application **reste arrêtée** : le dépôt est monté dans `web`, et relancer l'ancienne image lui ferait charger le code tiré ;

   puis `rails db:privileges`, qui se rejoue après chaque migration pour la raison que `lib/database_privileges.rb` donne ;
7. `make assets` ;
8. `docker compose up -d --no-deps web worker`, et `fake-france-connect` avec eux s'il a un conteneur — il emprunte le réseau de `web`, que la recréation détruit. `--no-deps` laisse la passerelle et sa base telles qu'elles tournent, même quand `docker-compose.yml` leur nomme une autre image : la commande le dit alors en finissant, et leur montée suit [la procédure plus bas](#monter-la-passerelle-dun-serveur-dont-la-base-existe) ;
9. `curl` sur `/up`, jusqu'au `200`, deux minutes au plus ([`scripts/ci/wait_for_web.sh`](../scripts/ci/wait_for_web.sh)).

**Une variable qu'aucun template ne déclare plus se supprime du `.env*` installé**, celles que `make check-env` signale au pas 3 : l'application ne la lit plus, et sa ligne laisserait croire qu'on y règle encore quelque chose. Le 2026-12-08 ([OOTS-391](https://linear.app/pole-api/issue/OOTS-391)), dix variables de `.env.oots` sont ainsi devenues des constantes du code, à la valeur que le template leur donnait : `DELAI_MAX_ATTENTE_DOMIBUS`, `DELAI_MAX_SERVICES_COMMUNS`, `DUREE_CACHE_SERVICES_COMMUNS`, `PAYS_SERVICES_COMMUNS`, `DEBIT_MAX_RESOLUTION_PAR_MINUTE`, `DELAI_REPONSE_LCM_MINUTES`, `DELAI_RESERVATION_REMISE_MINUTES`, `SUFFIXE_IDENTIFIANTS_DOMIBUS`, `IDENTIFIANT_CLIENT_FAUX_FRANCE_CONNECT` et `SECRET_CLIENT_FAUX_FRANCE_CONNECT`. Depuis [OOTS-395](https://linear.app/pole-api/issue/OOTS-395), la variable qui déclarait les deux entrées de la démarche de démonstration a disparu de même, et `make check-env` la signale : ces deux entrées sont des inscriptions en base, que `make setup` et `make update` posent ou remettent d'eux-mêmes (`rails demo:register`), à l'origine d'`OOTS_FRANCE_URL` et sous ses adresses — sans autre geste que de supprimer sa ligne.

### Passer aux noms anglais des variables

Le 2026-12-15 ([OOTS-416](https://linear.app/pole-api/issue/OOTS-416)), les variables de `.env` et de `.env.oots` ont pris les mots anglais du code qui les lit : `URL_OOTS_FRANCE` est devenue `OOTS_FRANCE_URL`, et ainsi de quarante-deux autres. Rien ne lit plus l'ancien nom. Un serveur installé avant porte encore ces lignes sous leur nom français, et deux choses se jouent dans l'ordre.

**1. Avant `make update`, ajouter chaque variable sous son nouveau nom, à côté de l'ancienne**, avec la même valeur. Sans cela, `make update` s'arrête avant d'arrêter quoi que ce soit, sur `make check-env`, qui nomme chaque variable manquante. Joué depuis la racine du dépôt, ce qui suit recopie chaque ligne sous son nouveau nom dans le fichier qui la porte, et ne touche ni à l'ancienne ni à un nouveau nom déjà présent ; la liste qu'il lit est la correspondance complète, ancien nom puis nouveau :

```sh
while read -r ancien nouveau; do
  for fichier in .env .env.oots; do
    ligne=$(sed -n "s/^$ancien=/$nouveau=/p" "$fichier" | head -n 1)
    [ -z "$ligne" ] || grep -q "^$nouveau=" "$fichier" && continue
    [ -z "$(tail -c 1 "$fichier")" ] || echo >> "$fichier"
    printf '%s\n' "$ligne" >> "$fichier"
  done
done <<'CORRESPONDANCE'
PORT_FAUX_FRANCE_CONNECT PORT_FAKE_FRANCE_CONNECT
INTERFACE_PUBLICATION_FAUX_FRANCE_CONNECT PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT
INTERFACE_PUBLICATION PUBLISH_INTERFACE
UTILISATEUR_CONTENEURS CONTAINER_USER
MOT_DE_PASSE_KEYSTORE_TRUSTSTORE KEYSTORE_TRUSTSTORE_PASSWORD
MOT_DE_PASSE_ACTIVEMQ ACTIVEMQ_PASSWORD
MOT_DE_PASSE_BASE_DE_DONNEES DATABASE_PASSWORD
AVEC_REQUETE_PIECE_JUSTIFICATIVE EVIDENCE_REQUEST_ENABLED
CLE_PRIVEE_JWK_EN_BASE64 PRIVATE_KEY_JWK_BASE64
CLE_PRIVEE_JWK_SIGNATURE_EN_BASE64 DELIVERY_SIGNING_KEY_JWK_BASE64
CLE_PRIVEE_JWK_DEMARCHE_EN_BASE64 FRANCE_CONNECT_PRIVATE_KEY_JWK_BASE64
CLE_PRIVEE_JWK_SIGNATURE_DEMARCHE_EN_BASE64 DEMO_SIGNING_KEY_JWK_BASE64
IDENTIFIANT_FOURNISSEUR_FRANCAIS FRENCH_PROVIDER_ID
TYPE_IDENTIFIANT_FOURNISSEUR_FRANCAIS FRENCH_PROVIDER_ID_SCHEME
NOM_FOURNISSEUR_FRANCAIS FRENCH_PROVIDER_NAME
URL_API_PARTICULIER API_PARTICULIER_URL
JETON_API_PARTICULIER API_PARTICULIER_TOKEN
URL_OOTS_FRANCE OOTS_FRANCE_URL
URL_FAUX_FRANCE_CONNECT FAKE_FRANCE_CONNECT_ISSUER
URL_VRAI_FRANCE_CONNECT REAL_FRANCE_CONNECT_ISSUER
IDENTIFIANT_CLIENT_VRAI_FRANCE_CONNECT REAL_FRANCE_CONNECT_CLIENT_ID
SECRET_CLIENT_VRAI_FRANCE_CONNECT REAL_FRANCE_CONNECT_CLIENT_SECRET
URL_PROCONNECT PROCONNECT_ISSUER
IDENTIFIANT_CLIENT_PROCONNECT PROCONNECT_CLIENT_ID
SECRET_CLIENT_PROCONNECT PROCONNECT_CLIENT_SECRET
DOMAINES_AGENTS_PROCONNECT PROCONNECT_AGENT_DOMAINS
ENVIRONNEMENT_SERVICES_COMMUNS COMMON_SERVICES_ENVIRONMENT
URL_BASE_EVIDENCE_BROKER EVIDENCE_BROKER_BASE_URL
URL_BASE_DATA_SERVICE_DIRECTORY DATA_SERVICE_DIRECTORY_BASE_URL
IDENTIFIANT_PARTIE_LCM LCM_PARTY
IDENTIFIANT_AUTORITE_LCM LCM_AUTHORITY_ID
TYPE_IDENTIFIANT_AUTORITE_LCM LCM_AUTHORITY_ID_SCHEME
IDENTIFIANT_EXPEDITEUR_DOMIBUS DOMIBUS_SENDER_ID
URL_BASE_DOMIBUS DOMIBUS_BASE_URL
MOT_DE_PASSE_API_REST DOMIBUS_PASSWORD
MOT_DE_PASSE_NOTIFICATION_DOMIBUS GATEWAY_NOTIFICATION_PASSWORD
CLE_CHIFFREMENT_JOURNAL AUDIT_TRAIL_PRIMARY_KEY
CLE_CHIFFREMENT_DETERMINISTE_JOURNAL AUDIT_TRAIL_DETERMINISTIC_KEY
SEL_DERIVATION_CLES_JOURNAL AUDIT_TRAIL_KEY_DERIVATION_SALT
HOTE_BASE_DE_DONNEES DATABASE_HOST
PORT_BASE_DE_DONNEES DATABASE_PORT
UTILISATEUR_APPLICATIF_BASE_DE_DONNEES APPLICATION_DATABASE_USERNAME
MOT_DE_PASSE_APPLICATIF_BASE_DE_DONNEES APPLICATION_DATABASE_PASSWORD
CORRESPONDANCE
```

Puis `make check-env`, qui ne doit plus nommer aucune variable manquante, et `make update`.

> [!WARNING]
> **D'ici l'étape 2, ne pas suivre le conseil de `make check-env`** : il signale chaque ancien nom comme une ligne qu'aucun template ne déclare, et conseille de la supprimer. `make rollback` ramène un arbre qui les lit encore, et aucune sauvegarde ne porte de `.env*` : les supprimer avant, c'est s'interdire le retour.

**2. Après, et pas avant que la mise à jour soit jugée saine, supprimer les anciens noms** de `.env` et de `.env.oots` — `make check-env` les nomme —, puis `docker compose up -d --no-deps --force-recreate web worker`, et `fake-france-connect` avec eux s'il a un conteneur.

Les variables qu'on passe aux scripts ont changé de nom en même temps, sans rien à faire sur le serveur : `make restore BACKUP=… ONLY=… OVERWRITE=…`, `make update-certifs KEY=… CERTIFICATE=… CHAIN=…`, et `PMODE_FILE`, `KEYSTORE_TRUSTSTORE_DIR` et `DOMIBUS_ADMIN_PASSWORD` pour `scripts/configure_domibus.sh`.

### Passer aux noms fixes des comptes et des bases

Le 2026-12-08 ([OOTS-402](https://linear.app/pole-api/issue/OOTS-402)), dix-neuf variables sont devenues des constantes du code ou ont disparu — les délais du chapitre 4.4.3 et leur interrupteur, la rétention du journal, le schéma du point d'accès, le destinataire d'API Particulier, les deux SIRET de la démarche de démonstration, les deux comptes entre l'application et la passerelle, les noms de la base de la passerelle, le nombre de sauvegardes et le truststore des annuaires —, et les six identifiants de la base de l'application sont ramenés à un mot de passe. `.env.domibus` et `.env.postgres` n'ont plus de template. Un serveur installé avant porte encore ces lignes et ces fichiers ; rien ne les lit plus, mais trois choses se jouent dans l'ordre.

**1. Avant `make update`, comparer.** Une base garde les comptes et le nom qu'elle a reçus à sa création : ni la mise à jour ni la suppression d'une ligne n'y renomment rien, et une base nommée autrement que le code l'attend refuse l'application à la première connexion.

| Fichier | Ce qui doit y valoir | Sinon |
| --- | --- | --- |
| `.env.postgres` | `POSTGRES_USER=oots_france`, `POSTGRES_DB=oots_france` | ramener d'abord, dans PostgreSQL, le propriétaire et la base à ces noms ; ne pas mettre à jour avant |
| `.env.domibus` | `MYSQL_DATABASE=domibus`, `MYSQL_USER=domibus`, `DB_USER=domibus` | ramener d'abord, dans MySQL, la base et le compte à ces noms ; ne pas mettre à jour avant |
| `.env.oots` | `LOGIN_API_REST=oots_ci`, `LOGIN_NOTIFICATION_DOMIBUS=domibus_push` | rejouer `scripts/configure_domibus.sh` après la mise à jour : il crée le Plugin User `oots_ci` là où il manque, et réécrit le compte des notifications — le Plugin User d'avant reste dans la passerelle, à supprimer dans sa console |
| `.env.oots`, `.env` | `DUREE_RETENTION_JOURNAL_MOIS=12`, `SAUVEGARDES_GARDEES=7`, et les délais `DELAI_*_MINUTES` et `AVEC_DELAI_EXPIRATION` à la valeur de leur template | la purge nocturne et la rotation des sauvegardes appliquent désormais douze mois et sept sauvegardes : copier à part, avant la mise à jour, ce qui dépasse et qu'on veut garder ; les délais et l'interrupteur prennent ceux du code |

> [!IMPORTANT]
> **Une base aux noms du dépôt ne demande rien de plus**, et c'est le cas de tout serveur installé par `scripts/setup_server.sh` sans les passer sur sa ligne de commande. Le renommage d'une base qui en différerait n'est pas outillé : il se fait dans son moteur, sauvegarde prise, avant la mise à jour.

**2. Pendant, ajouter le mot de passe.** `make update` s'arrête sur `make check-env`, qui nomme `DATABASE_PASSWORD` manquante dans `.env`. L'y ajouter **avec la valeur de `POSTGRES_PASSWORD` de `.env.postgres`** — celle que la base a reçue à sa création, et non une valeur neuve, qui ne changerait pas son compte —, et rien d'autre ; puis rejouer `make update`. Une fois la mise à jour passée, `docker compose up -d --no-deps mysql domibus` recrée `mysql` et `domibus` sur la nouvelle composition, sur leurs volumes.

**3. Après, et pas avant que la mise à jour soit jugée saine, supprimer.** `make rollback` ramène un arbre qui lit encore ces lignes et ces fichiers, et aucune sauvegarde ne porte de `.env*` : les supprimer avant, c'est s'interdire le retour.

- de `.env.oots` : `DELAI_EXPIRATION_REQUETEUR_MINUTES`, `DELAI_EXPIRATION_FOURNISSEUR_MINUTES`, `DELAI_REDIRECTION_REQUETEUR_MINUTES`, `DELAI_REDIRECTION_FOURNISSEUR_MINUTES`, `DELAI_PREVISUALISATION_REQUETEUR_MINUTES`, `DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES`, `AVEC_DELAI_EXPIRATION`, `DUREE_RETENTION_JOURNAL_MOIS`, `TYPE_IDENTIFIANT_EXPEDITEUR_DOMIBUS`, `SIRET_DESTINATAIRE_API_PARTICULIER`, `IDENTIFIANT_REQUETEUR_DEMARCHE`, `IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE`, `LOGIN_API_REST`, `LOGIN_NOTIFICATION_DOMIBUS`, `CERTIFICATS_SERVICES_COMMUNS`, `UTILISATEUR_BASE_DE_DONNEES`, `MOT_DE_PASSE_BASE_DE_DONNEES` et `NOM_BASE_DE_DONNEES` — `make check-env` les signale en avertissement ;
- de `.env` : `SAUVEGARDES_GARDEES` ;
- les fichiers `.env.domibus` et `.env.postgres` entiers, que `make check-env` ne lit plus.

Puis `docker compose up -d --no-deps --force-recreate web worker`, et `fake-france-connect` avec eux s'il a un conteneur. `make check-env` ne dit alors plus rien.

### Passer à l'image sans root

Une installation posée avant que l'image ne tourne sous le compte de l'hôte — serveur, poste ou worktree — garde dans le dépôt ce que root y a écrit : `tmp/`, `log/`, `public/assets`, `coverage/`. Les conteneurs, désormais sous le compte de l'hôte, ne peuvent plus y écrire, et `make assets` échoue le premier. **Avant le premier `make update` qui l'amène**, les rendre à ce compte, sans `sudo`, par un conteneur de l'image qui tourne déjà — `./domibus` et `./nginx` restent à qui les possède :

```sh
$ docker compose run --rm --no-deps --user root web find . -path ./domibus -prune -o -path ./nginx -prune -o -user 0 -exec chown "$(id -u):$(id -g)" {} +
```

Puis `make update` s'arrête sur `make check-env`, qui nomme trois variables à ajouter à `.env` :

- `CONTAINER_USER`, le compte sous lequel tournent les conteneurs, celui de l'exploitant : `echo "CONTAINER_USER=$(id -u):$(id -g)" >> .env` ;
- `PUBLISH_INTERFACE=127.0.0.1` ;
- `PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT=127.0.0.1`, ou `0.0.0.0` si le serveur sert le faux FranceConnect+ sans sous-domaine, [ce port devant alors être joignable](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre).

> [!IMPORTANT]
> **Avant cette mise à jour, faire viser `127.0.0.1` au frontal de l'hôte**, qui répondrait sinon `502` : voir [le frontal HTTPS](#4-le-frontal-https).

Un `docker-compose.override.yml` écrit pour lier les ports à `127.0.0.1` n'a plus d'objet et peut se retirer. Un frontal qui tourne hors du compose, comme celui de la machine d'acceptation, doit transmettre l'en-tête `Host` à `web` : sans lui, l'application répond `403` à tout ce qui n'est pas `/up`, et la mise à jour finit pourtant au vert.

### Revenir à la version d'avant

```sh
$ make rollback
```

[`scripts/rollback_server.sh`](../scripts/rollback_server.sh) ramène le serveur au commit que la dernière mise à jour a consigné. Il confronte d'abord la table `schema_migrations` aux migrations que ce commit connaît : si la base en porte une qu'il ignore, il la nomme, nomme la sauvegarde prise avant elle — ou dit qu'elle n'existe plus — et la commande qui la restaure, et s'arrête sans rien toucher. Il ne restaure jamais la base lui-même : restaurer efface ce qui s'est écrit depuis, le journal compris, et c'est le geste de l'exploitant. Sinon il arrête `web`, `worker` et `fake-france-connect` s'il a un conteneur, ramène l'arbre par `git reset --keep` — la branche reste `main`, et le `make update` suivant ramènera la version nouvelle —, remet l'image gardée sous son nom, rejoue `make assets` pour cet arbre, recrée ces services et attend le `200` de `/up` ; un pas qui échoue après l'arrêt le dit, l'application arrêtée. La passerelle n'est pas touchée. Le retour clôt la mise à jour : la suivante consigne son propre départ. Il refuse, avant de rien toucher, un commit qui nomme pour `postgres` une version majeure plus ancienne que celle de la base : une montée de PostgreSQL ne se traverse pas en arrière ([plus bas](#monter-la-base-de-lapplication-dune-version-majeure-de-postgresql)).

Si la mise à jour touche ce que `scripts/configure_domibus.sh` écrit dans `ws-plugin.properties`, le rejouer puis redémarrer la passerelle. Il lit ses variables dans les `.env*` —

```sh
$ scripts/configure_domibus.sh notification
$ docker compose restart domibus && scripts/ci/wait_for_domibus.sh
```

`notification` n'écrit que ce fichier, sans appeler la console. Rejoué en entier — `DOMIBUS_ADMIN_PASSWORD=… scripts/configure_domibus.sh` —, il garde le PMode du Technical Support Dashboard et la clé de la PKI, et finit par le test de connectivité. Un PMode ou des certificats nouveaux se chargent par `make update-certifs` ([plus bas](#raccorder-la-passerelle-à-lacceptation)), ou en les nommant : `PMODE_FILE` et `KEYSTORE_TRUSTSTORE_DIR`. Le [README](../README.md#configurer-domibus-en-une-commande) détaille.

### Monter la base de l'application d'une version majeure de PostgreSQL

L'image `postgres` refuse de démarrer à côté d'un cluster d'une autre version majeure ([son entrypoint](https://github.com/docker-library/postgres/blob/d01214e73b32f5c9795c54fc70ee169fbb9ea03d/19/alpine3.25/docker-entrypoint.sh)), et une version majeure ne lit pas les fichiers de la précédente : passer de l'une à l'autre demande un export et un chargement ([notes de version de PostgreSQL 19](https://www.postgresql.org/docs/19/release-19.html), « Migration to Version 19 »). Quand l'arbre tiré nomme une version plus récente que celle du cluster en service, `make update` le fait lui-même, après la construction de l'image et avant les migrations :

1. `web`, `worker` et `fake-france-connect` s'arrêtent, et ne redémarrent qu'en fin de mise à jour ;
2. `make backup` sauvegarde le cluster en service, sur l'image de **sa** version — `postgres` n'est pas recréé sur celle de l'arbre pour la prendre. Quand la mise à jour a consigné un départ, c'est la sauvegarde qu'elle consigne, et que la rétention garde ; une mise à jour rejouée après un échec garde consignée celle de la première tentative. Les migrations qui suivent n'en prennent pas de seconde : rien ne s'est écrit depuis ;
3. [`scripts/upgrade_postgres.sh`](../scripts/upgrade_postgres.sh) — `make upgrade-postgres`, qui se joue aussi seul — pose un cluster neuf de la nouvelle version dans le même volume, en `<nouvelle>/montee`, à l'abri du contrôle de l'entrypoint ; y exporte la base de l'application par le `pg_dump` de la nouvelle version, comme [la documentation de PostgreSQL le recommande](https://www.postgresql.org/docs/19/upgrading.html), et l'y charge en une seule transaction. L'export, qui contient toute la base et ses données personnelles, est écrit dans un fichier temporaire de l'hôte, effacé quand le script s'arrête, qu'il aboutisse, échoue, ou soit interrompu par une session SSH coupée ou un `Ctrl+C` ;
4. il compare les deux clusters : la liste des tables, le nombre exact de lignes de chacune, les versions de `schema_migrations`. Le moindre écart l'arrête, en nommant les tables qui diffèrent ;
5. **la bascule** : le cluster neuf prend la place `<nouvelle>/docker`, où l'image le sert, et l'ancien part en `<ancienne>/avant-montee`, où aucune image ne démarre ; `postgres` est recréé sur l'image de l'arbre, puis `rails db:privileges` repose le rôle applicatif, que l'export ne porte pas, sur les tables qui existent — une table qu'une migration en attente doit créer n'existe pas encore, et la tâche la nomme ;
6. les migrations, comme d'ordinaire, suivies d'un second passage de `rails db:privileges`, qui couvre les tables qu'elles viennent de créer.

`rails db:privileges` ne s'arrête sur une table en ajout seul manquante que si aucune migration n'attend : sur une base à jour, cette table passerait pour protégée sans l'être.

**Un échec avant la bascule laisse l'ancien cluster intact et en service** : le cluster neuf est retiré, `postgres` redémarre sur l'image de l'ancienne version, et l'application reste arrêtée. La sortie nomme le pas qui a échoué — `préparation`, `export`, `chargement`, `comparaison`, `bascule` — et les deux issues : lever la cause et relancer `make update`, qui repart du début sans nettoyage, ou `make rollback`, qui ramène l'arbre à la version qui tourne et lit le schéma sur ce même `postgres`, sans le recréer.

**Après la bascule, on corrige en avant.** Une fois la nouvelle version en service, tant que le commit consigné pour le retour nomme l'ancienne, `make rollback` refuse de le ramener — aucune image de l'ancienne version ne servirait la base — et aucune sortie de `make update` ni de `make restore` ne le propose : une migration qui échoue nomme `make restore BACKUP=<celle d'avant la montée> ONLY=application OVERWRITE=application`, qui recharge la sauvegarde dans le cluster en service, puis une mise à jour qui porte le correctif. Une mise à jour qui aboutit le dit en finissant : la base a changé de version majeure, et `make rollback` refusera de revenir. De même, `make update` refuse un arbre qui nomme une version plus ancienne que celle du cluster, avant de rien arrêter ni construire. Hors de `make update`, `make backup`, `make restore`, `make setup`, `make database` et `make database-test` refusent de démarrer `postgres` sur une autre version que celle du cluster, et nomment `make upgrade-postgres` quand l'arbre est le plus récent.

> [!WARNING]
> **L'ancien cluster reste dans le volume `postgres_data` après la bascule, avec le journal des échanges qu'il portait : une copie que la purge nocturne n'atteint plus.** La montée le dit en finissant, et nomme la commande qui le retire, à jouer une fois la nouvelle version jugée saine :
>
> ```sh
> $ docker compose run --rm --no-deps --entrypoint rm postgres -rf /var/lib/postgresql/<ancienne>/avant-montee
> ```
>
> Tant qu'il est là, une montée qui repartirait de cette même version refuse de partir.

### Monter la passerelle d'un serveur dont la base existe

`make update` ne monte jamais la passerelle : quand `docker-compose.yml` nomme pour `domibus` et `mysql` une autre image que celle qui tourne, il met l'application à jour, laisse la passerelle telle quelle et finit en renvoyant ici. La montée se fait à la main, une fois, par les scripts de montée de la Commission ([Domibus Upgrade Guides](https://docs.edelivery.tech.ec.europa.eu/domibus-upgrade/)) et **jamais par une base neuve** : la base porte le PMode, le compte d'accès, les filtres de message et les messages échangés, que `make setup` ne recréerait pas — le PMode du Technical Support Dashboard, une base neuve le remplacerait par celui d'exemple.

Ce qui suit monte la 5.2 en 5.2.2 ; [versions_domibus.md](versions_domibus.md#ce-que-la-522-a-changé-pour-ce-dépôt) dit ce que cette version change. Elle a été jouée telle quelle sur une pile locale partie de la 5.2 et portant 277 messages, qui les montrait encore après, et sur laquelle le test de bout en bout passait. Tout se lance depuis la racine du dépôt.

> [!IMPORTANT]
> La base passe de MySQL 8.0 à MySQL 8.4, sans retour arrière : un volume que MySQL 8.4 a ouvert ne s'ouvre plus en 8.0. Et la 5.2.2 démarre MySQL avec `--lower-case-table-names=1`, qu'un volume initialisé par la 5.2 refuse (`Different lower_case_table_names settings for server ('1') and data dictionary ('0')`) : la base ne se monte pas en place, elle s'exporte, puis s'importe dans un volume neuf. L'archive du volume prise à l'étape 2 est le seul retour arrière.

**1. Tirer le dépôt et compléter `.env`.** `make update` tire la version qui nomme les nouvelles images, puis s'arrête sur `make check-env`, qui nomme `MYSQL_ROOT_PASSWORD`, `MYSQL_PASSWORD` et `ACTIVEMQ_PASSWORD` : les images de la 5.2.2 ne les lisent plus que dans des secrets Docker. Les deux premiers se **recopient** de `.env.domibus`, jamais ne s'engendrent : la base garde les comptes qu'elle a reçus à sa création. Le troisième s'engendre, `openssl rand -hex 16`. Puis retirer de `.env.domibus` `MYSQL_ROOT_PASSWORD`, `MYSQL_PASSWORD` et `DB_PASS` — l'image MySQL de la 5.2.2 refuse de démarrer quand un mot de passe lui arrive aussi par une variable —, et rejouer `make update`, qui met l'application à jour et laisse la passerelle en 5.2. Les conteneurs de la passerelle gardent l'environnement de leur création, et tournent toujours.

**2. Arrêter la passerelle, puis sauvegarder.** La passerelle s'arrête d'abord, pour que l'export porte tout ce qu'elle a écrit ; la base, encore en route, s'exporte, puis s'arrête et son volume s'archive ; `./domibus` se met de côté entier, fichiers cachés compris. Chaque sauvegarde se vérifie avant de passer à la suivante — l'étape 3 détruit le volume :

```sh
$ docker compose stop -t 90 domibus
$ docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysqldump -u root --single-transaction --routines --triggers --databases "$MYSQL_DATABASE"' > <sauvegarde>/domibus-5.2.sql
$ tail -n 1 <sauvegarde>/domibus-5.2.sql                       # -- Dump completed on …, sinon s'arrêter là
$ docker compose stop mysql
$ docker volume ls --quiet --filter label=com.docker.compose.volume=shared_db_file_system   # le nom du volume, <projet>_shared_db_file_system
$ docker run --rm --entrypoint tar -v <volume>:/source:ro -v <sauvegarde>:/sauvegarde \
    code.europa.eu:4567/edelivery/docker/domibus-mysql8:5.2-JEE10 czf /sauvegarde/shared_db_file_system-5.2.tgz -C /source .
$ tar tzf <sauvegarde>/shared_db_file_system-5.2.tgz > /dev/null && echo archive lisible
$ docker compose rm --force domibus
$ mv domibus domibus.5.2 && mkdir domibus
$ setfacl -m u:"$(id -un)":rwX domibus && setfacl -d -m u:"$(id -un)":rwX domibus   # voir « 3. Installer »
```

Le délai de 90 s est celui que le guide demande pour Tomcat, au-dessus de `domibus.shutdown.timeout` et `domibus.shutdown.warning.delay` (70 s à eux deux) : l'arrêt laisse la passerelle finir ce qu'elle envoie. Les images 5.2 et 5.2.2 l'ont épuisé l'une et l'autre pendant la répétition, sans dommage.

**3. Monter la base.** Un volume neuf, que l'image 5.2.2 initialise à son schéma ; la base qu'elle y crée vide est remplacée par l'export, puis les deux scripts de montée que l'image livre se jouent dans l'ordre, et celui du plugin REST que l'image n'installe que sur une base neuve. Les commandes s'enchaînent par `&&` : la première qui échoue arrête la suite, et la passerelle ne démarre jamais sur un schéma à moitié monté — on repart alors de l'archive.

```sh
$ docker compose rm --stop --force mysql
$ docker volume rm <volume>
$ docker compose up --detach mysql && scripts/ci/wait_for_mysql.sh
$ racine() { docker compose exec -T mysql sh -c 'MYSQL_PWD="$(cat /run/secrets/secret-database-mysql-root)" mysql -u root'; }
$ passerelle() { docker compose exec -T mysql sh -c "MYSQL_PWD=\"\$(cat /run/secrets/secret-database-mysql)\" mysql -u \"\$MYSQL_USER\" \"\$MYSQL_DATABASE\" < /resources/domibus/sql-scripts/$1"; }
$ echo 'DROP DATABASE domibus' | racine \
    && racine < <sauvegarde>/domibus-5.2.sql \
    && passerelle mysql-5.2-to-5.2.1-upgrade.ddl \
    && passerelle mysql-5.2.1-to-5.2.2-upgrade.ddl \
    && passerelle rest-plugin-mysql.sql \
    && echo schéma monté
```

`DROP DATABASE` ne retire pas les droits du compte de la passerelle, que MySQL tient par le nom de la base. La procédure suit le guide de montée et les scripts, et non la page de version, qui les contredit — voir [versions_domibus.md](versions_domibus.md#ce-que-la-522-a-changé-pour-ce-dépôt).

**4. Démarrer la passerelle, et lui rendre ce que `./domibus` portait.** Sur un `./domibus` vide, l'image 5.2.2 écrit ce que le guide demande de remplacer — le WAR, les jars et les configurations des plugins, l'extension DSS, un `logback.xml` sans `shutdownHook` — et ses propres stores de démonstration. Le PMode, le compte d'accès et les filtres reviennent de la base ; le keystore et le truststore, eux, vivaient dans `./domibus/keystores`, et se rechargent depuis `domibus.5.2` — la clé de la PKI et le truststore du Technical Support Dashboard tels qu'ils étaient, sans rien retélécharger. Les fichiers que `make update-certifs` y avait déposés — le PMode publié, les `*.precedent` — reviennent aussi, et non le `logback.xml` de la 5.2, que l'image vient de remplacer :

```sh
$ docker compose up --detach --no-deps domibus && scripts/ci/wait_for_domibus.sh
$ for fichier in domibus.5.2/*.xml* domibus.5.2/keystores/*.precedent; do
    case "$fichier" in */logback.xml*) continue ;; esac
    [ -e "$fichier" ] && cp -p "$fichier" "domibus/${fichier#domibus.5.2/}"
  done
$ DOMIBUS_ADMIN_PASSWORD=… KEYSTORE_TRUSTSTORE_DIR=domibus.5.2/keystores scripts/configure_domibus.sh
$ docker compose restart -t 90 domibus && scripts/ci/wait_for_domibus.sh
```

`configure_domibus.sh` téléverse les deux stores, garde le PMode en place puisqu'il déclare `AP_FR_01`, remet `backendWSPlugin` en tête des filtres — l'image 5.2.2 installe le plugin REST à côté —, écrit la notification, et finit par le test de connectivité `AP_FR_01` → `AP_FR_01`.

**5. Vérifier.** Le test de connectivité qui clôt l'étape 4 est passé. Le keystore porte la clé d'avant — les deux empreintes sont égales :

```sh
$ for store in domibus.5.2 domibus; do
    openssl pkcs12 -legacy -in $store/keystores/gateway_keystore.p12 -nokeys -passin pass:<KEYSTORE_TRUSTSTORE_PASSWORD> | openssl x509 -noout -fingerprint -sha256
  done
```

`-legacy` parce que Java chiffre ce keystore en RC2-40, qu'OpenSSL 3 ne charge plus sans lui : sans l'option, les deux lignes répondent `unsupported` et `Could not find certificate`, quel que soit le keystore.

La page « Message Log » de la console montre les messages d'avant la montée, et `docker compose ps` les conteneurs `domibus` et `mysql` sur les images `5.2.2-JEE10`. `domibus.5.2` et les deux sauvegardes se gardent jusqu'à ce qu'un échange avec un correspondant ait abouti.

**Pour revenir en arrière**, tant que rien ne s'est échangé depuis : arrêter et retirer `domibus` et `mysql`, vider le volume et y désarchiver `shared_db_file_system-5.2.tgz` par la même commande `tar` (`xzf`), remettre `domibus.5.2` à la place de `domibus`, remettre dans `.env.domibus` les trois variables retirées, et démarrer les deux services sur la révision précédente de `docker-compose.yml`.

## Raccorder la passerelle à l'acceptation

> [!IMPORTANT]
> Ce raccordement échoue tant que le frontal ne mandate pas `/domibus/services/msh` vers la passerelle : le PMode du Technical Support Dashboard donne à `AP_FR_01` son adresse publique, et le test de connectivité qui clôt la procédure sort par elle. Le [gabarit](../nginx.template/conf/nginx.conf) du dépôt ne mandate que `web`. Et le frontal ne mandate **que** ce chemin : la console, `/domibus/rest/` et `/domibus/services/wsplugin` ne regardent que l'exploitant et `web`, voir [plus haut](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre).

Notre certificat se demande d'abord, sur le serveur et hors du dépôt, avec les deux scripts de [`scripts/pki/`](../scripts/pki/) :

```sh
$ cd <répertoire hors du dépôt>
$ <dépôt>/scripts/pki/generate_keystore.sh   # demande le keystore password, puis le keypair password
$ <dépôt>/scripts/pki/generate_csr.sh        # demande le keystore password, écrit OOTS_AP_ACC_FR_001.csr
```

Le premier crée `oots_acceptance_keystore.jks` et y engendre notre clé privée, une clé RSA de 3072 bits — le [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931#id-4.7eDeliveryProfilingandConfigurationv2.0.1%28July2026%29-4.2SecurityprofilingforuseofeDeliveryAS41.16) recommande plus de 3000 bits au § 4.2 —, sous le sujet `CN=OOTS_AP_ACC_FR_001, OU=OOTS, O=DINUM, C=FR`, les trois derniers champs étant ceux que le [§ 4.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931#id-4.7eDeliveryProfilingandConfigurationv2.0.1%28July2026%29-4.3SecurityprofilingforuseofeDeliveryAS42.0) demande au certificat d'un point d'accès ; le second en tire le CSR, qui part à la PKI eDelivery. Pour un renouvellement, les deux se rejouent dans le même répertoire : le premier ajoute au keystore une clé sous un alias neuf, `OOTS_AP_ACC_FR_001-2`, puis `-3`…, sans toucher les précédentes — celle du certificat déployé sert jusqu'à ce que le nouveau soit installé —, et le second tire le CSR de la dernière ajoutée, celle dont l'alias porte le plus haut numéro, dans `<alias>.csr`, sans jamais écraser un CSR déjà écrit. La PKI rend, dans S-CIRCABC, `OOTS_AP_ACC_FR_001.pem`, notre certificat, `OOTS_AP_ACC_FR_001-bundle.pem`, sa chaîne, et `OOTS_AP_ACC_FR_001.p7b`, les mêmes au format PKCS#7, qui ne sert pas ici.

> [!IMPORTANT]
> `oots_acceptance_keystore.jks` et ses mots de passe sont la seule copie de nos clés privées : la PKI ne les rend jamais, et sans elles le certificat ne sert à rien. Les deux scripts refusent de tourner dans un dépôt git, pour que ce fichier n'y entre jamais, et [`make backup`](#ce-quil-faut-sauvegarder) ne l'emporte pas : il se garde à part, avec ses mots de passe, hors de la machine.

Le point d'accès se déclare sur le [Technical Support Dashboard](https://tsd-acc.oots.tech.ec.europa.eu) de la Commission, que le coordinateur national ouvre à un *Technical Contact Point* — la démarche est celle du [Service Desk OOTS](https://ec.europa.eu/digital-building-blocks/sites/display/OOTS/Service+Desk). La déclaration porte la partie `AP_FR_01` sous `urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR` — celle que le DSD publie —, l'URL `https://<domaine>/domibus/services/msh`, l'adresse IP publique du serveur, et le certificat que la PKI eDelivery a rendu sur un CSR engendré ici, dont la clé privée n'a jamais quitté le serveur. Validée par un second TCP puis activée, elle fait publier par le Technical Support Dashboard un **PMode** (`AP_FR_01.xml`) et un **truststore** (`gateway_truststore.jks`, mot de passe `test123`), l'un et l'autre regénérés à chaque changement d'un point d'accès, quel que soit l'État membre : le Technical Support Dashboard le notifie, et il faut alors les recharger.

Ni l'un ni l'autre n'entre dans le dépôt : le PMode nomme les points d'accès de tous les États membres et n'est téléchargeable que par les TCP du même État. Ils vivent sur le serveur, sous `./domibus`, que `.gitignore` laisse sur place et que [la sauvegarde](#ce-quil-faut-sauvegarder) emporte.

Tout se charge par une commande, qui demande d'abord quoi mettre à jour, puis chaque fichier :

```sh
$ make update-certifs
```

- **Le PMode et le truststore** — le cas courant : le Technical Support Dashboard les régénère dès qu'un point d'accès du réseau change.
- **Notre certificat aussi** — le premier raccordement, ou un renouvellement : le keystore est reconstruit avec la clé privée qui a signé le CSR, le certificat que la PKI a rendu (`OOTS_AP_ACC_FR_001.pem`) et sa chaîne (`OOTS_AP_ACC_FR_001-bundle.pem`). La clé est dans le keystore que `scripts/pki/generate_keystore.sh` a créé avant le CSR — `oots_acceptance_keystore.jks` pour l'acceptation —, que la commande ouvre avec les deux mots de passe donnés à sa création : le *keystore password*, celui du keystore, et le *keypair password*, celui de la clé ; un fichier PEM `-----BEGIN … PRIVATE KEY-----` convient aussi. Un keystore qui porte plusieurs clés, une par CSR, les fait lister par la commande, qui marque celle du certificat et la propose par défaut ; en donnant tout à la commande, `KEY_ALIAS` la désigne.

Pour rejouer la commande sans questions, tout se donne sur sa ligne — les trois derniers seulement quand notre certificat change —, avec le *keystore password* dans `KEY_KEYSTORE_PASSWORD` et, s'il diffère, le *keypair password* dans `KEYPAIR_PASSWORD` :

```sh
$ DOMIBUS_ADMIN_PASSWORD=… KEY_KEYSTORE_PASSWORD=… make update-certifs PMODE=<AP_FR_01.xml> TRUSTSTORE=<gateway_truststore.jks> \
    KEY=<oots_acceptance_keystore.jks> CERTIFICATE=<OOTS_AP_ACC_FR_001.pem> CHAIN=<OOTS_AP_ACC_FR_001-bundle.pem>
```

[`scripts/update_certificates.sh`](../scripts/update_certificates.sh) et le script qu'il appelle lisent les identifiants dans les `.env*` ; les mots de passe qui n'y vivent pas — celui de la console, ceux du keystore de notre clé — se demandent ou se donnent. Quand notre certificat change, il lit la clé dans son keystore s'il en reçoit un, vérifie qu'elle est bien celle du certificat, puis construit le keystore sous l'alias `AP_FR_01`, au mot de passe de `KEYSTORE_TRUSTSTORE_PASSWORD` et au format PKCS#12 que `docker-compose.yml` impose. Sinon, il garde le keystore en place, et refuse de tourner s'il n'y en a pas. Il convertit le truststore publié en PKCS#12 au mot de passe de la passerelle sans toucher à ses alias, dépose le tout sous `domibus/` en gardant les précédents en `*.precedent`, le charge par `scripts/configure_domibus.sh` et redémarre la passerelle. Le chargement retire du PMode les processus où `AP_FR_01` ne figure pas — `lcmProcess`, tant que la France n'est pas déclarée pour le LCM —, que Domibus 5.2.2 refuserait sinon (`DOM_003`) ; il y ajoute `ExchangeId` et `SpecificationId`, que le [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) exige en 2.0.1 (§ 2.5.2 et § 2.6.2) et que ce PMode ne déclare pas, faute de quoi Domibus refuse tout message 2.0 (`EBMS:0010`) ; et il laisse le fichier publié intact. Il se termine par le test de connectivité `AP_FR_01` → `AP_FR_01`, que le truststore du Technical Support Dashboard permet : il porte le certificat de la France sous `ap_fr_01`.

Pour revenir à la publication précédente : remettre les `*.precedent` à leur place, puis recharger ce qu'ils remettent en place, que le script garderait sinon :

```sh
$ DOMIBUS_ADMIN_PASSWORD=… KEYSTORE_TRUSTSTORE_DIR=domibus/keystores PMODE_FILE=domibus/AP_FR_01.xml \
    scripts/configure_domibus.sh
$ docker compose restart domibus && scripts/ci/wait_for_domibus.sh
```

> [!IMPORTANT]
> Les alias du truststore ne se retouchent pas : la passerelle cherche le certificat d'un correspondant sous le nom de sa partie, exactement comme la Commission l'y a mis — c'est pourquoi elle tourne sans les profils de sécurité de Domibus, voir [domibus_context.md](domibus_context.md#concepts-clés). Rejouer `scripts/configure_domibus.sh` **sans** `KEYSTORE_TRUSTSTORE_DIR` les garde tant que le keystore porte la clé de notre point d'accès : le [README](../README.md#configurer-domibus-en-une-commande) dit quand il en engendre.
