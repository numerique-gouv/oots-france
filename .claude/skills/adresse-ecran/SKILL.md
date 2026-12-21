---
name: adresse-ecran
description: Monte la pile web d'un worktree sur l'état final et rend l'adresse de chaque page où le travail se constate — port lu dans .env, route complète, seeds, réponse vérifiée par curl, trois mots sur ce qu'on y voit, captures en 1280 et 375 px relues avant de rendre. À invoquer dès qu'une branche touche à ce qui se regarde dans un navigateur ; ship-plan et l'ouvrier l'appellent.
---

# adresse-ecran

Tout ce qui se livre et qui se regarde a une adresse, et l'utilisateur n'a aucun moyen de la reconstituer : `scripts/worktree.sh` décale les ports du worktree, donc ce n'est pas 3000, et rien ne dit lequel c'est sans lire son `.env`. Une revue lit du code ; elle ne dit pas si l'écran est utilisable, et c'est la seule chose que l'utilisateur puisse juger et pas nous. **Rends l'adresse, jamais une image à la place** : une image ne montre que ce que **tu** as vu, sous l'angle que tu as choisi ; l'adresse laisse cliquer, filtrer, redimensionner et changer les mots — ce qui est exactement ce qu'on demande à qui reprend l'écran. Tes captures (§ 5) servent à ce que tu regardes avant lui.

## 1. Monter la pile sur l'état final, et la laisser tourner

```sh
make database                                             # migrations de la branche, puis le rôle avec lequel web se connecte
docker compose up -d --no-deps web
docker compose exec -T web bundle exec rails db:seed      # compte et jeu de démonstration
```

