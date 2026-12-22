#!/usr/bin/env python3
"""« Reviews en attente », the review inbox: one file of cards, edited by commands, and the page generated from it.

The orchestrator writes what a card says and decides its marks; everything else is here: the order of the sections,
the orange frame of what blocks work, the hours, which cards the freeze holds back, which ✅ cards leave, the bell.
State in .claude/regisseur/review_inbox.json, written by this script alone. Owner: regisseur/revues.md.
"""
import argparse
import datetime as dt
import html
import json
import os
import pathlib
import re
import subprocess
import sys
import time

import reveil

ABSENCE_S = 3600  # a ✅ card leaves once the user, seen after its mark, stays away longer than this (the user, 2026-12-22)
LINEAR = "https://linear.app/pole-api/issue/"
SECTIONS = {"attend": "Ce qui t'attend", "human": "Tes tickets [Human]", "fait": "Ce qui s'est fait"}
MARKS = {"fait": "✅", "attente": "⏳"}
# Who designates the user in a --qui; « l'utilisateur ProConnect » is a third party (docs/glossaire.md), « sa revue » may be an agent's.
THE_USER = re.compile(r"(?i)\b(utilisat(eur|rice)s?(?!\s+ProConnect)|humain|toi|moi|vous|votre|vos|ta|ton|tes)\b")
MONTHS = "janvier février mars avril mai juin juillet août septembre octobre novembre décembre".split()
DAYS = "lun. mar. mer. jeu. ven. sam. dim.".split()

HERE = pathlib.Path(__file__).resolve().parent


def box_file():
    return reveil.state_dir() / "review_inbox.json"


def page_file():
    return pathlib.Path(os.environ.get("REVIEW_INBOX_PAGE") or reveil.main_checkout() / ".claude/captures/review_inbox.html")


def now():
    return float(os.environ.get("REGISSEUR_MAINTENANT") or time.time())


def load():
    f = box_file()
    return json.loads(f.read_text()) if f.exists() else {"cartes": []}


def save(box):
    f = box_file()
    f.parent.mkdir(parents=True, exist_ok=True)
    tmp = f.with_suffix(".tmp")
    tmp.write_text(json.dumps(box, indent=1, ensure_ascii=False))
    tmp.replace(f)


def state():
    f = reveil.state_dir() / "etat.json"
    return json.loads(f.read_text()) if f.exists() else {}


def log_removed(cards, reason, t):
    with (reveil.state_dir() / "review_inbox_removed.jsonl").open("a") as f:
        for c in cards:
            f.write(json.dumps({**c, "sortie": t, "raison": reason}, ensure_ascii=False) + "\n")


def hour(t, at=None):
    d, ref = dt.datetime.fromtimestamp(t), dt.datetime.fromtimestamp(at or now())
    hm = f"{d.hour} h {d.minute:02d}"
    return hm if d.date() == ref.date() else f"{DAYS[d.weekday()]} {d.day} à {hm}"


def find(box, key):
    key = key.upper() if re.fullmatch(r"(?i)oots-\d+", key) else key
    card = next((c for c in box["cartes"] if c["id"] == key and c["section"] != "fait"), None)
    if not card:
        sys.exit(f"revues   aucune carte {key} : `review_inbox.py voir` les liste")
    return card


# --- which cards leave, which the freeze holds back --------------------------------------------------------------

def signs(st, t):
    typed, comments = reveil.human_signs(t, st.get("artefact")) if st.get("actif") else ([], [])
    return sorted(typed + comments + ([st["lue"]] if st.get("lue") else []))


def last_closed_visit(all_signs, t):
    """End of the user's last visit followed by more than ABSENCE_S without a sign, whether they came back since or not."""
    end = None
    for s, nxt in zip(all_signs, all_signs[1:] + [t]):
        if nxt - s > ABSENCE_S:
            end = s
    return end


def leaving(box, st, t):
    end = last_closed_visit(signs(st, t), t)
    if end is None:
        return []
    return [c for c in box["cartes"]
            if (c["section"] == "fait" and c["cree"] <= end) or (c.get("etat") == "fait" and c["marquee"] <= end)]


def pending(box, st):
    """What changed since the last publication: (cards never published, published cards since rewritten or marked).
    The freeze holds back only the first: it keeps the page from growing under the user's eyes, never from answering
    what they just asked about (the user, 2026-12-22: « ben pourquoi c'est pas dans l'artefact ? »)."""
    published = st.get("publiee", 0)
    partly = max(published, st.get("marques_publiees", 0))
    new = [c for c in box["cartes"] if c["cree"] > published]
    updates = [c for c in box["cartes"] if c["cree"] <= published and max(c["changee"], c.get("marquee", 0)) > partly]
    return new, updates


