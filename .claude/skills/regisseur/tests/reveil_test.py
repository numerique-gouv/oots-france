#!/usr/bin/env python3
"""Essais de reveil.py : la décision de chaque réveil du régisseur, ses lignes et l'état qu'il écrit.

Tout est monté dans un répertoire temporaire : l'état, les transcripts, le payload de la statusline. L'heure est
figée (REGISSEUR_MAINTENANT) et le fuseau est UTC. La prévision de prevision.py est remplacée par une sortie figée,
en détournant subprocess.run du module. Joué par `python3 -B reveil_test.py`.
"""
import contextlib
import importlib.util
import io
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import types
import unittest
from datetime import datetime, timezone
from unittest import mock

sys.dont_write_bytecode = True
os.environ["TZ"] = "UTC"
os.environ["LC_ALL"] = "C"
import time  # noqa: E402

time.tzset()

SCRIPT = pathlib.Path(__file__).resolve().parent.parent / "reveil.py"
sys.path.insert(0, str(SCRIPT.parent))
_spec = importlib.util.spec_from_file_location("reveil", SCRIPT)
reveil = importlib.util.module_from_spec(_spec)
sys.modules["reveil"] = reveil  # review_inbox.py fait `import reveil` : les deux partagent ce module
_spec.loader.exec_module(reveil)

NOW = datetime(2026, 12, 22, 10, 0, 0, tzinfo=timezone.utc).timestamp()  # un mardi
HEURE = 3600
JOUR = 86400
# Les seuils de prevision.py sont les siens, pas ceux de reveil.py : ils se lisent dans le module, pour qu'on les règle là seul.
PLAFOND, FIN, MARGE, CIBLE = reveil.PLAFOND_PCT, reveil.FIN_DE_FENETRE_S, reveil.MARGE_SEMAINE_PCT, reveil.CIBLE_PCT

PREVISION_LANCER = """fenêtre  40 % dépensés à 10:00, ouverte à 7:30, remise à 12:30 (dans 2 h 30)
verdict  TIENT : 70 % à la remise, à ce rythme
lancer   2 agent(s) de plus : la fenêtre finirait à 88 %
"""
PREVISION_RETENIR = """fenêtre  40 % dépensés à 10:00, ouverte à 7:30, remise à 12:30 (dans 2 h 30)
verdict  TIENT : 80 % à la remise, à ce rythme
lancer   aucun ; un agent de plus finirait la fenêtre à 97 %
"""
PREVISION_SEMAINE = """fenêtre  40 % dépensés à 10:00, ouverte à 7:30, remise à 12:30 (dans 2 h 30)
verdict  TIENT : 60 % à la remise, à ce rythme
lancer   aucun ; la semaine ne laisse plus rien partir avant sa remise
"""
PREVISION_SANS_LANCER = """fenêtre  40 % dépensés à 10:00, ouverte à 7:30, remise à 12:30 (dans 2 h 30)
verdict  TIENT : 60 % à la remise, à ce rythme
"""
PREVISION_A_SEC = """fenêtre  40 % dépensés à 10:00, ouverte à 7:30, remise à 12:30 (dans 2 h 30)
verdict  À SEC vers 11:40, 50 min avant la remise
lancer   aucun ; la fenêtre se vide avant sa remise
"""


def hhmm(t):
    return datetime.fromtimestamp(t, timezone.utc).strftime("%a %H:%M")


class Monde:
    """Un régisseur de poche : son état, ses transcripts, son payload, et une prévision figée."""

    def __init__(self, tmp):
        self.racine = pathlib.Path(tmp)
        self.etat_dir = self.racine / "etat"
        self.transcripts = self.racine / "transcripts"
        self.transcripts.mkdir()
        self.payload = self.racine / "payload.json"
        self.page = self.racine / "page.html"
        self.appels = []

    def ecrire_etat(self, **etat):
        self.etat_dir.mkdir(exist_ok=True)
        (self.etat_dir / "etat.json").write_text(json.dumps(etat))

    def etat(self):
        return json.loads((self.etat_dir / "etat.json").read_text())

    def ecrire_payload(self, semaine=50, cinq_heures=(40, NOW + 2.5 * HEURE), reste_semaine=3.5 * JOUR):
        limites = {"seven_day": {"used_percentage": semaine, "resets_at": NOW + reste_semaine}}
        if cinq_heures:
            limites["five_hour"] = {"used_percentage": cinq_heures[0], "resets_at": cinq_heures[1]}
        self.payload.write_text(json.dumps({"rate_limits": limites}))

    def transcript(self, *entrees, nom="session.jsonl"):
        f = self.transcripts / nom
        f.write_text("".join(json.dumps(e) + "\n" for e in entrees))
        os.utime(f, (NOW, NOW))

    def message(self, il_y_a_s, texte="bonjour", origine="human"):
        t = datetime.fromtimestamp(NOW - il_y_a_s, timezone.utc).isoformat().replace("+00:00", "Z")
        return {"type": "user", "origin": {"kind": origine}, "message": {"content": texte}, "timestamp": t}

    def commentaire(self, il_y_a_s, slug):
        texte = f'<task-type>artifact-auto-react</task-type> un commentaire sur l\'artefact slug "{slug}"'
        return self.message(il_y_a_s, texte, origine="task-notification")

    def lancer(self, *argv, prevision=PREVISION_LANCER, payload=True):
        if payload and not self.payload.exists():
            self.ecrire_payload()

        def faux_run(cmd, **kw):
            self.appels.append(cmd)
            return types.SimpleNamespace(stdout=prevision, stderr="", returncode=0)

        env = {"REGISSEUR_ETAT": str(self.etat_dir), "REGISSEUR_TRANSCRIPTS": str(self.transcripts),
               "REGISSEUR_MAINTENANT": str(NOW), "REVIEW_INBOX_PAGE": str(self.page)}
        sortie = io.StringIO()
        with mock.patch.dict(os.environ, env), mock.patch.object(reveil, "PAYLOAD", self.payload), \
                mock.patch.object(subprocess, "run", faux_run), \
                mock.patch.object(sys, "argv", ["reveil.py", *argv]), contextlib.redirect_stdout(sortie):
            reveil.main()
        return sortie.getvalue().splitlines()

    def decision(self, *argv, **kw):
        return next(l for l in self.lancer(*argv, **kw) if l.startswith("décision"))