**`make database`, jamais `rails db:prepare` seul** : `web` se connecte avec le rôle applicatif, que seul `db:privileges` crée, et ses droits ne couvrent que les tables qui existaient quand il a tourné. Sans lui, la pile répond 500 « Database not found » alors que les seeds sont passés (ouvriers d'OOTS-300, d'OOTS-296 et d'OOTS-291, le 2026-11-16).

Ne pas éteindre `web` en fin de course : le laisser debout coûte un conteneur, l'éteindre coûte un aller-retour. Éteindre en revanche ce qui est lourd et sans rapport — Domibus et MySQL — sauf si la branche les concerne : d'autres agents travaillent sur la même machine.

**La branche touche la démarche de démonstration — `app/controllers/admin/demo/`, `app/components/demo_*`, `features/*demarche*`, un ticket du projet « Le portail de démonstration » — : la pile est complète, et l'écran est un parcours.** L'utilisateur joue la démarche de bout en bout à chaque écran, et un « Request the document » qui meurt sur `domibus:8080` lui coûte un aller-retour (demandé trois fois, les 2026-09-28 et 2026-09-29 sur OOTS-72 et OOTS-237). Donc en plus de `web` et `postgres` : `fake-france-connect`, `worker`, `mysql` et `domibus`, la passerelle configurée par `scripts/configure_domibus.sh` (sans variable : il lit les siennes dans les `.env*` du worktree), puis une demande de la démarche jouée jusqu'au justificatif — l'échange `delivered` dans le journal — avant de rendre l'adresse. Une pile complète de plus se monte quand `free -h` en a la place ([`orchestrateur/couts.md`](../orchestrateur/couts.md) § La machine), d'autres piles Domibus debout ou non. Ce parcours vérifié est la seule dérogation à « ne monte pas la pile Domibus » de `ouvrier.md` § 4.

`fake-france-connect` partage le réseau de `web` (`network_mode: "service:web"`) : chaque fois que `web` est recréé — un rebuild, un `.env` changé —, il reste `Up` dans `docker ps` et ne répond plus, et l'usager de la démo ne peut plus s'identifier (`ÉCRAN` d'OOTS-237 renvoyé le 2026-09-29). Après toute recréation de `web`, donc : `docker compose up -d --force-recreate fake-france-connect`, puis `curl -s -o /dev/null -w '%{http_code}' localhost:$PORT_FAKE_FRANCE_CONNECT/.well-known/openid-configuration` doit rendre `200`, port lu dans `.env` comme celui de `web`.

## 2. Lire le port, jamais le supposer

```sh
grep '^PORT_OOTS_FRANCE=' .env
```

Chaque worktree décale ses ports, donc `3000` est presque toujours faux — c'est celui du checkout principal, où l'on ne lance rien.

## 3. Une URL par page où le travail se constate, avec la route

**Autant d'URL que de pages où le travail se constate**, et pas une de plus : la liste et la fiche, l'état vide et l'état peuplé, la page qu'un paramètre place dans le cas qu'on vient d'ajouter. Fabrique le lien qui mène **directement** à ce qu'il faut regarder — `http://localhost:3002/admin/journal`, pas `http://localhost:3002` ; un écran qu'on n'atteint qu'en trois clics et un filtre à régler soi-même n'est pas vérifié, il est cherché — et accompagne chacun de trois mots disant ce qu'on y voit, sans quoi la liste ne dit pas pourquoi elle a plusieurs lignes.

**Une page de la console ou de l'espace du fournisseur se donne par son lien déjà connecté** : `<espace>/session/developpement?to=<chemin>` ouvre la session de développement et mène à la page, le `?` et les `&` du chemin encodés (`%3F`, `%26`). Jamais une page de connexion à ouvrir d'abord : chaque écran soumis coûtait un clic à l'utilisateur (« des liens déjà connectés en dev pour m'éviter un clic à chaque fois », 2026-12-21). La règle et ses bornes sont dans [`docs/espace_administration.md`](../../../docs/espace_administration.md).

```
http://localhost:3002/admin/session/developpement?to=/admin/journal%3Fevent_type%3Danswer_not_sent
  → le nouveau type, isolé par le filtre
http://localhost:3002/espace-fournisseur/session/developpement?to=/espace-fournisseur/modifier
  → le formulaire, avec le nouveau champ
```

Ce qui rend ces URL regardables, ce sont les **seeds** : une page qui n'a rien à montrer sans données est un `db/seeds.rb` à étendre — `CLAUDE.md` le demande déjà comme partie du changement — jamais une URL à omettre. Donne aussi **sur quoi la pile est branchée** quand ça change ce qui s'affiche : annuaires réels ou doublures du bout-en-bout, passerelle allumée ou non. Une capture d'écran d'un doublage lue comme une réponse de la Commission, c'est une revue faussée.

## 4. Vérifier que chacune répond avant de la donner

```sh
curl -sL -b '' -o /dev/null -w '%{http_code} %{url_effective}\n' '<url>'
```

`200` et l'adresse de la page, jamais celle de la connexion ; sans `-b ''`, curl perd la session à la redirection et finit toujours sur la connexion. Un 404 sur une fiche dont l'`id` n'existe pas se voit là, pas chez l'utilisateur, à qui une adresse morte coûte le temps de comprendre que la panne n'est pas de son côté. Celle que tu ne peux pas faire répondre, dis pourquoi et donne la commande qui la ramène, plutôt que de la passer sous silence.

## 5. Capturer chaque page et la relire toi-même

**Avant de rendre l'écran, regarde-le** : chaque URL du § 3, en 1280 et en 375 px de large, puis lis chaque image et corrige ce qui est décalé, coupé ou déborde. Une revue de code ne le voit pas, l'utilisateur si : le 2026-12-04, une erreur de formulaire décalait toute la ligne de l'écran d'OOTS-378 (« prend des screenshots de tes améliorations d'UI et check si tout reste aligné »).

```sh
rm -rf tmp/captures
docker compose exec -T web bundle exec ruby - tmp/captures <url>… < <principal>/.claude/skills/adresse-ecran/capturer.rb
mkdir -p <principal>/.claude/captures/OOTS-<n> && mv tmp/captures/*.png <principal>/.claude/captures/OOTS-<n>/
```

Le script tourne dans `web`, qui a Chromium et Ferrum, prend les liens déjà connectés du § 3 tels quels, et imprime l'adresse où chaque capture a fini : une capture de la page de connexion est un échec. Un état que l'URL seule n'atteint pas (une erreur de formulaire, un message après envoi) se met en place par les seeds ou par un paramètre, comme au § 3. Une fois par état final : un écran validé que la revue n'a pas changé garde ses captures.

## Ce que tu rends

La liste des URL, une par ligne, chacune avec ses trois mots et vérifiée joignable ; le dossier des captures relues ; sur quoi la pile est branchée. L'appelant la met aux trois endroits où elle doit figurer : le message qui annonce l'écran, le corps de la PR, et la ligne `Écran` de son verdict.
