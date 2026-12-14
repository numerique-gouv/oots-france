# `@oots-france/serveur` — le kit serveur Node

Le [kit serveur Node](../../docs/glossaire.md) fait, sur le serveur Node d'un fournisseur de service français, les gestes du contrat requêteur d'OOTS-France : publier la clé du fournisseur, générer le jeton du bénéficiaire et le jeton d'appel, vérifier l'envoi signé du justificatif, lire l'état d'un échange, récupérer le justificatif qu'OOTS-France garde. Le contrat lui-même — claims, statuts, refus — se lit dans sa description, [`docs/openapi.yml`](../../docs/openapi.yml), que le déploiement rend aussi à `/api/docs` ; le kit n'en est qu'un client, et l'exemple [`exemples/sans-le-kit`](exemples/sans-le-kit/serveur.js) fait chacun de ces gestes avec la seule bibliothèque [`jose`](https://github.com/panva/jose).

> [!IMPORTANT]
> Le paquet n'est pas encore publié sur npm, et son nom reste provisoire jusqu'à ce qu'il le soit. En attendant, il s'installe depuis ce répertoire.

Node 20.19 ou plus récent ; une seule dépendance, `jose`. Les gestionnaires sont des fonctions `(req, res)` de `node:http`, qu'Express 5 accepte telles quelles.

## Démarrage rapide

```sh
npx oots-france cle        # engendre la clé P-256 et l'écrit dans .env, sous OOTS_CLE_SIGNATURE
```

```js
import { ootsFrance } from '@oots-france/serveur'

const oots = ootsFrance({
  adresse: process.env.OOTS_FRANCE_URL,          // l'adresse du déploiement, l'`aud` de vos jetons
  siret: process.env.OOTS_SIRET,                  // celui de votre inscription, l'`iss` de vos jetons
  cleSignature: process.env.OOTS_CLE_SIGNATURE,  // JWK P-256 privée, en objet ou en JSON
})

app.get('/auth/cles_publiques', oots.clesPubliques())
app.post('/oots/jeton', oots.jeton((req) => req.session && ({
  identite: req.session.franceConnect,  // claims de l'ID Token et du UserInfo, dont acr
  reference: req.session.dossierId,     // rendue avec le justificatif et dans l'état
})))
app.post('/oots/document', oots.reception(async ({ reference, echange, conversation, format, contenu }) => {
  await dossiers.joindre(reference, { echange, format, contenu })
}))
```

Puis, l'adresse de votre clé publique inscrite :

```sh
npx oots-france verifier --cles https://portail.example.fr/auth/cles_publiques
```

## Ce que fait chaque méthode

| Méthode | Ce qu'elle fait | Ce qu'elle répond |
| --- | --- | --- |
| `clesPubliques()` | publie la clé publique sous un `kid` qui est son empreinte [RFC 7638](https://datatracker.ietf.org/doc/html/rfc7638), celui que l'en-tête de chaque jeton nomme | `200 { keys: [...] }` |
| `jeton(fn)` — corps `{}` | génère le jeton du bénéficiaire de la session : `niveauGarantie` tiré de l'`acr` (`eidas2` → `Substantial`, `eidas3` → `High`), `family_name` → `nomUsage`, `given_name` → `prenom`, `birthdate` → `dateNaissance`, `gender` → `sexe`, `birthplace` → `lieuNaissance` s'il est rendu, `reference` ; signé en ES256, chiffré en `RSA-OAEP-256`/`A256GCM` pour la clé qu'OOTS-France publie sous `use: enc`, à usage unique, valable quatre minutes | `200 { jeton }` ; `401 session_absente` quand `fn` ne rend rien ; `400 corps_illisible` ; `403 niveau_non_atteste` sous tout autre `acr` ; `500 reference_manquante`, `reference_invalide`, `identite_manquante`, `identite_incomplete` pour une session qui ne donne pas de quoi générer le jeton ; `502 cles_oots_inutilisables`, quand le jeu de clés d'OOTS-France ne se lit pas ou ne publie pas de clé `use: enc` utilisable |
| `jeton(fn)` — corps `{ "echange": "…" }` | relit l'état de l'échange, et ne génère le jeton d'appel restreint à cet échange que si sa `reference` est celle de la session | `200 { jeton }` ; `400 corps_illisible` pour un `echange` vide ou qui n'est pas une chaîne ; `403 echange_etranger` pour l'échange d'un autre dossier ou un échange qu'OOTS-France ne connaît pas (`demande_inconnue`) ; `500 reference_manquante`, `reference_invalide` ; `502 etat_illisible` pour tout autre refus ou un état illisible |
| `reception(fn, { limite })` | vérifie l'en-tête `Oots-Signature` contre la clé qu'OOTS-France publie sous `use: sig`, en ES256, et l'`echange` et la `conversation` signés contre ceux de l'adresse, avant de lire le corps ; puis l'empreinte contre le corps reçu ; puis appelle `fn`, qui peut voir deux fois le même échange, OOTS-France renvoyant un envoi qui n'a pas été acquitté | `204` ; `401` à un envoi qui ne se vérifie pas ; `503` tant que les clés d'OOTS-France ne se lisent pas ; `413` au-delà de `limite` (20 Mo par défaut) ; `500` si `fn` lève. `fn` n'est appelée que pour un envoi vérifié |
| `etat(echange)` | lit `GET /api/v1/demandes/:echange` sous un jeton d'appel sans `echange`, qui ne quitte pas le serveur | l'état en JSON ; lève une `ErreurOots { statut, code }` pour tout autre statut que `200`, et pour un `200` dont le corps n'est pas un objet JSON (`reponse_illisible`) ; laisse passer l'erreur de `fetch` quand OOTS-France ne répond pas |
| `retirer(echange)` | récupère à `GET /api/v1/demandes/:echange/document`, sous le même jeton d'appel sans `echange`, le justificatif qu'OOTS-France garde vingt-quatre heures après son arrivée dans tous les cas — l'état le dit par `documentARetirerAvant`. Il est rendu à chaque appel jusqu'à ce terme, puis effacé ; un fournisseur de service à qui il a été envoyé à son adresse de réception n'a pas à le récupérer, bien que l'état porte `documentARetirerAvant` | `{ format, contenu }`, le type en `Content-Type` et les octets en `Buffer` ; lève une `ErreurOots` pour tout autre statut que `200` — `410 document_efface` passé le terme, `404 document_pas_arrive`, `document_non_garde`, `demande_inconnue` |

Sur la route de jeton, `413 corps_trop_long` au-delà de la taille admise et `500 erreur_interne` pour ce qui ne se range nulle part. Chaque refus d'un envoi et chaque `5xx` laissent une ligne dans le journal du serveur. Les appels à OOTS-France abandonnent au bout de dix secondes.

Placez la route de jeton derrière la session de votre portail : c'est elle qui empêche qui que ce soit de faire générer un jeton à l'identité d'un autre. Ne placez pas d'analyseur JSON devant `reception` : l'empreinte se calcule sur les octets reçus.

## Les commandes

- `oots-france cle` écrit la clé dans le `.env` du répertoire courant, qu'elle crée au besoin, et affiche son `kid`. Elle refuse si `.env` porte déjà `OOTS_CLE_SIGNATURE` : une clé publiée ne se remplace pas sans casser l'inscription.
- `oots-france verifier --cles <url>` lit `OOTS_FRANCE_URL`, `OOTS_SIRET` et `OOTS_CLE_SIGNATURE` dans l'environnement ou dans `.env` (`--adresse` et `--siret` les remplacent), puis dit, ligne par ligne, si la clé publique est publiée à cette adresse, puis si OOTS-France connaît le SIRET et vérifie un jeton signé de cette clé. Elle lit pour cela l'état d'un échange qui ne peut pas exister, et n'émet aucune demande. Code de sortie `1` au premier échec.

## Les exemples et les tests

[`exemples/avec-le-kit`](exemples/avec-le-kit/serveur.js) et [`exemples/sans-le-kit`](exemples/sans-le-kit/serveur.js) sont deux serveurs Express aux mêmes routes ; `/connexion` y tient lieu du retour de FranceConnect+, et `POST /dossier`, la soumission du formulaire, relit l'état de chaque échange que porte `oots_echange`, vérifie qu'il est celui du dossier de la session, et récupère le justificatif quand l'état porte `documentARetirerAvant` et que l'adresse de réception du serveur ne l'a pas reçu. La CI les joue contre la pile entière ([`docs/test_e2e.md`](../../docs/test_e2e.md)).

```sh
npm ci && npm test   # contre un faux OOTS-France en node:http, exemples compris
```