def service(**plus):
    base = {"actif": True, "demarree": NOW - HEURE, "session": "S1", "cron": "c1", "cron_cree": NOW - HEURE}
    base.update(plus)
    return base


class Base(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.m = Monde(tmp.name)

    def contient(self, lignes, debut):
        trouvees = [l for l in lignes if l.startswith(debut)]
        self.assertTrue(trouvees, f"aucune ligne ne commence par {debut!r} dans :\n" + "\n".join(lignes))
        return trouvees[0]

    def absent(self, lignes, debut):
        self.assertFalse([l for l in lignes if l.startswith(debut)], f"une ligne {debut!r} ne devait pas paraître :\n" + "\n".join(lignes))


class TestDecisions(Base):
    def test_la_prevision_admet_des_agents_la_decision_est_lancer_n(self):
        self.m.ecrire_etat(**service())
        d = self.m.decision()
        self.assertEqual(d, "décision lancer 2 agent(s) au plus, la machine permettant (orchestrateur § 3) : la fenêtre finirait à 88 %")

    def test_la_prevision_n_admet_aucun_agent_la_decision_est_retenir_avec_sa_raison(self):
        self.m.ecrire_etat(**service())
        d = self.m.decision(prevision=PREVISION_RETENIR)
        self.assertEqual(d, "décision retenir : un agent de plus finirait la fenêtre à 97 %")

    def test_une_prevision_sans_ligne_lancer_retient_au_dela_de_la_cible(self):
        self.m.ecrire_etat(**service())
        d = self.m.decision(prevision=PREVISION_SANS_LANCER)
        self.assertEqual(d, f"décision retenir : un agent de plus finirait la fenêtre au-delà de {CIBLE} %")

    def test_le_verdict_et_la_depense_de_la_fenetre_sont_recopies(self):
        self.m.ecrire_etat(**service())
        lignes = self.m.lancer(prevision=PREVISION_A_SEC)
        self.contient(lignes, "fenêtre  40 % dépensés")
        self.assertIn("verdict  À SEC vers 11:40, 50 min avant la remise", lignes)

    def test_la_semaine_est_dite_avec_son_ecoulement_et_sa_remise(self):
        self.m.ecrire_etat(**service())
        lignes = self.m.lancer()
        self.assertIn(f"semaine  50 % dépensés pour 50 % écoulés, remise {hhmm(NOW + 3.5 * JOUR)}", lignes)

    def test_sans_etat_le_service_est_dit_rendu_et_le_budget_decide_encore(self):
        lignes = self.m.lancer()
        self.contient(lignes, "service  rendu")
        self.absent(lignes, "signes")
        self.contient(lignes, "décision lancer 2")

    def test_service_rendu_par_arreter_le_budget_suit_sans_reveil_ni_arret(self):
        self.m.ecrire_etat(**service(actif=False, demarree=NOW - 5 * JOUR))
        lignes = self.m.lancer()
        self.contient(lignes, "service  rendu")
        self.absent(lignes, "décision ARRÊT")
        self.absent(lignes, "repos")

    def test_hors_rejeu_la_prevision_se_repete_pour_le_hook_et_n_est_pas_rejouee(self):
        self.m.ecrire_etat(**service())
        copie = self.m.racine / "prevision-hook.txt"
        self.m.ecrire_payload()
        faux = lambda cmd, **kw: (self.m.appels.append(cmd), types.SimpleNamespace(stdout=PREVISION_LANCER, stderr="", returncode=0))[1]
        env = {"REGISSEUR_ETAT": str(self.m.etat_dir), "REGISSEUR_TRANSCRIPTS": str(self.m.transcripts), "REGISSEUR_MAINTENANT": ""}
        with mock.patch.dict(os.environ, env), mock.patch.object(reveil, "PAYLOAD", self.m.payload), \
                mock.patch.object(reveil, "HOOK_FORECAST", copie), mock.patch.object(reveil.time, "time", lambda: NOW), \
                mock.patch.object(subprocess, "run", faux), mock.patch.object(sys, "argv", ["reveil.py"]), \
                contextlib.redirect_stdout(io.StringIO()):
            reveil.main()
        self.assertEqual(copie.read_text(), PREVISION_LANCER)
        self.assertNotIn("--a", self.m.appels[-1])
        self.assertIn("--semaine", self.m.appels[-1])

    def test_en_rejeu_la_prevision_n_ecrase_pas_la_copie_du_hook(self):
        self.m.ecrire_etat(**service())
        copie = self.m.racine / "prevision-hook.txt"
        with mock.patch.object(reveil, "HOOK_FORECAST", copie):
            self.m.lancer()
        self.assertFalse(copie.exists())

    def test_la_prevision_est_demandee_rejouee_a_l_instant_fige_avec_la_semaine(self):
        self.m.ecrire_etat(**service())
        self.m.lancer()
        cmd = self.m.appels[-1]
        suite = cmd[cmd.index(str(pathlib.Path(reveil.__file__).resolve().parent.parent / "mesurer-les-jetons/prevision.py")) + 1:]
        self.assertEqual(suite, ["--a", "2026-12-22T10:00:00+00:00", "--pourcent", "40", "--remise", "2026-12-22T12:30:00+00:00",
                                 "--semaine", "50", "--semaine-remise", "2026-12-25T22:00:00+00:00"])


class TestArret(Base):
    def test_sans_signe_de_l_utilisateur_depuis_24_h_la_decision_est_arret(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        d = self.m.decision()
        self.assertTrue(d.startswith(f"décision ARRÊT : aucun signe de l'utilisateur depuis {hhmm(NOW - JOUR)}"), d)

    def test_une_seconde_avant_les_24_h_rien_n_est_arrete(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR + 1))
        self.assertTrue(self.m.decision().startswith("décision lancer 2"))

    def test_la_ligne_signes_dit_l_heure_du_dernier_signe_et_celle_de_l_arret(self):
        self.m.ecrire_etat(**service(demarree=NOW - 2 * JOUR))
        self.m.transcript(self.m.message(HEURE))
        ligne = self.contient(self.m.lancer(), "signes")
        self.assertEqual(ligne, f"signes   dernier message ou commentaire de l'utilisateur {hhmm(NOW - HEURE)} ; sans autre signe, arrêt à {hhmm(NOW - HEURE + JOUR)}")

    def test_un_message_tape_il_y_a_peu_empeche_l_arret_d_un_service_vieux_de_trois_jours(self):
        self.m.ecrire_etat(**service(demarree=NOW - 3 * JOUR))
        self.m.transcript(self.m.message(2 * HEURE))
        self.assertTrue(self.m.decision().startswith("décision lancer 2"))

    def test_la_premiere_fois_l_arret_se_publie_avec_la_cloche_et_supprime_les_reveils(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        d = self.m.decision()
        self.assertIn(" ; première fois : publie-le dans « Reviews en attente », avec la cloche", d)
        self.assertIn(" ; CronDelete du récurrent c1 et de tout réveil unique, puis `reveil.py --reveils-supprimes`", d)

    def test_la_premiere_fois_est_consignee_la_seconde_ne_republie_pas(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        self.m.lancer()
        self.assertEqual(self.m.etat()["arret"], NOW - JOUR)
        d = self.m.decision()
        self.assertNotIn("première fois", d)
        self.assertIn("CronDelete du récurrent c1", d)

    def test_un_nouveau_signe_puis_un_nouvel_arret_redonnent_la_premiere_fois(self):
        self.m.ecrire_etat(**service(demarree=NOW - 3 * JOUR, arret=NOW - 2 * JOUR))
        self.m.transcript(self.m.message(JOUR + 60))
        self.assertIn("première fois", self.m.decision())

    def test_a_l_arret_sans_reveil_aucune_suppression_n_est_demandee_et_la_ligne_reveil_le_dit(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR, cron=None))
        lignes = self.m.lancer()
        self.assertEqual(self.contient(lignes, "réveil   aucun depuis l'arrêt"),
                         "réveil   aucun depuis l'arrêt : le prochain message ou commentaire de l'utilisateur réveille la session (regisseur § 2)")
        d = self.contient(lignes, "décision")
        self.assertNotIn("CronDelete", d)

    def test_a_l_arret_un_reveil_unique_a_venir_est_supprime_aussi(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR, cron=None, reveil_unique=NOW + HEURE))
        d = self.m.decision()
        self.assertIn("--reveils-supprimes", d)

    def test_a_l_arret_ni_repos_ni_reveil_utile_ne_sont_proposes(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        lignes = self.m.lancer()
        self.absent(lignes, "repos")
        self.absent(lignes, "réveil   utile")

    def test_le_message_de_reveil_du_regisseur_n_est_pas_un_signe_de_l_utilisateur(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        self.m.transcript(self.m.message(60, "  Réveil du régisseur : regisseur § 2, session S1."))
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))

    def test_un_message_en_blocs_de_texte_est_lu_comme_un_message(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        message = self.m.message(60)
        message["message"]["content"] = [{"type": "text", "text": "salut"}, {"type": "image"}]
        self.m.transcript(message)
        self.assertTrue(self.m.decision().startswith("décision lancer"))

    def test_ce_que_l_utilisateur_n_a_pas_tape_n_est_pas_un_signe(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        self.m.transcript(self.m.message(60, origine="agent"), self.m.message(60, origine="task-notification"))
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))

    def test_un_transcript_vieux_de_plus_de_quatre_jours_est_ignore(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        self.m.transcript(self.m.message(60))
        vieux = self.m.transcripts / "session.jsonl"
        os.utime(vieux, (NOW - 4 * JOUR - 1, NOW - 4 * JOUR - 1))
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))

    def test_une_ligne_illisible_du_transcript_est_sautee(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        f = self.m.transcripts / "session.jsonl"
        f.write_text('{"human" pas du json\n' + json.dumps(self.m.message(60)) + "\n")
        os.utime(f, (NOW, NOW))
        self.assertTrue(self.m.decision().startswith("décision lancer"))

    def test_un_commentaire_sur_la_page_est_un_signe(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR, artefact="SLUG1"))
        self.m.transcript(self.m.commentaire(HEURE, "SLUG1"))
        lignes = self.m.lancer()
        self.assertIn(hhmm(NOW - HEURE), self.contient(lignes, "signes"))
        self.assertTrue(self.contient(lignes, "décision").startswith("décision lancer"))

    def test_un_commentaire_sur_un_autre_artefact_n_est_pas_un_signe(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR, artefact="SLUG1"))
        self.m.transcript(self.m.commentaire(HEURE, "AUTRE"))
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))

    def test_un_commentaire_qui_cite_le_slug_sans_etre_sur_lui_n_est_pas_un_signe(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR, artefact="SLUG1"))
        e = self.m.commentaire(HEURE, "AUTRE")
        e["message"]["content"] += " (voir aussi SLUG1)"
        self.m.transcript(e)
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))

    def test_un_commentaire_sans_artefact_connu_n_est_pas_un_signe(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        self.m.transcript(self.m.commentaire(HEURE, "SLUG1"))
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))

    def test_une_notification_d_un_autre_type_n_est_pas_un_commentaire(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR, artefact="SLUG1"))
        e = self.m.commentaire(HEURE, "SLUG1")
        e["message"]["content"] = e["message"]["content"].replace("artifact-auto-react", "autre")
        self.m.transcript(e)
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))


