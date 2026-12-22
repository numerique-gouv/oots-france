#!/usr/bin/env python3
"""Essais de forme.py : les seuils qui posent un `!`, la détection des doublons et le registre d'une découpe.

Le script lit le harnais versionné depuis la racine du dépôt : chaque essai monte donc un petit dépôt git dans un
répertoire temporaire, avec les fichiers que le cas lit, et y joue le script en sous-processus.

    python3 -B forme_test.py
"""
import os
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "forme.py")
ENV_GIT = {
    "GIT_CONFIG_GLOBAL": os.devnull,
    "GIT_CONFIG_NOSYSTEM": "1",
    "GIT_AUTHOR_NAME": "essai",
    "GIT_AUTHOR_EMAIL": "essai@example.org",
    "GIT_COMMITTER_NAME": "essai",
    "GIT_COMMITTER_EMAIL": "essai@example.org",
}


def paragraphe(mot, n=16):
    """Un paragraphe de prose d'au moins soixante caractères, que `mot` distingue de tout autre."""
    return " ".join([mot] * n)


def avec_lignes(texte, n):
    """Complète `texte` par des lignes de remplissage jusqu'à `n` retours à la ligne exactement."""
    manque = n - texte.count("\n")
    assert manque >= 0, (texte.count("\n"), n)
    return texte + "~\n" * manque


def skill(description="court", corps="", garde_fous=None, invocation_seule=False):
    fm = f"---\nname: x\ndescription: {description}\n" + ("disable-model-invocation: true\n" if invocation_seule else "") + "---\n"
    gf = ""
    if garde_fous is not None:
        gf = "## Garde-fous\n\n" + "".join(f"- règle {i}\n" for i in range(garde_fous)) + "\n"
    return fm + corps + "\n" + gf


class Depot:
    def __init__(self):
        self.dossier = tempfile.TemporaryDirectory()
        self.racine = self.dossier.name
        self.git("init", "-q")
        self.ecrit("CLAUDE.md", "mot\n")

    def ecrit(self, chemin, contenu):
        complet = os.path.join(self.racine, chemin)
        os.makedirs(os.path.dirname(complet), exist_ok=True)
        with open(complet, "w", encoding="utf-8") as f:
            f.write(contenu)

    def git(self, *args, date=None):
        env = dict(os.environ, **ENV_GIT)
        if date:
            env["GIT_AUTHOR_DATE"] = env["GIT_COMMITTER_DATE"] = date
        return subprocess.run(["git", "-c", "commit.gpgsign=false", *args], cwd=self.racine, env=env,
                              capture_output=True, text=True, check=True).stdout

    def commit(self, date="2026-01-01T12:00:00Z"):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", "essai", date=date)

    def forme(self, *options):
        r = subprocess.run([sys.executable, "-B", SCRIPT, *options], cwd=self.racine, capture_output=True, text=True, timeout=30)
        return Sortie(r)


class Sortie:
    def __init__(self, r):
        self.code, self.texte, self.erreur = r.returncode, r.stdout, r.stderr

    def rangee(self, chemin):
        """Les colonnes d'une ligne du tableau : lignes, mots, description, garde-fous, dates, commits, puis le reste."""
        for l in self.texte.splitlines():
            if l.startswith(chemin + " "):
                colonnes = l[len(chemin):].split(None, 6)
                return colonnes[:6] + [colonnes[6] if len(colonnes) > 6 else ""]
        self.fail_(f"pas de ligne pour {chemin} dans :\n{self.texte}")

    def fail_(self, message):
        raise AssertionError(message)


class Essai(unittest.TestCase):
    def setUp(self):
        self.depot = Depot()
        self.addCleanup(self.depot.dossier.cleanup)

    def ecrit_skill(self, nom="a", **options):
        self.depot.ecrit(f".claude/skills/{nom}/SKILL.md", skill(**options))
        return f".claude/skills/{nom}/SKILL.md"

    def rangee(self, chemin, *options):
        return self.depot.forme(*options).rangee(chemin)


