---
name: mesurer-les-jetons
description: Mesure ce qu'un arbre d'agents a coûté en jetons neufs et en cache relu, et ce qu'il reste de la fenêtre de cinq heures et de la semaine — à la source, dédoublonné par message.id, étalonné plutôt que recopié. regisseur la lit avant chaque lancement, harness-engineer à chaque audit. Déclencheurs : "combien a coûté…", "qu'est-ce qui reste dans la fenêtre ?", "qu'est-ce qui reste cette semaine ?".
---

# mesurer-les-jetons

Le CPU dit combien d'ouvriers travaillent **en même temps** ; les jetons disent combien de lots iront **jusqu'au bout**. Cette contrainte-là ne ralentit pas : elle coupe. Ce skill rend quatre chiffres — ce qu'un agent et ses enfants ont coûté, ce que la session a coûté, ce qu'il reste dans la fenêtre de cinq heures et dans la semaine, et l'heure où la fenêtre sera vide — et rien d'autre : ce qu'on en fait est à l'appelant, et les ordres de grandeur mesurés sont dans [`orchestrateur/couts.md`](../orchestrateur/couts.md).

## 1. Le coût d'un arbre d'agents

**Mesure à la source, roule l'arbre, et groupe par `message.id`.** Chaque tour du transcript a son `usage` — seule quantité absolue, insensible au forfait. Deux pièges avant de sommer. Le transcript d'un ouvrier **ne contient pas ce qu'il coûte** : les relecteurs que `review-loop` lance sont des agents à part entière, déposés à plat dans le même répertoire, et seul leur `.meta.json` les rattache à lui par `parentAgentId`. Et **une réponse d'API occupe une ligne par bloc de contenu**, toutes avec le même `usage` : un tour qui pense, parle et appelle quinze outils s'écrit en dix-sept lignes qui déclarent chacune le coût du tour entier.

```sh
T=$(jq -r .transcript_path ~/.claude/.statusline-derniere-entree.json); D="${T%.jsonl}/subagents"
neufs='[inputs | fromjson? // empty | select(.type=="assistant" and .message.usage) | {id: .message.id, u: .message.usage}]
  | group_by(.id) | map(.[0].u)
  | "\(((map((.input_tokens//0)+(.output_tokens//0)+(.cache_creation_input_tokens//0))|add)/1e6*100|floor)/100) M neufs, \((map(.cache_read_input_tokens//0)|add)/1e6|floor) M relus"'
arbre() {  # un agent et ses enfants
  { echo "$1/agent-$2.jsonl"; grep -l "\"parentAgentId\":\"$2\"" "$1"/*.meta.json | sed 's/\.meta\.json$/.jsonl/'; } |
    xargs jq -rRn "$neufs"
}
for m in "$D"/*.meta.json; do                              # chaque ouvrier, arbre compris
  [ "$(jq -r .agentType "$m")" = ouvrier ] || continue
  id=$(basename "$m" .meta.json); printf '%-24s %s\n' "$(jq -r .description "$m")" "$(arbre "$D" "${id#agent-}")"
done
jq -rRn "$neufs" "$T"                                      # toi
```

Les **jetons neufs** sont ce que le travail coûte ; le **cache relu**, ce que les contextes accumulés font repayer à chaque tour — vingt à vingt-cinq fois les jetons neufs, et c'est là que part l'essentiel : un agent repris rejoue tout son transcript, donc sa dépense par action ne cesse de croître.

> [!WARNING]
> **Trois façons de mal compter, toutes trois commises ici.** Le `subagent_tokens` des rapports de tâche minore d'un facteur dix — un ouvrier annonçant 425 k en avait dépensé 4,9 M. Le transcript de l'ouvrier pris seul minore d'un facteur deux, les relecteurs n'y étant pas. Et sommer `usage` ligne à ligne **majore d'un facteur 3 à 9** — mesuré le 2026-09-09 : 125 lignes pour 28 tours sur un `spec-nerd`, dont le coût passe de 9,56 M à 1,11 M une fois groupé. Le facteur croît avec le nombre d'appels d'outils par tour, donc il fausse aussi la comparaison entre deux rôles. Un chiffre mesuré autrement que par la commande ci-dessus ne se compare pas à ceux-ci.

## 2. Ce qu'il reste : la fenêtre de cinq heures, puis la semaine

Deux limites, deux clés du payload : `rate_limits.five_hour`, qui coupe tous les agents du compte en plein tour quand elle est vide, et `rate_limits.seven_day`. La fenêtre de cinq heures avait disparu début novembre 2026 ; elle est revenue début décembre, et le 2026-12-08 elle a coupé huit ouvriers en plein travail, dont deux en revue, quand la semaine n'en était qu'au quart. **Lis les deux** ; ce qu'on en décide appartient à [`regisseur`](../regisseur/SKILL.md).

