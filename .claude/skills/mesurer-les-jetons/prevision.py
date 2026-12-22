#!/usr/bin/env python3
"""La fenêtre de cinq heures tiendra-t-elle jusqu'à sa remise, et combien d'agents peut-on lancer avant de la vider ?

Lit le payload que la statusline dépose (`rate_limits.five_hour`) et les transcripts de tout le compte depuis l'ouverture
de la fenêtre. Rend le reste, le rythme pondéré vers l'heure présente de la session principale et des agents encore vivants, l'heure où la fenêtre sera vide à ce rythme, et combien d'agents lancer pour la finir près de CIBLE_PCT.

    python3 prevision.py                       # maintenant
    python3 prevision.py --taille 16           # taille de la fenêtre en M, quand elle ne peut pas s'étalonner
    python3 prevision.py --a 2026-12-08T09:10:00Z --pourcent 27 --remise 2026-12-08T13:40:00Z   # rejouer un instant passé
"""

import argparse
import glob
import json
import math
import os
import re
import sys
import time
from datetime import datetime, timezone

FENETRE_S = 5 * 3600
RECENT_S = 30 * 60
DEMI_VIE_S = 30 * 60
# Avant dix minutes, aucun rythme ne se prolonge : le premier tour d'une fenêtre écrit tout le contexte en cache, et le
# 2026-12-22 à 9:43 ce seul tour a fait dire « À SEC vers 13:41 ». Sur 44 fenêtres rejouées (2026-11-19 au 2026-12-22),
# la dépense prévue sur la réelle vaut 4,0 en médiane à 3 min, et entre 1,8 et 2,1 de 9 min à une heure (audit
# 2026-12-22-harnais-fenetre-jeune).
JEUNE_S = 10 * 60
# Un agent dont l'arbre n'a rien écrit depuis dix minutes est tenu pour arrêté : 99,5 % des silences entre deux tours
# d'un même arbre durent moins de 3,1 min (2026-11-16 au 2026-12-17) ; ce qui dépasse est surtout une attente de CI.
VIVANT_S = 10 * 60
# Un agent est fini quand le transcript de son lanceur note sa fin (`queue-operation`, `<task-notification>`), jamais sur
# un `end_turn` seul, que rend aussi un agent qui attend ses sous-agents ou sa CI. Le 2026-12-21 de 11:24 à 11:34, trois
# agents finis tenus pour vivants ont fait dire « 188 % à la remise » alors qu'aucun agent ne tournait.
FIN = re.compile(r"<task-id>([0-9a-z]+)</task-id>")
# Le coût d'un agent se mesure sur la part de la demi-heure qu'il a vécue, et pas avant cinq minutes : divisée par trente
# minutes, la dépense d'un agent né vingt secondes plus tôt a fait dire « lancer 7 » à 89 % le 2026-12-17.
MESURABLE_S = 5 * 60
# Sans agent mesurable, la médiane d'un ouvrier en revue (138 épisodes, audit 2026-12-17-harnais-prevision-vivants) :
# c'est la revue qui vide une fenêtre, et un ouvrier admis l'atteint en une demi-heure.
COUT_REPLI_MH = 1.91
# Au-delà, rien ne part, quoi que dise la marge : ce qui tourne finit la fenêtre.
PLAFOND_PCT = 85
# Sauf dans la dernière demi-heure : ce qu'un agent y dépense avant la remise ne peut plus vider la fenêtre, et le reste
# compte sur la suivante. Jusqu'à LANCEMENTS_EN_FIN partent alors, plafond et cible levés, tant que la fenêtre tient
# jusqu'à la remise avec eux. Le 2026-12-21 à 15:27, à 85 % et 23 min de la remise, l'utilisateur : « il va pas prendre
# 15 % à lui tout seul en 23 min non ? ».
FIN_DE_FENETRE_S = 30 * 60
LANCEMENTS_EN_FIN = 2
# Ce que `lancer` vise à la remise. Les dix points au-dessus couvrent l'écart d'un agent cher : rejouée sur 150 fenêtres
# (2026-11-16 au 2026-12-17), la règle finit à 84 % en moyenne et en coupe 0,4 % (audit 2026-12-17-harnais-fenetre-90).
CIBLE_PCT = 90
# Ce qu'un agent lancé dépense dans les cinq heures qui suivent, relecteurs compris : le troisième quartile de 156
# lancements d'ouvrier du même mois. Il finit : compté à son rythme jusqu'à la remise, il valait cinq à dix fois plus.
COUT_LANCEMENT_M = 1.3
# La semaine se garde jusqu'à sa remise : ce qui part, ce qui tourne compris, ne descend pas sous MARGE_SEMAINE_PCT de
# reste, laissés à l'utilisateur pour son propre travail. Le 2026-12-22, à 89 % pour 81 % écoulés et 31 h de la remise,
# la règle de la fenêtre seule disait « lancer 2 » ; l'utilisateur : « on va pas exploser la limite weekly là ? ».
MARGE_SEMAINE_PCT = 3
# Une fenêtre pleine consomme ~17 % de la semaine : 17,8, 17,2 et 16,3 % les 2026-12-17, 21 et 22, par l'écart des deux
# pourcentages entre deux réveils d'une même fenêtre (audit 2026-12-22-harnais-semaine).
FENETRE_EN_SEMAINE_PCT = 17
# Quand la taille ne s'étalonne pas (sous 5 %, ou sans jeton neuf dans les transcripts du poste) : celle de
# orchestrateur/couts.md, relevée le 2026-12-08.
TAILLE_REPLI_M = 16
PAYLOAD = os.path.expanduser("~/.claude/.statusline-derniere-entree.json")
PROJETS = os.path.expanduser("~/.claude/projects")