class Tableau(Essai):
    def test_une_rangee_par_skill_et_par_agent(self):
        self.ecrit_skill("a")
        self.ecrit_skill("b")
        self.depot.ecrit(".claude/agents/c.md", skill())
        self.depot.ecrit(".claude/agents/d.md", skill())
        self.depot.ecrit(".claude/agents/c/detail.md", "détail\n")
        s = self.depot.forme()
        self.assertEqual(s.code, 0)
        for chemin in (".claude/skills/a/SKILL.md", ".claude/skills/b/SKILL.md", ".claude/agents/c.md", ".claude/agents/d.md"):
            s.rangee(chemin)
        self.assertEqual(s.rangee(".claude/skills/a/SKILL.md")[6], "")
        self.assertNotIn(".claude/agents/c/detail.md ", s.texte)

    def test_cent_cinquante_lignes_passent_cent_cinquante_et_une_posent_un_point_d_exclamation(self):
        for n, marque in ((150, "150"), (151, "151!")):
            self.depot.ecrit(".claude/skills/a/SKILL.md", avec_lignes(skill(), n))
            self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[0], marque)

    def test_une_description_de_quatre_cents_caracteres_passe_une_de_quatre_cent_un_est_marquee(self):
        for n, marque in ((400, "400"), (401, "401!")):
            self.ecrit_skill(description="d" * n)
            self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[2], marque)

    def test_une_description_repliee_sur_plusieurs_lignes_se_compte_sur_une_seule(self):
        self.depot.ecrit(".claude/skills/a/SKILL.md", "---\nname: a\ndescription: un deux\n  trois\nother: x\n---\ncorps\n")
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[2], str(len("un deux trois")))

    def test_cinq_garde_fous_passent_six_sont_marques(self):
        for n, marque in ((5, "5"), (6, "6!")):
            self.ecrit_skill(garde_fous=n)
            self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[3], marque)

    def test_les_puces_d_une_autre_section_ne_sont_pas_des_garde_fous(self):
        self.ecrit_skill(corps="## Étapes\n\n- un\n- deux\n- trois\n- quatre\n- cinq\n- six\n- sept\n", garde_fous=2)
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[3], "2")

    def test_une_section_garde_fou_au_singulier_se_compte_aussi(self):
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps="## Garde-fou\n\n" + "".join(f"* r{i}\n" for i in range(7))))
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[3], "7!")

    def test_les_puces_qui_suivent_la_section_des_garde_fous_ne_sont_plus_les_siennes(self):
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps="## Garde-fous\n\n- un\n- deux\n\n## Suite\n\n- trois\n- quatre\n- cinq\n- six\n- sept\n"))
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[3], "2")

    def test_sans_section_de_garde_fous_le_compte_est_zero(self):
        self.ecrit_skill()
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[3], "0")

    def test_les_dates_du_corps_se_comptent_celles_du_frontmatter_non(self):
        self.depot.ecrit(".claude/skills/a/SKILL.md",
                         "---\nname: a\ndescription: vu le 2026-01-01\n---\nLe 2026-12-08 puis le 2026-12-09, et 2026-12-08 encore.\n")
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md")[4], "3")

    def test_les_commits_se_comptent_depuis_la_date_donnee(self):
        self.ecrit_skill(corps="v1")
        self.depot.commit(date="2020-01-01T12:00:00Z")
        self.ecrit_skill(corps="v2")
        self.depot.commit(date="2026-06-01T12:00:00Z")
        self.ecrit_skill("b")
        self.depot.commit(date="2026-07-01T12:00:00Z")
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md", "--depuis", "2019-01-01")[5], "2")
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md", "--depuis", "2025-01-01")[5], "1")
        self.assertEqual(self.rangee(".claude/skills/b/SKILL.md", "--depuis", "2025-01-01")[5], "1")
        self.assertEqual(self.rangee(".claude/skills/a/SKILL.md", "--depuis", "2027-01-01")[5], "0")

    def test_un_frere_de_cent_lignes_n_a_pas_besoin_de_sommaire_un_de_cent_et_une_en_demande_un(self):
        self.ecrit_skill()
        self.depot.ecrit(".claude/skills/a/court.md", avec_lignes("# c\n", 100))
        self.depot.ecrit(".claude/skills/a/long.md", avec_lignes("# l\n", 101))
        reste = self.rangee(".claude/skills/a/SKILL.md")[6]
        self.assertIn("court.md (100)", reste)
        self.assertIn("long.md (101, sans sommaire!)", reste)

    def test_un_frere_long_avec_un_sommaire_ou_un_contenu_n_est_pas_marque(self):
        self.ecrit_skill()
        self.depot.ecrit(".claude/skills/a/s.md", avec_lignes("# s\n\n## Sommaire\n", 120))
        self.depot.ecrit(".claude/skills/a/c.md", avec_lignes("# c\n\n## Contenu\n", 120))
        reste = self.rangee(".claude/skills/a/SKILL.md")[6]
        self.assertIn("s.md (120)", reste)
        self.assertIn("c.md (120)", reste)

    def test_les_freres_d_un_agent_sont_ceux_de_son_dossier_homonyme(self):
        self.depot.ecrit(".claude/agents/c.md", skill())
        self.depot.ecrit(".claude/agents/c/sous/profond.md", "x\n")
        self.depot.ecrit(".claude/agents/autre/hors.md", "x\n")
        reste = self.rangee(".claude/agents/c.md")[6]
        self.assertIn("profond.md (1)", reste)
        self.assertNotIn("hors.md", reste)

    def test_claude_md_a_six_mille_huit_cents_mots_passe_a_six_mille_huit_cent_un_il_est_marque(self):
        for n, attendu in ((6800, "CLAUDE.md : 6800 mots, plafond 6800"), (6801, "CLAUDE.md : 6801! mots, plafond 6800")):
            self.depot.ecrit("CLAUDE.md", "mot " * n)
            self.assertIn(attendu, self.depot.forme().texte)

    def test_les_descriptions_des_skills_sur_invocation_seule_ne_sont_pas_chargees(self):
        self.ecrit_skill("a", description="d" * 100)
        self.ecrit_skill("b", description="d" * 50)
        self.ecrit_skill("c", description="d" * 300, invocation_seule=True)
        self.depot.ecrit(".claude/agents/e.md", skill(description="d" * 20))
        self.assertIn("descriptions chargées à chaque tour : 170 caractères (1 sur invocation seule, non comptés)", self.depot.forme().texte)

    def test_le_total_des_mots_compte_skills_agents_freres_rules_et_claude_md(self):
        self.depot.ecrit("CLAUDE.md", "un deux trois\n")
        self.depot.ecrit(".claude/skills/a/SKILL.md", "---\nname: a\ndescription: d\n---\nquatre cinq\n")
        self.depot.ecrit(".claude/skills/a/frere.md", "six\n")
        self.depot.ecrit(".claude/agents/b.md", "sept huit\n")
        self.depot.ecrit(".claude/agents/b/frere.md", "neuf\n")
        self.depot.ecrit(".claude/rules/r.md", "dix onze\n")
        self.depot.ecrit(".claude/audits/hors.md", "ne compte pas du tout\n")
        total = len("---\nname: a\ndescription: d\n---\nquatre cinq\n".split()) + 1 + 2 + 1 + 2 + 3
        self.assertIn(f"harnais : {total} mots dans 6 fichiers", self.depot.forme().texte)