def frozen_until(st, t):
    if not st.get("actif"):
        return None
    last = max(signs(st, t), default=0)
    return last + reveil.FROZEN_AFTER_SIGN_S if last + reveil.FROZEN_AFTER_SIGN_S > t else None


def summary_for_reveil(st, t):
    """The `revues` line of reveil.py, or None when nothing is to publish."""
    if not box_file().exists():
        return None
    box = load()
    new, marks = pending(box, st)
    out = leaving(box, st, t)
    frozen = frozen_until(st, t)
    if frozen:
        return (f"figée jusqu'à {reveil.hhmm(frozen)}, l'utilisateur est là ; {len(marks)} carte(s) marquée(s) ou réécrite(s) à publier tout de suite : `review_inbox.py page`"
                if marks else f"figée jusqu'à {reveil.hhmm(frozen)}, l'utilisateur est là : rien à publier")
    if new or marks or out:
        return f"à republier ({len(new)} carte(s) neuve(s), {len(marks)} marquée(s) ou réécrite(s), {len(out)} à sortir) : `review_inbox.py page`"
    return None


# --- the page ----------------------------------------------------------------------------------------------------

INLINE = re.compile(r"\[([^\]]+)\]\((https?://[^)\s]+)\)|`([^`]+)`|\*\*(.+?)\*\*|(https?://[^\s<]+)")


def inline(text):
    def one(m):
        if m.group(1):
            return f'<a href="{m.group(2)}">{m.group(1)}</a>'
        if m.group(3):
            return f"<code>{m.group(3)}</code>"
        if m.group(4):
            return f"<strong>{m.group(4)}</strong>"
        url = m.group(5).rstrip(".,;:")
        return f'<a href="{url}">{url}</a>' + m.group(5)[len(url):]
    return INLINE.sub(one, html.escape(text, quote=False))


def heading(c):
    name = f"{c['issue']} — {c['titre']}" if c.get("issue") else c["titre"]
    name = f'<a href="{LINEAR}{c["issue"]}">{inline(name)}</a>' if c.get("issue") else inline(name)
    mark = MARKS.get(c.get("etat"), "")
    dur = f' <span class="dur">· {inline(c["duree"])}</span>' if c.get("duree") else ""
    return f"{mark + ' ' if mark else ''}{name}{dur}"


def card_html(c, t):
    css = "done" if c.get("etat") in MARKS else ("block" if c.get("bloquant") else "")
    parts = [f'<article{f" class=\"{css}\"" if css else ""}>', f"<h3>{heading(c)}</h3>"]
    if c.get("bloquant") and c.get("etat") not in MARKS:
        parts.append(f'<p class="reco">Bloque : {inline(c["bloquant"])}</p>')
    parts += [f"<p>{inline(p)}</p>" for p in c.get("texte", [])]
    if c.get("etat") in MARKS:
        who = f"attend {inline(c['qui'])} : " if c.get("qui") else ""
        parts.append(f"<p>{MARKS[c['etat']]} {hour(c['marquee'], t)} — {who}{inline(c['decision'])}</p>")
    parts.append("</article>")
    return "\n".join(parts)


def attend_order(c):
    rank = 0 if c.get("bloquant") and c.get("etat") not in MARKS else {None: 1, "attente": 2, "fait": 3}[c.get("etat")]
    return rank, c["cree"]


def reveil_lines():
    out = subprocess.run([sys.executable, str(HERE / "reveil.py")], capture_output=True, text=True).stdout.splitlines()
    keep = ("semaine", "fenêtre", "verdict", "décision")
    return [l for l in out if l.startswith(keep)]


