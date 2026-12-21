#!/usr/bin/env python3
"""What the orchestrator decides at each wake-up of the regisseur, measured rather than remembered.

Reads the five-hour window through prevision.py (mesurer-les-jetons, the one forecasting method),
the week from the status line's payload, the user's last message or review comment from the session transcripts,
and the regisseur's state on disk. Prints a few lines ending with one `décision`. Owner: regisseur/SKILL.md.
"""
import argparse
import datetime as dt
import json
import math
import os
import pathlib
import re
import subprocess
import sys
import time

REVIEW_HOURS = (10, 14, 19)
PREPARE_AHEAD_S = 40 * 60           # a wake-up fires every 30 min, late by a constant up to 15
MISSED_LIMIT = 3
WEEK_TOLERANCE = 5                  # points of the week spent ahead of the time elapsed; governs only when the plan has no five-hour window
CRON_RENEW_AFTER_S = 25 * 86400     # recurring CronCreate tasks expire after 30 days
WAKE_TEXT = "Réveil du régisseur"  # the fixed prompt of the cron, never a message of the user

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "mesurer-les-jetons"))
from prevision import CIBLE_PCT, FIN_DE_FENETRE_S, PLAFOND_PCT  # noqa: E402  owned by prevision.py
PAYLOAD = pathlib.Path(os.environ.get("STATUSLINE_PAYLOAD", pathlib.Path.home() / ".claude/.statusline-derniere-entree.json"))


def main_checkout():
    common = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
                            capture_output=True, text=True, cwd=HERE).stdout.strip()
    return pathlib.Path(common).parent


def state_dir():
    return pathlib.Path(os.environ.get("REGISSEUR_ETAT") or main_checkout() / ".claude/regisseur")


def transcripts_dir():
    if os.environ.get("REGISSEUR_TRANSCRIPTS"):
        return pathlib.Path(os.environ["REGISSEUR_TRANSCRIPTS"])
    return pathlib.Path.home() / ".claude/projects" / str(main_checkout()).replace("/", "-")


def text_of(content):
    if isinstance(content, str):
        return content
    return " ".join(b.get("text", "") for b in content if isinstance(b, dict))


def last_human_signs(now, review_slug=None):
    """The user's newest typed message and newest comment sent to Claude on the review artifact, in any main session of
    this repository (subagents excluded). Either says they are there; only the comment says they read a review."""
    typed = comment = None
    for f in transcripts_dir().glob("*.jsonl"):
        if f.stat().st_mtime < now - 4 * 86400:
            continue
        for line in f.open(errors="replace"):
            if '"human"' not in line and not (review_slug and review_slug in line):
                continue
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if e.get("type") != "user":
                continue
            text = text_of(e["message"].get("content", ""))
            t = dt.datetime.fromisoformat(e["timestamp"].replace("Z", "+00:00")).timestamp()
            if is_typed(e, text):
                typed = max(typed or t, t)
            elif is_review_comment(e, text, review_slug):
                comment = max(comment or t, t)
    return typed, comment


def is_typed(e, text):
    return (e.get("origin") or {}).get("kind") == "human" and not text.lstrip().startswith(WAKE_TEXT)


def is_review_comment(e, text, review_slug):
    # A comment sent to Claude on an artifact reaches the session as a task notification, not as a human turn
    # (2026-12-17, 13:38-13:43): <task-type>artifact-auto-react</task-type>, the artifact's slug in its body.
    return bool(review_slug) and (e.get("origin") or {}).get("kind") == "task-notification" \
        and "<task-type>artifact-auto-react</task-type>" in text and f'slug "{review_slug}"' in text


def slots(start, end):
    """Review times in (start, end], local time."""
    day = dt.datetime.fromtimestamp(start).date()
    while True:
        for h in REVIEW_HOURS:
            t = dt.datetime.combine(day, dt.time(h)).timestamp()
            if t > end:
                return
            if t > start:
                yield t
        day += dt.timedelta(days=1)


def hhmm(t):
    return dt.datetime.fromtimestamp(t).strftime("%a %H:%M")


def iso(t):
    return dt.datetime.fromtimestamp(t, dt.timezone.utc).isoformat()