class Doublons(Essai):
    def lance(self):
        s = self.depot.forme("--doublons")
        self.assertEqual(s.code, 0)
        return s

    def test_un_paragraphe_present_dans_deux_fichiers_est_releve_avec_ses_deux_fichiers(self):
        p = paragraphe("alpha")
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=p))
        self.depot.ecrit(".claude/agents/b.md", skill(corps=p))
        s = self.lance()
        self.assertIn(f"« {p[:90]}… »", s.texte)
        self.assertIn("    .claude/skills/a/SKILL.md", s.texte)
        self.assertIn("    .claude/agents/b.md", s.texte)
        self.assertIn("1 paragraphes présents dans deux fichiers", s.erreur)

    def test_des_paragraphes_differents_ne_sont_pas_des_doublons(self):
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=paragraphe("alpha")))
        self.depot.ecrit(".claude/agents/b.md", skill(corps=paragraphe("beta")))
        s = self.lance()
        self.assertEqual(s.texte, "")
        self.assertIn("0 paragraphes", s.erreur)

    def test_la_cle_d_un_paragraphe_est_ses_quarante_premiers_caracteres(self):
        tete = "a" * 40
        for suite_a, suite_b, attendu in (("x", "y", "1"), ("", "!", "1")):
            self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=f"{tete}{suite_a} et la suite qui ne change rien"))
            self.depot.ecrit(".claude/agents/b.md", skill(corps=f"{tete}{suite_b} et une autre suite, qui ne change rien non plus"))
            self.assertIn(f"{attendu} paragraphes", self.lance().erreur)

    def test_deux_paragraphes_qui_different_au_quarantieme_caractere_ne_sont_pas_des_doublons(self):
        reste = "b" * 20 + " la fin du paragraphe, qui est la même"
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps="a" * 39 + "x" + reste))
        self.depot.ecrit(".claude/agents/b.md", skill(corps="a" * 39 + "y" + reste))
        self.assertIn("0 paragraphes", self.lance().erreur)

    def test_un_paragraphe_suivi_d_un_autre_se_lit_aussi(self):
        p = paragraphe("alpha")
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=f"{p}\n\n{paragraphe('beta')}"))
        self.depot.ecrit(".claude/agents/b.md", skill(corps=f"{p}\n\n{paragraphe('gamma')}"))
        self.assertIn("1 paragraphes", self.lance().erreur)

    def test_un_paragraphe_repete_dans_un_seul_fichier_n_est_pas_un_doublon(self):
        p = paragraphe("alpha")
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=f"{p}\n\n{p}"))
        self.assertIn("0 paragraphes", self.lance().erreur)

    def test_la_casse_les_accents_la_ponctuation_et_la_puce_ne_distinguent_pas_deux_paragraphes(self):
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps="- Épreuve, ÉCRITE, du harnais : le même paragraphe qui se répète ici et là"))
        self.depot.ecrit(".claude/agents/b.md", skill(corps="3. epreuve ecrite du harnais le meme paragraphe qui se repete ici et la"))
        self.assertIn("1 paragraphes", self.lance().erreur)

    def test_un_paragraphe_de_moins_de_soixante_caracteres_est_laisse(self):
        for n, attendu in ((59, "0"), (60, "1")):
            p = "x" * n
            self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=p))
            self.depot.ecrit(".claude/agents/b.md", skill(corps=p))
            self.assertIn(f"{attendu} paragraphes", self.lance().erreur)

    def test_les_blocs_de_code_les_tableaux_et_les_titres_sont_laisses(self):
        p = paragraphe("alpha")
        for corps in (f"```\n{p}\n```", f"| {p} |", f"# {p}"):
            self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=corps))
            self.depot.ecrit(".claude/agents/b.md", skill(corps=corps))
            self.assertIn("0 paragraphes", self.lance().erreur, corps)

    def test_le_frontmatter_n_est_pas_lu(self):
        p = paragraphe("alpha")
        self.depot.ecrit(".claude/skills/a/SKILL.md", f"---\nname: a\ndescription: {p}\n---\ncorps\n")
        self.depot.ecrit(".claude/agents/b.md", f"---\nname: b\ndescription: {p}\n---\ncorps\n")
        self.assertIn("0 paragraphes", self.lance().erreur)

    def test_les_freres_et_claude_md_sont_lus(self):
        p = paragraphe("alpha")
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill())
        self.depot.ecrit(".claude/skills/a/frere.md", p + "\n")
        self.depot.ecrit("CLAUDE.md", p + "\n")
        s = self.lance()
        self.assertIn("    .claude/skills/a/frere.md", s.texte)
        self.assertIn("    CLAUDE.md", s.texte)

    def test_un_paragraphe_sur_plusieurs_lignes_se_lit_d_un_seul_tenant(self):
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps="une phrase assez longue pour\npasser soixante caractères sans peine"))
        self.depot.ecrit(".claude/agents/b.md", skill(corps="une phrase assez longue pour passer soixante caractères sans peine"))
        self.assertIn("1 paragraphes", self.lance().erreur)


