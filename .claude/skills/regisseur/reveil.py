#!/usr/bin/env python3
"""What the orchestrator decides at each wake-up of the regisseur, measured rather than remembered.

Reads the five-hour window through prevision.py (mesurer-les-jetons, the one forecasting method),
the week from the status line's payload, the user's last message or comment on the review box from the session transcripts,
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

FROZEN_AFTER_SIGN_S = 15 * 60      # the user's comments on the review box come in bursts of 6 min at most, 2 min apart (2026-12-17 to 22)
STOP_WITHOUT_SIGN_S = 24 * 3600     # no typed message nor comment for this long: nothing is launched any more
REST_S = 2 * 3600                   # how long the session sleeps when nothing runs and nothing can be launched
READ_SPAN_S = 2 * 86400             # what was done is shown back to the last reading, two days at most
WEEK_TOLERANCE = 5                  # points of the week spent ahead of the time elapsed; governs only when the plan has no five-hour window
CRON_RENEW_AFTER_S = 25 * 86400     # recurring CronCreate tasks expire after 30 days
WAKE_TEXT = "Réveil du régisseur"  # the fixed prompt of the cron, never a message of the user

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent / "mesurer-les-jetons"))
from prevision import CIBLE_PCT, FIN_DE_FENETRE_S, MARGE_SEMAINE_PCT, PLAFOND_PCT  # noqa: E402  owned by prevision.py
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
    """The user's newest typed message and newest comment sent to Claude on the review box, in any main session of
    this repository (subagents excluded). Either says they are there; only the comment says they read the box."""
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


def hhmm(t):
    return dt.datetime.fromtimestamp(t).strftime("%a %H:%M")


def cron_at(t):
    w = dt.datetime.fromtimestamp(t)
    return f"« {w.minute} {w.hour} {w.day} {w.month} * »"


def iso(t):
    return dt.datetime.fromtimestamp(t, dt.timezone.utc).isoformat()


def forecast(args=()):
    out = subprocess.run([sys.executable, str(HERE.parent / "mesurer-les-jetons/prevision.py"), *args],
                         capture_output=True, text=True).stdout
    verdict = next((l for l in out.splitlines() if l.startswith(("verdict", "fenêtre fermée", "trop tôt", "!"))), "verdict  illisible")
    launch = next((l for l in out.splitlines() if l.startswith("lancer")), None)
    spent = next((l for l in out.splitlines() if l.startswith("fenêtre  ")), None)
    week_holds = next((l for l in out.splitlines() if l.startswith("semaine  retient")), None)
    n = 0
    if launch and (m := re.match(r"lancer\s+(\d+)", launch)):
        n = int(m.group(1))
    return spent, verdict, launch, n, week_holds


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--demarrer", action="store_true", help="prend le service")
    p.add_argument("--arreter", action="store_true", help="rend le service")
    p.add_argument("--cron", help="identifiant du CronCreate du réveil, tout juste créé")
    p.add_argument("--boite-publiee", metavar="SLUG", help="la boîte de revue vient d'être publiée")
    p.add_argument("--cloche", action="store_true", help="avec --boite-publiee : le message qui la rend commence par la cloche")
    p.add_argument("--marques", action="store_true", help="avec --boite-publiee : la publication n'a posé que des ✅ ou des ⏳, rien de la file n'est parti")
    p.add_argument("--boite-lue", action="store_true", help="l'utilisateur a répondu par un message à une carte de la boîte")
    p.add_argument("--reveils-supprimes", action="store_true", help="à l'ARRÊT : le cron et le réveil unique sont supprimés, plus aucun réveil")
    p.add_argument("--reveil-unique", type=int, metavar="INSTANT", help="le cron récurrent est supprimé, un réveil unique est créé à cet instant (epoch)")
    p.add_argument("--session", help="la session qui porte le régisseur, que le hook de démarrage a nommée")
    a = p.parse_args()

    now = float(os.environ.get("REGISSEUR_MAINTENANT") or time.time())
    sd = state_dir()
    sd.mkdir(parents=True, exist_ok=True)
    state_file = sd / "etat.json"
    state = json.loads(state_file.read_text()) if state_file.exists() else {}

    typed, comment = last_human_signs(now, state.get("artefact")) if state.get("actif") else (None, None)
    # Any sign of the user freezes the box, a typed message as much as a comment on it (the user, 2026-12-22).
    last_sign = max(typed or 0, comment or 0)
    frozen_until = last_sign + FROZEN_AFTER_SIGN_S if last_sign + FROZEN_AFTER_SIGN_S > now else None
    # The box was read up to the user's last comment on it, or the last card they answered by a message (--boite-lue).
    read = max(state.get("lue", 0), comment or 0)

    if a.demarrer:
        if not a.session:
            p.error("--demarrer demande --session <id>, que la ligne du hook de démarrage donne")
        state.update(actif=True, demarree=now, session=a.session, battement=now)
        for key in ("cron", "revue_preparee", "revue_lue"):
            state.pop(key, None)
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
    if a.boite_publiee and a.marques:
        # A mark is published at once, frozen or not (the user, 2026-12-22); what the queue gained meanwhile still waits.
        state.update(artefact=a.boite_publiee)
    elif a.boite_publiee:
        if frozen_until:
            print(f"! la boîte est figée jusqu'à {hhmm(frozen_until)} : cette publication l'a changée pendant que l'utilisateur est là (regisseur/revues.md)")
        state.update(artefact=a.boite_publiee, publiee=now)
        if a.cloche:
            state["sonnee"] = now
    if a.boite_lue:
        state["lue"] = now
    if a.reveils_supprimes:
        state["reveils_supprimes"] = now
        for key in ("cron", "reveil_unique"):
            state.pop(key, None)
    if a.demarrer or a.arreter or a.cron or a.boite_publiee or a.boite_lue or a.reveil_unique or a.reveils_supprimes:
        state_file.write_text(json.dumps(state, indent=1))
        print(f"état     écrit dans {state_file}")
        return
    stopped = False
    if not state.get("actif"):
        print("service  rendu : seul le budget suit ; `reveil.py --demarrer` le reprend (regisseur § 1)")
    else:
        human = max(typed or 0, comment or 0) or state.get("demarree", now)
        stopped = now - human >= STOP_WITHOUT_SIGN_S
        since = max(read or state.get("demarree", now), now - READ_SPAN_S)
        print(f"signes   dernier message ou commentaire de l'utilisateur {hhmm(human)} ; sans autre signe, arrêt à {hhmm(human + STOP_WITHOUT_SIGN_S)}")
        queue = state_dir() / "file.md"
        changed = queue.exists() and queue.stat().st_mtime > state.get("publiee", 0)
        if frozen_until:
            print(f"boîte    figée jusqu'à {hhmm(frozen_until)} : l'utilisateur est là (dernier message ou commentaire {hhmm(last_sign)}), n'y publie rien (regisseur/revues.md)")
        elif changed:
            print(f"boîte    à republier : la file a changé depuis la dernière publication ; lue jusqu'à "
                  f"{dt.datetime.fromtimestamp(since).isoformat(timespec='minutes')}, ce qui s'est fait et les ✅ d'avant en sortent (regisseur/revues.md)")
        if state.get("sonnee", 0) > read:
            print(f"cloche   déjà sonnée à {hhmm(state['sonnee'])}, pas lue depuis : aucune autre avant sa prochaine lecture")
        else:
            print("cloche   libre : la prochaine chose qui attend l'utilisateur la sonne (`--boite-publiee <slug> --cloche`)")
        if state.get("reveil_unique", 0) > now:
            print(f"réveil   unique à {hhmm(state['reveil_unique'])}, qui recrée le récurrent : rien à faire d'ici là (regisseur § 2)")
        elif stopped and not state.get("cron"):
            print("réveil   aucun depuis l'arrêt : le prochain message ou commentaire de l'utilisateur réveille la session (regisseur § 2)")
        elif not state.get("cron") or now - state.get("cron_cree", 0) > CRON_RENEW_AFTER_S:
            print("réveil   à (re)créer : CronCreate puis `reveil.py --cron <id>` (regisseur § 1)")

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
    week_args = ["--semaine", str(week["used_percentage"]), "--semaine-remise", iso(week["resets_at"])]
    replay = ["--a", iso(now), "--pourcent", str(window["used_percentage"]), "--remise", iso(window["resets_at"])] \
        if window and os.environ.get("REGISSEUR_MAINTENANT") else []
    if fresh:
        print("fenêtre  neuve : remise passée, la suivante s'ouvre au prochain tour ; prévue vide sur cinq heures")
        window = {"used_percentage": 0, "resets_at": now + 5 * 3600}
        replay = (["--a", iso(now)] if os.environ.get("REGISSEUR_MAINTENANT") else []) + ["--pourcent", "0", "--remise", iso(window["resets_at"])]
    if window:
        spent, verdict, launch, n, week_holds = forecast(replay + week_args)
        if spent:
            print(spent)
        print(verdict)
        if week_holds:
            print(week_holds)
        if launch:
            print(launch)
    else:
        print("fenêtre  absente du payload : le forfait n'a pas de fenêtre de cinq heures, la dépense se règle sur la semaine seule")

    week_spent = not window and week["used_percentage"] >= 100 - MARGE_SEMAINE_PCT
    if state.get("actif") and state.get("cron") and not stopped and ((window and week_holds and n == 0) or week_spent):
        # The week lets nothing more go before its reset: the wake-ups until then would all hold back, and each one
        # spends a little of the margin kept for the user.
        wake = int(math.ceil((week["resets_at"] + 60) / 60) * 60)
        print(f"réveil   utile à {hhmm(wake)}, la remise de la semaine : CronDelete du récurrent {state['cron']}, CronCreate unique {cron_at(wake)}, "
              f"puis `reveil.py --reveil-unique {wake}` (regisseur § 2)")
    elif window and not fresh and state.get("actif") and state.get("cron") and not stopped \
            and window["used_percentage"] >= PLAFOND_PCT and n == 0:
        # Nothing can be launched before the last half-hour, where prevision.py lifts the ceiling, nor in it once it
        # holds back: the recurring wake-ups would all hold back. Sleep until then.
        until = window["resets_at"] - FIN_DE_FENETRE_S if window["resets_at"] - now > FIN_DE_FENETRE_S + 60 else window["resets_at"]
        wake = int(math.ceil((until + 60) / 60) * 60)
        print(f"réveil   utile à {hhmm(wake)} : CronDelete du récurrent {state['cron']}, CronCreate unique {cron_at(wake)}, "
              f"puis `reveil.py --reveil-unique {wake}` (regisseur § 2)")

    if not stopped and state.get("actif") and state.get("cron") and (not week_spent if not window else n > 0):
        rest = int(math.ceil((now + REST_S) / 60) * 60)
        print(f"repos    si rien ne tourne ni ne peut partir : CronDelete du récurrent {state['cron']}, CronCreate unique {cron_at(rest)}, "
              f"puis `reveil.py --reveil-unique {rest}` (regisseur § 2)")

    if stopped:
        first = state.get("arret") != human
        if first:
            state["arret"] = human
            state_file.write_text(json.dumps(state, indent=1))
        wakes = state.get("cron") or state.get("reveil_unique", 0) > now
        print(f"décision ARRÊT : aucun signe de l'utilisateur depuis {hhmm(human)}, ne lance rien jusqu'à son prochain message ou commentaire"
              + (" ; première fois : publie-le dans la boîte, avec la cloche" if first else "")
              + (f" ; CronDelete du récurrent {state.get('cron') or ''} et de tout réveil unique, puis `reveil.py --reveils-supprimes`" if wakes else ""))
    elif week_spent:
        print(f"décision retenir : {week['used_percentage']:.0f} % de la semaine dépensés : ce qui reste, sous la marge de {MARGE_SEMAINE_PCT} %, est à l'utilisateur")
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