def render(shown, t, lines):
    attend = sorted((c for c in shown if c["section"] == "attend"), key=attend_order)
    human = sorted((c for c in shown if c["section"] == "human"), key=lambda c: (c.get("rang", 999), c["cree"]))
    done = sorted((c for c in shown if c["section"] == "fait"), key=lambda c: -c["cree"])
    d = dt.datetime.fromtimestamp(t)
    out = [HEAD, f'<p class="sub">Mise à jour le {d.day} {MONTHS[d.month - 1]} {d.year} à {d.hour} h {d.minute:02d}. '
           "Réponds par un commentaire sur une carte. Une carte traitée reçoit ✅, ou ⏳ quand elle attend quelqu'un d'autre ; "
           "une carte ✅ disparaît quand tu reviens après plus d'une heure d'absence.</p>"]
    out.append(f"<h2>{SECTIONS['attend']}</h2>")
    out.append('<div class="cards">\n' + "\n".join(card_html(c, t) for c in attend) + "\n</div>" if attend else "<p>Rien pour l'instant.</p>")
    if human:
        out.append(f"<h2>{SECTIONS['human']}</h2>")
        out.append('<p class="sub">Les tickets que toi seul peux faire, du plus important au moins important.</p>')
        out.append('<div class="cards">\n' + "\n".join(card_html(c, t) for c in human) + "\n</div>")
    out.append(f"<h2>{SECTIONS['fait']}</h2>")
    items = [f"<li>{hour(c['cree'], t)} — "
             + (f'<a href="{LINEAR}{c["issue"]}">{inline(c["issue"] + " — " + c["titre"])}</a> : ' if c.get("issue") else f"{inline(c['titre'])} : ")
             + " ".join(inline(p) for p in c.get("texte", [])) + "</li>" for c in done]
    out.append("<ul>\n" + "\n".join(items or ["<li>Rien de neuf.</li>"]) + "\n</ul>")
    spend = [l for l in lines if not l.startswith("décision")]
    decision = next((l for l in lines if l.startswith("décision")), None)
    out.append("<h2>La dépense</h2>")
    out.append("<ul>\n" + "\n".join(f"<li><code>{html.escape(l)}</code></li>" for l in spend) + "\n</ul>" if spend else "<p>Illisible.</p>")
    out.append("<h2>L'état</h2>")
    if decision and decision.startswith("décision ARRÊT"):
        out.append('<article class="block"><h3>ARRÊT</h3>'
                   f"<p>{inline(decision.removeprefix('décision ARRÊT : ').split(' ; ')[0])}.</p></article>")
    else:
        out.append(f"<p><code>{html.escape(decision or 'décision illisible')}</code></p>")
    out.append("</main></body></html>\n")
    return "\n".join(out)


HEAD = """<!DOCTYPE html>
<html lang="fr">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Reviews en attente</title>
<style>
:root{color-scheme:light dark;--bg:light-dark(#fff,#0d0e18);--ink:light-dark(#14110f,#ecebf3);--mute:light-dark(#5d6270,#a3a7b8);--acc:light-dark(#1d2bd8,#8d95ff);--line:light-dark(#e3e5ea,#262838);--org:light-dark(#c2410c,#fb923c)}
*{box-sizing:border-box;min-width:0}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.55 system-ui,sans-serif;overflow-x:clip}
main{max-width:1040px;margin:0 auto;padding:24px 16px 64px}
h1{font-size:32px;margin:0 0 6px}h2{font-size:22px;margin:40px 0 12px}
.sub{color:var(--mute);margin:0}
a{color:var(--acc);overflow-wrap:anywhere}
.cards{display:grid;gap:14px;grid-template-columns:minmax(0,1fr)}
.cards article,article.block{border:2px solid var(--acc);border-radius:10px;padding:14px 18px}
.cards article.block,article.block{border-color:var(--org)}
.cards article.done{border-color:var(--line)}
h3{margin:0 0 6px;font-size:17px}p{margin:6px 0}
.reco{color:var(--org);font-weight:600}
.dur{color:var(--mute);font-size:14px;font-weight:400}
ul{padding-left:20px}li{margin:6px 0}
code{font-size:14px;overflow-wrap:anywhere}
</style>
</head>
<body><main>
<h1>Reviews en attente</h1>"""


# --- commands ----------------------------------------------------------------------------------------------------

def cmd_add(a, box, t):
    if a.section != "fait" and not (a.issue or a.id):
        sys.exit("revues   une carte se nomme par --issue OOTS-<n>, ou --id quand elle n'a pas d'issue")
    issue = a.issue.upper() if a.issue else None
    key = issue or a.id
    card = {"section": a.section, "issue": issue, "titre": a.titre, "texte": a.texte, "cree": t, "changee": t}
    if a.bloquant:
        card["bloquant"] = a.bloquant
    if a.duree:
        card["duree"] = a.duree
    if a.section == "fait":
        card["id"] = f"{key or 'fait'}@{int(t)}"
        box["cartes"].append(card)
        print(f"revues   fait : {card['id']}")
        return
    old = next((c for c in box["cartes"] if c["id"] == key and c["section"] != "fait"), None)
    card["id"] = key
    if old:
        card["cree"] = old["cree"]
        card["rang"] = old.get("rang")
        box["cartes"].remove(old)
    box["cartes"].append(card)
    print(f"revues   {'carte réécrite, rouverte' if old else 'carte ajoutée'} : {key} ({SECTIONS[a.section]})")


