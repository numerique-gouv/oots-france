# Sécurité réseau et transport vers les Common Services

> Ce document confronte le [chapitre 3.7 des TDD](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932927) — *Common Services Network and Transport Security*, v2.0.1 — à ce que fait ce dépôt quand il interroge l'*Evidence Broker* et le *Data Service Directory*. Chaque exigence y reçoit un verdict, et ce qui la satisfait est nommé. Pour la vérification de la signature détachée des réponses, qui relève du [chapitre 3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932954) et pas de celui-ci, voir `CommonServicesSignature`.

## Un profil TLS défini en un seul endroit

`config/initializers/tls_profile.rb` ajoute en préfixe à `OpenSSL::SSL::SSLContext#set_params` un module `TlsProfile`, qui applique quatre valeurs par défaut sous celles de l'appelant : le plancher `TLS1_2_VERSION`, la liste des suites TLS 1.2 augmentée des deux CCM du §3.3, les quatre suites TLS 1.3 dont `TLS_AES_128_CCM_SHA256`, et une liste de groupes d'où `ffdhe2048` a disparu. Ce module, et non le réglage par défaut de l'image de base, décide de ce que la France offre à la poignée de main.

Les quatre connexions sortantes (`CommonServicesQuery`, `CodeListClient`, `EvidenceForwarder`, `JwksFetcher`) sont des connexions [Faraday](https://lostisland.github.io/faraday/) sur l'adaptateur `net_http`, sans option `ssl:`, car aucune option ne permet de définir ce profil. `Faraday::SSLOptions` et `Net::HTTP::SSL_ATTRIBUTES` connaissent `ciphers` et `min_version`, mais aucun des deux ne connaît `ciphersuites` ni la liste des groupes. Et `Net::HTTP#connect` construit lui-même son `SSLContext`, puis passe à `set_params` un hash construit dans une variable locale : il n'y a donc ni contexte à injecter ni option à transmettre. `set_params` est le seul appel qu'il fait à chaque fois : le préfixer couvre les quatre connexions d'un coup, ainsi qu'une cinquième ajoutée plus tard sans y penser.

> [!IMPORTANT]
> Le profil s'applique à tous les contextes TLS que le processus ouvre, donc au-delà des seules connexions aux Common Services que régit ce chapitre : `DomibusClient` joint la passerelle par `DOMIBUS_BASE_URL`, une URL `https://` dans un déploiement réel, et hérite donc du profil. C'est voulu : `Net::HTTP` ne permet pas de régler TLS connexion par connexion, et sur cette connexion-là le profil ne fait que durcir : trois suites ajoutées et aucune supprimée, un plancher de version relevé, un seul groupe écarté parce qu'il est sous le plancher recommandé, et les cinq courbes du §3.4 toujours offertes. Le profil eDelivery du [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931), qui régit ce saut, exige lui aussi TLS 1.2 au minimum.

### Relever le profil : image nue et profil appliqué

Les listes exactes se lisent dans le `ClientHello` que le client envoie. Pour capturer celui de l'image nue, point de départ qui permet de mesurer ce que le profil ajoute, faites dialoguer un contexte OpenSSL Ruby par défaut avec un `s_server -trace`, dans l'image épinglée elle-même :

```sh
docker run --rm ruby:4.0.10-slim sh -c '
cd /tmp
openssl req -x509 -newkey rsa:3072 -keyout k.pem -out c.pem -days 2 -nodes -subj "/CN=localhost" >/dev/null 2>&1
(openssl s_server -cert c.pem -key k.pem -accept 4433 -trace -www > trace.txt 2>&1 &)
sleep 2
ruby -ropenssl -rsocket -e "
  ctx = OpenSSL::SSL::SSLContext.new
  ctx.set_params(verify_mode: OpenSSL::SSL::VERIFY_NONE)
  s = OpenSSL::SSL::SSLSocket.new(TCPSocket.new(\"127.0.0.1\", 4433), ctx)
  s.connect; puts s.ssl_version; s.close"
sed -n "/cipher_suites (len=/,/compression_methods/p;/extension_type=supported_/,+12p" trace.txt'
```

Une poignée de main réelle contre l'instance d'acceptation confirme le résultat : `openssl s_client -connect query.cs.acc.oots.tech.ec.europa.eu:443` négocie **TLSv1.3 / TLS_AES_128_GCM_SHA256**, certificat vérifié (`Verify return code: 0 (ok)`), signature du pair `ecdsa_secp384r1_sha384`.

Pour lire ce que l'application offre vraiment, c'est-à-dire le profil appliqué, refaites la même capture en chargeant l'initializer : `bundle exec rails runner` dans le conteneur `web`, avec le même `s_server -trace` en face. Les trois suites CCM y sont : `TLS_AES_128_CCM_SHA256` après les trois suites TLS 1.3 par défaut, et les deux `ECDHE-ECDSA-…-CCM` en fin de liste, dans l'ordre de préférence du chapitre. `supported_groups` est réduit à `X25519MLKEM768, x25519, secp256r1, x448, secp384r1, secp521r1, ffdhe3072`, sans le premier quand l'OpenSSL lié ne le connaît pas.

> [!IMPORTANT]
> **Le profil dépend de l'OpenSSL lié au processus, pas de la version de Ruby épinglée.** Les trois setters n'échouent pas de la même façon : `ciphers=` et `ciphersuites=` **ignorent sans erreur** un nom qu'ils ne reconnaissent pas et gardent le reste (une suite peut donc manquer sans avertissement), tandis que `SSL_CTX_set1_groups_list` **rejette la liste entière** sur un seul nom inconnu. Comme le profil s'applique à tout contexte du processus, un groupe inconnu ferait échouer *toutes* les connexions sortantes : c'est pourquoi `TlsProfile` filtre les groupes par ce que le build accepte, et pourquoi `X25519MLKEM768`, apparu dans OpenSSL 3.5, est offert là où il existe et absent ailleurs, sans que la conformité au §3.4 en dépende. Un runner d'intégration continue nu et l'image `ruby:4.0.10-slim` n'ont pas le même OpenSSL.

`spec/initializers/tls_profile_spec.rb` garantit le profil : il lit les suites offertes par un contexte réel, et il fait échouer une poignée de main en boucle locale contre un serveur borné à TLS 1.1 puis contre un serveur n'offrant que `ffdhe2048`. Chaque refus y est accompagné de sa contre-épreuve, la même poignée de main par un contexte sans le profil, qui réussit. Sans elle, la suite pourrait passer au vert grâce à la seule tolérance d'OpenSSL, dont ce dépôt ne dépend plus.

## Le tableau des verdicts

| Exigence | Force | Ce que fait la configuration réelle | Verdict |
| --- | --- | --- | --- |
| §3.1 — « *It MUST be possible to configure the accepted TLS version(s) in the TLS implementation* » | MUST | La possibilité existe et **elle est exercée** : `TlsProfile::PROFILE` définit `min_version: OpenSSL::SSL::TLS1_2_VERSION`. | **satisfaite** |
| §3.1 — « *It MUST be possible to configure accepted TLS cipher suites in the TLS implementation* » | MUST | Idem : le profil définit `ciphers` et `ciphersuites`, les deux listes que le §3.3 vise. | **satisfaite** |
| §3.2 — « *MUST NOT use SSL 3.0, TLS 1.0 and 1.1* » | MUST NOT | Le plancher vient du profil, pas du réglage par défaut de l'image : une poignée de main contre un serveur borné à TLS 1.1 échoue, y compris sur un contexte dont les réglages propres l'accepteraient ; c'est ce que vérifie `spec/initializers/tls_profile_spec.rb`. | **satisfaite** |
| §3.2 — « *MUST therefore at a minimum support TLS 1.2* » | MUST | TLS 1.2 est annoncé et négocié avec succès contre un serveur qui n'offre que lui. | **satisfaite** |
| §3.2 — « *SHOULD support the use of TLS 1.3* » | SHOULD | TLS 1.3 est annoncé en premier et effectivement négocié avec `query.cs.acc.oots.tech.ec.europa.eu`. | **satisfaite** |
| §3.3 — suites TLS 1.3 : `TLS_AES_128_GCM_SHA256`, `TLS_AES_256_GCM_SHA384`, `TLS_AES_128_CCM_SHA256`, plus `TLS_CHACHA20_POLY1305_SHA256` en option | SHOULD | Les quatre sont offertes : `TlsProfile::CIPHERSUITES` reprend les trois suites par défaut d'OpenSSL et y ajoute `TLS_AES_128_CCM_SHA256`, qui n'en faisait pas partie. | **satisfaite** |
| §3.3 — suites TLS 1.2 à confidentialité persistante énumérées par le chapitre | SHOULD | Les six sont offertes : aux quatre `ECDHE_{ECDSA,RSA}_AES{128,256}_GCM_SHA{256,384}` par défaut, `TlsProfile::CIPHERS` ajoute `ECDHE-ECDSA-AES256-CCM` et `ECDHE-ECDSA-AES128-CCM`. Le client offre aussi des suites que le chapitre n'énumère pas et qu'OpenSSL offrait déjà, ce que le §3.3 permet explicitement — « *Further cipher suites may be used when following specific regulations.* » | **satisfaite** |
| §3.4 — courbes : `secp256r1`, `secp384r1`, `secp521r1`, `x25519`, `x448` | SHOULD | Les cinq sont dans `TlsProfile::GROUPS`, précédées de `X25519MLKEM768` là où l'OpenSSL lié le connaît : c'est un groupe hybride post-quantique, que le chapitre ne nomme pas et n'interdit pas. | **satisfaite** |
| §3.4 — « *at least ffdhe3072 should be used* » | SHOULD | `ffdhe3072` est le seul groupe à corps fini offert : `ffdhe2048` a été supprimé de la liste et ne peut donc plus être préféré. | **satisfaite** |
| §3.5 — profil de certificat (`digitalSignature`, `serverAuth` obligatoires, `clientAuth` interdit, `cA = false`, `subjectAltName`, validité ≤ 398 jours…) | MUST | Le titre de la section est « *Certificate Profile for TLS Server Certificates* » : ces exigences s'appliquent aux certificats **serveur** des Common Services, que ce dépôt ne délivre pas. | **sans objet** |
| §3.5 + §4 — corollaire : `clientAuth` interdit, donc **aucun TLS mutuel** vers les Common Services | MUST NOT | Aucune connexion ne fixe `client_cert` ni `client_key`, et `Net::HTTP#cert` vaut `nil` par défaut : le client ne présente aucun certificat. La vérification du certificat serveur, elle, reste active (`VERIFY_PEER` et `verify_hostname` viennent de `DEFAULT_PARAMS`). | **satisfaite** |
| §4 — « *Access to the OOTS common services by clients using the REST interface shall be public* » | SHALL | Exigence adressée aux *providers of OOTS common services*, pas au client. Ce dépôt n'en délivre aucun. | **sans objet** |
| §4 — « *Clients should limit unnecessary access* » et « *proxy caching* » | SHOULD | Tout est mis en cache pendant une heure (`CommonServicesQuery::CACHE_DURATION`) : la résolution NAPTR dans `CommonServicesInstance`, les réponses des annuaires dans `CommonServicesQuery` et les listes de codes dans `CodeListClient`. Les clés publiques des requêteurs sont mises en cache cinq minutes dans `JwksFetcher`, qui abandonne la lecture au-delà de 1 000 000 octets ou de 10 s, toutes adresses de l'hôte confondues. Il compare la durée écoulée à cette limite avant chaque adresse et à chaque morceau reçu ; si l'hôte n'envoie rien, le client HTTP coupe au bout de 10 s. Les reprises sont limitées (`retry, max: 2`, `backoff_factor: 2`) et le délai d'attente est de 10 s (`CommonServicesQuery::TIMEOUT`). `GET /api/v1/resolution`, qui interroge les annuaires sans jeton, limite les appels de chaque adresse cliente ([oots_context.md](oots_context.md)). | **satisfaite** |
| §4 — « *rate limiting and/or other technical measures may be applied* » | MAY | Faculté ouverte aux *common service operators*. Côté client, rien à appliquer. | **sans objet** |
| §2 — « *It is RECOMMENDED that all DNS record lookups in OOTS are secured using DNSSEC* » | RECOMMENDED | `CommonServicesInstance#records` interroge par `Resolv::DNS`, qui **ne connaît pas DNSSEC** : le mot n'apparaît pas dans `resolv.rb`, la bibliothèque n'active pas le bit DO et ne lit pas le bit AD. La validation, si elle a lieu, se fait dans le résolveur du système, que ce dépôt ne choisit pas. | **non établi** |

**Récapitulatif : 11 satisfaites, 1 non établie, 3 sans objet.**

## Ajouts et suppressions du profil

Le profil ajoute et n'enlève presque rien. Il ajoute trois suites à celles qu'OpenSSL offrait déjà, et remplace le plancher qu'OpenSSL appliquait de lui-même par le même plancher, écrit ici. La seule suppression est `ffdhe2048` : le §3.4 fixe un plancher sur ce qui est *employé*, et sans cette suppression un correspondant mal configuré pouvait faire descendre l'échange en dessous.

Lisez ce paragraphe avant de modifier ce fichier : ce choix est volontaire. Les deux listes du §3.3 sont introduites par « *should support the following* » : elles obligent à **offrir** ces suites sans interdire les autres. Le chapitre le dit d'ailleurs en toutes lettres — « *Further cipher suites may be used when following specific regulations* » — et aucune de ses phrases n'interdit une suite, n'interdit le mode CBC, ni n'exige la confidentialité persistante. Lire ces listes comme une liste blanche est l'erreur qui a fait ouvrir [OOTS-156](https://linear.app/pole-api/issue/OOTS-156), annulé pour cette raison. `spec/initializers/tls_profile_spec.rb` le vérifie : le contexte avec profil offre tout ce qu'offre un contexte sans profil.

Le même raisonnement vaut pour le §3.4 : `X25519MLKEM768` reste en tête des groupes bien que le chapitre, antérieur à ce mécanisme d'échange, ne le nomme pas. Supprimer une clé hybride post-quantique pour suivre une liste plus ancienne qu'elle affaiblirait la sécurité au nom de la conformité.

> [!IMPORTANT]
> **La liste des suites TLS 1.2 est dérivée de celle du contexte par défaut, puis complétée** : on ne peut pas l'écrire en chaîne OpenSSL. Les suites CCM sont dans `COMPLEMENTOFDEFAULT`, que le mot-clé `DEFAULT` supprime par un `!`, et OpenSSL ne réintroduit pas une suite qu'un `!` a supprimée : `ciphers = 'DEFAULT:ECDHE-ECDSA-AES256-CCM'` n'offre **aucune** suite CCM. Remplacer la dérivation par une chaîne littérale donnerait une liste incomplète, sans aucune erreur.

> [!WARNING]
> En production, `config.cache_store` désigne le `:file_store` de `tmp/cache` (`config/environments/production.rb`), celui que Rails utiliserait de toute façon. Le cache répond au *should* du §4, mais **`web` et `worker` ne le partagent que par le volume monté de la pile locale** : un déploiement où les deux processus ne partagent pas ce répertoire double les appels aux annuaires, sans aucun signal.

## Hors périmètre

- **La signature détachée des réponses** (`oots-response-sig`), qui relève du [chapitre 3.6](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932954) : `CommonServicesSignature` la vérifie, sous `ES256` comme sous `EdDSA`, avec les certificats de l'instance que désigne le pays de la requête. Pour l'instance d'un État membre, ce sont les certificats qu'il déclare (`CommonServicesInstance::DECLARED_CERTIFICATES`, l'Italie en acceptation et en production) ; pour celle de la Commission, celui de l'environnement que nomme `COMMON_SERVICES_ENVIRONMENT` (`CommonServicesInstance::COMMISSION_CERTIFICATES`) ; pour la copie des annuaires de production, `config/certificats/services_communs_prod.pem`. Pour l'instance de la Commission, le certificat final doit en plus contenir `OU=OOTS` dans son sujet (`CommonServicesInstance::COMMISSION_SIGNER_UNIT`). Ces truststores sont en effet des racines qui valident tout certificat de la Commission, quel que soit son usage, et l'unité est le seul attribut distinctif commun au profil « CS Sealing QCert » du [chapitre 3.6.2 § 2.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932954) et aux certificats présentés : `O` et `CN` y diffèrent (`DIGIT` et `OOTS Common Services` au profil, `European Commission` et `EC-OOTS-CS` dans le certificat), et `C=BE` ne distingue rien. Ce contrôle est local : il va au-delà du « *the clients shall validate* » du chapitre 3.4 § 4, qui n'exige rien du sujet. Le chapitre 3.7 place volontairement cette garantie au-dessus du transport, parce que le [chapitre 3.4](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932916) invite à intercaler un cache mandataire qui terminerait TLS.
- **Le transport AS4 vers la passerelle**, qui suit le profil eDelivery du [chapitre 4.7](https://ec.europa.eu/digital-building-blocks/sites/spaces/TDD/pages/973932931) et la configuration de Domibus, pas ce chapitre : voir [domibus_context.md](domibus_context.md). Le profil TLS défini ici s'y applique quand même, faute de réglage par connexion : c'est l'objet de l'avertissement en tête de document.
- **Le TLS que les fournisseurs de service français rencontrent en appelant cette application** : un mandataire inverse le termine (`config.assume_ssl` et `config.force_ssl` en production), et le chapitre 3.7 ne régit que l'accès *aux* Common Services.