def instant(texte):
    return datetime.fromisoformat(texte.replace("Z", "+00:00")).timestamp()


def heure(t):
    return time.strftime("%H:%M", time.localtime(t))


def duree(s):
    m = max(0, int(s // 60))
    return f"{m // 60} h {m % 60:02d}" if m >= 60 else f"{m} min"


def racine(fichier, metas):
    """L'agent de tête dont ce transcript fait partie, un ouvrier comptant avec ses relecteurs : (identifiant, rôle, nom)."""
    agent = os.path.basename(fichier)[:-6]
    if agent not in metas:
        return agent, "session", agent[:8]
    while metas.get(agent, {}).get("parentAgentId"):
        agent = "agent-" + metas[agent]["parentAgentId"]
    meta = metas.get(agent, {})
    return agent, meta.get("agentType", "?"), meta.get("description", agent)[:40]


def tours(depuis, jusqua, rejeu):
    """Les réponses de la fenêtre ; la dernière activité de chaque arbre : son dernier tour, ou en direct l'écriture la
    plus récente de ses transcripts, qui bouge aussi quand un outil rend ; et les agents qui ont rendu leur rapport."""
    metas = {}
    for m in glob.glob(f"{PROJETS}/*/*/subagents/*.meta.json"):
        try:
            metas[os.path.basename(m)[:-10]] = json.load(open(m))
        except (OSError, ValueError):
            pass
    vus, activite, avertis, dernier = {}, {}, {}, {}
    for f in glob.glob(f"{PROJETS}/**/*.jsonl", recursive=True):
        if os.path.getmtime(f) < depuis:
            continue
        role = racine(f, metas)
        agent = os.path.basename(f)[:-6]
        if not rejeu:
            activite[role[0]] = max(activite.get(role[0], 0), os.path.getmtime(f))
        for ligne in open(f, errors="ignore"):
            try:
                o = json.loads(ligne)  # une ligne tronquée, en cours d'écriture, se saute
            except ValueError:
                continue
            if "timestamp" in o and instant(o["timestamp"]) <= jusqua:
                t = instant(o["timestamp"])
                dernier[agent] = max(dernier.get(agent, 0), t)
                contenu = o.get("content")
                if o.get("type") == "queue-operation" and isinstance(contenu, str) and contenu.startswith("<task-notification>"):
                    for tache in FIN.findall(contenu):
                        avertis["agent-" + tache] = max(avertis.get("agent-" + tache, 0), t)
            u = (o.get("message") or {}).get("usage") if o.get("type") == "assistant" else None
            if not u or "timestamp" not in o:
                continue
            t = instant(o["timestamp"])
            if depuis <= t <= jusqua:
                # Une réponse occupe une ligne par bloc, chacune portant le même usage : on groupe par message.id.
                vus[o["message"]["id"]] = (t, u.get("input_tokens", 0) + u.get("output_tokens", 0) + u.get("cache_creation_input_tokens", 0), role)
                activite[role[0]] = max(activite.get(role[0], 0), t)
    # Fini : averti après sa dernière ligne. Repris par SendMessage, il écrit de nouveau et redevient vivant.
    finis = {a for a, t in avertis.items() if t >= dernier.get(a, math.inf)}
    return vus.values(), activite, finis


def rythme_pondere(points, ouverture, maintenant):
    """Unités par seconde, chaque dépense pesant moitié moins toutes les DEMI_VIE_S : la moyenne exponentielle du rythme.

    Normalisée sur le temps écoulé depuis l'ouverture, elle vaut la moyenne simple au début de la fenêtre et pèse
    l'heure présente ensuite. La statusline (`a_sec` de `.claude/statusline/session.sh`) applique la même formule aux
    pourcentages qu'elle relève : la changer ici, c'est la changer là."""
    if maintenant <= ouverture:
        return 0.0
    somme = sum(n * 2 ** (-(maintenant - t) / DEMI_VIE_S) for t, n in points if t <= maintenant)
    return somme / (DEMI_VIE_S / math.log(2) * (1 - 2 ** (-(maintenant - ouverture) / DEMI_VIE_S)))


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--taille", type=float, help="taille de la fenêtre en M de jetons neufs, si l'étalonnage est impossible")
    p.add_argument("--a", help="instant à rejouer (ISO 8601), au lieu de maintenant")
    p.add_argument("--pourcent", type=float, help="pourcentage dépensé à cet instant, au lieu du payload")
    p.add_argument("--remise", help="remise de la fenêtre à cet instant (ISO 8601), au lieu du payload")
    p.add_argument("--semaine", type=float, help="pourcentage de la semaine dépensé à cet instant, au lieu du payload")
    p.add_argument("--semaine-remise", help="remise de la semaine (ISO 8601), au lieu du payload")
    a = p.parse_args()

    maintenant = instant(a.a) if a.a else time.time()
    if a.pourcent is not None and a.remise:
        pct, remise = a.pourcent, instant(a.remise)
    else:
        try:
            entree = json.load(open(PAYLOAD))
        except (OSError, ValueError):
            sys.exit(f"payload illisible : {PAYLOAD} — `touch ~/.claude/.statusline-debug` et attends un tick")
        age = time.time() - os.path.getmtime(PAYLOAD)
        if age > 120 and not a.a:
            print(f"! payload vieux de {duree(age)} : témoin éteint ou statusline arrêtée, les chiffres sont figés")
        f = (entree.get("rate_limits") or {}).get("five_hour")
        if not f:
            sys.exit("pas de rate_limits.five_hour dans le payload : le forfait n'a pas de fenêtre de cinq heures, seule la semaine compte")
        pct, remise = float(f["used_percentage"]), float(f["resets_at"])

    if a.semaine is not None and a.semaine_remise:
        semaine = (a.semaine, instant(a.semaine_remise))
    else:
        try:
            s7 = json.load(open(PAYLOAD))["rate_limits"]["seven_day"]
            semaine = (float(s7["used_percentage"]), float(s7["resets_at"]))
        except (OSError, ValueError, KeyError, TypeError):
            semaine = None

    if remise <= maintenant:
        print(f"fenêtre fermée depuis {heure(remise)} : rien n'est dépensé, la suivante s'ouvre au prochain tour")
        return
    ouverture = remise - FENETRE_S
    ecoule, reste_s = maintenant - ouverture, remise - maintenant
    print(f"fenêtre  {pct:.0f} % dépensés à {heure(maintenant)}, ouverte à {heure(ouverture)}, remise à {heure(remise)} (dans {duree(reste_s)})")

    liste, activite, finis = tours(ouverture, maintenant, bool(a.a))
    liste = list(liste)
    depuis_ouverture = sum(n for _, n, _ in liste) / 1e6
    recents = [(t, n, r) for t, n, r in liste if t >= maintenant - RECENT_S]
    if pct >= 5 and depuis_ouverture > 0:
        taille, origine = depuis_ouverture * 100 / pct, "étalonnée"
    elif a.taille:
        taille, origine = a.taille, "donnée"
    elif pct >= 5:
        taille, origine = TAILLE_REPLI_M, "aucun jeton neuf dans les transcripts de ce poste, celle de orchestrateur/couts.md"
    else:
        taille, origine = TAILLE_REPLI_M, f"trop tôt pour l'étalonner à {pct:.0f} %, celle de orchestrateur/couts.md"
    print(f"taille   ≈ {taille:.1f} M de jetons neufs ({origine}), dont {depuis_ouverture:.2f} M dépensés")
    if pct >= 5 and depuis_ouverture == 0:
        # La fenêtre est celle du compte : ce qu'un autre poste ou claude.ai y dépense n'est dans aucun transcript d'ici,
        # et un rythme nul y dirait « rien ne dépense » d'une fenêtre qui se vide.
        print(f"verdict  INCONNU : {pct:.0f} % dépensés, et aucun transcript de ce poste ne dit à quel rythme")
        print("lancer   aucun ; le rythme de la fenêtre ne se mesure pas d'ici")
        return

    # Rejoué sur les fenêtres du 2026-11-16 au 2026-12-17, le rythme pondéré prévoyait mieux que la moyenne depuis
    # l'ouverture et que la dernière demi-heure seule : 15,3 points d'erreur moyenne contre 16,6 et 16,0.
    moyenne = pct / (ecoule / 60) if ecoule > 0 else 0.0
    # Seuls la session principale et les agents vivants se prolongent ; un agent fini sort dès sa fin, un agent pendu après
    # VIVANT_S. Sur le même banc, l'erreur moyenne passe de 14,8 à 13,6 points.
    def vivant(role):
        if role[1] == "session":
            return True
        return role[0] not in finis and activite.get(role[0], 0) >= maintenant - VIVANT_S
    pondere_mh = rythme_pondere([(t, n) for t, n, r in liste if vivant(r)], ouverture, maintenant) / 1e6 * 3600
    rythme = pondere_mh / taille * 100 / 60
    print(f"rythme   {moyenne:.2f} %/min depuis l'ouverture, {rythme:.2f} %/min pondéré sur une demi-vie de 30 min ({pondere_mh:.1f} M/h)")
    morts = {r for _, _, r in liste if not vivant(r)}
    vivants = {r for _, _, r in liste if r[1] != "session" and vivant(r)}
    if morts:
        arretes_m = sum(n for _, n, r in liste if r in morts) / 1e6
        print(f"agents   {len(vivants)} vivant(s) ; {len(morts)} fini(s), ou muet(s) depuis plus de {VIVANT_S // 60} min, dont les {arretes_m:.2f} M ne se prolongent pas")

    if ecoule < JEUNE_S:
        rythme = 0.0
    a_sec = maintenant + (100 - pct) / rythme * 60 if rythme > 0 else remise
    if ecoule < JEUNE_S:
        print(f"verdict  TIENT : ouverte depuis {duree(ecoule)}, trop tôt pour qu'un rythme dise quand elle sera vide")
    elif rythme <= 0:
        print("verdict  TIENT : rien ne dépense")
    elif a_sec >= remise:
        print(f"verdict  TIENT : {pct + rythme * reste_s / 60:.0f} % à la remise, à ce rythme")
    else:
        print(f"verdict  À SEC vers {heure(a_sec)}, {duree(remise - a_sec)} avant la remise")

    par_agent, ne = {}, {}
    for t, n, r in recents:
        if r[1] != "session" and vivant(r):
            par_agent[r] = par_agent.get(r, 0) + n
            ne[r] = min(ne.get(r, t), t)
    couts = {r: n / 1e6 * 3600 / (maintenant - ne[r]) for r, n in par_agent.items() if maintenant - ne[r] >= MESURABLE_S}
    if couts:
        unitaire = sum(couts.values()) / len(couts)
        cout = f"un agent vivant coûte ici {unitaire:.1f} M/h"
    else:
        unitaire = COUT_REPLI_MH
        cout = f"aucun agent vivant depuis {MESURABLE_S // 60} min pour le mesurer, {unitaire} M/h, la médiane d'un ouvrier en revue"
    # Un agent lancé ne compte que ce qu'il dépensera avant la remise, une demi-heure au moins : prolongé jusqu'à elle à
    # 1,9 à 3 M/h, il a fait retenir quatre réveils de la fenêtre du 2026-12-17 14:10, qui a fini vers 88 %.
    prevu = pct + rythme * reste_s / 60
    lancement = min(COUT_LANCEMENT_M, unitaire * max(reste_s, RECENT_S) / 3600)
    marge = (CIBLE_PCT - prevu) / 100 * taille
    print(f"marge    {marge:+.1f} M avant {CIBLE_PCT} % à la remise ; un agent lancé y dépensera {lancement:.1f} M ; {cout}")
    place_fin = (100 - prevu) / 100 * taille
    fin = unitaire * reste_s / 3600
    if reste_s <= FIN_DE_FENETRE_S and a_sec >= remise:
        n = min(LANCEMENTS_EN_FIN, math.floor(place_fin / fin)) if fin > 0 else LANCEMENTS_EN_FIN
        if n > 0:
            raison = f"la remise est dans {duree(reste_s)}, et la fenêtre tient jusqu'à elle avec {'eux' if n > 1 else 'lui'}"
        else:
            raison = f"un agent de plus viderait la fenêtre dans les {duree(reste_s)} qui restent avant la remise"
    elif pct >= PLAFOND_PCT:
        n, raison = 0, f"{pct:.0f} % dépensés, au plafond de {PLAFOND_PCT} % ; ce qui tourne finit la fenêtre"
    elif marge >= 0:
        n, raison = math.floor(marge / lancement), f"pour finir sous {CIBLE_PCT} % à la remise"
    else:
        n, raison = 0, f"à ce rythme la fenêtre finit vers {prevu:.0f} %, au-delà de {CIBLE_PCT} %"

    # La semaine plafonne ce que la fenêtre admet, quand elle se remet après elle : ce qui tourne y dépensera au moins ce
    # qu'il dépense d'ici la remise de la fenêtre, et chaque agent vivant au plus un lancement.
    if semaine and semaine[1] > remise:
        sem_pct, sem_remise = semaine
        place_sem = (100 - MARGE_SEMAINE_PCT - sem_pct) / FENETRE_EN_SEMAINE_PCT * taille
        engage = max((prevu - pct) / 100 * taille, len(vivants) * COUT_LANCEMENT_M)
        n_sem = max(0, math.floor((place_sem - engage) / COUT_LANCEMENT_M))
        print(f"semaine  {sem_pct:.0f} % dépensés, remise {time.strftime("%a %H:%M", time.localtime(sem_remise))} : {place_sem:+.1f} M avant les {MARGE_SEMAINE_PCT} % "
              f"gardés pour l'utilisateur, dont {engage:.1f} M pris par ce qui tourne ; elle tient {n_sem} agent(s) de plus")
        if n_sem < n:
            # La raison de `lancer` est la seule ligne qui dise ce que la semaine retient : une seconde ligne
            # « retient » à côté d'un `lancer 4` a fait lire deux décisions le 2026-12-22 à 15 h 20.
            n = n_sem
            raison = (f"la semaine n'en tient {f'pas plus de {n_sem}' if n_sem else 'plus aucun'} jusqu'à sa remise "
                      f"sans entamer les {MARGE_SEMAINE_PCT} % gardés pour l'utilisateur")
    if n > 0:
        print(f"lancer   {n} agent(s) de plus : {raison}")
    else:
        print(f"lancer   aucun ; {raison}")
    for r in sorted(par_agent, key=lambda r: -couts.get(r, 0))[:6]:
        print(f"  {f'{couts[r]:5.1f} M/h' if r in couts else 'trop jeune'}  {r[1]} — {r[2]}")


if __name__ == "__main__":
    main()