def forecast(args=()):
    out = subprocess.run([sys.executable, str(HERE.parent / "mesurer-les-jetons/prevision.py"), *args],
                         capture_output=True, text=True).stdout
    verdict = next((l for l in out.splitlines() if l.startswith(("verdict", "fenêtre fermée", "trop tôt", "!"))), "verdict  illisible")
    launch = next((l for l in out.splitlines() if l.startswith("lancer")), None)
    spent = next((l for l in out.splitlines() if l.startswith("fenêtre  ")), None)
    n = 0
    if launch and (m := re.match(r"lancer\s+(\d+)", launch)):
        n = int(m.group(1))
    return spent, verdict, launch, n


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--demarrer", action="store_true", help="prend le service : la revue passée compte pour préparée")
    p.add_argument("--arreter", action="store_true", help="rend le service")
    p.add_argument("--cron", help="identifiant du CronCreate du réveil, tout juste créé")
    p.add_argument("--revue-publiee", metavar="SLUG", help="l'artefact de la revue vient d'être publié")
    p.add_argument("--revue-lue", action="store_true", help="l'utilisateur a répondu à la dernière revue publiée")
    p.add_argument("--reveil-unique", type=int, metavar="INSTANT", help="le cron récurrent est supprimé, un réveil unique est créé à cet instant (epoch)")
    p.add_argument("--session", help="la session qui porte le régisseur, que le hook de démarrage a nommée")
    a = p.parse_args()

    now = float(os.environ.get("REGISSEUR_MAINTENANT") or time.time())
    sd = state_dir()
    sd.mkdir(parents=True, exist_ok=True)
    state_file = sd / "etat.json"
    state = json.loads(state_file.read_text()) if state_file.exists() else {}

    past = list(slots(now - 2 * 86400, now))
    latest_slot = past[-1] if past else None
    upcoming = next(slots(now, now + 86400))
    prepared = state.get("revue_preparee", 0)
    due = None
    if upcoming - now <= PREPARE_AHEAD_S and prepared < upcoming:
        due = upcoming
    elif latest_slot and prepared < latest_slot:
        due = latest_slot
    to_publish = upcoming if prepared < upcoming else next(slots(upcoming, upcoming + 86400))

    if a.demarrer:
        if not a.session:
            p.error("--demarrer demande --session <id>, que la ligne du hook de démarrage donne")
        state.update(actif=True, demarree=now, revue_preparee=latest_slot or 0, session=a.session, battement=now)
        state.pop("cron", None)
    elif a.session and a.session == state.get("session"):
        state["battement"] = now  # the heartbeat regisseur_au_demarrage.sh reads
        state_file.write_text(json.dumps(state, indent=1))
    if a.arreter:
        state["actif"] = False
    if a.cron:
        state.update(cron=a.cron, cron_cree=now)
        state.pop("reveil_unique", None)
    if a.reveil_unique:
        state.update(reveil_unique=a.reveil_unique)
        state.pop("cron", None)
    if a.revue_publiee:
        # Published while no review is due, it was published ahead: it counts for the next one.
        state.update(revue_preparee=due or upcoming, artefact=a.revue_publiee)
    if a.revue_lue:
        state.update(revue_lue=min(state.get("revue_preparee", 0), now))
    if a.demarrer or a.arreter or a.cron or a.revue_publiee or a.revue_lue or a.reveil_unique:
        state_file.write_text(json.dumps(state, indent=1))
        print(f"état     écrit dans {state_file}")
        return
    missed = 0
    if not state.get("actif"):
        print("service  rendu : seul le budget suit ; `reveil.py --demarrer` le reprend (regisseur § 1)")
    else:
        typed, comment = last_human_signs(now, state.get("artefact"))
        human = max(typed or 0, comment or 0) or state.get("demarree", now)
        missed = max(len(list(slots(human, now))) - 1, 0)
        # A review counts as read once the user answered it: a comment on its artifact, or a message the session marked
        # with --revue-lue. A message alone does not: on 2026-12-21 they wrote all afternoon without opening the 14:00 one.
        commented = list(slots(comment - 2 * 86400, comment)) if comment else []
        read = max(state.get("revue_lue", 0), commented[-1] if commented else 0)
        since = max(read or state.get("demarree", now), now - 2 * 86400)
        print(f"revues   {missed} manquée(s) sur {MISSED_LIMIT} ; dernier message ou commentaire de l'utilisateur {hhmm(human)} ; "
              f"prochaine à publier {hhmm(to_publish)}, due dès {hhmm(to_publish - PREPARE_AHEAD_S)}")
        if state.get("reveil_unique", 0) > now:
            print(f"réveil   unique à {hhmm(state['reveil_unique'])}, qui recrée le récurrent : rien à faire d'ici là (regisseur § 2)")
        elif not state.get("cron") or now - state.get("cron_cree", 0) > CRON_RENEW_AFTER_S:
            print("réveil   à (re)créer : CronCreate puis `reveil.py --cron <id>` (regisseur § 1)")
        if due:
            print(f"revue    à publier pour {hhmm(due)}, ce qui s'est passé depuis {dt.datetime.fromtimestamp(since).isoformat(timespec='minutes')} (regisseur/revues.md)")

    payload = json.loads(PAYLOAD.read_text())
    week = payload["rate_limits"]["seven_day"]
    elapsed = (604800 - (week["resets_at"] - now)) * 100 / 604800
    ahead = week["used_percentage"] - elapsed
    print(f"semaine  {week['used_percentage']:.0f} % dépensés pour {elapsed:.0f} % écoulés, remise {hhmm(week['resets_at'])}")
    window = (payload.get("rate_limits") or {}).get("five_hour")
    # Right after a reset the payload may carry no five-hour window until the first turn opens the next one (2026-12-17,
    # 14:11): absent less than a day after the last reset seen, or past its reset, it is a fresh one, not a plan without one.
    fresh = window["resets_at"] <= now if window else now - 86400 < state.get("fenetre_remise", 0) <= now
    if window and window.get("resets_at") != state.get("fenetre_remise"):
        state["fenetre_remise"] = window["resets_at"]
        state_file.write_text(json.dumps(state, indent=1))
    replay = ["--a", iso(now), "--pourcent", str(window["used_percentage"]), "--remise", iso(window["resets_at"])] \
        if window and os.environ.get("REGISSEUR_MAINTENANT") else []
    if fresh:
        print("fenêtre  neuve : remise passée, la suivante s'ouvre au prochain tour ; prévue vide sur cinq heures")
        window = {"used_percentage": 0, "resets_at": now + 5 * 3600}
        replay = (["--a", iso(now)] if os.environ.get("REGISSEUR_MAINTENANT") else []) + ["--pourcent", "0", "--remise", iso(window["resets_at"])]
    if window:
        spent, verdict, launch, n = forecast(replay)
        if spent:
            print(spent)
        print(verdict)
        if launch:
            print(launch)
    else:
        print("fenêtre  absente du payload : le forfait n'a pas de fenêtre de cinq heures, la dépense se règle sur la semaine seule")

    if window and not fresh and state.get("actif") and state.get("cron") and missed < MISSED_LIMIT \
            and window["used_percentage"] >= PLAFOND_PCT and n == 0:
        # Nothing can be launched before the last half-hour, where prevision.py lifts the ceiling, nor in it once it
        # holds back: the recurring wake-ups would all hold back. Sleep until then, or until the next review must be
        # prepared, if it comes first.
        nxt = to_publish if due != upcoming else next(slots(upcoming, upcoming + 86400))
        until = window["resets_at"] - FIN_DE_FENETRE_S if window["resets_at"] - now > FIN_DE_FENETRE_S + 60 else window["resets_at"]
        wake = int(min(math.ceil((until + 60) / 60) * 60, nxt - 30 * 60))
        w = dt.datetime.fromtimestamp(wake)
        print(f"réveil   utile à {hhmm(wake)} : CronDelete du récurrent {state['cron']}, CronCreate unique « {w.minute} {w.hour} {w.day} {w.month} * », "
              f"puis `reveil.py --reveil-unique {wake}` (regisseur § 2)")

    if missed >= MISSED_LIMIT:
        print(f"décision ARRÊT : {missed} revues manquées d'affilée, ne lance rien jusqu'au prochain message de l'utilisateur")
    elif not window and ahead > WEEK_TOLERANCE:
        print(f"décision retenir : la semaine est dépensée {ahead:.0f} points plus vite qu'elle ne s'écoule")
    elif not window:
        print("décision lancer autant que la machine en porte (orchestrateur § 3) : la semaine est à l'allure")
    elif n > 0:
        print(f"décision lancer {n} agent(s) au plus, la machine permettant (orchestrateur § 3)")
    else:
        why = re.sub(r"^lancer\s+aucun\s*[;:]\s*", "", launch) if launch else f"un agent de plus finirait la fenêtre au-delà de {CIBLE_PCT} %"
        print(f"décision retenir : {why}")


if __name__ == "__main__":
    main()