**Étalonne, ne recopie pas.** La taille d'une limite en jetons périme au prochain changement de forfait : celle de la fenêtre s'est démentie d'un facteur dix en une journée (2026-09-09). La commande la remesure — `L=five_hour D=18000` pour la fenêtre, `L=seven_day D=604800` pour la semaine : l'ouverture est `resets_at` moins la durée, les jetons dépensés depuis sont la somme dédoublonnée des `usage` postérieurs, et la taille est `jetons × 100 / pourcentage` — le pourcentage n'étant publié qu'en entier, c'est un ordre de grandeur, qui ne distingue pas les modèles et ignore le cache relu.

```sh
touch ~/.claude/.statusline-debug   # une fois ; réécrit toutes les 10 s
E=~/.claude/.statusline-derniere-entree.json; L=five_hour D=18000   # ou L=seven_day D=604800
OUV=$(jq -r --arg l $L --argjson d $D '(.rate_limits[$l].resets_at - $d) | todate' "$E")
PCT=$(jq -r --arg l $L '.rate_limits[$l].used_percentage' "$E")
NEUFS=$(find ~/.claude/projects -name '*.jsonl' -newermt "$(date -d "$OUV" '+%F %T')" -print0 |
  xargs -0 jq -rR --arg o "$OUV" 'fromjson? // empty | select(.type=="assistant" and .message.usage and .timestamp >= $o)
    | [.message.id, ((.message.usage.input_tokens//0)+(.message.usage.output_tokens//0)+(.message.usage.cache_creation_input_tokens//0))] | @tsv' |
  sort -u -k1,1 | awk -F'\t' '{n+=$2} END {printf "%.2f", n/1e6}')
awk -v p="$PCT" -v n="$NEUFS" 'BEGIN {
  if (p < 5) print "trop tôt pour étalonner : garde le dernier chiffre de couts.md";
  else printf "≈ %.0f M de jetons neufs, dont %.2f M déjà dépensés\n", n * 100 / p, n }'
```

> [!WARNING]
> **La semaine s'étalonne par différence, pas depuis son ouverture.** Le 2026-12-08, la commande rendait 259 M pour la semaine quand deux lectures du même jour — 26 % à 14:44, 35 % à 15:38 — et les 8,33 M dépensés entre elles en donnaient 93 : le compteur de la semaine ne part pas toujours de `resets_at` moins sept jours. Pour la semaine, relis donc le payload une heure plus tard, et divise les jetons dépensés entre les deux lectures par l'écart des pourcentages ; la fenêtre, elle, a rendu 16,0 et 16,9 M par les deux méthodes le même jour.

Ce `xargs` tourne sans `-P` : deux `jq` qui écrivent dans le même tube entrelacent leurs lignes, et la somme meurt sur une erreur de parsing. Et les deux commandes lisent en `-R` avec `fromjson? // empty`, jamais en `-s` ni en JSON direct : un transcript en cours d'écriture finit sur une ligne tronquée, sur laquelle `jq` meurt en abandonnant le fichier entier — la même mesure a rendu 4,31 M puis 7,35 M le 2026-09-10 selon que la ligne était filtrée ou non. Ce qui reste se lit ensuite dans le même payload, que [`session.sh`](../../statusline/session.sh) dépose sur disque — `m` étant la taille que l'étalonnage vient de rendre :

```sh
jq -r --argjson m <taille> '.rate_limits.seven_day as $f | (($f.resets_at - now) / 3600) as $h |
  "fenêtre reste \(100 - .rate_limits.five_hour.used_percentage)%, réinitialisée à \(.rate_limits.five_hour.resets_at | localtime | strftime("%H:%M"))",
  "reste   \(100 - $f.used_percentage)% ≈ \((($m * (100 - $f.used_percentage) / 100) * 10 | floor) / 10) M jetons",
  "recharge \($f.resets_at | localtime | strftime("%a %H:%M")), dans \($h / 24 | floor) j \($h | floor % 24) h",
  "rythme  \($f.used_percentage)% dépensés pour \((604800 - ($f.resets_at - now)) / 6048 | floor)% de la semaine écoulée"' \
   ~/.claude/.statusline-derniere-entree.json
```

Elle rend ce sur quoi on décide pour la semaine — des jetons, des jours, et le **rythme** : la part de la semaine dépensée face à la part écoulée, qui dit si l'on finira la semaine à sec bien avant que le reste ne paraisse court —, pas un pourcentage à convertir de tête ni une date à soustraire. **Vérifie son horodatage** : témoin éteint ou statusline arrêtée, il reste figé. **Remesure au moment de te servir du chiffre, jamais depuis ta mémoire** : la dépense se fait chez les ouvriers, hors du transcript de l'appelant, et une passe de revue en avale plus que tout ce qu'il a fait pendant qu'elle tournait — le 2026-09-08, « il reste ~16 M » relevé avant trois `review-loop` a été redit vingt minutes plus tard, quand le fichier disait **5,2 M**. **Et lis `resets_at`, ne le déduis jamais** : c'est lui qui date chaque limite, et le forfait a déjà changé de forme deux fois.

## 3. Quand la fenêtre sera vide, et ce qu'on peut encore lancer