def cmd_mark(a, box, t, etat, qui=None):
    card = find(box, a.carte)
    name = f"--issue {card['issue']}" if card.get("issue") else f"--id {card['id']}"
    reopen = f"ajouter --section {card['section']} {name} --titre … --texte …"
    if qui and THE_USER.search(qui):
        sys.exit(f"revues   ⏳ attend un tiers, pas l'utilisateur : pour lui remettre {card['id']} sous les yeux, "
                 f"`review_inbox.py {reopen}` la réécrit et la rouvre dans « {SECTIONS[card['section']]} »")
    card.update(etat=etat, decision=a.decision, marquee=t)
    card.pop("qui", None)
    if qui:
        card["qui"] = qui
    who = f", attend {qui}" if qui else ""
    print(f"revues   {MARKS[etat]} {card['id']} à {hour(t, t)}{who} : n'est plus à faire pour l'utilisateur (`{reopen}` la lui rouvre)")


def cmd_remove(a, box, t):
    card = find(box, a.carte)
    box["cartes"].remove(card)
    log_removed([card], a.raison, t)
    print(f"revues   retirée : {card['id']} ({a.raison})")


def cmd_human(a, box, t):
    keys = [k.upper() for k in a.issues]
    gone = [c for c in box["cartes"] if c["section"] == "human" and c.get("issue") and c["issue"] not in keys]
    for c in gone:
        box["cartes"].remove(c)
    if gone:
        log_removed(gone, "ticket [Human] fermé dans Linear", t)
    have = {c["issue"]: c for c in box["cartes"] if c["section"] == "human"}
    for rank, k in enumerate(keys):
        if k in have:
            have[k]["rang"] = rank
    missing = [k for k in keys if k not in have]
    print(f"revues   [Human] : {len(keys) - len(missing)} en place, sortis {', '.join(c['issue'] for c in gone) or 'aucun'}")
    for k in missing:
        print(f"         à ajouter : review_inbox.py ajouter --section human --issue {k} --titre … --texte … [--duree …]")


def cmd_show(a, box, t):
    for c in sorted(box["cartes"], key=lambda c: (list(SECTIONS).index(c["section"]), c["cree"])):
        mark = MARKS.get(c.get("etat"), "·")
        print(f"{c['id']:<22} {c['section']:<6} {mark} {('BLOQUANT ' if c.get('bloquant') and not c.get('etat') else '')}{c['titre'][:70]}")


def cmd_page(a, box, t):
    st = state()
    out = leaving(box, st, t)
    for c in out:
        box["cartes"].remove(c)
    if out:
        log_removed(out, "✅ vu, puis plus d'une heure d'absence", t)
    new, marks = pending(box, st)
    frozen = frozen_until(st, t)
    held = new if frozen else []
    shown = [c for c in box["cartes"] if c not in held]
    page = page_file()
    page.parent.mkdir(parents=True, exist_ok=True)
    page.write_text(render(shown, t, reveil_lines()))
    save(box)
    count = lambda s, e=None: sum(1 for c in shown if c["section"] == s and c.get("etat") == e)
    blocking = sum(1 for c in shown if c["section"] == "attend" and c.get("bloquant") and not c.get("etat"))
    print(f"page     {page} : {count('attend')} à faire dont {blocking} bloquante(s), "
          f"{count('attend', 'attente') + count('human', 'attente')} ⏳, {count('attend', 'fait') + count('human', 'fait')} ✅, "
          f"{sum(1 for c in shown if c['section'] == 'human')} [Human], {count('fait')} fait(s)")
    if out:
        print(f"sorties  {', '.join(c['id'] for c in out)}")
    if frozen and not marks and not out:
        print(f"gel      jusqu'à {reveil.hhmm(frozen)}, aucune carte marquée ou réécrite : ne publie pas")
        return
    if held:
        print(f"gel      jusqu'à {reveil.hhmm(frozen)} : {len(held)} carte(s) neuve(s) attendent, les cartes marquées ou réécrites partent")
    read = max(st.get("lue", 0), max(reveil.human_signs(t, st.get("artefact"))[1], default=0)) if st.get("actif") else 0
    ring = not frozen and st.get("sonnee", 0) <= read and any(c["section"] == "attend" and not c.get("etat") for c in new + marks)
    slug, version = st.get("artefact"), st.get("artefact_version")
    flags = (" --marques" if frozen else "") + (" --cloche" if ring else "")
    label = f"{'Réponses' if frozen else 'Ajout'} du {dt.datetime.fromtimestamp(t).strftime('%d/%m %H h %M')}"
    if slug and version:
        print(f"publier  publish_files slug={slug} base_version={version} label=« {label} » files=[{{as: index.html, path: {page}}}]")
    elif slug:
        print(f"publier  get_artifact {slug} pour sa version, puis publish_files slug={slug} label=« {label} » files=[{{as: index.html, path: {page}}}]")
    else:
        print(f"publier  publish_files sans slug, title « Reviews en attente », icon review, files=[{{as: index.html, path: {page}}}]")
    print(f"puis     reveil.py --revues-publiees {slug or '<slug rendu>'} --version <version rendue>{flags}")
    if ring:
        first = next(c for c in sorted(new + marks, key=attend_order) if c["section"] == "attend" and not c.get("etat"))
        name = f"{first['issue']} — {first['titre']}" if first.get("issue") else first["titre"]
        print(f"cloche   le message qui rend la publication commence par « 🔔 Reviews en attente a une chose pour toi : {name}. », le lien dessous")


