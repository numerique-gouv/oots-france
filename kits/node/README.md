# `@oots-france/server` — le kit serveur Node

Le [kit serveur Node](../../docs/glossaire.md) fournit au serveur Node d'un fournisseur de service français les opérations du contrat requêteur d'OOTS-France : publier la clé du fournisseur, générer le jeton du bénéficiaire et le jeton d'appel, vérifier l'envoi signé du justificatif, lire l'état d'un échange, récupérer le justificatif qu'OOTS-France garde. Le contrat lui-même (claims, statuts, refus) est décrit dans [`docs/openapi.yml`](../../docs/openapi.yml), que le déploiement affiche aussi à `/api/docs`. Le kit est un simple client de ce contrat, et l'exemple [`examples/without-the-kit`](examples/without-the-kit/server.js) réalise chacune de ces opérations avec la seule bibliothèque [`jose`](https://github.com/panva/jose).

> [!IMPORTANT]
> Le paquet n'est pas encore publié sur npm, et son nom reste provisoire jusqu'à ce qu'il le soit. En attendant, installez-le depuis ce répertoire, à côté de votre projet :
>
> ```sh
> git clone https://github.com/numerique-gouv/oots-france.git ../oots-france
> npm install --install-links ../oots-france/kits/node
> ```
>
> Sans `--install-links`, npm lie le répertoire sans installer `jose`, et le kit ne se charge pas. Les commandes du kit passent `--no` à `npx` : il exécute le kit installé et ne télécharge rien depuis le registre npm.

Node 20.19 ou plus récent ; une seule dépendance, `jose`. Les gestionnaires sont des fonctions `(req, res)` de `node:http`, qu'Express 5 accepte telles quelles.

## Démarrage rapide

```sh
npx --no oots-france key   # génère la clé P-256 et l'écrit dans .env, sous OOTS_SIGNING_KEY
```

```js
import { ootsFrance } from '@oots-france/server'

const oots = ootsFrance({
  url: process.env.OOTS_FRANCE_URL,              // l'adresse du déploiement, l'`aud` de vos jetons
  siret: process.env.OOTS_SIRET,                  // celui de votre inscription, l'`iss` de vos jetons
  signingKey: process.env.OOTS_SIGNING_KEY,    // JWK P-256 privée, en objet ou en JSON
})

app.get('/auth/public_keys', oots.publicKeys())
app.post('/oots/token', oots.tokenRoute((req) => req.session && ({
  identity: req.session.franceConnect,  // claims de l'ID Token et du UserInfo, dont acr
  reference: req.session.caseId,        // rendue avec le justificatif et dans l'état
})))
app.post('/oots/document', oots.delivery(async ({ reference, exchange, conversation, format, content }) => {
  await cases.attach(reference, { exchange, format, content })
}))
```

Une fois l'adresse de votre clé publique inscrite, vérifiez l'installation :

```sh
npx --no oots-france check --keys https://portail.example.fr/auth/public_keys
```

## Ce que fait chaque méthode

| Méthode | Ce qu'elle fait | Ce qu'elle répond |
| --- | --- | --- |
| `publicKeys()` | publie la clé publique sous un `kid` qui est son empreinte [RFC 7638](https://datatracker.ietf.org/doc/html/rfc7638), celui que l'en-tête de chaque jeton nomme | `200 { keys: [...] }` |
| `tokenRoute(fn)` — corps `{}` | génère le jeton du bénéficiaire de la session : `levelOfAssurance` tiré de l'`acr` (`eidas2` → `Substantial`, `eidas3` → `High`), `family_name` → `familyName`, `given_name` → `givenName`, `birthdate` → `dateOfBirth`, `gender` → `gender`, `birthplace` → `placeOfBirth` s'il est rendu, `reference` ; signé en ES256, chiffré en `RSA-OAEP-256`/`A256GCM` pour la clé qu'OOTS-France publie sous `use: enc`, à usage unique, valable quatre minutes | `200 { token }` ; `401 no_session` quand `fn` ne rend rien ; `400 unreadable_body` ; `403 level_not_attested` sous tout autre `acr` ; `500 missing_reference`, `invalid_reference`, `missing_identity`, `incomplete_identity` pour une session qui ne donne pas de quoi générer le jeton ; `502 oots_keys_unusable`, quand le jeu de clés d'OOTS-France ne se lit pas ou ne publie pas de clé `use: enc` utilisable |
| `tokenRoute(fn)` — corps `{ "exchange": "…" }` | relit l'état de l'échange, et ne génère le jeton d'appel restreint à cet échange que si sa `reference` est celle de la session | `200 { token }` ; `400 unreadable_body` pour un `exchange` vide ou qui n'est pas une chaîne ; `403 foreign_exchange` pour l'échange d'un autre dossier ou un échange qu'OOTS-France ne connaît pas (`unknown_exchange`) ; `500 missing_reference`, `invalid_reference` ; `502 unreadable_state` pour tout autre refus ou un état illisible |
| `delivery(fn, { limit })` | vérifie l'en-tête `Oots-Signature` contre la clé qu'OOTS-France publie sous `use: sig`, en ES256, et l'`exchange` et la `conversation` signés contre ceux de l'adresse, avant de lire le corps ; puis le `digest` contre le corps reçu ; puis appelle `fn`. `fn` peut recevoir deux fois le même échange, car OOTS-France renvoie un envoi qui n'a pas été acquitté | `204` ; `401` si la vérification de l'envoi échoue ; `503` tant que les clés d'OOTS-France sont illisibles ; `413` au-delà de `limit` (20 Mo par défaut) ; `500` si `fn` lève. `fn` n'est appelée que pour un envoi vérifié |
| `state(exchange)` | lit `GET /api/v1/evidence_requests/:exchange` sous un jeton d'appel sans `exchange`, qui ne quitte pas le serveur | l'état en JSON ; lève une `OotsError { status, code }` pour tout autre statut que `200`, et pour un `200` dont le corps n'est pas un objet JSON (`unreadable_response`) ; laisse passer l'erreur de `fetch` quand OOTS-France ne répond pas |
| `retrieve(exchange)` | récupère à `GET /api/v1/evidence_requests/:exchange/document`, sous le même jeton d'appel sans `exchange`, le justificatif qu'OOTS-France garde vingt-quatre heures après son arrivée, qu'il ait été envoyé ou non (`heldUntil` dans l'état donne l'échéance). Il est rendu à chaque appel jusqu'à cette échéance, puis effacé. Si OOTS-France l'a déjà envoyé à l'adresse de réception du fournisseur de service, celui-ci n'a pas à le récupérer, même si l'état contient `heldUntil` | `{ format, content }`, le type en `Content-Type` et les octets en `Buffer` ; lève une `OotsError` pour tout autre statut que `200` — `410 evidence_erased` après l'échéance, `404 evidence_not_arrived`, `evidence_not_held`, `unknown_exchange` |

Sur la route de jeton, `413 body_too_long` au-delà de la taille admise et `500 internal_error` pour toute autre erreur. Chaque refus d'un envoi et chaque `5xx` laissent une ligne dans le journal du serveur. Les appels à OOTS-France expirent au bout de dix secondes.

Protégez la route de jeton par la session de votre portail : c'est ce qui empêche quiconque d'obtenir un jeton au nom d'un autre usager. N'ajoutez pas d'analyseur JSON avant `delivery` : l'empreinte est calculée sur les octets reçus.

## Les commandes

- `oots-france key` écrit la clé dans le `.env` du répertoire courant, qu'elle crée au besoin, et affiche son `kid`. Elle s'arrête si `.env` contient déjà `OOTS_SIGNING_KEY` : remplacer une clé déjà publiée casserait l'inscription.
- `oots-france check --keys <url>` lit `OOTS_FRANCE_URL`, `OOTS_SIRET` et `OOTS_SIGNING_KEY` dans l'environnement ou dans `.env` (`--url` et `--siret` les remplacent), puis dit, ligne par ligne, si la clé publique est publiée à cette adresse, puis si OOTS-France connaît le SIRET et vérifie un jeton signé de cette clé. Elle lit pour cela l'état d'un échange qui ne peut pas exister, et n'émet aucune demande. Code de sortie `1` au premier échec.

## Les exemples et les tests

[`examples/with-the-kit`](examples/with-the-kit/server.js) et [`examples/without-the-kit`](examples/without-the-kit/server.js) sont deux serveurs Express aux mêmes routes. Dans les deux, `/login` remplace le retour de FranceConnect+. `POST /case` lit le formulaire du dossier, envoyé en `multipart/form-data`. Chaque carte y ajoute un champ `oots_exchange`, qui contient ses échanges séparés par une espace. La route relit l'état de chacun et vérifie qu'il appartient au dossier de la session, puis récupère les justificatifs une fois tous les échanges vérifiés. Si l'état contient `heldUntil` et que le justificatif n'est pas arrivé à l'adresse de réception du serveur, la route le récupère. La CI les lance contre la pile entière ([`docs/test_e2e.md`](../../docs/test_e2e.md)).

```sh
npm ci && npm test   # contre un faux OOTS-France en node:http, exemples compris
```

Pour essayer l'un ou l'autre contre l'acceptation sans inscription, lancez-le avec l'identifiant et la clé du fournisseur de service de test, que [`examples/test-requester.env`](examples/test-requester.env) contient et que `/developpeurs` publie. OOTS-France les connaît hors production, sous la démarche de test `00` seulement, et affiche alors la carte dans une page servie par `http://localhost` ou `http://127.0.0.1`, quel que soit le port :

```sh
cd examples/with-the-kit
OOTS_FRANCE_URL=<adresse de l'acceptation> node --env-file=../test-requester.env server.js
```

Une variable déjà dans l'environnement l'emporte sur le fichier.
