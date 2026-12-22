#!/usr/bin/env python3
"""Essais de review_inbox.py : les cartes de « Reviews en attente », les ✅ qui sortent, le gel, la page et ce qu'elle dit de publier.

Tout est monté dans un répertoire temporaire : l'état du régisseur, les transcripts, le fichier de cartes, la page.
L'heure est figée (REGISSEUR_MAINTENANT) et le fuseau est UTC. Les commandes sont jouées dans le processus, comme
`review_inbox.py <commande>` les joue. Joué par `python3 -B review_inbox_test.py`.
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

RACINE = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(RACINE))


def charger(nom):
    spec = importlib.util.spec_from_file_location(nom, RACINE / f"{nom}.py")
    module = importlib.util.module_from_spec(spec)
    sys.modules[nom] = module  # review_inbox.py fait `import reveil` : les deux partagent ce module
    spec.loader.exec_module(module)
    return module


reveil = charger("reveil")
review_inbox = charger("review_inbox")

NOW = datetime(2026, 12, 22, 10, 0, 0, tzinfo=timezone.utc).timestamp()  # un mardi
HEURE = 3600
JOUR = 86400
LIGNES_DE_DEPENSE = ["semaine  50 % dépensés pour 50 % écoulés, remise Fri 22:00", "fenêtre  40 % dépensés à 10:00",
                     "verdict  TIENT : 70 % à la remise, à ce rythme", "décision lancer 2 agent(s) au plus, la machine permettant"]


class Boite:
    """Un régisseur de poche : son état, ses transcripts, son fichier de cartes et sa page."""

    def __init__(self, tmp):
        self.racine = pathlib.Path(tmp)
        self.etat_dir = self.racine / "etat"
        self.transcripts = self.racine / "transcripts"
        self.transcripts.mkdir()
        self.page = self.racine / "captures" / "page.html"

    def ecrire_etat(self, **etat):
        self.etat_dir.mkdir(exist_ok=True)
        (self.etat_dir / "etat.json").write_text(json.dumps(etat))

    def ecrire_cartes(self, *cartes):
        self.etat_dir.mkdir(exist_ok=True)
        (self.etat_dir / "review_inbox.json").write_text(json.dumps({"cartes": list(cartes)}))

    def cartes(self):
        return json.loads((self.etat_dir / "review_inbox.json").read_text())["cartes"]

    def carte(self, cle):
        return next(c for c in self.cartes() if c["id"] == cle)

    def retirees(self):
        f = self.etat_dir / "review_inbox_removed.jsonl"
        return [json.loads(l) for l in f.read_text().splitlines()] if f.exists() else []

    def html(self):
        return self.page.read_text()

    def message(self, il_y_a_s):
        t = datetime.fromtimestamp(NOW - il_y_a_s, timezone.utc).isoformat().replace("+00:00", "Z")
        return {"type": "user", "origin": {"kind": "human"}, "message": {"content": "salut"}, "timestamp": t}

    def commentaire(self, il_y_a_s, slug):
        e = self.message(il_y_a_s)
        e["origin"] = {"kind": "task-notification"}
        e["message"]["content"] = f'<task-type>artifact-auto-react</task-type> sur l\'artefact slug "{slug}"'
        return e

    def signes(self, *entrees):
        f = self.transcripts / "session.jsonl"
        f.write_text("".join(json.dumps(e) + "\n" for e in entrees))
        os.utime(f, (NOW, NOW))

    def jouer(self, *argv, lignes=LIGNES_DE_DEPENSE):
        env = {"REGISSEUR_ETAT": str(self.etat_dir), "REGISSEUR_TRANSCRIPTS": str(self.transcripts),
               "REGISSEUR_MAINTENANT": str(NOW), "REVIEW_INBOX_PAGE": str(self.page)}
        sortie = io.StringIO()
        with mock.patch.dict(os.environ, env), mock.patch.object(sys, "argv", ["review_inbox.py", *argv]), \
                mock.patch.object(review_inbox, "reveil_lines", lambda: list(lignes)), contextlib.redirect_stdout(sortie):
            review_inbox.main()
        return sortie.getvalue().splitlines()

    def refuse(self, *argv):
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()), self.assertRaises(SystemExit) as c:
            self.jouer(*argv)
        return c.exception.code


def carte(cle="OOTS-1", section="attend", **plus):
    c = {"id": cle, "section": section, "issue": cle if cle.startswith("OOTS-") else None, "titre": f"titre {cle}", "texte": [],
         "cree": NOW - HEURE, "changee": NOW - HEURE}
    c.update(plus)
    return c


def actif(**plus):
    return {"actif": True, "demarree": NOW - 3 * JOUR, "session": "S1", **plus}


def hhmm(t):
    return datetime.fromtimestamp(t, timezone.utc).strftime("%a %H:%M")


class Base(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.b = Boite(tmp.name)
        self.b.assertEqual = self.assertEqual
        self.b.assertRaises = self.assertRaises

    def contient(self, lignes, debut):
        trouvees = [l for l in lignes if l.startswith(debut)]
        self.assertTrue(trouvees, f"aucune ligne ne commence par {debut!r} dans :\n" + "\n".join(lignes))
        return trouvees[0]

    def absent(self, lignes, debut):
        self.assertFalse([l for l in lignes if l.startswith(debut)], f"une ligne {debut!r} ne devait pas paraître :\n" + "\n".join(lignes))

    def avant(self, texte, premier, second):
        self.assertIn(premier, texte)
        self.assertIn(second, texte)
        self.assertLess(texte.index(premier), texte.index(second), f"{premier!r} doit précéder {second!r}")


class TestAjouter(Base):
    def test_une_carte_ajoutee_garde_son_issue_en_majuscules_ses_textes_et_ses_dates(self):
        lignes = self.b.jouer("ajouter", "--issue", "oots-5", "--titre", "Un titre", "--texte", "un", "--texte", "deux")
        self.assertEqual(lignes, ["revues   carte ajoutée : OOTS-5 (Ce qui t'attend)"])
        self.assertEqual(self.b.carte("OOTS-5"), {"section": "attend", "issue": "OOTS-5", "titre": "Un titre", "texte": ["un", "deux"],
                                                  "cree": NOW, "changee": NOW, "id": "OOTS-5"})

    def test_le_bloquant_et_la_duree_sont_gardes_quand_ils_sont_donnes(self):
        self.b.jouer("ajouter", "--section", "human", "--issue", "OOTS-6", "--titre", "t", "--duree", "20 min", "--bloquant", "le déploiement")
        c = self.b.carte("OOTS-6")
        self.assertEqual((c["section"], c["duree"], c["bloquant"]), ("human", "20 min", "le déploiement"))

    def test_une_carte_sans_issue_se_nomme_par_son_id(self):
        self.b.jouer("ajouter", "--id", "arret", "--titre", "ARRÊT")
        c = self.b.carte("arret")
        self.assertEqual((c["issue"], c["id"]), (None, "arret"))

    def test_une_carte_ni_issue_ni_id_est_refusee(self):
        self.assertEqual(self.b.refuse("ajouter", "--titre", "t"), "revues   une carte se nomme par --issue OOTS-<n>, ou --id quand elle n'a pas d'issue")

    def test_une_section_inconnue_est_refusee_par_l_analyseur(self):
        self.assertEqual(self.b.refuse("ajouter", "--section", "autre", "--issue", "OOTS-1", "--titre", "t"), 2)

    def test_une_carte_du_meme_ticket_est_reecrite_rouverte_et_garde_sa_date_et_son_rang(self):
        self.b.ecrire_cartes(carte("OOTS-5", cree=NOW - 5 * HEURE, rang=3, etat="fait", marquee=NOW - HEURE, decision="vu", titre="ancien"))
        lignes = self.b.jouer("ajouter", "--issue", "OOTS-5", "--titre", "nouveau")
        self.assertEqual(lignes, ["revues   carte réécrite, rouverte : OOTS-5 (Ce qui t'attend)"])
        self.assertEqual(len(self.b.cartes()), 1)
        c = self.b.carte("OOTS-5")
        self.assertEqual((c["titre"], c["cree"], c["changee"], c["rang"]), ("nouveau", NOW - 5 * HEURE, NOW, 3))
        self.assertNotIn("etat", c)

    def test_une_carte_fait_est_toujours_neuve_avec_un_id_date(self):
        self.b.ecrire_cartes(carte("OOTS-5", section="fait"))
        lignes = self.b.jouer("ajouter", "--section", "fait", "--issue", "OOTS-5", "--titre", "PR fusionnée")
        self.assertEqual(lignes, [f"revues   fait : OOTS-5@{int(NOW)}"])
        self.assertEqual(len(self.b.cartes()), 2)

    def test_une_carte_fait_n_a_besoin_ni_d_issue_ni_d_id(self):
        lignes = self.b.jouer("ajouter", "--section", "fait", "--titre", "Un ouvrier lancé")
        self.assertEqual(lignes, [f"revues   fait : fait@{int(NOW)}"])

    def test_une_carte_fait_ne_reecrit_pas_une_carte_ouverte_du_meme_ticket(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        self.b.jouer("ajouter", "--section", "fait", "--issue", "OOTS-5", "--titre", "t")
        self.assertEqual(sorted(c["section"] for c in self.b.cartes()), ["attend", "fait"])

    def test_une_carte_attend_ne_reecrit_pas_une_carte_fait_du_meme_ticket(self):
        self.b.ecrire_cartes(carte("OOTS-5", section="fait"))
        self.b.jouer("ajouter", "--issue", "OOTS-5", "--titre", "t")
        self.assertEqual(sorted(c["section"] for c in self.b.cartes()), ["attend", "fait"])


class TestMarquer(Base):
    def test_cocher_marque_fait_avec_la_decision_et_l_heure(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        lignes = self.b.jouer("cocher", "OOTS-5", "--decision", "pris en compte")
        self.assertEqual(lignes, ["revues   ✅ OOTS-5 à 10 h 00 : n'est plus à faire pour l'utilisateur (`ajouter --section attend --issue OOTS-5 --titre … --texte …` la lui rouvre)"])
        c = self.b.carte("OOTS-5")
        self.assertEqual((c["etat"], c["decision"], c["marquee"]), ("fait", "pris en compte", NOW))

    def test_attendre_tiers_marque_en_attente_et_dit_de_qui_et_comment_rouvrir(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        lignes = self.b.jouer("attendre-tiers", "OOTS-5", "--qui", "la CI", "--decision", "le vert")
        self.assertEqual(lignes, ["revues   ⏳ OOTS-5 à 10 h 00, attend la CI : n'est plus à faire pour l'utilisateur (`ajouter --section attend --issue OOTS-5 --titre … --texte …` la lui rouvre)"])
        c = self.b.carte("OOTS-5")
        self.assertEqual((c["etat"], c["qui"], c["decision"]), ("attente", "la CI", "le vert"))

    def test_une_carte_sans_issue_se_rouvre_par_son_id(self):
        self.b.ecrire_cartes(carte("arret", issue=None))
        lignes = self.b.jouer("attendre-tiers", "arret", "--qui", "l'ouvrier", "--decision", "d")
        self.assertTrue(lignes[-1].endswith("(`ajouter --section attend --id arret --titre … --texte …` la lui rouvre)"), lignes)

    def test_une_carte_human_se_rouvre_dans_sa_section(self):
        self.b.ecrire_cartes(carte("OOTS-6", section="human"))
        self.assertEqual(self.b.refuse("attendre-tiers", "OOTS-6", "--qui", "l'utilisateur", "--decision", "d"),
                         "revues   ⏳ attend un tiers, pas l'utilisateur : pour lui remettre OOTS-6 sous les yeux, "
                         "`review_inbox.py ajouter --section human --issue OOTS-6 --titre … --texte …` la réécrit et la rouvre dans « Tes tickets [Human] »")

    def test_attendre_tiers_refuse_l_utilisateur_et_dit_comment_lui_rouvrir_la_carte(self):
        for qui in ("l'utilisateur", "les utilisateurs", "l'utilisatrice", "un humain", "toi", "Moi", "ta validation", "ton accord", "votre accord"):
            with self.subTest(qui=qui):
                self.b.ecrire_cartes(carte("OOTS-5", etat="fait", marquee=NOW - HEURE, decision="validé"))
                avant = (self.b.etat_dir / "review_inbox.json").read_bytes()
                self.assertEqual(self.b.refuse("attendre-tiers", "oots-5", "--qui", qui, "--decision", "à revoir"),
                                 "revues   ⏳ attend un tiers, pas l'utilisateur : pour lui remettre OOTS-5 sous les yeux, "
                                 "`review_inbox.py ajouter --section attend --issue OOTS-5 --titre … --texte …` la réécrit et la rouvre dans « Ce qui t'attend »")
                self.assertEqual((self.b.etat_dir / "review_inbox.json").read_bytes(), avant)

    def test_un_tiers_passe_meme_quand_il_contient_un_mot_de_la_liste(self):
        for qui in ("Antoine, à la Commission", "l'ouvrier, après sa revue", "l'utilisateur ProConnect du fournisseur", "le Plugin User de Domibus"):
            with self.subTest(qui=qui):
                self.b.ecrire_cartes(carte("OOTS-5"))
                self.b.jouer("attendre-tiers", "OOTS-5", "--qui", qui, "--decision", "d")
                self.assertEqual(self.b.carte("OOTS-5")["qui"], qui)

    def test_attendre_tiers_exige_de_dire_qui(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        self.assertEqual(self.b.refuse("attendre-tiers", "OOTS-5", "--decision", "d"), 2)

    def test_attendre_seul_n_existe_plus(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        self.assertEqual(self.b.refuse("attendre", "OOTS-5", "--decision", "d"), 2)

    def test_l_issue_se_donne_en_minuscules_et_une_carte_sans_issue_par_son_id(self):
        self.b.ecrire_cartes(carte("OOTS-5"), carte("arret", issue=None))
        self.b.jouer("cocher", "oots-5", "--decision", "d")
        self.b.jouer("cocher", "arret", "--decision", "d")
        self.assertEqual(self.b.carte("OOTS-5")["etat"], "fait")
        self.assertEqual(self.b.carte("arret")["etat"], "fait")

    def test_une_carte_inconnue_est_refusee_en_pointant_voir(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        self.assertEqual(self.b.refuse("cocher", "OOTS-9", "--decision", "d"), "revues   aucune carte OOTS-9 : `review_inbox.py voir` les liste")

    def test_une_carte_de_la_section_fait_ne_se_marque_pas(self):
        self.b.ecrire_cartes(carte("OOTS-5", section="fait"))
        self.assertIn("aucune carte OOTS-5", self.b.refuse("cocher", "OOTS-5", "--decision", "d"))

    def test_la_decision_est_obligatoire(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        self.assertEqual(self.b.refuse("cocher", "OOTS-5"), 2)

    def test_marquer_une_deuxieme_fois_remplace_la_marque(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        self.b.jouer("attendre-tiers", "OOTS-5", "--qui", "la CI", "--decision", "a")
        self.b.jouer("cocher", "OOTS-5", "--decision", "b")
        c = self.b.carte("OOTS-5")
        self.assertEqual((c["etat"], c["decision"]), ("fait", "b"))


class TestRetirer(Base):
    def test_retirer_ote_la_carte_et_la_consigne_avec_sa_raison(self):
        self.b.ecrire_cartes(carte("OOTS-5"), carte("OOTS-6"))
        lignes = self.b.jouer("retirer", "OOTS-5", "--raison", "ajoutée par erreur")
        self.assertEqual(lignes, ["revues   retirée : OOTS-5 (ajoutée par erreur)"])
        self.assertEqual([c["id"] for c in self.b.cartes()], ["OOTS-6"])
        (journal,) = self.b.retirees()
        self.assertEqual((journal["id"], journal["raison"], journal["sortie"]), ("OOTS-5", "ajoutée par erreur", NOW))

    def test_retirer_demande_une_raison(self):
        self.b.ecrire_cartes(carte("OOTS-5"))
        self.assertEqual(self.b.refuse("retirer", "OOTS-5"), 2)

    def test_retirer_une_carte_inconnue_est_refuse(self):
        self.assertIn("aucune carte OOTS-5", self.b.refuse("retirer", "OOTS-5", "--raison", "r"))


class TestHumains(Base):
    def test_les_tickets_human_sont_ranges_dans_l_ordre_donne(self):
        self.b.ecrire_cartes(carte("OOTS-1", section="human"), carte("OOTS-2", section="human"))
        lignes = self.b.jouer("humains", "OOTS-2", "OOTS-1")
        self.assertEqual(lignes, ["revues   [Human] : 2 en place, sortis aucun"])
        self.assertEqual((self.b.carte("OOTS-2")["rang"], self.b.carte("OOTS-1")["rang"]), (0, 1))

    def test_un_ticket_ferme_dans_linear_sort_et_se_consigne(self):
        self.b.ecrire_cartes(carte("OOTS-1", section="human"), carte("OOTS-2", section="human"))
        lignes = self.b.jouer("humains", "OOTS-2")
        self.assertEqual(lignes, ["revues   [Human] : 1 en place, sortis OOTS-1"])
        self.assertEqual([c["id"] for c in self.b.cartes()], ["OOTS-2"])
        (journal,) = self.b.retirees()
        self.assertEqual((journal["id"], journal["raison"]), ("OOTS-1", "ticket [Human] fermé dans Linear"))

    def test_un_ticket_sans_carte_est_a_ajouter_et_la_commande_est_dite(self):
        self.b.ecrire_cartes(carte("OOTS-1", section="human"))
        lignes = self.b.jouer("humains", "oots-1", "oots-9")
        self.assertEqual(lignes, ["revues   [Human] : 1 en place, sortis aucun",
                                  "         à ajouter : review_inbox.py ajouter --section human --issue OOTS-9 --titre … --texte … [--duree …]"])

    def test_les_cartes_des_autres_sections_et_les_cartes_sans_issue_restent(self):
        self.b.ecrire_cartes(carte("OOTS-1", section="attend"), carte("note", section="human", issue=None), carte("OOTS-3", section="fait"))
        self.b.jouer("humains")
        self.assertEqual(sorted(c["id"] for c in self.b.cartes()), ["OOTS-1", "OOTS-3", "note"])

    def test_la_liste_vide_vide_les_tickets_human(self):
        self.b.ecrire_cartes(carte("OOTS-1", section="human"))
        lignes = self.b.jouer("humains")
        self.assertEqual(lignes, ["revues   [Human] : 0 en place, sortis OOTS-1"])


class TestVoir(Base):
    def test_voir_liste_par_section_puis_par_date_avec_les_marques(self):
        self.b.ecrire_cartes(
            carte("OOTS-4", section="fait", cree=NOW - 4 * HEURE),
            carte("OOTS-3", section="human", cree=NOW - 3 * HEURE),
            carte("OOTS-2", section="attend", cree=NOW - 2 * HEURE, etat="attente", marquee=NOW),
            carte("OOTS-1", section="attend", cree=NOW - 9 * HEURE, bloquant="le geste"),
            carte("OOTS-7", section="attend", cree=NOW - HEURE, etat="fait", marquee=NOW, bloquant="déjà fait"))
        lignes = self.b.jouer("voir")
        self.assertEqual(lignes, [
            "OOTS-1                 attend · BLOQUANT titre OOTS-1",
            "OOTS-2                 attend ⏳ titre OOTS-2",
            "OOTS-7                 attend ✅ titre OOTS-7",
            "OOTS-3                 human  · titre OOTS-3",
            "OOTS-4                 fait   · titre OOTS-4"])

    def test_voir_coupe_les_titres_a_soixante_dix_caracteres(self):
        self.b.ecrire_cartes(carte("OOTS-1", titre="x" * 100))
        self.assertTrue(self.b.jouer("voir")[0].endswith(" " + "x" * 70))

    def test_voir_ne_change_rien_sur_disque(self):
        self.b.ecrire_cartes(carte("OOTS-1"))
        avant = (self.b.etat_dir / "review_inbox.json").read_text()
        self.b.jouer("voir")
        self.assertEqual((self.b.etat_dir / "review_inbox.json").read_text(), avant)

    def test_voir_sans_boite_ne_dit_rien(self):
        self.assertEqual(self.b.jouer("voir"), [])


class TestSortieDesCochees(Base):
    """Une carte ✅ sort quand l'utilisateur, revu après sa marque, reste absent plus d'une heure."""

    def jouer_page(self, **kw):
        return self.b.jouer("page", **kw)

    def test_une_carte_fait_sort_apres_une_visite_close_depuis_plus_d_une_heure(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 4 * HEURE), carte("OOTS-2", section="attend"))
        lignes = self.jouer_page()
        self.assertIn("sorties  OOTS-1", lignes)
        self.assertEqual([c["id"] for c in self.b.cartes()], ["OOTS-2"])
        (journal,) = self.b.retirees()
        self.assertEqual((journal["id"], journal["raison"]), ("OOTS-1", "✅ vu, puis plus d'une heure d'absence"))

    def test_une_carte_cochee_sort_de_meme_si_elle_a_ete_marquee_avant_la_fin_de_la_visite(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", etat="fait", marquee=NOW - 3 * HEURE - 60, decision="d"))
        self.assertIn("sorties  OOTS-1", self.jouer_page())

    def test_une_carte_cochee_apres_la_derniere_visite_reste(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", etat="fait", marquee=NOW - 2 * HEURE, decision="d"))
        self.absent(self.jouer_page(), "sorties")
        self.assertEqual(len(self.b.cartes()), 1)

    def test_une_carte_fait_ecrite_apres_la_derniere_visite_reste(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 2 * HEURE))
        self.absent(self.jouer_page(), "sorties")

    def test_une_carte_en_attente_ne_sort_jamais(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", etat="attente", marquee=NOW - 4 * HEURE, decision="d"))
        self.absent(self.jouer_page(), "sorties")

    def test_une_absence_d_une_heure_pile_ne_clot_pas_la_visite(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 4 * HEURE))
        self.absent(self.jouer_page(), "sorties")

    def test_une_absence_d_une_heure_et_une_seconde_clot_la_visite(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(HEURE + 1))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 4 * HEURE))
        self.assertIn("sorties  OOTS-1", self.jouer_page())

    def test_la_visite_qui_compte_est_la_derniere_close_meme_si_l_utilisateur_est_revenu_depuis(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(6 * HEURE), self.b.message(30 * 60))  # visite close à -6 h, retour à -30 min
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 7 * HEURE), carte("OOTS-2", section="fait", cree=NOW - 5 * HEURE))
        lignes = self.jouer_page()
        self.assertIn("sorties  OOTS-1", lignes)
        self.assertEqual([c["id"] for c in self.b.cartes()], ["OOTS-2"])

    def test_sans_aucun_signe_rien_ne_sort(self):
        self.b.ecrire_etat(**actif())
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 40 * HEURE))
        self.absent(self.jouer_page(), "sorties")

    def test_un_service_rendu_ne_lit_pas_les_transcripts(self):
        self.b.ecrire_etat(actif=False)
        self.b.signes(self.b.message(3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 4 * HEURE))
        self.absent(self.jouer_page(), "sorties")

    def test_la_reponse_par_message_compte_comme_un_signe(self):
        self.b.ecrire_etat(**actif(lue=NOW - 3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 4 * HEURE))
        self.assertIn("sorties  OOTS-1", self.jouer_page())

    def test_un_commentaire_sur_la_page_compte_comme_un_signe(self):
        self.b.ecrire_etat(**actif(artefact="SLUG1"))
        self.b.signes(self.b.commentaire(3 * HEURE, "SLUG1"))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 4 * HEURE))
        self.assertIn("sorties  OOTS-1", self.jouer_page())


class TestGelEtPublication(Base):
    def test_pendant_le_gel_une_carte_neuve_n_est_pas_sur_la_page_et_rien_n_est_a_publier(self):
        self.b.ecrire_etat(**actif(publiee=NOW - HEURE, artefact="SLUG1", artefact_version="v1"))
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 600, changee=NOW - 600, titre="Neuve"))
        lignes = self.b.jouer("page")
        self.assertNotIn("Neuve", self.b.html())
        self.assertEqual(lignes[-1], f"gel      jusqu'à {hhmm(NOW - 60 + 900)}, aucune carte marquée ou réécrite : ne publie pas")
        self.absent(lignes, "publier")
        self.assertEqual(len(self.b.cartes()), 1)  # la carte reste dans le fichier

    def test_pendant_le_gel_une_carte_marquee_part_et_la_neuve_attend(self):
        self.b.ecrire_etat(**actif(publiee=NOW - HEURE, artefact="SLUG1", artefact_version="v1"))
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, etat="fait", marquee=NOW - 30, decision="vu", titre="Marquée"),
                             carte("OOTS-2", cree=NOW - 600, titre="Neuve"))
        lignes = self.b.jouer("page")
        self.assertIn("Marquée", self.b.html())
        self.assertNotIn("Neuve", self.b.html())
        self.assertEqual(self.contient(lignes, "gel"), f"gel      jusqu'à {hhmm(NOW - 60 + 900)} : 1 carte(s) neuve(s) attendent, les cartes marquées ou réécrites partent")
        self.assertEqual(self.contient(lignes, "puis"), "puis     reveil.py --revues-publiees SLUG1 --version <version rendue> --marques")
        self.assertEqual(self.contient(lignes, "publier")[:36], "publier  publish_files slug=SLUG1 ba")
        self.assertIn("label=« Réponses du 22/12 10 h 00 »", self.contient(lignes, "publier"))

    def test_une_carte_reecrite_apres_la_publication_part_pendant_le_gel(self):
        self.b.ecrire_etat(**actif(publiee=NOW - HEURE))
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, changee=NOW - 100))
        lignes = self.b.jouer("page")
        self.absent(lignes, "gel      jusqu'à " + hhmm(NOW - 60 + 900) + ", aucune")
        self.contient(lignes, "publier")

    def test_une_carte_creee_a_l_instant_de_la_publication_n_est_pas_neuve(self):
        self.b.ecrire_etat(**actif(publiee=NOW - HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - HEURE, changee=NOW - HEURE))
        self.assertEqual(review_inbox.pending(json.loads((self.b.etat_dir / "review_inbox.json").read_text()), actif(publiee=NOW - HEURE)), ([], []))

    def test_pendant_le_gel_une_carte_a_sortir_est_publiee_et_la_marque_des_reponses_s_ajoute(self):
        self.b.ecrire_etat(**actif(publiee=NOW - 5 * HEURE, artefact="SLUG1", artefact_version="v1"))
        self.b.signes(self.b.message(3 * HEURE), self.b.message(60))  # visite close à -3 h, retour à -1 min : gel
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 6 * HEURE, changee=NOW - 6 * HEURE))
        lignes = self.b.jouer("page")
        self.assertIn("sorties  OOTS-1", lignes)
        self.assertIn("--marques", self.contient(lignes, "puis"))
        self.absent(lignes, "gel")

    def test_une_marque_deja_publiee_ne_repart_pas(self):
        self.b.ecrire_etat(**actif(publiee=NOW - HEURE, marques_publiees=NOW - 10))
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, etat="fait", marquee=NOW - 30, decision="vu"))
        self.assertTrue(self.b.jouer("page")[-1].startswith("gel      jusqu'à"))

    def test_le_gel_s_arrete_quinze_minutes_apres_le_dernier_signe(self):
        self.b.ecrire_etat(**actif(artefact="SLUG1", artefact_version="v1"))
        self.b.signes(self.b.message(15 * 60))
        self.b.ecrire_cartes(carte("OOTS-1", titre="Neuve"))
        lignes = self.b.jouer("page")
        self.assertIn("Neuve", self.b.html())
        self.absent(lignes, "gel")
        self.assertNotIn("--marques", self.contient(lignes, "puis"))

    def test_hors_gel_la_page_publie_avec_la_version_connue_et_le_label_ajout(self):
        self.b.ecrire_etat(**actif(artefact="SLUG1", artefact_version="v7"))
        self.b.ecrire_cartes(carte("OOTS-1"))
        lignes = self.b.jouer("page")
        self.assertEqual(self.contient(lignes, "publier"),
                         f"publier  publish_files slug=SLUG1 base_version=v7 label=« Ajout du 22/12 10 h 00 » files=[{{as: index.html, path: {self.b.page}}}]")

    def test_un_artefact_sans_version_connue_demande_d_abord_sa_version(self):
        self.b.ecrire_etat(**actif(artefact="SLUG1"))
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.assertEqual(self.contient(self.b.jouer("page"), "publier"),
                         f"publier  get_artifact SLUG1 pour sa version, puis publish_files slug=SLUG1 label=« Ajout du 22/12 10 h 00 » files=[{{as: index.html, path: {self.b.page}}}]")

    def test_sans_artefact_la_premiere_publication_cree_la_page(self):
        self.b.ecrire_etat(**actif())
        self.b.ecrire_cartes(carte("OOTS-1"))
        lignes = self.b.jouer("page")
        self.assertEqual(self.contient(lignes, "publier"),
                         f"publier  publish_files sans slug, title « Reviews en attente », icon review, files=[{{as: index.html, path: {self.b.page}}}]")
        self.assertIn("reveil.py --revues-publiees <slug rendu> --version <version rendue>", self.contient(lignes, "puis"))

    def test_la_ligne_page_compte_ce_qui_est_montre(self):
        self.b.ecrire_etat(**actif())
        self.b.ecrire_cartes(
            carte("OOTS-1", bloquant="un geste"), carte("OOTS-2"), carte("OOTS-3", etat="attente", marquee=NOW - 60, decision="d", bloquant="x"),
            carte("OOTS-4", etat="fait", marquee=NOW - 60, decision="d"), carte("OOTS-5", section="human"),
            carte("OOTS-6", section="human", etat="attente", marquee=NOW - 60, decision="d"), carte("OOTS-7", section="fait"))
        ligne = self.contient(self.b.jouer("page"), "page")
        self.assertEqual(ligne, f"page     {self.b.page} : 2 à faire dont 1 bloquante(s), 2 ⏳, 1 ✅, 2 [Human], 1 fait(s)")

    def test_la_page_est_ecrite_et_les_cartes_sauvegardees_meme_pendant_le_gel(self):
        self.b.ecrire_etat(**actif())
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.b.jouer("page")
        self.assertTrue(self.b.page.exists())
        self.assertEqual(len(self.b.cartes()), 1)


class TestCloche(Base):
    def preparer(self, etat, *cartes, signes=()):
        self.b.ecrire_etat(**actif(**etat))
        if signes:
            self.b.signes(*signes)
        self.b.ecrire_cartes(*cartes)
        return self.b.jouer("page")

    def test_une_carte_neuve_a_faire_sonne_et_la_ligne_cloche_nomme_la_premiere(self):
        lignes = self.preparer({}, carte("OOTS-2", titre="Seconde", cree=NOW - 600, bloquant="un geste"), carte("OOTS-1", titre="Première", cree=NOW - 2 * HEURE))
        self.assertIn(" --cloche", self.contient(lignes, "puis"))
        # le bloquant d'abord, même s'il est plus récent
        self.assertEqual(self.contient(lignes, "cloche"),
                         "cloche   le message qui rend la publication commence par « 🔔 Reviews en attente a une chose pour toi : OOTS-2 — Seconde. », le lien dessous")

    def test_une_carte_sans_issue_est_nommee_par_son_titre(self):
        lignes = self.preparer({}, carte("arret", issue=None, titre="ARRÊT"))
        self.assertIn("pour toi : ARRÊT. »", self.contient(lignes, "cloche"))

    def test_deja_sonnee_et_pas_lue_depuis_la_cloche_ne_sonne_pas_deux_fois(self):
        lignes = self.preparer({"sonnee": NOW - 600, "lue": NOW - 1200}, carte("OOTS-1"))
        self.absent(lignes, "cloche")
        self.assertNotIn("--cloche", self.contient(lignes, "puis"))

    def test_lue_depuis_la_derniere_cloche_elle_sonne_de_nouveau(self):
        lignes = self.preparer({"sonnee": NOW - 2 * HEURE, "lue": NOW - HEURE}, carte("OOTS-1"))
        self.contient(lignes, "cloche")

    def test_un_commentaire_sur_la_page_apres_la_cloche_vaut_lecture(self):
        lignes = self.preparer({"sonnee": NOW - 3600, "artefact": "SLUG1", "artefact_version": "v1"}, carte("OOTS-1", cree=NOW - 2 * HEURE),
                               signes=[self.b.commentaire(20 * 60, "SLUG1")])
        self.contient(lignes, "cloche")

    def test_pendant_le_gel_aucune_cloche(self):
        lignes = self.preparer({"publiee": NOW - HEURE}, carte("OOTS-1", cree=NOW - 2 * HEURE, changee=NOW - 100), signes=[self.b.message(60)])
        self.absent(lignes, "cloche")

    def test_une_carte_ticket_human_ou_deja_cochee_ne_fait_pas_sonner(self):
        lignes = self.preparer({}, carte("OOTS-1", section="human"), carte("OOTS-2", etat="fait", marquee=NOW - 60, decision="d"))
        self.absent(lignes, "cloche")

    def test_une_carte_reecrite_depuis_la_publication_fait_sonner_comme_une_neuve(self):
        lignes = self.preparer({"publiee": NOW - HEURE}, carte("OOTS-1", cree=NOW - 2 * HEURE, changee=NOW - 600))
        self.contient(lignes, "cloche")

    def test_hors_service_la_reponse_du_message_ne_compte_pas_pour_la_cloche(self):
        self.b.ecrire_etat(actif=False, sonnee=NOW - 600, lue=NOW - 300)
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.absent(self.b.jouer("page"), "cloche")

    def test_une_carte_deja_publiee_et_inchangee_ne_fait_pas_sonner(self):
        lignes = self.preparer({"publiee": NOW}, carte("OOTS-1"))
        self.absent(lignes, "cloche")

    def test_hors_service_la_cloche_sonne_pour_une_carte_neuve(self):
        self.b.ecrire_etat(actif=False)
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.contient(self.b.jouer("page"), "cloche")


class TestPage(Base):
    def page(self, *cartes, etat=None, lignes=LIGNES_DE_DEPENSE):
        self.b.ecrire_etat(**actif(**(etat or {})))
        self.b.ecrire_cartes(*cartes)
        self.b.jouer("page", lignes=lignes)
        return self.b.html()

    def test_la_page_porte_son_titre_sa_date_et_ses_quatre_sections(self):
        h = self.page()
        self.assertTrue(h.startswith("<!DOCTYPE html>"))
        self.assertIn("<title>Reviews en attente</title>", h)
        self.assertIn("Mise à jour le 22 décembre 2026 à 10 h 00.", h)
        for a, b in (("<h2>Ce qui t'attend</h2>", "<h2>Ce qui s'est fait</h2>"), ("<h2>Ce qui s'est fait</h2>", "<h2>La dépense</h2>"), ("<h2>La dépense</h2>", "<h2>L'état</h2>")):
            self.avant(h, a, b)
        self.assertIn("<p>Rien pour l'instant.</p>", h)
        self.assertIn("<li>Rien de neuf.</li>", h)
        self.assertNotIn("Tes tickets [Human]", h)

    def test_les_cartes_a_faire_vont_du_bloquant_au_fait_puis_par_anciennete(self):
        h = self.page(
            carte("OOTS-1", titre="neutre récente", cree=NOW - 600),
            carte("OOTS-2", titre="neutre ancienne", cree=NOW - 5 * HEURE),
            carte("OOTS-3", titre="en attente", etat="attente", marquee=NOW - 60, decision="d", cree=NOW - 6 * HEURE),
            carte("OOTS-4", titre="cochée", etat="fait", marquee=NOW - 60, decision="d", cree=NOW - 7 * HEURE),
            carte("OOTS-5", titre="bloquante récente", bloquant="le geste", cree=NOW - 300),
            carte("OOTS-6", titre="bloquante ancienne", bloquant="le geste", cree=NOW - 9 * HEURE),
            carte("OOTS-7", titre="bloquante mais cochée", bloquant="le geste", etat="fait", marquee=NOW - 60, decision="d", cree=NOW - 8 * HEURE))
        ordre = ["bloquante ancienne", "bloquante récente", "neutre ancienne", "neutre récente", "en attente", "bloquante mais cochée", "cochée"]
        positions = [h.index(f"— {t}</a>") for t in ordre]
        self.assertEqual(positions, sorted(positions))

    def test_une_carte_bloquante_est_encadree_et_dit_ce_qu_elle_retient(self):
        h = self.page(carte("OOTS-1", bloquant="le **déploiement** part"))
        self.assertIn('<article class="block">', h)
        self.assertIn('<p class="reco">Bloque : le <strong>déploiement</strong> part</p>', h)

    def test_une_carte_cochee_n_est_plus_encadree_et_dit_l_heure_et_la_decision(self):
        h = self.page(carte("OOTS-1", bloquant="le geste", etat="fait", marquee=NOW - 30 * 60, decision="pris en `compte`"))
        self.assertIn('<article class="done">', h)
        self.assertNotIn("Bloque :", h)
        self.assertIn("<h3>✅ <a ", h)
        self.assertIn("<p>✅ 9 h 30 — pris en <code>compte</code></p>", h)

    def test_une_carte_en_attente_porte_le_sablier(self):
        h = self.page(carte("OOTS-1", etat="attente", marquee=NOW - 2 * JOUR, decision="la CI"))
        self.assertIn("<h3>⏳ <a ", h)
        self.assertIn("<p>⏳ dim. 20 à 10 h 00 — la CI</p>", h)

    def test_une_carte_en_attente_dit_de_qui(self):
        h = self.page(carte("OOTS-1", etat="attente", marquee=NOW - 2 * JOUR, qui="l'ouvrier", decision="retire l'onglet"))
        self.assertIn("<p>⏳ dim. 20 à 10 h 00 — attend l'ouvrier : retire l'onglet</p>", h)

    def test_le_titre_d_une_carte_est_un_lien_linear_et_porte_la_duree(self):
        h = self.page(carte("OOTS-12", titre="Un titre", duree="20 min"))
        self.assertIn('<h3><a href="https://linear.app/pole-api/issue/OOTS-12">OOTS-12 — Un titre</a> <span class="dur">· 20 min</span></h3>', h)

    def test_une_carte_sans_issue_n_a_pas_de_lien(self):
        h = self.page(carte("arret", issue=None, titre="ARRÊT"))
        self.assertIn("<h3>ARRÊT</h3>", h)

    def test_le_texte_est_echappe_et_rend_liens_code_gras_et_adresses(self):
        h = self.page(carte("OOTS-1", texte=["a < b & **gras** `code` [la PR](https://github.com/o/r/pull/1) et https://exemple.fr/x, fin"]))
        self.assertIn('<p>a &lt; b &amp; <strong>gras</strong> <code>code</code> <a href="https://github.com/o/r/pull/1">la PR</a> '
                      'et <a href="https://exemple.fr/x">https://exemple.fr/x</a>, fin</p>', h)

    def test_un_titre_est_echappe(self):
        h = self.page(carte("OOTS-1", titre="<script>x</script>"))
        self.assertNotIn("<script>x", h)
        self.assertIn("&lt;script&gt;x&lt;/script&gt;", h)

    def test_les_tickets_human_ont_leur_section_triee_par_rang_puis_par_anciennete(self):
        h = self.page(carte("OOTS-1", section="human", titre="sans rang", cree=NOW - 600),
                      carte("OOTS-2", section="human", titre="rang deux", rang=2),
                      carte("OOTS-3", section="human", titre="rang zéro", rang=0, cree=NOW - 10),
                      carte("OOTS-4", section="human", titre="sans rang ancien", cree=NOW - 5 * HEURE))
        self.avant(h, "<h2>Tes tickets [Human]</h2>", "Les tickets que toi seul peux faire, du plus important au moins important.")
        positions = [h.index(f"— {t}</a>") for t in ("rang zéro", "rang deux", "sans rang ancien", "sans rang")]
        self.assertEqual(positions, sorted(positions))
        self.avant(h, "<h2>Ce qui t'attend</h2>", "<h2>Tes tickets [Human]</h2>")
        self.avant(h, "<h2>Tes tickets [Human]</h2>", "<h2>Ce qui s'est fait</h2>")

    def test_la_section_fait_liste_le_plus_recent_d_abord_avec_l_heure(self):
        h = self.page(carte("OOTS-1", section="fait", titre="ancien", texte=["PR fusionnée"], cree=NOW - 2 * JOUR),
                      carte("OOTS-2", section="fait", titre="récent", texte=["un", "deux"], cree=NOW - 30 * 60),
                      carte("note", section="fait", issue=None, titre="Sans issue", texte=["rien"], cree=NOW - 3 * HEURE))
        self.assertIn('<li>9 h 30 — <a href="https://linear.app/pole-api/issue/OOTS-2">OOTS-2 — récent</a> : un deux</li>', h)
        self.assertIn("<li>7 h 00 — Sans issue : rien</li>", h)
        self.assertIn("<li>dim. 20 à 10 h 00 — ", h)
        self.avant(h, "OOTS-2 — récent", "Sans issue")
        self.avant(h, "Sans issue", "OOTS-1 — ancien")

    def test_la_depense_recopie_les_lignes_du_script_hors_decision_et_l_etat_la_decision(self):
        h = self.page()
        self.assertIn("<li><code>semaine  50 % dépensés pour 50 % écoulés, remise Fri 22:00</code></li>", h)
        self.assertIn("<li><code>verdict  TIENT : 70 % à la remise, à ce rythme</code></li>", h)
        self.assertIn("<p><code>décision lancer 2 agent(s) au plus, la machine permettant</code></p>", h)
        spend = h[h.index("<h2>La dépense</h2>"):h.index("<h2>L'état</h2>")]
        self.assertNotIn("décision", spend)

    def test_une_decision_arret_devient_un_encadre_avec_sa_premiere_phrase(self):
        h = self.page(lignes=["décision ARRÊT : aucun signe de l'utilisateur depuis Mon 10:00, ne lance rien ; première fois : publie-le ; CronDelete du récurrent c1"])
        self.assertIn('<article class="block"><h3>ARRÊT</h3><p>aucun signe de l\'utilisateur depuis Mon 10:00, ne lance rien.</p></article>', h)
        self.assertNotIn("CronDelete", h)
        self.assertIn("<p>Illisible.</p>", h)

    def test_sans_sortie_du_script_la_page_dit_illisible(self):
        h = self.page(lignes=[])
        self.assertIn("<p>Illisible.</p>", h)
        self.assertIn("<p><code>décision illisible</code></p>", h)

    def test_les_lignes_du_script_sont_filtrees_sur_leur_debut(self):
        sortie = "semaine  50 %\nfenêtre  40 %\nverdict  TIENT\nréveil   à (re)créer\nrepos    ...\nsignes   ...\ndécision retenir : x\n"
        with mock.patch.object(subprocess, "run", lambda cmd, **kw: types.SimpleNamespace(stdout=sortie)):
            self.assertEqual(review_inbox.reveil_lines(), ["semaine  50 %", "fenêtre  40 %", "verdict  TIENT", "décision retenir : x"])


class TestResumePourReveil(Base):
    def resume(self, etat):
        with mock.patch.dict(os.environ, {"REGISSEUR_ETAT": str(self.b.etat_dir), "REGISSEUR_TRANSCRIPTS": str(self.b.transcripts)}):
            return review_inbox.summary_for_reveil(etat, NOW)

    def test_sans_fichier_de_cartes_rien_a_dire(self):
        self.assertIsNone(self.resume(actif()))

    def test_une_carte_neuve_est_a_republier(self):
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.assertEqual(self.resume(actif()), "à republier (1 carte(s) neuve(s), 0 marquée(s) ou réécrite(s), 0 à sortir) : `review_inbox.py page`")

    def test_une_carte_marquee_apres_la_publication_est_a_republier(self):
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, etat="fait", marquee=NOW - 60, decision="d"))
        self.assertIn("0 carte(s) neuve(s), 1 marquée(s)", self.resume(actif(publiee=NOW - HEURE)))

    def test_une_carte_reecrite_apres_la_publication_est_a_republier(self):
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, changee=NOW - 60))
        self.assertIn("0 carte(s) neuve(s), 1 marquée(s)", self.resume(actif(publiee=NOW - HEURE)))

    def test_une_marque_deja_publiee_seule_n_est_pas_a_republier(self):
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, changee=NOW - 2 * HEURE, etat="fait", marquee=NOW - 60, decision="d"))
        self.assertIsNone(self.resume(actif(publiee=NOW - HEURE, marques_publiees=NOW - 30)))

    def test_une_carte_a_sortir_est_a_republier(self):
        self.b.signes(self.b.message(3 * HEURE))
        self.b.ecrire_cartes(carte("OOTS-1", section="fait", cree=NOW - 5 * HEURE, changee=NOW - 5 * HEURE))
        self.assertIn("0 carte(s) neuve(s), 0 marquée(s) ou réécrite(s), 1 à sortir", self.resume(actif(publiee=NOW - 4 * HEURE)))

    def test_pendant_le_gel_il_n_y_a_rien_a_publier_sans_marque(self):
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.assertEqual(self.resume(actif()), f"figée jusqu'à {hhmm(NOW - 60 + 900)}, l'utilisateur est là : rien à publier")

    def test_pendant_le_gel_les_marques_se_publient_tout_de_suite(self):
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, etat="fait", marquee=NOW - 30, decision="d"))
        self.assertIn("1 carte(s) marquée(s) ou réécrite(s) à publier tout de suite : `review_inbox.py page`", self.resume(actif(publiee=NOW - HEURE)))

    def test_hors_service_meme_une_reponse_recente_ne_gele_pas(self):
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.assertTrue(self.resume({"actif": False, "lue": NOW - 60}).startswith("à republier"))

    def test_hors_service_aucun_gel(self):
        self.b.signes(self.b.message(60))
        self.b.ecrire_cartes(carte("OOTS-1"))
        self.assertTrue(self.resume({"actif": False}).startswith("à republier"))

    def test_une_carte_publiee_et_inchangee_ne_demande_rien(self):
        self.b.ecrire_cartes(carte("OOTS-1", cree=NOW - 2 * HEURE, changee=NOW - 2 * HEURE))
        self.assertIsNone(self.resume(actif(publiee=NOW - HEURE)))


if __name__ == "__main__":
    unittest.main(warnings="ignore")  # reveil.py laisse ses transcripts ouverts : sans conséquence ici