class Registre(Essai):
    ANCIEN = "---\nname: a\ndescription: d\n---\n"

    def lance(self, *options):
        return self.depot.forme("--registre", *options)

    def test_une_decoupe_qui_garde_chaque_paragraphe_rend_zero(self):
        p1, p2 = paragraphe("alpha"), paragraphe("beta")
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{p1}\n\n{p2}\n")
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=p1))
        self.depot.ecrit(".claude/skills/a/detail.md", p2 + "\n")
        s = self.lance("ancien.md")
        self.assertEqual((s.code, s.texte), (0, ""))
        self.assertIn("0 paragraphes de ancien.md sans équivalent", s.erreur)

    def test_un_paragraphe_perdu_est_liste_et_le_code_de_sortie_est_un(self):
        p1, p2 = paragraphe("alpha"), paragraphe("beta")
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{p1}\n\n{p2}\n")
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=p1))
        s = self.lance("ancien.md")
        self.assertEqual(s.code, 1)
        self.assertEqual(s.texte, f"- {p2[:120]}\n")
        self.assertIn("1 paragraphes de ancien.md sans équivalent", s.erreur)

    def test_la_ligne_listee_est_coupee_a_cent_vingt_caracteres(self):
        long = "beta " * 60
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{long.strip()}\n")
        s = self.lance("ancien.md")
        self.assertEqual(s.texte, f"- {long.strip()[:120]}\n")

    def test_un_paragraphe_retrouve_dans_claude_md_ou_claude_local_md_est_garde(self):
        p1, p2 = paragraphe("alpha"), paragraphe("beta")
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{p1}\n\n{p2}\n")
        self.depot.ecrit("CLAUDE.md", p1 + "\n")
        self.depot.ecrit("CLAUDE.local.md", p2 + "\n")
        self.assertEqual(self.lance("ancien.md").code, 0)

    def test_un_paragraphe_retrouve_dans_un_sous_dossier_du_harnais_est_garde(self):
        p = paragraphe("alpha")
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{p}\n")
        self.depot.ecrit(".claude/rules/sous/dossier/r.md", p + "\n")
        self.assertEqual(self.lance("ancien.md").code, 0)

    def test_un_paragraphe_a_peine_retouche_apres_ses_quarante_premiers_caracteres_est_tenu_pour_garde(self):
        debut = "Le paragraphe garde son début, et change ensuite"
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{debut} de fond en comble, mot pour mot.\n")
        self.depot.ecrit("CLAUDE.md", f"{debut} un peu, par endroits seulement.\n")
        self.assertEqual(self.lance("ancien.md").code, 0)

    def test_un_paragraphe_dont_le_debut_change_est_tenu_pour_perdu(self):
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}Le paragraphe garde son début, et change ensuite de fond en comble.\n")
        self.depot.ecrit("CLAUDE.md", "Un autre début, et la suite est la même : change ensuite de fond en comble.\n")
        self.assertEqual(self.lance("ancien.md").code, 1)

    def test_le_frontmatter_de_l_ancien_fichier_n_est_pas_lu(self):
        p = paragraphe("alpha")
        self.depot.ecrit("ancien.md", f"---\nname: a\ndescription: {p}\n---\ncorps\n")
        self.assertEqual(self.lance("ancien.md").code, 0)

    def test_l_ancien_fichier_se_lit_aussi_dans_un_commit_par_rev_deux_points_chemin(self):
        p1, p2 = paragraphe("alpha"), paragraphe("beta")
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=f"{p1}\n\n{p2}"))
        self.depot.commit()
        self.depot.ecrit(".claude/skills/a/SKILL.md", skill(corps=p1))
        s = self.lance("HEAD:.claude/skills/a/SKILL.md")
        self.assertEqual(s.code, 1)
        self.assertIn(f"- {p2[:120]}", s.texte)

    def test_un_chemin_qui_existe_et_porte_des_deux_points_se_lit_comme_un_chemin(self):
        p = paragraphe("alpha")
        self.depot.ecrit("rev:fichier.md", f"{self.ANCIEN}{p}\n")
        s = self.lance("rev:fichier.md")
        self.assertEqual(s.code, 1)
        self.assertNotIn("Traceback", s.erreur)
        self.assertEqual(s.texte, f"- {p[:120]}\n")

    def test_l_arbre_se_donne_par_option(self):
        p = paragraphe("alpha")
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{p}\n")
        self.depot.ecrit("ailleurs/CLAUDE.md", p + "\n")
        self.assertEqual(self.lance("ancien.md").code, 1)
        self.assertEqual(self.lance("ancien.md", "--arbre", "ailleurs").code, 0)

    def test_un_fichier_du_harnais_qui_n_est_pas_du_markdown_n_est_pas_lu(self):
        p = paragraphe("alpha")
        self.depot.ecrit("ancien.md", f"{self.ANCIEN}{p}\n")
        self.depot.ecrit(".claude/skills/a/notes.txt", p + "\n")
        self.assertEqual(self.lance("ancien.md").code, 1)


if __name__ == "__main__":
    unittest.main()
