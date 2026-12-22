#!/usr/bin/env python3
"""Essais de prevision.py : le verdict de la fenêtre de cinq heures et le nombre d'agents qu'elle admet.

Le script est joué en sous-processus, comme ses appelants le font, avec un HOME de banc : ses transcripts et son
payload sont ceux que ce fichier écrit, jamais ceux du vrai ~/.claude. L'instant, le pourcentage et la remise se
rejouent par --a, --pourcent et --remise, et TZ=UTC fige les heures affichées.

    python3 -B prevision_test.py
"""
import json
import os
import re
import subprocess
import sys
import tempfile
import time
import unittest
from datetime import datetime, timezone

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "prevision.py")
OUVERTURE = datetime(2026, 12, 8, 9, 0, tzinfo=timezone.utc).timestamp()
REMISE = OUVERTURE + 5 * 3600
MIN = 60


def iso(t):
    return datetime.fromtimestamp(t, timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")


def reponse(t, ident, sortie=0, entree=0, creation=0, lecture=0):
    usage = {"input_tokens": entree, "output_tokens": sortie, "cache_creation_input_tokens": creation,
             "cache_read_input_tokens": lecture}
    return {"type": "assistant", "timestamp": iso(t), "message": {"id": ident, "usage": usage}}


class Banc:
    """Un HOME d'essai : ~/.claude/projects/p/<session>.jsonl, ses sous-agents et le payload de la statusline."""

    def __init__(self):
        self.dossier = tempfile.TemporaryDirectory()
        self.home = self.dossier.name
        self.claude = os.path.join(self.home, ".claude")
        self.projet = os.path.join(self.claude, "projects", "p")
        os.makedirs(os.path.join(self.projet, "sess", "subagents"))
        self.lignes = {}
        self.metas = {}

    def ajoute(self, chemin, objet):
        self.lignes.setdefault(chemin, []).append(objet if isinstance(objet, str) else json.dumps(objet))

    def session(self, points, prefixe="s"):
        """points : [(instant, jetons neufs)]"""
        chemin = os.path.join(self.projet, "sess.jsonl")
        for i, (t, n) in enumerate(points):
            self.ajoute(chemin, reponse(t, f"{prefixe}{i}", sortie=n))

    def agent(self, ident, points, parent=None, type_="ouvrier", description="OOTS-1"):
        chemin = os.path.join(self.projet, "sess", "subagents", f"agent-{ident}.jsonl")
        for i, (t, n) in enumerate(points):
            self.ajoute(chemin, reponse(t, f"{ident}-{i}", sortie=n))
        meta = {"agentType": type_, "description": description}
        if parent:
            meta["parentAgentId"] = parent
        self.metas[os.path.join(self.projet, "sess", "subagents", f"agent-{ident}.meta.json")] = meta

    def notifie_la_fin(self, instant_, ident, type_="queue-operation"):
        contenu = f"<task-notification><task-id>{ident}</task-id><status>completed</status></task-notification>"
        self.ajoute(os.path.join(self.projet, "sess.jsonl"), {"type": type_, "timestamp": iso(instant_), "content": contenu})

    def payload(self, contenu, age_s=0):
        chemin = os.path.join(self.claude, ".statusline-derniere-entree.json")
        with open(chemin, "w") as f:
            f.write(contenu if isinstance(contenu, str) else json.dumps(contenu))
        vieux = time.time() - age_s
        os.utime(chemin, (vieux, vieux))

    def ecrit(self):
        for chemin, lignes in self.lignes.items():
            with open(chemin, "w") as f:
                f.write("\n".join(lignes) + "\n")
            os.utime(chemin, (REMISE + 86400, REMISE + 86400))
        for chemin, meta in self.metas.items():
            with open(chemin, "w") as f:
                json.dump(meta, f)

    def joue(self, *options):
        self.ecrit()
        env = {k: v for k, v in os.environ.items() if k not in ("CLAUDE_CONFIG_DIR",)}
        env.update(HOME=self.home, TZ="UTC", LC_ALL="C", PYTHONDONTWRITEBYTECODE="1")
        r = subprocess.run([sys.executable, "-B", SCRIPT, *options], env=env, capture_output=True, text=True, timeout=30)
        return Sortie(r)

    def rejoue(self, minutes, pct, *options, remise=REMISE):
        """La fenêtre ouverte à 09:00 UTC, remise à 14:00, rejouée `minutes` après son ouverture."""
        return self.joue("--a", iso(OUVERTURE + minutes * MIN), "--pourcent", str(pct), "--remise", iso(remise), *options)

    def ferme(self):
        self.dossier.cleanup()


class Sortie:
    def __init__(self, r):
        self.code, self.texte, self.erreur = r.returncode, r.stdout, r.stderr

    def ligne(self, cle):
        for l in self.texte.splitlines():
            if l.startswith(cle):
                return l
        return None

    @property
    def verdict(self):
        return self.ligne("verdict")

    @property
    def lancer(self):
        """Le nombre d'agents que la ligne `lancer` admet."""
        m = re.match(r"lancer\s+(\d+) agent", self.ligne("lancer"))
        return int(m.group(1)) if m else 0


def uniforme(debut_min, fin_min, total_m, n=120):
    """Une dépense régulière : n réponses de la minute debut_min à la minute fin_min, total_m millions de jetons."""
    pas = (fin_min - debut_min) * MIN / n
    return [(OUVERTURE + debut_min * MIN + (i + 0.5) * pas, int(total_m * 1e6 / n)) for i in range(n)]


class Essai(unittest.TestCase):
    def setUp(self):
        self.banc = Banc()
        self.addCleanup(self.banc.ferme)

    def fenetre(self, minutes, pct, taille=16):
        """Une session qui a dépensé pct % d'une fenêtre de `taille` M, au rythme régulier, jusqu'à `minutes`."""
        self.banc.session(uniforme(0, minutes, taille * pct / 100))

    def precoce(self, pct, taille=100):
        """La même dépense, toute dans les vingt premières minutes : le rythme pondéré d'après est quasi nul."""
        self.banc.session(uniforme(0.5, 20, taille * pct / 100, n=40))

    # --- ce que le script lit

    def test_une_fenetre_fermee_ne_depense_rien(self):
        s = self.banc.rejoue(60, 30, remise=OUVERTURE + 30 * MIN)
        self.assertEqual(s.code, 0)
        self.assertIn("fenêtre fermée depuis 09:30", s.texte)
        self.assertIsNone(s.verdict)

    def test_une_fenetre_qui_se_remet_a_l_instant_meme_est_fermee(self):
        s = self.banc.rejoue(60, 30, remise=OUVERTURE + 60 * MIN)
        self.assertIn("fenêtre fermée depuis 10:00", s.texte)

    def test_la_fenetre_dit_son_ouverture_sa_remise_et_ce_qui_reste(self):
        self.fenetre(180, 30)
        s = self.banc.rejoue(180, 30)
        self.assertIn("30 % dépensés à 12:00, ouverte à 09:00, remise à 14:00 (dans 2 h 00)", s.ligne("fenêtre"))

    def test_la_taille_s_etalonne_sur_les_jetons_neufs_et_le_pourcentage(self):
        self.fenetre(180, 30, taille=16)
        s = self.banc.rejoue(180, 30)
        self.assertRegex(s.ligne("taille"), r"≈ 16\.0 M .*étalonnée.*dont 4\.80 M dépensés")

    def test_la_lecture_du_cache_ne_compte_pas_dans_les_jetons_neufs(self):
        chemin = os.path.join(self.banc.projet, "sess.jsonl")
        self.banc.ajoute(chemin, reponse(OUVERTURE + 3600, "a", sortie=500_000, entree=100_000, creation=400_000, lecture=90_000_000))
        s = self.banc.rejoue(120, 50)
        self.assertIn("dont 1.00 M dépensés", s.ligne("taille"))

    def test_une_reponse_ecrite_sur_plusieurs_lignes_ne_compte_qu_une_fois(self):
        chemin = os.path.join(self.banc.projet, "sess.jsonl")
        for _ in range(3):
            self.banc.ajoute(chemin, reponse(OUVERTURE + 3600, "meme-id", sortie=1_000_000))
        s = self.banc.rejoue(120, 50)
        self.assertIn("dont 1.00 M dépensés", s.ligne("taille"))

    def test_une_ligne_tronquee_se_saute(self):
        chemin = os.path.join(self.banc.projet, "sess.jsonl")
        self.banc.ajoute(chemin, reponse(OUVERTURE + 3600, "a", sortie=1_000_000))
        self.banc.ajoute(chemin, '{"type": "assistant", "timestamp": "2026-12-08T10:')
        s = self.banc.rejoue(120, 50)
        self.assertEqual(s.code, 0)
        self.assertIn("dont 1.00 M dépensés", s.ligne("taille"))

    def test_ce_qui_precede_l_ouverture_ou_suit_l_instant_rejoue_ne_compte_pas(self):
        self.banc.session([(OUVERTURE - 60, 9_000_000), (OUVERTURE + 3600, 1_000_000), (OUVERTURE + 130 * MIN, 9_000_000)])
        s = self.banc.rejoue(120, 50)
        self.assertIn("dont 1.00 M dépensés", s.ligne("taille"))

    # --- la taille

    def test_sous_cinq_pour_cent_la_taille_donnee_sert(self):
        s = self.banc.rejoue(60, 4, "--taille", "20")
        self.assertRegex(s.ligne("taille"), r"≈ 20\.0 M .*\(donnée\)")

    def test_sous_cinq_pour_cent_sans_taille_donnee_celle_de_repli_sert(self):
        s = self.banc.rejoue(60, 4)
        self.assertRegex(s.ligne("taille"), r"≈ 16\.0 M .*trop tôt pour l'étalonner à 4 %")

    def test_des_cinq_pour_cent_la_taille_s_etalonne_et_ignore_celle_qu_on_donne(self):
        self.fenetre(60, 5, taille=10)
        s = self.banc.rejoue(60, 5, "--taille", "20")
        self.assertRegex(s.ligne("taille"), r"≈ 10\.0 M .*étalonnée")

    def test_des_cinq_pour_cent_sans_aucun_transcript_rien_ne_part(self):
        s = self.banc.rejoue(60, 30)
        self.assertEqual(s.code, 0, s.erreur)
        self.assertRegex(s.ligne("taille"), r"≈ 16\.0 M .*aucun jeton neuf dans les transcripts de ce poste")
        self.assertRegex(s.verdict, r"^verdict\s+INCONNU")
        self.assertRegex(s.ligne("lancer"), r"^lancer\s+aucun ; le rythme de la fenêtre ne se mesure pas")

    def test_a_cinq_pour_cent_tout_juste_sans_aucun_transcript_rien_ne_part(self):
        s = self.banc.rejoue(60, 5)
        self.assertRegex(s.verdict, r"^verdict\s+INCONNU")
        self.assertRegex(s.ligne("lancer"), r"^lancer\s+aucun")

    def test_des_cinq_pour_cent_sans_aucun_transcript_la_taille_donnee_sert_et_rien_ne_part(self):
        s = self.banc.rejoue(60, 30, "--taille", "20")
        self.assertRegex(s.ligne("taille"), r"≈ 20\.0 M .*\(donnée\)")
        self.assertRegex(s.ligne("lancer"), r"^lancer\s+aucun")

    # --- le verdict

    def test_une_fenetre_qui_finit_sous_cent_pour_cent_tient(self):
        self.fenetre(120, 35)
        s = self.banc.rejoue(120, 35)
        self.assertRegex(s.verdict, r"TIENT : 8[6-9] % à la remise")

    def test_une_fenetre_qui_se_vide_avant_sa_remise_est_a_sec(self):
        self.fenetre(120, 45)
        s = self.banc.rejoue(120, 45)
        self.assertRegex(s.verdict, r"À SEC vers 13:[12]\d, 3\d min avant la remise")

    def test_sans_aucune_depense_rien_ne_depense(self):
        s = self.banc.rejoue(120, 4)
        self.assertEqual(s.verdict, "verdict  TIENT : rien ne dépense")

    def test_avant_dix_minutes_aucun_rythme_ne_se_prolonge(self):
        self.fenetre(9.98, 20)
        s = self.banc.rejoue(9.98, 20)
        self.assertRegex(s.verdict, r"TIENT : ouverte depuis 9 min, trop tôt")

    def test_a_dix_minutes_le_rythme_se_prolonge(self):
        self.fenetre(10, 20)
        s = self.banc.rejoue(10, 20)
        self.assertRegex(s.verdict, r"À SEC vers")

    # --- combien d'agents

    def test_la_marge_avant_la_cible_dit_combien_d_agents_partent(self):
        self.fenetre(180, 30)
        s = self.banc.rejoue(180, 30)
        self.assertRegex(s.ligne("marge"), r"marge    \+6\.\d M avant 90 % à la remise ; un agent lancé y dépensera 1\.3 M")
        self.assertRegex(s.ligne("lancer"), r"^lancer   4 agent\(s\) de plus : pour finir sous 90 % à la remise$")

    def test_au_dela_de_la_cible_rien_ne_part(self):
        self.fenetre(150, 50)
        s = self.banc.rejoue(150, 50)
        self.assertRegex(s.ligne("lancer"), r"^lancer   aucun ; à ce rythme la fenêtre finit vers 1\d\d %, au-delà de 90 %")

    def test_une_marge_d_un_agent_en_laisse_partir_un(self):
        self.fenetre(150, 40)
        s = self.banc.rejoue(150, 40)
        self.assertEqual(s.lancer, 1)

    def test_sous_le_plafond_il_part_des_agents_meme_tard_dans_la_fenetre(self):
        self.precoce(84.9)
        self.assertGreaterEqual(self.banc.rejoue(250, 84.9).lancer, 3)

    def test_au_plafond_de_quatre_vingt_cinq_pour_cent_rien_ne_part_quelle_que_soit_la_marge(self):
        self.precoce(85)
        s = self.banc.rejoue(250, 85)
        self.assertEqual(s.lancer, 0)
        self.assertIn("85 % dépensés, au plafond de 85 % ; ce qui tourne finit la fenêtre", s.ligne("lancer"))

    # --- la dernière demi-heure

    def test_dans_la_derniere_demi_heure_deux_agents_partent_malgre_le_plafond(self):
        self.precoce(90)
        s = self.banc.rejoue(270, 90)
        self.assertRegex(s.ligne("lancer"), r"^lancer   2 agent\(s\) de plus : la remise est dans 30 min, et la fenêtre tient jusqu'à elle avec eux$")

    def test_une_minute_avant_la_derniere_demi_heure_le_plafond_retient_tout(self):
        self.precoce(90)
        s = self.banc.rejoue(269, 90)
        self.assertRegex(s.ligne("lancer"), r"^lancer   aucun ; 90 % dépensés, au plafond")

    def test_dans_la_derniere_demi_heure_la_place_restante_borne_les_lancements(self):
        self.precoce(98.5)
        s = self.banc.rejoue(270, 98.5)
        self.assertRegex(s.ligne("lancer"), r"^lancer   1 agent\(s\) de plus : la remise est dans 30 min, et la fenêtre tient jusqu'à elle avec lui$")

    def test_dans_la_derniere_demi_heure_un_agent_qui_viderait_la_fenetre_ne_part_pas(self):
        self.precoce(99.6)
        s = self.banc.rejoue(270, 99.6)
        self.assertRegex(s.ligne("lancer"), r"^lancer   aucun ; un agent de plus viderait la fenêtre dans les 30 min")

    def test_dans_la_derniere_demi_heure_une_fenetre_a_sec_reste_au_plafond(self):
        self.fenetre(280, 98)
        s = self.banc.rejoue(280, 98)
        self.assertRegex(s.verdict, r"À SEC")
        self.assertRegex(s.ligne("lancer"), r"^lancer   aucun ; 98 % dépensés, au plafond")

    # --- les agents vivants

    def agent_gros(self, derniere_reponse_min):
        """Une session discrète et un agent qui a dépensé 7 M sur une demi-heure, dernière réponse à `derniere_reponse_min`."""
        self.banc.session(uniforme(0, 120, 1))
        self.banc.agent("a1", uniforme(derniere_reponse_min - 30, derniere_reponse_min, 7, n=60))

    def test_un_agent_qui_a_ecrit_depuis_moins_de_dix_minutes_prolonge_son_rythme(self):
        self.agent_gros(111)
        s = self.banc.rejoue(120, 50)
        self.assertIn("À SEC", s.verdict)
        self.assertIsNone(s.ligne("agents"))

    def test_un_agent_muet_depuis_dix_minutes_pile_est_encore_vivant(self):
        self.banc.session(uniforme(0, 120, 1))
        self.banc.agent("a1", uniforme(80, 109, 7, n=59) + [(OUVERTURE + 110 * MIN, 1)])
        s = self.banc.rejoue(120, 50)
        self.assertIn("À SEC", s.verdict)
        self.assertIsNone(s.ligne("agents"))

    def test_un_agent_muet_depuis_plus_de_dix_minutes_est_tenu_pour_arrete(self):
        self.agent_gros(108.8)
        s = self.banc.rejoue(120, 50)
        self.assertIn("TIENT", s.verdict)
        self.assertRegex(s.ligne("agents"), r"0 vivant\(s\) ; 1 fini\(s\), ou muet\(s\) depuis plus de 10 min, dont les 7\.00 M ne se prolongent pas")

    def test_un_agent_dont_le_lanceur_note_la_fin_est_fini_meme_s_il_a_ecrit_a_l_instant(self):
        self.agent_gros(119)
        self.banc.notifie_la_fin(OUVERTURE + 119.5 * MIN, "a1")
        s = self.banc.rejoue(120, 50)
        self.assertIn("TIENT", s.verdict)
        self.assertRegex(s.ligne("agents"), r"1 fini\(s\)")

    def test_un_agent_repris_apres_sa_fin_redevient_vivant(self):
        self.agent_gros(119)
        self.banc.notifie_la_fin(OUVERTURE + 100 * MIN, "a1")
        s = self.banc.rejoue(120, 50)
        self.assertIn("À SEC", s.verdict)
        self.assertIsNone(s.ligne("agents"))

    def test_seule_une_queue_operation_note_une_fin(self):
        self.agent_gros(119)
        self.banc.notifie_la_fin(OUVERTURE + 119.5 * MIN, "a1", type_="user")
        s = self.banc.rejoue(120, 50)
        self.assertIn("À SEC", s.verdict)

    def test_un_relecteur_prolonge_l_ouvrier_qui_l_a_lance(self):
        self.banc.session(uniforme(0, 120, 1))
        self.banc.agent("pere", uniforme(60, 90, 3.5, n=30))
        self.banc.agent("fils", uniforme(95, 115, 3.5, n=30), parent="pere")
        s = self.banc.rejoue(120, 50)
        self.assertIn("À SEC", s.verdict)
        self.assertIsNone(s.ligne("agents"))

    def test_la_session_principale_se_prolonge_meme_muette_depuis_plus_de_dix_minutes(self):
        self.banc.session(uniforme(70, 108, 8, n=60))
        s = self.banc.rejoue(120, 50)
        self.assertIsNone(s.ligne("agents"))
        self.assertIn("À SEC", s.verdict)

    # --- ce que coûte un agent

    def test_un_agent_vivant_depuis_cinq_minutes_se_mesure(self):
        self.banc.session(uniforme(0, 120, 4))
        self.banc.agent("a1", [(OUVERTURE + 110 * MIN, 250_000), (OUVERTURE + 119 * MIN, 250_000)])
        s = self.banc.rejoue(120, 40)
        self.assertIn("un agent vivant coûte ici 3.0 M/h", s.ligne("marge"))
        self.assertRegex(s.texte, r"\n\s+3\.0 M/h  ouvrier — OOTS-1\n")

    def test_un_agent_ne_se_mesure_pas_avant_cinq_minutes_et_le_repli_sert(self):
        self.banc.session(uniforme(0, 120, 4))
        self.banc.agent("a1", [(OUVERTURE + 115.02 * MIN, 250_000), (OUVERTURE + 119 * MIN, 250_000)])
        s = self.banc.rejoue(120, 40)
        self.assertIn("aucun agent vivant depuis 5 min pour le mesurer, 1.91 M/h", s.ligne("marge"))
        self.assertRegex(s.texte, r"\n\s+trop jeune  ouvrier — OOTS-1\n")

    def test_a_cinq_minutes_pile_un_agent_se_mesure(self):
        self.banc.session(uniforme(0, 120, 4))
        self.banc.agent("a1", [(OUVERTURE + 115 * MIN, 250_000), (OUVERTURE + 119 * MIN, 250_000)])
        s = self.banc.rejoue(120, 40)
        self.assertIn("un agent vivant coûte ici 6.0 M/h", s.ligne("marge"))

    def test_un_lancement_ne_coute_que_ce_qu_un_agent_depensera_avant_la_remise(self):
        self.banc.session(uniforme(0, 240, 2.3))
        self.banc.agent("a1", [(OUVERTURE + 225 * MIN, 50_000), (OUVERTURE + 239 * MIN, 50_000)])
        s = self.banc.rejoue(240, 15)
        self.assertRegex(s.ligne("marge"), r"un agent lancé y dépensera 0\.4 M ; un agent vivant coûte ici 0\.4 M/h")

    def test_un_lancement_ne_vaut_pas_moins_d_une_demi_heure_de_depense(self):
        self.banc.session(uniforme(0, 280, 2.4))
        self.banc.agent("a1", [(OUVERTURE + 265 * MIN, 50_000), (OUVERTURE + 279 * MIN, 50_000)])
        s = self.banc.rejoue(280, 15)
        self.assertRegex(s.ligne("marge"), r"un agent lancé y dépensera 0\.2 M")

    def test_un_agent_n_est_mesure_que_sur_la_derniere_demi_heure(self):
        self.banc.session(uniforme(0, 120, 4))
        self.banc.agent("a1", [(OUVERTURE + 20 * MIN, 5_000_000), (OUVERTURE + 100 * MIN, 250_000), (OUVERTURE + 119 * MIN, 250_000)])
        s = self.banc.rejoue(120, 60)
        self.assertIn("un agent vivant coûte ici 1.5 M/h", s.ligne("marge"))

    # --- la semaine

    def semaine(self, pct, remise=REMISE + 3 * 86400):
        return self.banc.rejoue(150, 10, "--semaine", str(pct), "--semaine-remise", iso(remise))

    def test_une_semaine_large_ne_retient_rien(self):
        self.fenetre(150, 10)
        s = self.semaine(50)
        self.assertRegex(s.ligne("semaine"), r"semaine  50 % dépensés, remise \w{3} \d\d:\d\d : \+\d+\.\d M avant les 3 % gardés pour l'utilisateur")
        self.assertEqual(s.lancer, 8)
        self.assertIn("pour finir sous 90 %", s.ligne("lancer"))

    def test_une_semaine_presque_pleine_retient_une_part_des_agents_que_la_fenetre_admet(self):
        self.fenetre(150, 10)
        s = self.semaine(90)
        self.assertIn("elle tient 3 agent(s) de plus", s.ligne("semaine"))
        self.assertRegex(s.ligne("lancer"), r"^lancer   3 agent\(s\) de plus : la semaine n'en tient pas plus de 3 jusqu'à sa remise sans entamer les 3 % gardés")

    def test_une_semaine_sans_place_n_en_laisse_partir_aucun(self):
        self.fenetre(150, 10)
        s = self.semaine(95)
        self.assertIn("elle tient 0 agent(s) de plus", s.ligne("semaine"))
        self.assertRegex(s.ligne("lancer"), r"^lancer   aucun ; la semaine n'en tient plus aucun jusqu'à sa remise")

    def test_la_semaine_ne_retient_que_ce_qu_elle_ne_tient_pas(self):
        self.fenetre(150, 10)
        s = self.semaine(92)
        self.assertIn("elle tient 2 agent(s) de plus", s.ligne("semaine"))
        self.assertEqual(s.lancer, 2)

    def test_quand_la_semaine_en_tient_autant_que_la_fenetre_la_fenetre_reste_la_raison(self):
        self.fenetre(150, 10)
        s = self.semaine(84)
        self.assertIn("elle tient 8 agent(s) de plus", s.ligne("semaine"))
        self.assertRegex(s.ligne("lancer"), r"^lancer   8 agent\(s\) de plus : pour finir sous 90 %")

    def test_une_semaine_qui_se_remet_avant_la_fenetre_est_ignoree(self):
        self.fenetre(150, 10)
        s = self.semaine(99, remise=REMISE - 3600)
        self.assertIsNone(s.ligne("semaine"))
        self.assertEqual(s.lancer, 8)

    def test_chaque_agent_vivant_prend_un_lancement_sur_la_semaine(self):
        self.fenetre(150, 10)
        for i in range(3):
            self.banc.agent(f"v{i}", [(OUVERTURE + 148 * MIN, 1_000)])
        s = self.semaine(88)
        self.assertRegex(s.ligne("semaine"), r"dont 3\.9 M pris par ce qui tourne ; elle tient 3 agent\(s\) de plus")

    def test_ce_que_la_fenetre_va_depenser_encore_est_pris_sur_la_semaine(self):
        self.fenetre(150, 10)
        s = self.semaine(88)
        self.assertRegex(s.ligne("semaine"), r"dont 1\.[56] M pris par ce qui tourne ; elle tient 5 agent\(s\) de plus")

    def test_la_semaine_se_lit_dans_le_payload_a_defaut_d_options(self):
        self.fenetre(150, 10)
        self.banc.payload({"rate_limits": {"seven_day": {"used_percentage": 95, "resets_at": REMISE + 86400}}})
        s = self.banc.rejoue(150, 10)
        self.assertIn("elle tient 0 agent(s) de plus", s.ligne("semaine"))

    def test_un_payload_sans_semaine_laisse_la_fenetre_decider_seule(self):
        self.fenetre(150, 10)
        self.banc.payload({"rate_limits": {"five_hour": {"used_percentage": 10, "resets_at": REMISE}}})
        s = self.banc.rejoue(150, 10)
        self.assertIsNone(s.ligne("semaine"))
        self.assertEqual(s.lancer, 8)

    # --- le payload

    def payload_cinq_heures(self, pct, remise, age_s=0, **plus):
        self.banc.payload({"rate_limits": {"five_hour": {"used_percentage": pct, "resets_at": remise}, **plus}}, age_s=age_s)

    def test_sans_options_la_fenetre_se_lit_dans_le_payload(self):
        self.fenetre(120, 30)
        self.payload_cinq_heures(30, REMISE)
        s = self.banc.joue("--a", iso(OUVERTURE + 120 * MIN))
        self.assertIn("30 % dépensés à 11:00, ouverte à 09:00, remise à 14:00", s.ligne("fenêtre"))

    def test_un_payload_absent_arrete_le_script_en_le_disant(self):
        s = self.banc.joue("--a", iso(OUVERTURE + 120 * MIN))
        self.assertNotEqual(s.code, 0)
        self.assertIn("payload illisible", s.erreur)

    def test_un_payload_illisible_arrete_le_script_en_le_disant(self):
        self.banc.payload("{pas du json")
        s = self.banc.joue("--a", iso(OUVERTURE + 120 * MIN))
        self.assertNotEqual(s.code, 0)
        self.assertIn("payload illisible", s.erreur)

    def test_un_forfait_sans_fenetre_de_cinq_heures_arrete_le_script_en_le_disant(self):
        self.banc.payload({"rate_limits": {"seven_day": {"used_percentage": 3, "resets_at": REMISE}}})
        s = self.banc.joue("--a", iso(OUVERTURE + 120 * MIN))
        self.assertNotEqual(s.code, 0)
        self.assertIn("pas de rate_limits.five_hour", s.erreur)

    def test_les_options_dispensent_du_payload(self):
        s = self.banc.rejoue(120, 4)
        self.assertEqual(s.code, 0)
        self.assertIsNotNone(s.verdict)

    def en_direct(self, age_s):
        """Sans --a : l'instant est l'horloge, la fenêtre est ouverte depuis deux heures, le payload a `age_s`."""
        maintenant = time.time()
        self.payload_cinq_heures(3, maintenant + 3 * 3600, age_s=age_s)
        return self.banc.joue("--taille", "16")

    def test_un_payload_de_plus_de_deux_minutes_est_signale_comme_fige(self):
        s = self.en_direct(150)
        self.assertEqual(s.code, 0)
        self.assertRegex(s.ligne("!"), r"^! payload vieux de 2 min : témoin éteint ou statusline arrêtée")

    def test_un_payload_de_moins_de_deux_minutes_n_est_pas_signale(self):
        s = self.en_direct(60)
        self.assertEqual(s.code, 0)
        self.assertIsNone(s.ligne("!"))

    def test_un_instant_rejoue_ne_signale_pas_l_age_du_payload(self):
        self.fenetre(120, 30)
        self.payload_cinq_heures(30, REMISE, age_s=3600)
        s = self.banc.joue("--a", iso(OUVERTURE + 120 * MIN))
        self.assertIsNone(s.ligne("!"))


if __name__ == "__main__":
    unittest.main()