def main():
    p = argparse.ArgumentParser(description="Reviews en attente : les cartes, et la page qu'on en tire (regisseur/revues.md).")
    sub = p.add_subparsers(dest="cmd", required=True)
    add = sub.add_parser("ajouter", help="ajoute une carte, ou réécrit et rouvre celle de la même issue")
    add.add_argument("--section", choices=SECTIONS, default="attend")
    add.add_argument("--issue", help="OOTS-<n> ; le lien Linear s'en déduit")
    add.add_argument("--id", help="nom court d'une carte sans issue")
    add.add_argument("--titre", required=True, help="le titre de l'issue, ou ce qu'est la carte")
    add.add_argument("--texte", action="append", default=[], help="un paragraphe ; [texte](url), `code`, **gras** ; répétable")
    add.add_argument("--bloquant", metavar="CE_QUI_ATTEND", help="ce que la carte retient et ce qui partira une fois le geste fait")
    add.add_argument("--duree", help="pour un ticket [Human] : le temps qu'il demande")
    for name, help_ in (("cocher", "✅ : la réponse est prise en compte, ou le travail est fini"),
                        ("attendre-tiers", "⏳ : on attend quelqu'un d'autre que l'utilisateur ; ce qui attend l'utilisateur se rouvre par `ajouter`")):
        m = sub.add_parser(name, help=help_)
        m.add_argument("carte", help="OOTS-<n> ou l'--id de la carte")
        if name == "attendre-tiers":
            m.add_argument("--qui", required=True, help="de qui on attend : l'ouvrier, la CI, la Commission… ; jamais l'utilisateur")
        m.add_argument("--decision", required=True, help="en une ligne : ce que tu as fait, ou ce qu'on attend")
    rm = sub.add_parser("retirer", help="retire une carte, seulement à la demande de l'utilisateur ou si elle était une erreur")
    rm.add_argument("carte")
    rm.add_argument("--raison", required=True)
    hu = sub.add_parser("humains", help="les tickets [Human] ouverts dans Linear, du plus au moins important")
    hu.add_argument("issues", nargs="*")
    sub.add_parser("voir", help="liste les cartes, une ligne chacune")
    sub.add_parser("page", help="sort les ✅ dus, écrit la page, dit quoi publier")
    a = p.parse_args()

    t = now()
    box = load()
    if a.cmd == "ajouter":
        cmd_add(a, box, t)
    elif a.cmd in ("cocher", "attendre-tiers"):
        cmd_mark(a, box, t, "fait") if a.cmd == "cocher" else cmd_mark(a, box, t, "attente", a.qui)
    elif a.cmd == "retirer":
        cmd_remove(a, box, t)
    elif a.cmd == "humains":
        cmd_human(a, box, t)
    elif a.cmd == "voir":
        return cmd_show(a, box, t)
    elif a.cmd == "page":
        return cmd_page(a, box, t)
    save(box)


if __name__ == "__main__":
    main()