class TestReveils(Base):
    def test_sans_cron_le_reveil_est_a_recreer(self):
        self.m.ecrire_etat(**service(cron=None))
        self.assertEqual(self.contient(self.m.lancer(), "réveil"), "réveil   à (re)créer : CronCreate puis `reveil.py --cron <id>` (regisseur § 1)")

    def test_un_cron_de_plus_de_25_jours_est_a_recreer(self):
        self.m.ecrire_etat(**service(cron_cree=NOW - 25 * JOUR - 1))
        self.assertIn("à (re)créer", self.contient(self.m.lancer(), "réveil"))

    def test_un_cron_de_25_jours_pile_est_encore_bon(self):
        self.m.ecrire_etat(**service(cron_cree=NOW - 25 * JOUR))
        self.absent(self.m.lancer(), "réveil   à (re)créer")

    def test_un_cron_neuf_ne_demande_aucun_reveil(self):
        self.m.ecrire_etat(**service())
        self.absent(self.m.lancer(), "réveil")

    def test_un_reveil_unique_a_venir_est_dit_et_ne_demande_rien_de_plus(self):
        self.m.ecrire_etat(**service(cron=None, reveil_unique=NOW + HEURE))
        lignes = self.m.lancer()
        self.assertEqual(self.contient(lignes, "réveil"), f"réveil   unique à {hhmm(NOW + HEURE)}, qui recrée le récurrent : rien à faire d'ici là (regisseur § 2)")
        self.absent(lignes, "réveil   à (re)créer")

    def test_un_reveil_unique_passe_est_a_recreer(self):
        self.m.ecrire_etat(**service(cron=None, reveil_unique=NOW))
        self.assertIn("à (re)créer", self.contient(self.m.lancer(), "réveil"))

    def test_le_reveil_utile_quand_la_semaine_ne_laisse_rien_partir_tombe_a_sa_remise(self):
        self.m.ecrire_etat(**service())
        remise = NOW + 3.5 * JOUR
        lignes = self.m.lancer(prevision=PREVISION_SEMAINE)
        attendu = int(-(-(remise + 60) // 60) * 60)
        self.assertEqual(self.contient(lignes, "réveil"),
                         f"réveil   utile à {hhmm(attendu)}, la remise de la semaine : CronDelete du récurrent c1, CronCreate unique « {datetime.fromtimestamp(attendu, timezone.utc).minute} "
                         f"{datetime.fromtimestamp(attendu, timezone.utc).hour} {datetime.fromtimestamp(attendu, timezone.utc).day} 12 * », puis `reveil.py --reveil-unique {attendu}` (regisseur § 2)")

    def test_le_reveil_utile_de_la_semaine_s_arrondit_a_la_minute_suivante(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(reste_semaine=3 * JOUR + 5)  # remise à 10:00:05 + 3 j : +60 s -> 10:01:05 -> 10:02
        ligne = self.contient(self.m.lancer(prevision=PREVISION_SEMAINE), "réveil")
        self.assertIn("--reveil-unique " + str(int(NOW + 3 * JOUR + 120)), ligne)

    def test_pas_de_reveil_utile_de_la_semaine_sans_cron(self):
        self.m.ecrire_etat(**service(cron=None, cron_cree=None))
        self.absent(self.m.lancer(prevision=PREVISION_SEMAINE), "réveil   utile")

    def test_pas_de_reveil_utile_de_la_semaine_quand_la_semaine_n_est_pas_la_raison(self):
        self.m.ecrire_etat(**service())
        self.absent(self.m.lancer(prevision=PREVISION_RETENIR), "réveil   utile")

    def test_au_dela_du_plafond_de_prevision_on_dort_jusqu_a_la_derniere_demi_heure(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(PLAFOND, NOW + 2 * HEURE))
        ligne = self.contient(self.m.lancer(prevision=PREVISION_RETENIR), "réveil")
        attendu = int(-(-(NOW + 2 * HEURE - FIN + 60) // 60) * 60)
        self.assertTrue(ligne.startswith(f"réveil   utile à {hhmm(attendu)} : CronDelete du récurrent c1"), ligne)
        self.assertIn(f"--reveil-unique {attendu}", ligne)

    def test_sous_le_plafond_il_n_y_a_pas_de_reveil_utile(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(PLAFOND - 1, NOW + 2 * HEURE))
        self.absent(self.m.lancer(prevision=PREVISION_RETENIR), "réveil   utile")

    def test_au_plafond_dans_la_derniere_demi_heure_on_dort_jusqu_a_la_remise(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(PLAFOND + 5, NOW + FIN - 10 * 60))
        ligne = self.contient(self.m.lancer(prevision=PREVISION_RETENIR), "réveil")
        attendu = int(-(-(NOW + FIN - 10 * 60 + 60) // 60) * 60)
        self.assertIn(f"--reveil-unique {attendu}", ligne)

    def test_a_une_minute_de_plus_que_la_demi_heure_finale_on_dort_jusqu_a_son_entree_et_pas_au_dela(self):
        # la frontière est FIN + 60 s : à FIN + 60 s de la remise on dort jusqu'à la remise, une seconde de plus et c'est jusqu'à l'entrée dans la demi-heure
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(PLAFOND + 5, NOW + FIN + 60))
        ligne = self.contient(self.m.lancer(prevision=PREVISION_RETENIR), "réveil")
        self.assertIn(f"--reveil-unique {int(NOW + FIN + 60 + 60)}", ligne)  # jusqu'à la remise, à une minute près
        self.m.ecrire_payload(cinq_heures=(PLAFOND + 5, NOW + FIN + 60 + 1))
        ligne = self.contient(self.m.lancer(prevision=PREVISION_RETENIR), "réveil")
        self.assertIn(f"--reveil-unique {int(-(-(NOW + 61 + 60) // 60) * 60)}", ligne)

    def test_au_plafond_quand_la_prevision_admet_des_agents_on_ne_dort_pas(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(PLAFOND + 5, NOW + FIN - 10 * 60))
        self.absent(self.m.lancer(prevision=PREVISION_LANCER), "réveil   utile")

    def test_au_plafond_sans_cron_on_ne_propose_aucun_reveil_utile(self):
        self.m.ecrire_etat(**service(cron=None))
        self.m.ecrire_payload(cinq_heures=(PLAFOND + 5, NOW + 2 * HEURE))
        self.absent(self.m.lancer(prevision=PREVISION_RETENIR), "réveil   utile")

    def test_le_repos_est_propose_quand_des_agents_peuvent_partir(self):
        self.m.ecrire_etat(**service())
        ligne = self.contient(self.m.lancer(), "repos")
        rest = int(-(-(NOW + 2 * HEURE) // 60) * 60)
        self.assertTrue(ligne.startswith("repos    si rien ne tourne ni ne peut partir : CronDelete du récurrent c1, CronCreate unique « 0 12 22 12 * »"), ligne)
        self.assertIn(f"--reveil-unique {rest}", ligne)

    def test_pas_de_repos_quand_la_prevision_ne_laisse_partir_personne(self):
        self.m.ecrire_etat(**service())
        self.absent(self.m.lancer(prevision=PREVISION_RETENIR), "repos")

    def test_pas_de_repos_sans_cron(self):
        self.m.ecrire_etat(**service(cron=None))
        self.absent(self.m.lancer(), "repos")

    def test_sans_fenetre_le_repos_est_propose_tant_que_la_semaine_n_est_pas_depensee(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=None)
        self.contient(self.m.lancer(), "repos")

    def test_sans_fenetre_et_semaine_depensee_pas_de_repos_mais_un_reveil_a_la_remise(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(semaine=100 - MARGE, cinq_heures=None)
        lignes = self.m.lancer()
        self.absent(lignes, "repos")
        self.assertIn("réveil   utile", self.contient(lignes, "réveil"))


class TestSemaineSansFenetre(Base):
    def setUp(self):
        super().setUp()
        self.m.ecrire_etat(**service())

    def test_l_ecoulement_de_la_semaine_se_calcule_sur_sept_jours(self):
        self.m.ecrire_payload(semaine=10, reste_semaine=0.5 * JOUR)
        self.assertIn(f"semaine  10 % dépensés pour 93 % écoulés, remise {hhmm(NOW + 0.5 * JOUR)}", self.m.lancer())

    def test_le_forfait_sans_fenetre_le_dit(self):
        self.m.ecrire_payload(cinq_heures=None)
        self.contient(self.m.lancer(), "fenêtre  absente du payload")

    def test_la_semaine_a_l_allure_laisse_lancer_autant_que_la_machine_en_porte(self):
        self.m.ecrire_payload(semaine=55, cinq_heures=None)  # 50 % écoulés : 5 points d'avance, la tolérance
        self.assertEqual(self.m.decision(), "décision lancer autant que la machine en porte (orchestrateur § 3) : la semaine est à l'allure")

    def test_la_semaine_depensee_plus_de_cinq_points_trop_vite_retient(self):
        self.m.ecrire_payload(semaine=56, cinq_heures=None)
        self.assertEqual(self.m.decision(), "décision retenir : la semaine est dépensée 6 points plus vite qu'elle ne s'écoule")

    def test_la_semaine_entamant_la_marge_de_l_utilisateur_retient(self):
        self.m.ecrire_payload(semaine=100 - MARGE, cinq_heures=None)
        self.assertEqual(self.m.decision(), f"décision retenir : {100 - MARGE} % de la semaine dépensés : ce qui reste, sous la marge de {MARGE} %, est à l'utilisateur")

    def test_a_un_point_sous_le_seuil_la_marge_n_est_pas_encore_entamee(self):
        self.m.ecrire_payload(semaine=100 - MARGE - 1, cinq_heures=None, reste_semaine=0.5 * JOUR)
        self.assertTrue(self.m.decision().startswith("décision lancer autant"))

    def test_la_marge_de_la_semaine_prime_sur_la_decision_de_la_fenetre(self):
        self.m.ecrire_payload(semaine=100 - MARGE)
        # avec fenêtre, week_spent ne vaut que sans fenêtre : la prévision décide
        self.assertTrue(self.m.decision().startswith("décision lancer 2"))

    def test_l_arret_prime_sur_la_semaine(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR))
        self.m.ecrire_payload(semaine=100 - MARGE, cinq_heures=None)
        self.assertTrue(self.m.decision().startswith("décision ARRÊT"))


class TestFenetreNeuve(Base):
    def test_une_remise_passee_donne_une_fenetre_neuve_prevue_vide(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(90, NOW - 60))
        lignes = self.m.lancer()
        self.assertEqual(self.contient(lignes, "fenêtre  neuve"), "fenêtre  neuve : remise passée, la suivante s'ouvre au prochain tour ; prévue vide sur cinq heures")
        cmd = self.m.appels[-1]
        self.assertEqual(cmd[cmd.index("--a") + 1], "2026-12-22T10:00:00+00:00")
        self.assertEqual(cmd[cmd.index("--pourcent") + 1], "0")
        self.assertEqual(cmd[cmd.index("--remise") + 1], "2026-12-22T15:00:00+00:00")

    def test_une_remise_tombee_a_l_instant_meme_donne_une_fenetre_neuve(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(90, NOW))
        self.contient(self.m.lancer(), "fenêtre  neuve")

    def test_une_fenetre_absente_juste_apres_une_remise_connue_est_neuve(self):
        self.m.ecrire_etat(**service(fenetre_remise=NOW - HEURE))
        self.m.ecrire_payload(cinq_heures=None)
        lignes = self.m.lancer()
        self.contient(lignes, "fenêtre  neuve")
        self.absent(lignes, "fenêtre  absente")

    def test_une_fenetre_absente_plus_d_un_jour_apres_la_derniere_remise_est_un_forfait_sans_fenetre(self):
        self.m.ecrire_etat(**service(fenetre_remise=NOW - JOUR))
        self.m.ecrire_payload(cinq_heures=None)
        lignes = self.m.lancer()
        self.contient(lignes, "fenêtre  absente du payload")
        self.absent(lignes, "fenêtre  neuve")

    def test_une_fenetre_neuve_ne_propose_pas_de_reveil_utile_au_plafond(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(PLAFOND + 10, NOW - 60))
        self.absent(self.m.lancer(prevision=PREVISION_RETENIR), "réveil   utile")

    def test_la_remise_de_la_fenetre_vue_est_retenue(self):
        self.m.ecrire_etat(**service())
        self.m.ecrire_payload(cinq_heures=(40, NOW + HEURE))
        self.m.lancer()
        self.assertEqual(self.m.etat()["fenetre_remise"], NOW + HEURE)


class TestEtat(Base):
    def test_demarrer_sans_session_est_refuse(self):
        with contextlib.redirect_stderr(io.StringIO()) as err, self.assertRaises(SystemExit) as c:
            self.m.lancer("--demarrer")
        self.assertEqual(c.exception.code, 2)
        self.assertIn("--demarrer demande --session", err.getvalue())

    def test_demarrer_prend_le_service_et_efface_cron_et_revue(self):
        self.m.ecrire_etat(actif=False, cron="ancien", revue_preparee=1, revue_lue=2, artefact="SLUG1")
        lignes = self.m.lancer("--demarrer", "--session", "S9")
        self.assertEqual(lignes, [f"état     écrit dans {self.m.etat_dir / 'etat.json'}"])
        e = self.m.etat()
        self.assertEqual((e["actif"], e["demarree"], e["session"], e["battement"]), (True, NOW, "S9", NOW))
        for cle in ("cron", "revue_preparee", "revue_lue"):
            self.assertNotIn(cle, e)
        self.assertEqual(e["artefact"], "SLUG1")

    def test_demarrer_sur_un_etat_vide_le_cree(self):
        self.m.lancer("--demarrer", "--session", "S9")
        self.assertTrue(self.m.etat()["actif"])

    def test_arreter_rend_le_service(self):
        self.m.ecrire_etat(**service())
        self.m.lancer("--arreter")
        self.assertFalse(self.m.etat()["actif"])
        self.assertEqual(self.m.etat()["cron"], "c1")

    def test_cron_note_l_identifiant_et_la_date_et_retire_le_reveil_unique(self):
        self.m.ecrire_etat(**service(cron=None, reveil_unique=NOW + HEURE))
        self.m.lancer("--cron", "c2")
        e = self.m.etat()
        self.assertEqual((e["cron"], e["cron_cree"]), ("c2", NOW))
        self.assertNotIn("reveil_unique", e)

    def test_reveil_unique_le_note_et_retire_le_cron(self):
        self.m.ecrire_etat(**service())
        self.m.lancer("--reveil-unique", str(int(NOW + 2 * HEURE)))
        e = self.m.etat()
        self.assertEqual(e["reveil_unique"], int(NOW + 2 * HEURE))
        self.assertNotIn("cron", e)

    def test_reveils_supprimes_retire_cron_et_reveil_unique_et_date_la_suppression(self):
        self.m.ecrire_etat(**service(reveil_unique=NOW + HEURE, fenetre_remise=NOW + 2.5 * HEURE))
        self.m.lancer("--reveils-supprimes")
        e = self.m.etat()
        self.assertNotIn("cron", e)
        self.assertNotIn("reveil_unique", e)
        self.assertEqual(e["reveils_supprimes"], NOW)

    def test_revues_lues_date_la_reponse_par_message(self):
        self.m.ecrire_etat(**service())
        self.m.lancer("--revues-lues")
        self.assertEqual(self.m.etat()["lue"], NOW)

    def test_le_battement_est_rafraichi_par_la_session_qui_tient_le_service(self):
        self.m.ecrire_etat(**service(battement=NOW - 1000))
        self.m.lancer("--session", "S1")
        self.assertEqual(self.m.etat()["battement"], NOW)

    def test_une_autre_session_ne_touche_pas_au_battement(self):
        self.m.ecrire_etat(**service(battement=NOW - 1000))
        self.m.lancer("--session", "AUTRE")
        self.assertEqual(self.m.etat()["battement"], NOW - 1000)

    def test_sans_session_le_battement_n_est_pas_touche(self):
        self.m.ecrire_etat(**service(battement=NOW - 1000))
        self.m.lancer()
        self.assertEqual(self.m.etat()["battement"], NOW - 1000)

    def test_le_hook_de_demarrage_lit_la_prise_du_service_ecrite_par_le_script(self):
        # contrat : ce que reveil.py --demarrer écrit est ce que regisseur_au_demarrage.sh lit
        hook = SCRIPT.parent.parent.parent / "hooks" / "regisseur_au_demarrage.sh"
        self.m.lancer("--demarrer", "--session", "S9")

        def hook_dit(session, plus_tard=0):
            env = {**os.environ, "REGISSEUR_ETAT": str(self.m.etat_dir), "HOOK_NOW": str(int(NOW + plus_tard))}
            r = subprocess.run(["sh", str(hook)], input=json.dumps({"session_id": session}), capture_output=True, text=True, env=env)
            return json.loads(r.stdout)["hookSpecificOutput"]["additionalContext"]

        self.assertTrue(hook_dit("S9").startswith("Tu es le régisseur de ce poste (session S9)"))
        self.assertTrue(hook_dit("S2", 600).startswith("Un régisseur tourne déjà sur ce poste (session S9"))
        self.assertTrue(hook_dit("S2", 3601).startswith("Aucun régisseur vivant"))


class TestPublicationDeLaPage(Base):
    def test_une_publication_ecrit_le_slug_et_la_date_et_rend_la_main(self):
        self.m.ecrire_etat(**service())
        lignes = self.m.lancer("--revues-publiees", "SLUG1")
        self.assertEqual(lignes, [f"état     écrit dans {self.m.etat_dir / 'etat.json'}"])
        e = self.m.etat()
        self.assertEqual((e["artefact"], e["publiee"]), ("SLUG1", NOW))
        self.assertNotIn("sonnee", e)

    def test_la_version_rendue_est_gardee_pour_la_suivante(self):
        self.m.ecrire_etat(**service())
        self.m.lancer("--revues-publiees", "SLUG1", "--version", "v7")
        self.assertEqual(self.m.etat()["artefact_version"], "v7")

    def test_la_cloche_est_datee(self):
        self.m.ecrire_etat(**service())
        self.m.lancer("--revues-publiees", "SLUG1", "--cloche")
        self.assertEqual(self.m.etat()["sonnee"], NOW)

    def test_publier_dans_les_quinze_minutes_d_un_signe_previent_que_la_page_a_change_pendant_le_gel(self):
        self.m.ecrire_etat(**service())
        self.m.transcript(self.m.message(15 * 60 - 1))
        lignes = self.m.lancer("--revues-publiees", "SLUG1")
        self.assertEqual(lignes[0], f"! « Reviews en attente » est figée jusqu'à {hhmm(NOW + 1)} : cette publication l'a changée pendant que l'utilisateur est là (regisseur/revues.md)")

    def test_a_quinze_minutes_pile_la_page_n_est_plus_figee(self):
        self.m.ecrire_etat(**service())
        self.m.transcript(self.m.message(15 * 60))
        self.absent(self.m.lancer("--revues-publiees", "SLUG1"), "!")

    def test_un_commentaire_gele_aussi_la_page(self):
        self.m.ecrire_etat(**service(artefact="SLUG1"))
        self.m.transcript(self.m.commentaire(60, "SLUG1"))
        self.contient(self.m.lancer("--revues-publiees", "SLUG1"), "!")

    def test_hors_service_aucun_gel_n_est_signale(self):
        self.m.ecrire_etat(**service(actif=False))
        self.m.transcript(self.m.message(60))
        self.absent(self.m.lancer("--revues-publiees", "SLUG1"), "!")

    def test_une_publication_de_marques_pendant_le_gel_se_fait_sans_avertissement_et_sans_toucher_a_la_date_de_publication(self):
        self.m.ecrire_etat(**service(publiee=NOW - 5 * 60))
        self.m.transcript(self.m.message(60))
        lignes = self.m.lancer("--revues-publiees", "SLUG1", "--marques")
        self.absent(lignes, "!")
        e = self.m.etat()
        self.assertEqual((e["marques_publiees"], e["publiee"], e["artefact"]), (NOW, NOW - 5 * 60, "SLUG1"))

    def test_la_cloche_d_une_publication_de_marques_n_est_pas_comptee(self):
        self.m.ecrire_etat(**service())
        self.m.lancer("--revues-publiees", "SLUG1", "--marques", "--cloche")
        self.assertNotIn("sonnee", self.m.etat())


class TestLigneRevues(Base):
    def carte(self, **plus):
        c = {"id": "OOTS-1", "section": "attend", "issue": "OOTS-1", "titre": "t", "texte": [], "cree": NOW - 60, "changee": NOW - 60}
        c.update(plus)
        return c

    def ecrire_boite(self, *cartes):
        (self.m.etat_dir).mkdir(exist_ok=True)
        (self.m.etat_dir / "review_inbox.json").write_text(json.dumps({"cartes": list(cartes)}))

    def test_sans_boite_aucune_ligne_revues(self):
        self.m.ecrire_etat(**service())
        self.absent(self.m.lancer(), "revues")

    def test_une_carte_jamais_publiee_est_a_republier(self):
        self.m.ecrire_etat(**service(demarree=NOW - JOUR + 60))
        self.ecrire_boite(self.carte())
        self.m.transcript(self.m.message(2 * HEURE))
        self.assertEqual(self.contient(self.m.lancer(), "revues"),
                         "revues   à republier (1 carte(s) neuve(s), 0 marquée(s) ou réécrite(s), 0 à sortir) : `review_inbox.py page` (regisseur/revues.md)")

    def test_pendant_le_gel_une_carte_neuve_attend_la_fin_du_gel(self):
        self.m.ecrire_etat(**service())
        self.ecrire_boite(self.carte())
        self.m.transcript(self.m.message(60))
        self.assertEqual(self.contient(self.m.lancer(), "revues"),
                         f"revues   figée jusqu'à {hhmm(NOW - 60 + 900)}, l'utilisateur est là : rien à publier (regisseur/revues.md)")

    def test_pendant_le_gel_une_carte_marquee_part_tout_de_suite(self):
        self.m.ecrire_etat(**service(publiee=NOW - 600))
        self.ecrire_boite(self.carte(cree=NOW - 900, changee=NOW - 900, etat="fait", marquee=NOW - 30, decision="vu"))
        self.m.transcript(self.m.message(60))
        self.assertIn("1 carte(s) marquée(s) ou réécrite(s) à publier tout de suite", self.contient(self.m.lancer(), "revues"))

    def test_rien_a_publier_aucune_ligne(self):
        self.m.ecrire_etat(**service(publiee=NOW - 600))
        self.ecrire_boite(self.carte(cree=NOW - 900, changee=NOW - 900))
        self.m.transcript(self.m.message(HEURE))
        self.absent(self.m.lancer(), "revues")

    def test_hors_service_la_boite_n_est_pas_lue(self):
        self.m.ecrire_etat(**service(actif=False))
        self.ecrire_boite(self.carte())
        self.absent(self.m.lancer(), "revues")


if __name__ == "__main__":
    unittest.main(warnings="ignore")  # reveil.py laisse ses transcripts ouverts : sans conséquence ici