Le reste ne dit pas si la fenêtre tiendra : 40 % restants durent quatre heures à trois agents, quarante minutes à dix. **La question qui décide d'un lancement est l'heure où elle sera vide, au rythme de la flotte d'à présent**, et [`prevision.py`](prevision.py) la rend :

```sh
python3 "$(dirname "$(git rev-parse --git-common-dir)")/.claude/skills/mesurer-les-jetons/prevision.py"
```

Il lit `rate_limits.five_hour` dans le payload, étalonne la taille de la fenêtre comme le § 2, mesure le rythme sur les transcripts de tout le compte — toutes sessions, tout orchestrateur — en **moyenne exponentielle d'une demi-vie de trente minutes** : chaque jeton pèse moitié moins par demi-heure écoulée, si bien qu'un lot lancé il y a quarante minutes compte encore et qu'un lot rendu depuis deux heures ne compte presque plus. **Seules la session principale et les racines vivantes se prolongent** : une racine qui a rendu son rapport sort du rythme dès sa fin, et un arbre dont aucun transcript n'a bougé depuis dix minutes est tenu pour arrêté ; dans les deux cas sa dépense, comptée dans le pourcentage, sort du rythme. La fin se lit dans le transcript du lanceur, où le harnais note `<task-notification>` quand l'agent s'arrête sans tâche de fond à attendre ; un `end_turn` seul ne suffit pas, un agent qui attend ses relecteurs ou sa CI rend aussi la main. Le 2026-12-21 de 11:24 à 11:34, trois agents finis portaient encore le rythme et le régisseur a retenu tout lancement ; rejoué à 11:26, le script disait « 201 % » et `lancer aucun` à 4,6 M/h, et, sortis dès leur fin, 0,6 M/h et `lancer 3`. Un agent repris par `SendMessage` redevient vivant à sa ligne suivante — le statut « running » du panneau n'en dit rien, il reste affiché pour un agent mort depuis deux jours. Le 2026-12-17 à 11:27, la flotte en pause depuis 11:10, la formule sans ce tri disait « À SEC vers 12:15 » à 74 % ; avec, « TIENT : 80 % à la remise ». C'est la formule du « dry at » de la statusline, qui l'applique aux pourcentages qu'elle relève, sans ce tri : un pourcentage ne dit pas qui l'a dépensé. Le script rend le verdict `TIENT` ou `À SEC vers HH:MM`, la marge en M entre ce que la flotte aura dépensé à la réinitialisation, à son rythme, et une cible sous les 100 %, et la ligne **`lancer`** : combien d'agents de plus y tiennent. **Un agent lancé ne compte que ce qu'il dépensera avant la réinitialisation** — un ouvrier finit, et compté à son rythme jusqu'à elle il valait cinq à dix fois sa dépense réelle : le 2026-12-17, la fenêtre de 14:10 a retenu quatre réveils et fini vers 88 %. Le coût horaire d'un agent, qui borne ce qu'un lancement dépensera quand la remise est proche, se lit, lui, sur les racines vivantes de la dernière demi-heure, chacune sur la part qu'elle en a vécu, et pas avant cinq minutes : divisée par trente minutes, la dépense d'un ouvrier né vingt secondes plus tôt a fait dire « lancer 7 » à 89 % le 2026-12-17. Sans racine mesurable, il vaut la médiane d'un ouvrier en revue. Suivent les racines vivantes, les plus chères d'abord — un ouvrier en revue y paraît deux à trois fois plus cher que les autres. **Au-delà d'un plafond, `lancer` dit `aucun` quoi que dise la marge.** Sous 5 % la taille ne s'étalonne pas : le script prend celle de [`orchestrateur/couts.md`](../orchestrateur/couts.md), que `--taille` remplace. Ces chiffres — la cible, le coût d'un lancement, le plafond, la taille de repli — sont des constantes du script, et ne sont écrits que là. Et `--a <instant> --pourcent <p> --remise <instant>` rejoue un moment passé : rejoué à 10:00 le 2026-12-08, il rend « À SEC vers 11:30 » et `lancer aucun`, et la coupure a eu lieu à 11:27, après cinq lancements de plus ; la dernière demi-heure seule disait 11:37.

## 4. Le cache, et ce qu'une attente coûte

Une attente ne fait repayer son contexte au parent que si le cache a expiré entre-temps, et ce délai se lit : `jq .prompt_cache ~/.claude/.statusline-derniere-entree.json` rend `ttl`, `expires_at`, `warm`, et `recache_tokens_if_cold`, qui chiffre à l'instant même ce qu'une reprise à froid coûterait. Une erreur d'API (`429`, `529`) ne coûte rien — `usage` à zéro — mais la reprise qui suit rejoue tout le transcript.

## Ce que tu rends

Quatre lignes : le coût de chaque arbre demandé (neufs, relus), le coût de la session, la semaine — sa taille étalonnée, ce qui est dépensé, ce qui reste en jetons et en jours, le rythme —, et la fenêtre de cinq heures — le verdict de `prevision.py` et sa ligne `lancer` —, avec l'horodatage du payload lu.
