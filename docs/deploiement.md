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
> **Ce déploiement n'est pas la production française**, dont la configuration (Ansible, durcissement système, passerelle raccordée à la PKI eDelivery) est hors de ce dépôt. Le système n'est pas homologué : n'activez `EVIDENCE_REQUEST_ENABLED` que sur un serveur de test, et jamais sur des données réelles.

## Ce qu'un serveur fait, et ce qu'il ne fait pas encore

La composition livrée installe tout sur une seule machine : l'application (`web`), son worker (`worker`), PostgreSQL, la passerelle Domibus et sa base MySQL, et `nginx` en frontal HTTPS. Une fois en place, le serveur interroge les **vrais annuaires** de la Commission (l'acceptation, voir [README](../README.md#les-annuaires-centraux)), répond sur `https://<domaine>` et ouvre l'espace d'administration.

Il ne fait pas encore ce qui suit, documenté ailleurs :

- **Le vrai FranceConnect+.** Dans la démarche de démonstration, l'usager s'identifie sur le faux FranceConnect+ du dépôt, que ce serveur lance avec la pile, en HTTP, sur des identités de test : cela suffit à montrer la démarche. Le faux est déclaré par sa seule adresse, `FAKE_FRANCE_CONNECT_ISSUER`, ses identifiants étant des constantes du code. Le vrai est déclaré **à côté** de lui, par ses trois variables `REAL_FRANCE_CONNECT_*` : on peut montrer le parcours sur des identités de test puis le tester contre le bac à sable sans reconfigurer le serveur entre les deux. [eidas_context.md](eidas_context.md#adresses-à-déclarer-à-franceconnect) dit quoi déclarer auprès de FranceConnect+.
- **Un autre État membre.** Tant que [le raccordement à l'acceptation](#raccorder-la-passerelle-à-lacceptation) n'a pas été fait, la passerelle dialogue avec elle-même : certificats auto-signés, PMode à une seule partie sur `localhost` (voir [domibus_context.md](domibus_context.md#le-pmode-dexemple)). Et il faut un `nginx` qui mandate `/domibus/services/msh` — le [gabarit](../nginx.template/conf/nginx.conf) ne mandate que `web`.
- **Être trouvé.** La France est inscrite à l'Evidence Broker et au Data Service Directory de l'acceptation sous `AP_FR_01`, mais ce point d'accès est la passerelle de démonstration : [reste_à_faire.md](reste_à_faire.md) dit où en est ce raccordement.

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

Le CPU demande peu : le trafic est machine à machine, et le seul pic est le déploiement de la webapp Domibus, quelques minutes sur un cœur à chaque démarrage de la passerelle.

L'image de l'application est celle de l'étape `production` du `Dockerfile`, mesurée en décembre 2026 : ni navigateur ni compilateur, et ses processus tournent sous le compte de l'hôte, jamais en root. `make setup` et `make update` la choisissent d'eux-mêmes dès que `.env.oots` contient `RAILS_ENV=production`. Un simple `docker compose up` sans image existante construirait l'étape d'un poste de développement, avec Chromium : elle est moins durcie, mais rien ne casse.

- **Minimum** : 2 vCPU, 4 Gio de RAM, 20 Go de disque. La pile tourne, mais il n'y a pas de marge pour construire l'image pendant qu'elle tourne.
- **Recommandé** : 2 vCPU, 8 Gio, 40 Go. Assez pour reconstruire l'image et migrer pendant que la pile tourne, sans manquer de mémoire.

> [!NOTE]
> La JVM de Domibus est lancée sans `-Xmx`, et prend donc par défaut un quart de la mémoire visible comme tas maximal, soit 1 Gio sur une machine à 4 Gio. Suffisant à vide, sans marge. Pour la limiter, ajoutez `-Xmx` à `SERVER_INIT_PROPERTIES` dans `docker-compose.yml`, que l'image injecte dans `JAVA_OPTS`.

Prérequis sur la machine : Git, `make` et Docker avec [Compose v2](https://docs.docker.com/compose/releases/migrate/) (2.24 au moins), rien d'autre ; [la section suivante](#installer-les-outils-sur-une-machine-nue) les installe. Sur le réseau : un nom de domaine qui pointe sur le serveur, les ports 80 et 443 ouverts en entrée et les autres fermés par le pare-feu de l'hébergeur (la pile ne publie les siens que sur la boucle locale, voir [plus bas](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre)), et en sortie l'accès à `code.europa.eu:4567` (les images Domibus et MySQL), à `query.cs.acc.oots.tech.ec.europa.eu` en HTTPS, à Let's Encrypt, et une **résolution DNS qui rend les enregistrements NAPTR** — sans elle, toute demande de justificatif échoue en `502`.

### Installer les outils sur une machine nue

Sur Debian (Ubuntu ne diffère que par le segment `debian` de l'adresse du dépôt), installez Docker depuis [son propre dépôt apt](https://docs.docker.com/engine/install/debian/) : il fournit Compose v2 en plugin, dans une version plus récente que celle des paquets de la distribution :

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

Puis, une fois reconnecté avec cet utilisateur, `docker compose version` doit répondre 2.24 ou plus, et `docker run --rm hello-world` doit passer sans `sudo`. Faites tout ce qui suit avec cet utilisateur, jamais en root : un `make setup` lancé en root laisse `./domibus` et les `.env*` à son nom.

> [!WARNING]
> Installez `docker-compose-plugin` (la commande `docker compose`), pas le paquet `docker-compose` de la distribution : c'est l'ancien binaire v1, que les scripts du dépôt n'appellent pas. N'installez pas `docker.io` en plus : les deux paquets entrent en conflit. Écrivez l'entrée du dépôt apt sur **une seule** ligne : un terminal qui replie une ligne collée trop longue la coupe en deux, et `apt-get update` répond `Malformed entry`.

Les journaux de `web` et `worker` vont sur la sortie standard, donc dans `docker logs` : limitez leur taille avant de lancer la pile, pour qu'ils ne remplissent pas le disque.

```sh
printf '{ "log-driver": "json-file", "log-opts": { "max-size": "50m", "max-file": "5" } }\n' > /etc/docker/daemon.json
systemctl restart docker
```

## L'ordre des opérations

`make setup` enregistre certaines valeurs à des endroits où on ne peut plus les changer sans tout refaire : le mot de passe de chaque base dans son volume, le mot de passe du keystore et du truststore dans les certificats, le compte d'accès et les identifiants de notification dans la passerelle. **Remplissez donc les fichiers d'environnement avant `make setup`.**

### 1. Cloner, et générer les fichiers d'environnement

```sh
$ git clone https://github.com/numerique-gouv/oots-france.git && cd oots-france
$ OOTS_FRANCE_URL=https://<domaine> scripts/setup_server.sh
```

Le script écrit `.env` et `.env.oots`, et ne demande presque rien : il **génère lui-même chaque secret qui peut l'être**, écrit `RAILS_ENV=production` avec le `SECRET_KEY_BASE` qui va avec, génère les quatre clés JWK, et prend partout ailleurs la valeur du template. Il exige `OOTS_FRANCE_URL`, qu'il ne peut pas deviner : un `http://localhost:3000` rendrait injoignables les trois adresses que la démarche déclare à FranceConnect+, et rien ne le signalerait avant la première authentification d'un usager. Il exige aussi le jeton d'API Particulier quand le déploiement appelle une autre adresse que le staging ([§ 2](#2-ce-quon-lui-passe-en-plus)).

> [!IMPORTANT]
> **Pour une installation de production, passez vide l'adresse du faux FranceConnect+, `FAKE_FRANCE_CONNECT_ISSUER`** : sinon le script refuse de s'exécuter avant d'écrire quoi que ce soit, et l'application refuserait de démarrer. Un déploiement est de production s'il passe `COMMON_SERVICES_ENVIRONMENT=prod` ou une `API_PARTICULIER_URL` autre que le staging : le faux y laisserait un visiteur saisir à la main l'identité d'une personne réelle. Le même critère retire le fournisseur de service de test, dont `/developpeurs` publie la clé ([espace_administration.md](espace_administration.md#inscrire-un-fournisseur-de-service)). Déclarez le vrai FranceConnect+ sur la même ligne de commande :
>
> ```sh
> $ OOTS_FRANCE_URL=https://<domaine> COMMON_SERVICES_ENVIRONMENT=prod \
>     FAKE_FRANCE_CONNECT_ISSUER= \
>     REAL_FRANCE_CONNECT_ISSUER=… REAL_FRANCE_CONNECT_CLIENT_ID=… REAL_FRANCE_CONNECT_CLIENT_SECRET=… \
>     scripts/setup_server.sh
> ```

Il génère les secrets que [`scripts/secret_variables`](../scripts/secret_variables) nomme, sauf le jeton d'API Particulier (`fourni`), chacun dans le format que son destinataire exige. Deux de ces formats sont vérifiés : Domibus refuse un compte d'accès mal formé au moment de `make setup`, et l'application refuse de démarrer avec des clés du journal mal formées. Aucun générateur ne produit de guillemet, de `$`, de `#` ni d'espace, que Compose réinterpréterait dans un `env_file` :

| Secret | Format | Générateur |
| --- | --- | --- |
| `DOMIBUS_PASSWORD` | 16 à 32 caractères, avec majuscule, minuscule, chiffre et caractère spécial, ce que Domibus exige d'un compte créé par son API REST | `echo "$(openssl rand -hex 6)Aa1!$(openssl rand -hex 6)"` |
| `AUDIT_TRAIL_PRIMARY_KEY`, `AUDIT_TRAIL_DETERMINISTIC_KEY`, `AUDIT_TRAIL_KEY_DERIVATION_SALT` | 32 caractères au moins | `openssl rand -hex 32` |
| `SECRET_KEY_BASE` | long, sans autre règle | `openssl rand -hex 64` |
| `KEYSTORE_TRUSTSTORE_PASSWORD` | sans espace | `openssl rand -hex 16` |
| les autres mots de passe (bases, dont `DATABASE_PASSWORD`, celui du propriétaire de la base de l'application, sur sa seule ligne de `.env` ; rôle applicatif ; notification, qui n'est qu'une propriété du plugin) | libres | `openssl rand -hex 16` |

Le mot de passe de la console Domibus n'est dans aucun `.env*` : changez-le à la main dans la console une fois la passerelle installée ([étape 3](#3-installer)). Sa règle est celle de la première ligne.

Il finit par `make check-secrets`, qui compare ce qu'il vient d'écrire aux valeurs de développement des templates : elles sont versionnées dans ce dépôt, et un déploiement qui en garderait une fonctionnerait comme un déploiement correct, sans rien signaler. Il refuse aussi un secret **vide**, pire encore et qu'aucune comparaison ne détecte, et une installation où un `.env*` manque, qu'il ne pourrait pas vérifier. Relancez cette commande quand vous voulez, et après toute modification à la main d'un `.env*`.

### 2. Ce qu'on lui passe en plus

Les variables que le script ne génère pas prennent la valeur de leur template, celle d'un poste de développement. Pour leur donner une autre valeur, passez-les sur la même ligne de commande, une variable par valeur ; le [template](../.env.oots.template) dit ce que chacune attend :

| Variable | Ce qu'elle vaut sur un serveur |
| --- | --- |
| `FRENCH_PROVIDER_ID`, `FRENCH_PROVIDER_ID_SCHEME`, `FRENCH_PROVIDER_NAME` | l'identifiant, son schéma et le nom du fournisseur que la France publie au Data Service Directory — sur le serveur d'acceptation `00000000-0000-0000-0000-000000000000`, `urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR` et « FR - Test Evidence Provider ». La réponse d'erreur les annonce, les justificatifs de test les nomment comme autorité émettrice, et la ligne `request_received` du journal les enregistre ; une réponse de justificatif annonce le fournisseur que la requête nomme, et ces valeurs font concorder `request_received` et `response_sent` d'un même échange quand le requêteur désigne le fournisseur que la France publie |
| `FAKE_FRANCE_CONNECT_ISSUER` — `https://<sous-domaine>/api/v2` derrière le frontal, ou `http://<domaine>:<PORT_FAKE_FRANCE_CONNECT>/api/v2` sans lui | l'émetteur du faux doit être la même adresse pour le navigateur de l'usager et pour `web`, et `localhost` ne fonctionne que sur un poste de développement. Derrière un frontal, le faux écoute `PORT_FAKE_FRANCE_CONNECT` et annonce l'adresse publique : le port reste fermé. Si cette variable est vide, l'accueil de la démarche n'affiche pas la carte du faux. **Elle doit être vide sur un déploiement de production** ([§ 1](#1-cloner-et-générer-les-fichiers-denvironnement)) : le démarrage et `make check-secrets` refusent le faux à côté de `COMMON_SERVICES_ENVIRONMENT=prod` ou d'une autre API Particulier que le staging |
| `REAL_FRANCE_CONNECT_ISSUER`, `REAL_FRANCE_CONNECT_CLIENT_ID`, `REAL_FRANCE_CONNECT_CLIENT_SECRET` | l'*issuer* et les identifiants que FranceConnect+ a délivrés à ce déploiement, bac à sable ou production ; ce que l'application en fait est dans [eidas_context.md](eidas_context.md#ce-que-ce-dépôt-en-fait-aujourdhui) |
| `PROCONNECT_ISSUER`, `PROCONNECT_CLIENT_ID`, `PROCONNECT_CLIENT_SECRET` | l'*issuer* et les identifiants que ProConnect a délivrés à ce déploiement, intégration ou production ([espace_administration.md](espace_administration.md#déclarer-proconnect)). Les trois ou aucune ; sans aucune, ce que donne le template, l'application démarre et l'espace d'administration reste fermé |
| `API_PARTICULIER_URL`, `API_PARTICULIER_TOKEN` | rien sur le serveur d'acceptation, qui appelle comme un poste de développement le staging d'[API Particulier](https://particulier.api.gouv.fr/developpeurs) avec son jeton public : c'est le seul environnement qui renvoie l'attestation PDF du statut étudiant, la production ignorant l'en-tête qui la demande tant qu'[apistration #671](https://github.com/datagouv/apistration/pull/671) n'est pas fusionnée. Le script n'exige alors pas le jeton, et `make check-secrets` admet le jeton public à côté de l'adresse du staging, et nulle part ailleurs. Un déploiement qui appelle une autre adresse doit passer le jeton que DataPass lui a délivré, sans lequel le script refuse de s'exécuter ; avec une autre adresse, le déploiement est aussi de production, et le faux FranceConnect+ est refusé ([§ 1](#1-cloner-et-générer-les-fichiers-denvironnement)) |
| `PROCONNECT_AGENT_DOMAINS` | les domaines d'adresse des utilisateurs ProConnect admis dans l'espace d'administration, `numerique.gouv.fr` par défaut |

Les noms des bases et de leurs comptes sont fixes : `oots_france` pour le propriétaire et la base de l'application, `domibus` pour la base de la passerelle et le compte avec lequel elle s'y connecte, écrits dans `docker-compose.yml`, et les mêmes sur tout déploiement. Seuls leurs mots de passe sont propres au déploiement, générés par le script. Celui de la base de l'application est écrit **une seule fois**, dans `DATABASE_PASSWORD` de `.env`, que `docker-compose.yml` passe à l'image qui crée le compte et à l'application qui s'y connecte : il n'y a pas deux fichiers à garder synchronisés.

> [!IMPORTANT]
> **`RAILS_ENV=production` change aussi ce que fait `make setup`** : avec lui, `db/seeds.rb` ne crée pas les vingt-sept échanges de démonstration. Si vous l'écrivez après coup, le serveur a déjà ces échanges dans sa base : écrivez-le ici, avant `make setup`. Et **ne le déclarez jamais vide** : un `RAILS_ENV=` sans valeur n'est pas absent pour Ruby, et les suites de tests, qui ne choisissent `test` que si la variable manque, tourneraient alors en `development`. C'est pourquoi `.env.oots.template` ne le déclare pas, et pourquoi `scripts/setup_server.sh` est seul à l'écrire.
>
> Sans `SECRET_KEY_BASE`, Rails refuse de démarrer en production (`Missing secret_key_base for 'production' environment`). En production, l'application ne lit rien dans ses *credentials* : seul l'environnement `development` en lit, pour les identifiants ProConnect d'un poste ([README](../README.md#les-identifiants-proconnect-du-poste)). Cette variable suffit, et `config/master.key` n'a pas à exister sur le serveur.

### 3. Installer

```sh
$ mkdir domibus && setfacl -m u:"$(id -un)":rwX domibus && setfacl -d -m u:"$(id -un)":rwX domibus
$ make setup
```

> [!IMPORTANT]
> **Sans les deux `setfacl`, l'utilisateur du serveur perd l'accès à `./domibus` au premier démarrage de la passerelle, et à chacun des suivants.** L'image `domibus-tomcat10` tourne sous `edelivery`, uid 1000, et son point d'entrée redonne tout le répertoire monté à cet utilisateur à chaque démarrage (`resetOwnership` dans `/data/domInstall/scripts/entrypoint.sh`, un `sudo chown -R edelivery:edelivery`), puis Tomcat y écrit avec un `umask` de 0027. Un groupe commun ne suffit donc pas : le `chown` suivant le supprime. Une entrée d'ACL nommée résiste à `chown`, et l'ACL par défaut s'applique à tout ce qui est créé ensuite dans le répertoire. Le propriétaire du répertoire peut l'écrire sans `sudo`, d'où le `mkdir` avant que la passerelle ne se l'approprie. Sur un serveur installé sans elle : `sudo setfacl -R -m u:<utilisateur>:rwX domibus && sudo setfacl -R -d -m u:<utilisateur>:rwX domibus`. Un `./domibus` recréé les perd : créez-le de la même façon.

Le script trouve les deux fichiers, les garde tels quels et vérifie seulement qu'il ne leur manque aucune variable déclarée par un template. À partir d'ici, plus rien ne passe par l'environnement : il lit le contenu de ces fichiers. Il démarre MySQL, la passerelle, PostgreSQL, construit l'image, configure la passerelle avec les identifiants lus dans les fichiers, la redémarre, applique le schéma et crée le rôle applicatif. Comptez plusieurs minutes.

Ensuite, dans la console Domibus (joignable sur le port `PORT_DOMIBUS` de la machine, donc par un tunnel SSH plutôt qu'en l'exposant), changez le mot de passe du compte `admin` et créez un second compte d'administration : [configurer_domibus_via_l_interface.md](configurer_domibus_via_l_interface.md#sécuriser-les-comptes-dadministration). Passez ensuite le nouveau mot de passe à chaque lancement de `scripts/configure_domibus.sh` par `DOMIBUS_ADMIN_PASSWORD`.

### 4. Le frontal HTTPS

Voir avec Jo.

Quel que soit le frontal, la pile attend de lui qu'il termine TLS et qu'il mandate `web` sur `PORT_OOTS_FRANCE` **en transmettant l'en-tête `Host`**. La production refuse en `403` un hôte qui n'est ni celui d'`OOTS_FRANCE_URL` ni `web`, le nom sous lequel la passerelle la notifie ; le gabarit transmet cet en-tête (`$http_host`). Rails suppose que TLS est terminé en amont (`config.assume_ssl`, `config.force_ssl`), y compris pour la passerelle, qui notifie `web` en HTTP sur le réseau docker sans que rien ne redirige cet appel. Le `nginx` de `docker-compose.yml` et son [gabarit](../nginx.template/conf/nginx.conf) sont une façon de faire parmi d'autres. Un frontal qui tourne hors du compose doit viser l'adresse sur laquelle est publié le port qu'il mandate, `127.0.0.1` tant que les variables d'interface gardent leur défaut ([Ce qui est exposé, et ce qui ne doit pas l'être](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre)). Pas `[::1]`, ni `localhost` qui peut s'y résoudre : rien n'y écoute, et le frontal répond `502`. Avec un tel frontal, ne lancez ni `nginx` ni `certbot` : la machine renouvelle elle-même les certificats, par exemple avec le `certbot.timer` du système, et le `certbot` du compose écrit dans `nginx/certbot/conf`, que ce frontal ne lit pas. Retirez un `certbot` déjà lancé avec `docker compose rm -sf certbot`, et nommez toujours les services dans `docker compose up -d` : sans nom, la commande recréerait `certbot` et le `nginx` dont il dépend, qui ne démarrerait pas, les ports 80 et 443 étant pris par le frontal.

> [!IMPORTANT]
> **Le frontal doit accepter des entêtes plus grandes que ses défauts, en réponse comme en requête.** L'application garde dans le navigateur plusieurs cookies chiffrés, de 4 Ko au plus chacun : la session, l'identité que la démarche de démonstration a obtenue de FranceConnect+ et son ID Token (deux paires quand un même navigateur ouvre la démarche sur la console et sur le site public, ce qui peut dépasser à lui seul les 8 Ko par défaut), l'ID Token ProConnect, le départ de l'identification de l'espace de prévisualisation et ses verdicts. En réponse, le tampon d'entêtes de nginx fait 4 Ko pour le bloc entier : il est dépassé dès que la démarche identifie un usager, et la page renvoie un `502`, avec `upstream sent too big header` dans le journal d'erreur du frontal, alors que Rails avait bien produit la page. En requête, l'en-tête `Cookie` qui les renvoie tous doit tenir dans un tampon de [`large_client_header_buffers`](https://nginx.org/en/docs/http/ngx_http_core_module.html#large_client_header_buffers), 8 Ko par défaut, faute de quoi nginx répond `400`. Le gabarit du dépôt contient les `proxy_buffer_size`, `proxy_buffers`, `proxy_busy_buffers_size` et `large_client_header_buffers` nécessaires ; pour un frontal qui tourne hors du compose, comme celui de la machine d'acceptation, ou pour un autre frontal, réglez l'équivalent à la main.

> [!IMPORTANT]
> **Lancez `make assets` à l'installation et à chaque mise à jour.** Propshaft ne sert rien en production (son réglage `config.assets.server` ne s'applique qu'en développement et en test) et, sans cette compilation, les pages s'affichent sans style ni icône. Les fichiers sont écrits dans `public/assets`, dans le dépôt déployé, que la composition monte par-dessus l'image : les compiler à la construction de l'image ne servirait à rien.

```sh
$ make assets
$ docker compose up -d web worker fake-france-connect
```

Ce sont les trois services de `make up`, mais lancés en arrière-plan ; `make up` les garde au premier plan, ce qui convient à un poste de développement. Les bases et la passerelle démarrent par dépendance ; `make logs` suit `web` et `worker`, `make down` arrête tout en gardant les volumes.

Seuls `nginx` et `certbot`, les deux services du frontal, sont déclarés `restart: unless-stopped` dans `docker-compose.yml` : après un redémarrage de la machine, le reste ne redémarre pas seul. Ajoutez ce réglage aux six autres services dans `docker-compose.override.yml`, que Compose charge automatiquement. Avec le démon activé par `systemctl enable`, la pile redémarre alors avec la machine :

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

On y entre par ProConnect, et uniquement par lui : déclarez ce déploiement sur l'[espace partenaires](https://partenaires.proconnect.gouv.fr/docs/fournisseur-service), avec ses deux adresses de retour et un algorithme asymétrique, puis renseignez les trois variables dans `.env.oots` et redémarrez `web` ([espace_administration.md](espace_administration.md#déclarer-proconnect) dit quoi déclarer). Tant qu'aucun ProConnect n'est déclaré, la page de connexion l'indique et n'affiche aucun bouton ; le reste de l'application tourne.

Tout utilisateur ProConnect admis peut alors consulter les annuaires ; le journal, les jobs et les points d'accès restent fermés tant que vous n'avez pas **nommé le premier administrateur**, en console (les seeds ne nomment personne en production) :

```sh
make console
> Administrator.appoint('prenom.nom@numerique.gouv.fr')
```

[espace_administration.md](espace_administration.md#nommer-les-administrateurs) dit comment en nommer d'autres et les révoquer, et [comment inviter](espace_administration.md#inviter-une-adresse-hors-domaine) une adresse hors des domaines admis.

### 6. Vérifier

```sh
$ curl -s https://<domaine>/up                                                     # 200
$ curl -s -X POST https://<domaine>/api/v1/evidence_requests -H 'Content-Type: application/json' -d '{}'
{"code":"invalid_token","error":"Le jeton doit être envoyé dans l'en-tête Authorization: Bearer."}
```

Le `401` montre que le serveur écoute, mais rien sur la passerelle. Dans la console Domibus, « Connection Monitoring » doit afficher `AP_FR_01` en vert, et `https://<domaine>/admin` doit s'ouvrir par ProConnect pour une adresse d'un domaine admis, ou indiquer qu'aucun ProConnect n'est déclaré. Les pages « Common Services » de l'espace confirment que les annuaires répondent depuis ce réseau.

## Ce qui est exposé, et ce qui ne doit pas l'être

`docker-compose.yml` publie les ports que `.env` nomme (`PORT_DOMIBUS` pour la console de la passerelle, `PORT_POSTGRES` pour la base, `PORT_OOTS_FRANCE` et `PORT_FAKE_FRANCE_CONNECT` sur `web`) **sur la boucle locale de la machine**, et seuls les 80 et 443 de `nginx` sur toutes ses interfaces. Deux réglages de `.env` choisissent l'interface de ces publications, et valent `127.0.0.1` s'ils sont absents ou vides : `PUBLISH_INTERFACE` pour les trois premiers, `PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT` pour le dernier. La démarche renvoie le navigateur de l'usager vers le faux FranceConnect+ : donnez à celui-ci un sous-domaine que le frontal mandate vers `PORT_FAKE_FRANCE_CONNECT`, et il est servi en HTTPS sans rien ouvrir de plus (le faux ne gère pas TLS, et n'en a pas besoin). Sans sous-domaine, ce port doit être joignable, en clair : `PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT=0.0.0.0` l'ouvre, lui seul ; il ne sert que des identités de test.

> [!WARNING]
> Gardez le pare-feu de l'hébergeur devant tout ce qui n'est pas 80 et 443 : la boucle locale protège de ce que la pile publie, pas de ce qu'un autre service de la machine écoute. Une règle `iptables` écrite à la main ne suffit pas pour ce que Docker publie, car Docker insère ses propres règles avant celles de l'hôte.

La passerelle, elle, a une adresse publique par nature : `/domibus/services/msh`, où un correspondant envoie ses messages. Le frontal mandate ce chemin **et lui seul** : sous le même `/domibus/` se trouvent la console d'administration, son API `/domibus/rest/` et le plugin WS `/domibus/services/wsplugin` par lequel `web` soumet ses messages, qu'un simple mot de passe protégerait alors. L'équipe OOTS-France atteint la console par un tunnel SSH sur `PORT_DOMIBUS`, `web` le plugin par le réseau docker.

Les annuaires centraux sont interrogés en direct, sans cache mandataire. Le [chapitre 3.4 § 4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) en recommande fortement un, pour la charge, la latence et la tenue pendant une panne de l'annuaire ; le cache de l'application (une heure, `CommonServicesQuery::CACHE_DURATION`) couvre les deux premières, et servir des réponses périmées pendant une panne de l'annuaire d'acceptation n'a pas d'intérêt sur ce serveur. Un mandataire se brancherait sans code, par `EVIDENCE_BROKER_BASE_URL` et `DATA_SERVICE_DIRECTORY_BASE_URL` ; la question est à réexaminer pour la production.

Les journaux de `web` et `worker` vont dans `docker logs`, limités par la rotation réglée [à l'installation](#installer-les-outils-sur-une-machine-nue). Ceux de Domibus restent dans son conteneur, où `make logs-domibus` les suit.

## Ce qu'il faut sauvegarder

```sh
$ make backup
```

[`scripts/backup_server.sh`](../scripts/backup_server.sh) écrit sous `sauvegardes/<date UTC>/`, à la racine du dépôt (que `.gitignore` et `.dockerignore` excluent du dépôt et de l'image), tout ce que le dépôt ne reconstruit pas :

- `application.sql` — la base de l'application, volume `postgres_data` : l'état des échanges, le journal des échanges que l'article 17 impose de garder douze mois, la file des jobs. Exportée par `pg_dump`, sans propriétaire ni droits : la restauration les recrée par `rails db:privileges` ;
- `passerelle.sql` — la base de Domibus, volume `shared_db_file_system`, qui contient le PMode, le compte d'accès, les filtres de message et les messages échangés ;
- `domibus.tgz` — le répertoire `./domibus`, **fichiers cachés compris** : le keystore et le truststore que la passerelle relit à chaque démarrage, sous `keystores/`, le PMode et le truststore que le Technical Support Dashboard a publiés et leurs `*.precedent`, et les règles de notification que `configure_domibus.sh` a écrites. Sans `.configured`, l'image refait son initialisation au démarrage suivant et écrase ces règles et ces stores ;
- `nginx.tgz`, s'il existe, le répertoire `./nginx` du gabarit : la configuration éditée du frontal, le compte Let's Encrypt et les certificats, dont le renouvellement forcé compte dans les limites de l'autorité ; et `docker-compose.override.yml` s'il existe.

Le script vérifie chaque export (la ligne de fin de chaque dump, la lecture de chaque archive) avant de donner son nom définitif à la sauvegarde ; un export incomplet fait sortir la commande en erreur, sans laisser de répertoire. Les archives sont faites dans un conteneur de l'image de l'application, en `root` : `./domibus` appartient à l'utilisateur de l'image de la passerelle, et il est lu sans les ACL de [l'installation](#3-installer). La machine garde les sept dernières sauvegardes, celles de `make backup` comme celles que `make update` prend, et ne supprime jamais celle de la dernière mise à jour. C'est à l'équipe OOTS-France de lancer la commande : rien ne la planifie.

> [!IMPORTANT]
> **Les fichiers `.env*` ne sont jamais dans la sauvegarde, et sans eux elle ne suffit pas à reconstruire le serveur : gardez-les à part.** Ils contiennent les secrets qui déchiffrent le journal (en perdre un le rend définitivement illisible, [journal_des_echanges.md](journal_des_echanges.md)) et le mot de passe du keystore de `./domibus` : ils ne sont pas stockés avec ce qu'ils protègent. Gardez aussi le keystore de nos clés privées, `oots_acceptance_keystore.jks`, là où [`scripts/pki/`](../scripts/pki/) l'a créé, son *keystore password* et le *keypair password* de chaque clé, et la configuration d'un frontal qui tourne hors de la composition.

> [!WARNING]
> **Une sauvegarde contient, sans les chiffrer, les clés privées de la passerelle et du frontal** (`keystores/gateway_keystore.p12` dans `domibus.tgz`, les clés Let's Encrypt dans `nginx.tgz`) et une copie du journal que la purge nocturne ne touche plus. Le répertoire n'est lisible que par le compte de l'équipe OOTS-France (`umask 077`). Ce document ne dit pas encore où envoyer une copie hors de la machine, ni comment la protéger.

### Restaurer

```sh
$ make restore BACKUP=<date> OVERWRITE="application passerelle"   # tout
$ make restore BACKUP=<date> ONLY=application OVERWRITE=application   # la base de l'application seule
```

[`scripts/restore_server.sh`](../scripts/restore_server.sh) procède ainsi :

1. Avant d'arrêter quoi que ce soit, il refuse une sauvegarde dont un export est tronqué ou une archive illisible, et refuse d'écraser ce qu'`OVERWRITE` ne nomme pas : la base de l'application dès qu'elle contient une table, la base et le répertoire de la passerelle dans tous les cas (l'image de la passerelle initialise sa base dès son premier démarrage, et une base qui paraît vide ne prouve rien).
2. Il arrête `web`, `worker` et `fake-france-connect`, et la passerelle pour une restauration entière.
3. Il recrée la base de l'application depuis l'export, en une seule transaction, et relance `rails db:privileges` sur les tables que la sauvegarde contient.
4. Pour une restauration entière, il remplace la base de la passerelle par son export, vide `./domibus` et y désarchive le sien. `./nginx` et `docker-compose.override.yml` ne sont restaurés que s'ils manquent : la configuration d'un frontal qui tourne n'est pas écrasée.
5. Il laisse démarrées les bases qu'il a dû démarrer. Parmi `web`, `worker`, `fake-france-connect` et la passerelle, il redémarre ce qui tournait avant lui, et rien d'autre.

Deux cas font exception au redémarrage. Si la base restaurée est antérieure à la version de l'arbre, qui attend encore des migrations sur elle, `web`, `worker` et `fake-france-connect` restent arrêtés, et `make rollback` les démarre sur la version que la dernière mise à jour a consignée ; sans cette version, `make rollback` n'a rien à ramener, et c'est à l'équipe OOTS-France de ramener l'arbre à une version qui n'attend pas ces migrations. De même, si la base contient des migrations que l'arbre ne connaît pas (une sauvegarde prise sur une version plus récente, restaurée après un retour), ils restent arrêtés, et `make update` ramène la version qui les contient.

Une fois la restauration faite, il l'indique, et sort en erreur si `/up` ne répond pas ou si un service redémarré ne tourne pas.

**Testez la restauration à blanc** sur une pile jetable, par exemple un worktree (`scripts/worktree.sh`, puis `make setup`) qui reçoit les mêmes `.env*` et la sauvegarde sous `sauvegardes/` :

```sh
$ make backup
$ docker compose down --volumes
$ make restore BACKUP=<date> OVERWRITE="application passerelle"
$ docker compose up --detach --no-deps postgres web worker
```

Relisez alors le journal dans `/admin/journal` : si la fiche d'un événement affiche son sujet déchiffré, les secrets correspondent bien à la sauvegarde.

## Mettre à jour

```sh
$ make update
```

[`scripts/update_server.sh`](../scripts/update_server.sh) enchaîne, dans cet ordre, et s'arrête au premier pas qui échoue :

1. `git pull --ff-only`, puis il se relance lui-même depuis la copie tirée, pour ne pas exécuter la moitié d'une version et la moitié de la suivante. Un arbre qui ne peut pas avancer en *fast-forward* a été modifié sur place, et le script s'y arrête ;
2. si l'arbre a changé depuis la version que la dernière mise à jour ou le dernier retour a laissée (tiré par ce `git pull` ou à la main), il enregistre cette version dans `sauvegardes/.mise-a-jour` et garde l'image de l'application sous le tag `precedente`, ce dont `make rollback` a besoin. Une mise à jour arrêtée en chemin puis relancée, sans `make rollback` entre les deux, ne réécrit ni l'un ni l'autre : le retour mène toujours à la dernière version qui a réussi ;
3. `make check-env` et `make check-secrets`, avant de rien construire, pour qu'une variable ajoutée à un template soit signalée ici et non par un `web` qui refuse de démarrer une fois l'ancien conteneur arrêté. `make check-env` nomme les variables à ajouter aux `.env*` et, en avertissement, celles qu'un template ne déclare plus, dont il faut supprimer la ligne. Les templates disent ce qu'attendent les premières, et la valeur qu'elles prennent sur un poste de développement, à ne pas recopier telle quelle : `make check-secrets` le vérifie pour celles qui sont des secrets ;
4. `docker compose build web`, l'étape `production` du `Dockerfile` puisque `.env.oots` contient `RAILS_ENV=production` ;
5. quand l'arbre tiré nomme pour `postgres` une version majeure plus récente que celle de la base, la montée de version de cette base, après une sauvegarde ([plus bas](#monter-la-base-de-lapplication-dune-version-majeure-de-postgresql)) ; une version plus ancienne l'arrête avant même la construction de l'image, sans rien arrêter ni recréer ;
6. les migrations en attente, lues par `rails db:migrate:status` sur la nouvelle image :
   - **aucune** : `rails db:prepare` pendant que l'ancienne version sert encore, jusqu'au redémarrage, sauf après une montée de version de PostgreSQL, qui l'a déjà arrêtée ;
   - **au moins une** : `web`, `worker` et `fake-france-connect` s'arrêtent, `make backup` prend une sauvegarde (rien ne s'écrit entre elle et la première migration), puis `rails db:prepare` exécute les migrations. Le dépôt s'autorise une migration sans fenêtre de compatibilité ([CLAUDE.md](../CLAUDE.md#architecture-rules)) : l'ancien code ne saurait pas forcément lire le nouveau schéma, et le service est coupé le temps des migrations. Si la sauvegarde échoue, tout s'arrête avant la première migration. Si une migration échoue, tout s'arrête aussi, et la sortie nomme celles qui ont réussi, celle qui a échoué, puis les deux commandes du retour, dans l'ordre : `make restore BACKUP=<celle d'avant> ONLY=application OVERWRITE=application`, puis `make rollback`. Quand cette mise à jour n'a enregistré aucun départ (l'arbre n'ayant pas changé depuis la version qui tourne), seule la restauration est proposée : il n'y a pas de version précédente où revenir. Dans les deux cas l'application **reste arrêtée** : le dépôt est monté dans `web`, et relancer l'ancienne image lui ferait charger le code tiré ;

   puis `rails db:privileges`, relancé après chaque migration pour la raison que donne `lib/database_privileges.rb` ;
7. `make assets` ;
8. `docker compose up -d --no-deps web worker`, et `fake-france-connect` avec eux s'il a un conteneur : il utilise le réseau de `web`, que la recréation détruit. `--no-deps` laisse la passerelle et sa base tourner telles quelles, même quand `docker-compose.yml` leur nomme une autre image : la commande le signale alors à la fin, et leur montée de version suit [la procédure plus bas](#monter-la-passerelle-dun-serveur-dont-la-base-existe) ;
9. `curl` sur `/up`, jusqu'au `200`, deux minutes au plus ([`scripts/ci/wait_for_web.sh`](../scripts/ci/wait_for_web.sh)).

**Supprimez du `.env*` installé toute variable qu'aucun template ne déclare plus** (celles que `make check-env` signale au pas 3) : l'application ne la lit plus, et sa ligne laisserait croire qu'elle règle encore quelque chose. Le 2026-12-08 ([OOTS-391](https://linear.app/pole-api/issue/OOTS-391)), dix variables de `.env.oots` sont ainsi devenues des constantes du code, à la valeur que le template leur donnait : `DELAI_MAX_ATTENTE_DOMIBUS`, `DELAI_MAX_SERVICES_COMMUNS`, `DUREE_CACHE_SERVICES_COMMUNS`, `PAYS_SERVICES_COMMUNS`, `DEBIT_MAX_RESOLUTION_PAR_MINUTE`, `DELAI_REPONSE_LCM_MINUTES`, `DELAI_RESERVATION_REMISE_MINUTES`, `SUFFIXE_IDENTIFIANTS_DOMIBUS`, `IDENTIFIANT_CLIENT_FAUX_FRANCE_CONNECT` et `SECRET_CLIENT_FAUX_FRANCE_CONNECT`. Depuis [OOTS-395](https://linear.app/pole-api/issue/OOTS-395), la variable qui déclarait les deux entrées de la démarche de démonstration a disparu de même, et `make check-env` la signale : ces deux entrées sont des inscriptions en base, que `make setup` et `make update` créent ou mettent à jour d'eux-mêmes (`rails demo:register`), à l'origine d'`OOTS_FRANCE_URL` et sous ses adresses. Il suffit de supprimer sa ligne.

### Passer aux noms anglais des variables

Le 2026-12-15 ([OOTS-416](https://linear.app/pole-api/issue/OOTS-416)), les variables de `.env` et de `.env.oots` ont pris les mots anglais du code qui les lit : `URL_OOTS_FRANCE` est devenue `OOTS_FRANCE_URL`, et ainsi de quarante-deux autres. Rien ne lit plus l'ancien nom. Un serveur installé avant cette date a encore ces lignes sous leur nom français. Procédez dans cet ordre.

**1. Avant `make update`, ajoutez chaque variable sous son nouveau nom, à côté de l'ancienne**, avec la même valeur. Sinon, `make update` s'arrête avant d'arrêter quoi que ce soit, sur `make check-env`, qui nomme chaque variable manquante. Lancé depuis la racine du dépôt, le script suivant recopie chaque ligne sous son nouveau nom dans le fichier qui la contient, et ne touche ni à l'ancienne ni à un nouveau nom déjà présent ; la liste qu'il lit est la correspondance complète, ancien nom puis nouveau :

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
> **Jusqu'à l'étape 2, ne suivez pas le conseil de `make check-env`** : il signale chaque ancien nom comme une ligne qu'aucun template ne déclare, et conseille de la supprimer. `make rollback` ramène un arbre qui les lit encore, et aucune sauvegarde ne contient de `.env*` : les supprimer avant rendrait le retour en arrière impossible.

**2. Une fois la mise à jour jugée saine, et pas avant, supprimez les anciens noms** de `.env` et de `.env.oots` (`make check-env` les nomme), puis `docker compose up -d --no-deps --force-recreate web worker`, et `fake-france-connect` avec eux s'il a un conteneur.

Les variables que l'on passe aux scripts ont changé de nom en même temps, sans rien à faire sur le serveur : `make restore BACKUP=… ONLY=… OVERWRITE=…`, `make update-certifs KEY=… CERTIFICATE=… CHAIN=…`, et `PMODE_FILE`, `KEYSTORE_TRUSTSTORE_DIR` et `DOMIBUS_ADMIN_PASSWORD` pour `scripts/configure_domibus.sh`.

### Passer aux noms fixes des comptes et des bases

Le 2026-12-08 ([OOTS-402](https://linear.app/pole-api/issue/OOTS-402)), dix-neuf variables sont devenues des constantes du code ou ont disparu : les délais du chapitre 4.4.3 et leur interrupteur, la rétention du journal, le schéma du point d'accès, le destinataire d'API Particulier, les deux SIRET de la démarche de démonstration, les deux comptes entre l'application et la passerelle, les noms de la base de la passerelle, le nombre de sauvegardes et le truststore des annuaires. Les six identifiants de la base de l'application sont ramenés à un mot de passe. `.env.domibus` et `.env.postgres` n'ont plus de template. Un serveur installé avant cette date a encore ces lignes et ces fichiers ; rien ne les lit plus, mais procédez dans cet ordre.

**1. Avant `make update`, comparez.** Une base garde les comptes et le nom qu'elle a reçus à sa création : ni la mise à jour ni la suppression d'une ligne n'y renomment rien, et une base nommée autrement que ce que le code attend refuse l'application à la première connexion.

| Fichier | Ce qui doit y valoir | Sinon |
| --- | --- | --- |
| `.env.postgres` | `POSTGRES_USER=oots_france`, `POSTGRES_DB=oots_france` | renommez d'abord, dans PostgreSQL, le propriétaire et la base ; ne mettez pas à jour avant |
| `.env.domibus` | `MYSQL_DATABASE=domibus`, `MYSQL_USER=domibus`, `DB_USER=domibus` | renommez d'abord, dans MySQL, la base et le compte ; ne mettez pas à jour avant |
| `.env.oots` | `LOGIN_API_REST=oots_ci`, `LOGIN_NOTIFICATION_DOMIBUS=domibus_push` | relancez `scripts/configure_domibus.sh` après la mise à jour : il crée le Plugin User `oots_ci` s'il manque, et réécrit le compte des notifications. L'ancien Plugin User reste dans la passerelle : supprimez-le dans sa console |
| `.env.oots`, `.env` | `DUREE_RETENTION_JOURNAL_MOIS=12`, `SAUVEGARDES_GARDEES=7`, et les délais `DELAI_*_MINUTES` et `AVEC_DELAI_EXPIRATION` à la valeur de leur template | la purge nocturne et la rotation des sauvegardes appliquent désormais douze mois et sept sauvegardes : avant la mise à jour, copiez à part ce qui dépasse et que vous voulez garder ; les délais et l'interrupteur prennent les valeurs du code |

> [!IMPORTANT]
> **Une base aux noms du dépôt ne demande rien de plus**, et c'est le cas de tout serveur installé par `scripts/setup_server.sh` sans passer ces noms sur sa ligne de commande. Aucun outil ne renomme une base qui en différerait : renommez-la dans son moteur, après une sauvegarde, avant la mise à jour.

**2. Pendant, ajoutez le mot de passe.** `make update` s'arrête sur `make check-env`, qui signale `DATABASE_PASSWORD` manquante dans `.env`. Ajoutez-la **avec la valeur de `POSTGRES_PASSWORD` de `.env.postgres`** (celle que la base a reçue à sa création ; une valeur neuve ne changerait pas son compte), et rien d'autre ; puis relancez `make update`. Une fois la mise à jour terminée, `docker compose up -d --no-deps mysql domibus` recrée `mysql` et `domibus` sur la nouvelle composition, sur leurs volumes.

**3. Une fois la mise à jour jugée saine, et pas avant, supprimez.** `make rollback` ramène un arbre qui lit encore ces lignes et ces fichiers, et aucune sauvegarde ne contient de `.env*` : les supprimer avant rendrait le retour en arrière impossible.

- de `.env.oots` : `DELAI_EXPIRATION_REQUETEUR_MINUTES`, `DELAI_EXPIRATION_FOURNISSEUR_MINUTES`, `DELAI_REDIRECTION_REQUETEUR_MINUTES`, `DELAI_REDIRECTION_FOURNISSEUR_MINUTES`, `DELAI_PREVISUALISATION_REQUETEUR_MINUTES`, `DELAI_PREVISUALISATION_FOURNISSEUR_MINUTES`, `AVEC_DELAI_EXPIRATION`, `DUREE_RETENTION_JOURNAL_MOIS`, `TYPE_IDENTIFIANT_EXPEDITEUR_DOMIBUS`, `SIRET_DESTINATAIRE_API_PARTICULIER`, `IDENTIFIANT_REQUETEUR_DEMARCHE`, `IDENTIFIANT_REQUETEUR_DEMONSTRATION_PUBLIQUE`, `LOGIN_API_REST`, `LOGIN_NOTIFICATION_DOMIBUS`, `CERTIFICATS_SERVICES_COMMUNS`, `UTILISATEUR_BASE_DE_DONNEES`, `MOT_DE_PASSE_BASE_DE_DONNEES` et `NOM_BASE_DE_DONNEES` — `make check-env` les signale en avertissement ;
- de `.env` : `SAUVEGARDES_GARDEES` ;
- les fichiers `.env.domibus` et `.env.postgres` entiers, que `make check-env` ne lit plus.

Puis `docker compose up -d --no-deps --force-recreate web worker`, et `fake-france-connect` avec eux s'il a un conteneur. `make check-env` ne dit alors plus rien.

### Passer à l'image sans root

Une installation faite avant que l'image ne tourne sous le compte de l'hôte (serveur, poste ou worktree) garde dans le dépôt ce que root y a écrit : `tmp/`, `log/`, `public/assets`, `coverage/`. Les conteneurs, désormais sous le compte de l'hôte, ne peuvent plus y écrire, et `make assets` échoue le premier. **Avant le premier `make update` qui l'amène**, redonnez-les à ce compte, sans `sudo`, par un conteneur de l'image qui tourne déjà (`./domibus` et `./nginx` gardent leur propriétaire) :

```sh
$ docker compose run --rm --no-deps --user root web find . -path ./domibus -prune -o -path ./nginx -prune -o -user 0 -exec chown "$(id -u):$(id -g)" {} +
```

`make update` s'arrête ensuite sur `make check-env`, qui nomme trois variables à ajouter à `.env` :

- `CONTAINER_USER`, le compte sous lequel tournent les conteneurs, celui de l'équipe OOTS-France : `echo "CONTAINER_USER=$(id -u):$(id -g)" >> .env` ;
- `PUBLISH_INTERFACE=127.0.0.1` ;
- `PUBLISH_INTERFACE_FAKE_FRANCE_CONNECT=127.0.0.1`, ou `0.0.0.0` si le serveur sert le faux FranceConnect+ sans sous-domaine, [ce port devant alors être joignable](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre).

> [!IMPORTANT]
> **Avant cette mise à jour, faites viser `127.0.0.1` au frontal de l'hôte**, qui répondrait sinon `502` : voir [le frontal HTTPS](#4-le-frontal-https).

Un `docker-compose.override.yml` écrit pour lier les ports à `127.0.0.1` ne sert plus et peut être supprimé. Un frontal qui tourne hors du compose, comme celui de la machine d'acceptation, doit transmettre l'en-tête `Host` à `web` : sans lui, l'application répond `403` à tout ce qui n'est pas `/up`, et la mise à jour se termine pourtant sans erreur.

### Revenir à la version d'avant

```sh
$ make rollback
```

[`scripts/rollback_server.sh`](../scripts/rollback_server.sh) ramène le serveur au commit que la dernière mise à jour a consigné. Il compare d'abord la table `schema_migrations` aux migrations que ce commit connaît : si la base en contient une qu'il ignore, il la nomme, nomme la sauvegarde prise avant elle (ou indique qu'elle n'existe plus) et la commande qui la restaure, et s'arrête sans rien toucher. Il ne restaure jamais la base lui-même : restaurer efface ce qui a été écrit depuis, journal compris, et c'est à l'équipe OOTS-France de le décider. Sinon il arrête `web`, `worker` et `fake-france-connect` s'il a un conteneur, ramène l'arbre par `git reset --keep` (la branche reste `main`, et le `make update` suivant ramènera la nouvelle version), redonne son nom à l'image gardée, relance `make assets` pour cet arbre, recrée ces services et attend le `200` de `/up`. Si une étape échoue après l'arrêt, il le signale et laisse l'application arrêtée. La passerelle n'est pas touchée. Le retour clôt la mise à jour : la suivante enregistre son propre départ. Avant de rien toucher, il refuse un commit qui nomme pour `postgres` une version majeure plus ancienne que celle de la base : une montée de version de PostgreSQL ne peut pas être annulée ([plus bas](#monter-la-base-de-lapplication-dune-version-majeure-de-postgresql)).

Si la mise à jour modifie ce que `scripts/configure_domibus.sh` écrit dans `ws-plugin.properties`, relancez-le puis redémarrez la passerelle. Il lit ses variables dans les `.env*` :

```sh
$ scripts/configure_domibus.sh notification
$ docker compose restart domibus && scripts/ci/wait_for_domibus.sh
```

`notification` n'écrit que ce fichier, sans appeler la console. Lancé en entier (`DOMIBUS_ADMIN_PASSWORD=… scripts/configure_domibus.sh`), il garde le PMode du Technical Support Dashboard et la clé de la PKI, et finit par le test de connectivité. Pour charger un nouveau PMode ou de nouveaux certificats, utilisez `make update-certifs` ([plus bas](#raccorder-la-passerelle-à-lacceptation)), ou nommez-les : `PMODE_FILE` et `KEYSTORE_TRUSTSTORE_DIR`. Le [README](../README.md#configurer-domibus-en-une-commande) donne le détail.

### Monter la base de l'application d'une version majeure de PostgreSQL

L'image `postgres` refuse de démarrer à côté d'un cluster d'une autre version majeure ([son entrypoint](https://github.com/docker-library/postgres/blob/d01214e73b32f5c9795c54fc70ee169fbb9ea03d/19/alpine3.25/docker-entrypoint.sh)), et une version majeure ne lit pas les fichiers de la précédente : passer de l'une à l'autre demande un export et un chargement ([notes de version de PostgreSQL 19](https://www.postgresql.org/docs/19/release-19.html), « Migration to Version 19 »). Quand l'arbre tiré nomme une version plus récente que celle du cluster en service, `make update` le fait lui-même, après la construction de l'image et avant les migrations :

1. `web`, `worker` et `fake-france-connect` s'arrêtent, et ne redémarrent qu'en fin de mise à jour ;
2. `make backup` sauvegarde le cluster en service, sur l'image de **sa** version (`postgres` n'est pas recréé sur celle de l'arbre pour la prendre). Quand la mise à jour a enregistré un départ, elle enregistre cette sauvegarde, que la rotation garde ; une mise à jour relancée après un échec garde celle de la première tentative. Les migrations qui suivent n'en prennent pas de seconde : rien ne s'est écrit depuis ;
3. [`scripts/upgrade_postgres.sh`](../scripts/upgrade_postgres.sh) (`make upgrade-postgres`, qui se lance aussi seul) crée un cluster neuf de la nouvelle version dans le même volume, en `<nouvelle>/montee`, à l'écart du contrôle de l'entrypoint ; il exporte la base de l'application par le `pg_dump` de la nouvelle version, comme [la documentation de PostgreSQL le recommande](https://www.postgresql.org/docs/19/upgrading.html), et l'y charge en une seule transaction. L'export, qui contient toute la base et ses données personnelles, est écrit dans un fichier temporaire de l'hôte, effacé quand le script s'arrête, qu'il aboutisse, échoue, ou soit interrompu par une session SSH coupée ou un `Ctrl+C` ;
4. il compare les deux clusters : la liste des tables, le nombre exact de lignes de chacune, les versions de `schema_migrations`. Le moindre écart l'arrête, en nommant les tables qui diffèrent ;
5. **la bascule** : le cluster neuf prend la place `<nouvelle>/docker`, où l'image le sert, et l'ancien est déplacé en `<ancienne>/avant-montee`, où aucune image ne démarre ; `postgres` est recréé sur l'image de l'arbre, puis `rails db:privileges` recrée les droits du rôle applicatif, que l'export ne contient pas, sur les tables qui existent (une table qu'une migration en attente doit créer n'existe pas encore, et la tâche la nomme) ;
6. les migrations, comme d'ordinaire, suivies d'un second passage de `rails db:privileges`, qui couvre les tables qu'elles viennent de créer.

`rails db:privileges` ne s'arrête sur une table en ajout seul manquante que si aucune migration n'attend : sur une base à jour, cette table passerait pour protégée sans l'être.

**Un échec avant la bascule laisse l'ancien cluster intact et en service** : le cluster neuf est supprimé, `postgres` redémarre sur l'image de l'ancienne version, et l'application reste arrêtée. La sortie nomme l'étape qui a échoué (`préparation`, `export`, `chargement`, `comparaison`, `bascule`) et les deux façons d'en sortir : corriger la cause et relancer `make update`, qui repart du début sans nettoyage, ou `make rollback`, qui ramène l'arbre à la version qui tourne et lit le schéma sur ce même `postgres`, sans le recréer.

**Après la bascule, corrigez par une nouvelle version.** Une fois la nouvelle version en service, tant que le commit enregistré pour le retour nomme l'ancienne, `make rollback` refuse de le ramener (aucune image de l'ancienne version ne servirait la base), et aucune sortie de `make update` ni de `make restore` ne le propose : une migration qui échoue nomme `make restore BACKUP=<celle d'avant la montée> ONLY=application OVERWRITE=application`, qui recharge la sauvegarde dans le cluster en service, puis une mise à jour qui apporte le correctif. Une mise à jour qui aboutit l'indique à la fin : la base a changé de version majeure, et `make rollback` refusera de revenir. De même, `make update` refuse un arbre qui nomme une version plus ancienne que celle du cluster, avant de rien arrêter ni construire. Hors de `make update`, `make backup`, `make restore`, `make setup`, `make database` et `make database-test` refusent de démarrer `postgres` sur une autre version que celle du cluster, et nomment `make upgrade-postgres` quand l'arbre est le plus récent.

> [!WARNING]
> **L'ancien cluster reste dans le volume `postgres_data` après la bascule, avec le journal des échanges qu'il contenait : une copie que la purge nocturne ne touche plus.** La montée de version le signale à la fin, et nomme la commande qui le supprime, à lancer une fois la nouvelle version jugée saine :
>
> ```sh
> $ docker compose run --rm --no-deps --entrypoint rm postgres -rf /var/lib/postgresql/<ancienne>/avant-montee
> ```
>
> Tant qu'il est là, une nouvelle montée depuis cette même version refuse de démarrer.

### Monter la passerelle d'un serveur dont la base existe

`make update` ne change jamais la version de la passerelle : quand `docker-compose.yml` nomme pour `domibus` et `mysql` une autre image que celle qui tourne, il met l'application à jour, laisse la passerelle telle quelle et renvoie à cette section. Faites la montée de version à la main, une fois, avec les scripts de montée de la Commission ([Domibus Upgrade Guides](https://docs.edelivery.tech.ec.europa.eu/domibus-upgrade/)), et **jamais en repartant d'une base neuve** : la base contient le PMode, le compte d'accès, les filtres de message et les messages échangés, que `make setup` ne recréerait pas ; une base neuve remplacerait notamment le PMode du Technical Support Dashboard par celui d'exemple.

Ce qui suit monte la 5.2 en 5.2.2 ; [versions_domibus.md](versions_domibus.md#changements-de-la-522) dit ce que cette version change. Elle a été testée telle quelle sur une pile locale en 5.2 qui contenait 277 messages : ils s'affichaient toujours après la montée, et le test de bout en bout passait. Lancez tout depuis la racine du dépôt.

> [!IMPORTANT]
> La base passe de MySQL 8.0 à MySQL 8.4, sans retour arrière : un volume que MySQL 8.4 a ouvert ne s'ouvre plus en 8.0. Et la 5.2.2 démarre MySQL avec `--lower-case-table-names=1`, qu'un volume initialisé par la 5.2 refuse (`Different lower_case_table_names settings for server ('1') and data dictionary ('0')`) : la base doit donc être exportée, puis importée dans un volume neuf. L'archive du volume prise à l'étape 2 est le seul moyen de revenir en arrière.

**1. Tirer le dépôt et compléter `.env`.** `make update` tire la version qui nomme les nouvelles images, puis s'arrête sur `make check-env`, qui nomme `MYSQL_ROOT_PASSWORD`, `MYSQL_PASSWORD` et `ACTIVEMQ_PASSWORD` : les images de la 5.2.2 ne les lisent plus que dans des secrets Docker. **Recopiez** les deux premiers depuis `.env.domibus`, sans jamais en générer de nouveaux : la base garde les comptes qu'elle a reçus à sa création. Générez le troisième avec `openssl rand -hex 16`. Supprimez ensuite de `.env.domibus` `MYSQL_ROOT_PASSWORD`, `MYSQL_PASSWORD` et `DB_PASS` (l'image MySQL de la 5.2.2 refuse de démarrer quand un mot de passe lui arrive aussi par une variable), et relancez `make update`, qui met l'application à jour et laisse la passerelle en 5.2. Les conteneurs de la passerelle gardent l'environnement de leur création, et tournent toujours.

**2. Arrêter la passerelle, puis sauvegarder.** Arrêtez d'abord la passerelle, pour que l'export contienne tout ce qu'elle a écrit. Exportez ensuite la base, qui tourne encore, puis arrêtez-la et archivez son volume. Mettez `./domibus` de côté en entier, fichiers cachés compris. Vérifiez chaque sauvegarde avant de passer à la suivante, car l'étape 3 détruit le volume :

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

Le délai de 90 s est celui que le guide demande pour Tomcat, au-dessus de `domibus.shutdown.timeout` et `domibus.shutdown.warning.delay` (70 s à eux deux) : l'arrêt laisse la passerelle finir ce qu'elle envoie. Les images 5.2 et 5.2.2 ont toutes deux utilisé tout ce délai pendant le test, sans dommage.

**3. Monter la base.** Créez un volume neuf, que l'image 5.2.2 initialise à son schéma. Remplacez la base vide qu'elle y crée par l'export, puis lancez dans l'ordre les deux scripts de montée que l'image fournit, et celui du plugin REST, que l'image n'installe que sur une base neuve. Les commandes sont enchaînées par `&&` : la première qui échoue arrête la suite, et la passerelle ne démarre jamais sur un schéma à moitié monté. Repartez alors de l'archive.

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

`DROP DATABASE` ne supprime pas les droits du compte de la passerelle, que MySQL rattache au nom de la base. La procédure suit le guide de montée et les scripts, et non la page de version, qui les contredit — voir [versions_domibus.md](versions_domibus.md#changements-de-la-522).

**4. Démarrer la passerelle, et lui redonner ce que `./domibus` contenait.** Sur un `./domibus` vide, l'image 5.2.2 écrit ce que le guide demande de remplacer (le WAR, les jars et les configurations des plugins, l'extension DSS, un `logback.xml` sans `shutdownHook`) et ses propres stores de démonstration. Le PMode, le compte d'accès et les filtres sont relus dans la base. Le keystore et le truststore étaient dans `./domibus/keystores` : rechargez-les depuis `domibus.5.2`, avec la clé de la PKI et le truststore du Technical Support Dashboard tels qu'ils étaient, sans rien retélécharger. Recopiez aussi les fichiers que `make update-certifs` y avait déposés (le PMode publié, les `*.precedent`), mais pas le `logback.xml` de la 5.2, que l'image vient de remplacer :

```sh
$ docker compose up --detach --no-deps domibus && scripts/ci/wait_for_domibus.sh
$ for fichier in domibus.5.2/*.xml* domibus.5.2/keystores/*.precedent; do
    case "$fichier" in */logback.xml*) continue ;; esac
    [ -e "$fichier" ] && cp -p "$fichier" "domibus/${fichier#domibus.5.2/}"
  done
$ DOMIBUS_ADMIN_PASSWORD=… KEYSTORE_TRUSTSTORE_DIR=domibus.5.2/keystores scripts/configure_domibus.sh
$ docker compose restart -t 90 domibus && scripts/ci/wait_for_domibus.sh
```

`configure_domibus.sh` téléverse les deux stores, garde le PMode en place puisqu'il déclare `AP_FR_01`, replace `backendWSPlugin` en tête des filtres (l'image 5.2.2 installe le plugin REST à côté), écrit la notification, et finit par le test de connectivité `AP_FR_01` → `AP_FR_01`.

**5. Vérifier.** Le test de connectivité qui clôt l'étape 4 a réussi. Le keystore contient la clé d'avant : les deux empreintes sont égales.

```sh
$ for store in domibus.5.2 domibus; do
    openssl pkcs12 -legacy -in $store/keystores/gateway_keystore.p12 -nokeys -passin pass:<KEYSTORE_TRUSTSTORE_PASSWORD> | openssl x509 -noout -fingerprint -sha256
  done
```

`-legacy` parce que Java chiffre ce keystore en RC2-40, qu'OpenSSL 3 ne charge plus sans lui : sans l'option, les deux lignes répondent `unsupported` et `Could not find certificate`, quel que soit le keystore.

La page « Message Log » de la console affiche les messages d'avant la montée, et `docker compose ps` les conteneurs `domibus` et `mysql` sur les images `5.2.2-JEE10`. Gardez `domibus.5.2` et les deux sauvegardes jusqu'à ce qu'un échange avec un correspondant ait abouti.

**Pour revenir en arrière**, tant que rien n'a été échangé depuis : arrêtez et supprimez `domibus` et `mysql`, videz le volume et désarchivez-y `shared_db_file_system-5.2.tgz` par la même commande `tar` (`xzf`), replacez `domibus.5.2` à la place de `domibus`, rajoutez dans `.env.domibus` les trois variables supprimées, et démarrez les deux services sur la révision précédente de `docker-compose.yml`.

## Raccorder la passerelle à l'acceptation

> [!IMPORTANT]
> Ce raccordement échoue tant que le frontal ne mandate pas `/domibus/services/msh` vers la passerelle : le PMode du Technical Support Dashboard donne à `AP_FR_01` son adresse publique, et le test de connectivité qui clôt la procédure sort par elle. Le [gabarit](../nginx.template/conf/nginx.conf) du dépôt ne mandate que `web`. Et le frontal ne mandate **que** ce chemin : la console, `/domibus/rest/` et `/domibus/services/wsplugin` ne servent qu'à l'équipe OOTS-France et à `web`, voir [plus haut](#ce-qui-est-exposé-et-ce-qui-ne-doit-pas-lêtre).

Demandez d'abord notre certificat, sur le serveur et hors du dépôt, avec les deux scripts de [`scripts/pki/`](../scripts/pki/) :

```sh
$ cd <répertoire hors du dépôt>
$ <dépôt>/scripts/pki/generate_keystore.sh   # demande le keystore password, puis le keypair password
$ <dépôt>/scripts/pki/generate_csr.sh        # demande le keystore password, écrit OOTS_AP_ACC_FR_001.csr
```

Le premier crée `oots_acceptance_keystore.jks` et y génère notre clé privée, une clé RSA de 3072 bits (le [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931#id-4.7eDeliveryProfilingandConfigurationv2.0.1%28July2026%29-4.2SecurityprofilingforuseofeDeliveryAS41.16) recommande plus de 3000 bits au § 4.2), sous le sujet `CN=OOTS_AP_ACC_FR_001, OU=OOTS, O=DINUM, C=FR`, les trois derniers champs étant ceux que le [§ 4.3](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931#id-4.7eDeliveryProfilingandConfigurationv2.0.1%28July2026%29-4.3SecurityprofilingforuseofeDeliveryAS42.0) demande au certificat d'un point d'accès ; le second en tire le CSR, à envoyer à la PKI eDelivery. Pour un renouvellement, relancez les deux dans le même répertoire : le premier ajoute au keystore une clé sous un nouvel alias, `OOTS_AP_ACC_FR_001-2`, puis `-3`…, sans toucher aux précédentes (celle du certificat déployé sert jusqu'à ce que le nouveau soit installé), et le second tire le CSR de la dernière ajoutée, celle dont l'alias a le plus haut numéro, dans `<alias>.csr`, sans jamais écraser un CSR déjà écrit. La PKI renvoie, dans S-CIRCABC, `OOTS_AP_ACC_FR_001.pem`, notre certificat, `OOTS_AP_ACC_FR_001-bundle.pem`, sa chaîne, et `OOTS_AP_ACC_FR_001.p7b`, les mêmes au format PKCS#7, qui ne sert pas ici.

> [!IMPORTANT]
> `oots_acceptance_keystore.jks` et ses mots de passe sont la seule copie de nos clés privées : la PKI ne les renvoie jamais, et sans elles le certificat ne sert à rien. Les deux scripts refusent de tourner dans un dépôt git, pour que ce fichier n'y soit jamais commité, et [`make backup`](#ce-quil-faut-sauvegarder) ne le sauvegarde pas : gardez-le à part, avec ses mots de passe, hors de la machine.

Déclarez le point d'accès sur le [Technical Support Dashboard](https://tsd-acc.oots.tech.ec.europa.eu) de la Commission, auquel le coordinateur national donne accès à un *Technical Contact Point* (la démarche est celle du [Service Desk OOTS](https://ec.europa.eu/digital-building-blocks/sites/display/OOTS/Service+Desk)). La déclaration contient la partie `AP_FR_01` sous `urn:oasis:names:tc:ebcore:partyid-type:unregistered:FR` (celle que le DSD publie), l'URL `https://<domaine>/domibus/services/msh`, l'adresse IP publique du serveur, et le certificat que la PKI eDelivery a renvoyé pour un CSR généré ici, dont la clé privée n'a jamais quitté le serveur. Une fois validée par un second TCP puis activée, le Technical Support Dashboard publie un **PMode** (`AP_FR_01.xml`) et un **truststore** (`gateway_truststore.jks`, mot de passe `test123`), régénérés l'un et l'autre à chaque changement d'un point d'accès, quel que soit l'État membre : le Technical Support Dashboard envoie alors une notification, et il faut les recharger.

Ni l'un ni l'autre n'est versionné : le PMode nomme les points d'accès de tous les États membres et n'est téléchargeable que par les TCP du même État. Ils sont sur le serveur, sous `./domibus`, que `.gitignore` exclut et que [la sauvegarde](#ce-quil-faut-sauvegarder) inclut.

Une seule commande charge tout ; elle demande d'abord quoi mettre à jour, puis chaque fichier :

```sh
$ make update-certifs
```

- **Le PMode et le truststore**, le cas courant : le Technical Support Dashboard les régénère dès qu'un point d'accès du réseau change.
- **Notre certificat aussi**, au premier raccordement ou à un renouvellement : le keystore est reconstruit avec la clé privée qui a signé le CSR, le certificat que la PKI a rendu (`OOTS_AP_ACC_FR_001.pem`) et sa chaîne (`OOTS_AP_ACC_FR_001-bundle.pem`). La clé est dans le keystore que `scripts/pki/generate_keystore.sh` a créé avant le CSR (`oots_acceptance_keystore.jks` pour l'acceptation), que la commande ouvre avec les deux mots de passe donnés à sa création : le *keystore password*, celui du keystore, et le *keypair password*, celui de la clé ; un fichier PEM `-----BEGIN … PRIVATE KEY-----` convient aussi. Si le keystore contient plusieurs clés, une par CSR, la commande les liste, marque celle du certificat et la propose par défaut ; si vous passez tout sur la ligne de commande, `KEY_ALIAS` la désigne.

Pour lancer la commande sans questions, passez tout sur sa ligne (les trois derniers seulement quand notre certificat change), avec le *keystore password* dans `KEY_KEYSTORE_PASSWORD` et, s'il diffère, le *keypair password* dans `KEYPAIR_PASSWORD` :

```sh
$ DOMIBUS_ADMIN_PASSWORD=… KEY_KEYSTORE_PASSWORD=… make update-certifs PMODE=<AP_FR_01.xml> TRUSTSTORE=<gateway_truststore.jks> \
    KEY=<oots_acceptance_keystore.jks> CERTIFICATE=<OOTS_AP_ACC_FR_001.pem> CHAIN=<OOTS_AP_ACC_FR_001-bundle.pem>
```

[`scripts/update_certificates.sh`](../scripts/update_certificates.sh) et le script qu'il appelle lisent les identifiants dans les `.env*` ; ils demandent les mots de passe qui n'y sont pas (celui de la console, ceux du keystore de notre clé), sauf si vous les passez. Quand notre certificat change, il lit la clé dans son keystore s'il en reçoit un, vérifie qu'elle est bien celle du certificat, puis construit le keystore sous l'alias `AP_FR_01`, au mot de passe de `KEYSTORE_TRUSTSTORE_PASSWORD` et au format PKCS#12 que `docker-compose.yml` impose. Sinon, il garde le keystore en place, et refuse de tourner s'il n'y en a pas. Il convertit le truststore publié en PKCS#12 au mot de passe de la passerelle sans toucher à ses alias, dépose le tout sous `domibus/` en gardant les précédents en `*.precedent`, le charge par `scripts/configure_domibus.sh` et redémarre la passerelle. Le chargement supprime du PMode les processus où `AP_FR_01` ne figure pas (`lcmProcess`, tant que la France n'est pas déclarée pour le LCM), que Domibus 5.2.2 refuserait sinon (`DOM_003`) ; il y ajoute `ExchangeId` et `SpecificationId`, que le [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) exige en 2.0.1 (§ 2.5.2 et § 2.6.2) et que ce PMode ne déclare pas, faute de quoi Domibus refuse tout message 2.0 (`EBMS:0010`) ; et il laisse le fichier publié intact. Il se termine par le test de connectivité `AP_FR_01` → `AP_FR_01`, que le truststore du Technical Support Dashboard permet : il contient le certificat de la France sous `ap_fr_01`.

Pour revenir à la publication précédente, renommez les `*.precedent` à la place des fichiers actuels, puis rechargez-les (sinon le script garderait ce qui est chargé) :

```sh
$ DOMIBUS_ADMIN_PASSWORD=… KEYSTORE_TRUSTSTORE_DIR=domibus/keystores PMODE_FILE=domibus/AP_FR_01.xml \
    scripts/configure_domibus.sh
$ docker compose restart domibus && scripts/ci/wait_for_domibus.sh
```

> [!IMPORTANT]
> Ne modifiez pas les alias du truststore : la passerelle cherche le certificat d'un correspondant sous le nom de sa partie, tel que la Commission l'y a mis (c'est aussi pourquoi elle tourne sans les profils de sécurité de Domibus, voir [domibus_context.md](domibus_context.md#concepts-clés)). Relancer `scripts/configure_domibus.sh` **sans** `KEYSTORE_TRUSTSTORE_DIR` conserve les stores tant que le keystore contient la clé de notre point d'accès : le [README](../README.md#configurer-domibus-en-une-commande) dit quand il en génère.
