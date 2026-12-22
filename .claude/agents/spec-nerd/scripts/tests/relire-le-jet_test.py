#!/usr/bin/env python3
"""Essais de relire-le-jet.py : ce que chacune de ses six sections relève d'un jet de ticket, et ce qu'elle laisse passer.

Le script lit le jet, l'arbre .schematron, les fichiers cités, git et .claude/rules/textes.md depuis la racine du dépôt :
chaque essai monte donc un petit dépôt git dans un répertoire temporaire, avec ce que le cas lit, et y joue le script en
sous-processus, comme le font ses appelants. Le nom du fichier porte un tiret, il n'est jamais importé.

    python3 -B relire-le-jet_test.py
"""
import os
import re
import subprocess
import sys
import tempfile
import unittest

SCRIPT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "relire-le-jet.py")
ENV_GIT = {
    "GIT_CONFIG_GLOBAL": os.devnull,
    "GIT_CONFIG_NOSYSTEM": "1",
    "GIT_AUTHOR_NAME": "essai",
    "GIT_AUTHOR_EMAIL": "essai@example.org",
    "GIT_COMMITTER_NAME": "essai",
    "GIT_COMMITTER_EMAIL": "essai@example.org",
}

TEXTES = """# Textes

- **A rare verb where a common one exists**: *engendrer*, *sceller*, *remettre*, *retirer*, and *porter* for what a message contains.
- **A sentence turned around for effect** — « c'est elle qui… », « c'est tout ce que… », « qui que ce soit » — where the plain order says it.
- **Another rule** about *engendrer* that is not read.
"""

JET = """# US - Demander une preuve
| **Chapitre** | 4.9 |
| **Acteur** | Usager |
| **Priorité** | Haute |
| **Description** | En tant qu'**usager**, je dois **voir** afin que **je sache** |

## Contexte

Du contexte.

## Règles de gestion

| ID | Règle |
| --- | --- |
| RG1 | Première |
| RG2 | Seconde |

## Critères d'acceptance

| ID | Scénario | RG |
| --- | --- | --- |
| CA1 | **Étant donné** a **Lorsque** b **Alors** c | RG1 |
| CA2 | **Étant donné** a **Lorsque** b **Alors** c | RG2 |

## Hors périmètre

Rien.

## Vérification

À faire.
"""


class Sortie:
    def __init__(self, r):
        self.code, self.texte, self.erreur = r.returncode, r.stdout, r.stderr

    def section(self, nom):
        """Les puces d'une section, ou le texte de remplacement quand elle n'en a pas."""
        for morceau in ("\n" + self.texte).split("\n== ")[1:]:
            titre, _, corps = morceau.partition(" ==\n")
            if titre.startswith(nom):
                return [l[2:] for l in corps.splitlines() if l.startswith("- ")] or corps.strip().splitlines()
        raise AssertionError(f"pas de section {nom} dans :\n{self.texte}")


class Essai(unittest.TestCase):
    def setUp(self):
        self.dossier = tempfile.TemporaryDirectory()
        self.addCleanup(self.dossier.cleanup)
        self.racine = self.dossier.name
        self.git("init", "-q")
        self.ecrit(".claude/rules/textes.md", TEXTES)

    def ecrit(self, chemin, contenu):
        complet = os.path.join(self.racine, chemin)
        os.makedirs(os.path.dirname(complet), exist_ok=True)
        with open(complet, "w", encoding="utf-8") as f:
            f.write(contenu)

    def git(self, *args):
        env = dict(os.environ, **ENV_GIT)
        return subprocess.run(["git", "-c", "commit.gpgsign=false", *args], cwd=self.racine, env=env,
                              capture_output=True, text=True, check=True).stdout.strip()

    def commit(self, message="essai"):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", message)
        return self.git("rev-parse", "--short=7", "HEAD")

    def joue(self, jet, *options, nom="jet.md", depuis=""):
        self.ecrit(nom, jet)
        chemin = nom if not depuis else os.path.join(self.racine, nom)
        r = subprocess.run([sys.executable, "-B", SCRIPT, chemin, *options], cwd=os.path.join(self.racine, depuis), capture_output=True, text=True, timeout=30)
        return Sortie(r)

    def forme(self, jet):
        return self.joue(jet).section("FORME")

    def langue(self, texte):
        return self.joue(texte).section("LANGUE")

    def langue_seule(self, texte):
        s = self.joue(texte, "--langue")
        self.assertEqual(s.code, 0)
        return s.texte.splitlines()


class Forme(Essai):
    RIEN = ["rien : le jet a la forme du gabarit"]

    def test_un_jet_conforme_au_gabarit_ne_releve_rien(self):
        self.assertEqual(self.forme(JET), self.RIEN)

    def test_le_script_rend_toujours_zero(self):
        s = self.joue("n'importe quoi\n")
        self.assertEqual(s.code, 0)
        self.assertEqual([t[:2] for t in re.findall(r"^== (\w+)", s.texte, re.M)], ["FO", "RÈ", "DÉ", "VO", "BA", "LA"])

    def test_un_titre_qui_ne_commence_pas_par_us_est_releve(self):
        self.assertEqual(self.forme(JET.replace("# US - Demander", "# Demander")), ["le titre ne commence pas par `US - ` : « # Demander une preuve »"])

    def test_le_prefixe_human_et_l_absence_de_diese_sont_admis(self):
        self.assertEqual(self.forme(JET.replace("# US - ", "[Human] US - ")), self.RIEN)
        self.assertEqual(self.forme(JET.replace("# US - ", "US - ")), self.RIEN)

    def test_chaque_ligne_d_en_tete_absente_est_relevee(self):
        for label, ligne in (("Chapitre", "| **Chapitre** | 4.9 |\n"), ("Acteur", "| **Acteur** | Usager |\n"), ("Priorité", "| **Priorité** | Haute |\n")):
            self.assertEqual(self.forme(JET.replace(ligne, "")), [f"l'en-tête n'a pas de ligne `{label}`"])
        sans_description = [l for l in JET.splitlines(True) if "**Description**" not in l]
        self.assertEqual(self.forme("".join(sans_description))[0], "l'en-tête n'a pas de ligne `Description`")

    def test_une_description_sans_ses_trois_segments_en_gras_est_relevee(self):
        jet = JET.replace("afin que **je sache**", "afin que je sache")
        self.assertEqual(self.forme(jet), ["la description n'a pas ses trois segments en gras, *En tant que / je dois / afin que*, dans cet ordre"])

    def test_chacun_des_trois_segments_doit_etre_en_gras(self):
        for gras, nu in (("**usager**", "usager"), ("**voir**", "voir"), ("**je sache**", "je sache")):
            constats = self.forme(JET.replace(gras, nu, 1))
            self.assertEqual(len(constats), 1, gras)
            self.assertIn("la description n'a pas ses trois segments en gras", constats[0])

    def test_des_segments_dans_le_desordre_sont_relevés(self):
        jet = JET.replace("En tant qu'**usager**, je dois **voir** afin que **je sache**", "Je dois **voir** en tant qu'**usager** afin que **je sache**")
        self.assertEqual(len(self.forme(jet)), 1)

    def test_une_section_du_gabarit_qui_manque_est_relevee_mais_le_contexte_est_facultatif(self):
        sans_contexte = JET.replace("## Contexte\n\nDu contexte.\n\n", "")
        self.assertEqual(self.forme(sans_contexte), self.RIEN)
        sans_verification = JET.replace("## Vérification\n\nÀ faire.\n", "")
        self.assertEqual(self.forme(sans_verification), ["la section `## Vérification` manque"])

    def test_chaque_section_obligatoire_qui_manque_est_relevee(self):
        for titre in ("Règles de gestion", "Critères d'acceptance", "Hors périmètre"):
            constats = self.forme(re.sub(rf"## {titre}\n.*?(?=\n## |\Z)", "", JET, flags=re.S))
            self.assertIn(f"la section `## {titre}` manque", constats)

    def test_une_section_vide_est_relevee(self):
        self.assertEqual(self.forme(JET.replace("Rien.", "")), ["la section `## Hors périmètre` est vide"])

    def test_une_section_qui_n_est_pas_au_gabarit_est_relevee(self):
        self.assertEqual(self.forme(JET + "\n## Notes\n\nquelque chose\n"), ["la section `## Notes` n'est pas dans le gabarit"])

    def test_des_sections_dans_le_desordre_sont_relevees(self):
        jet = JET.replace("## Hors périmètre\n\nRien.\n\n## Vérification\n\nÀ faire.\n", "## Vérification\n\nÀ faire.\n\n## Hors périmètre\n\nRien.\n")
        self.assertEqual(len(self.forme(jet)), 1)
        self.assertIn("pas dans l'ordre du gabarit", self.forme(jet)[0])

    def test_un_trou_dans_la_numerotation_des_regles_est_releve(self):
        jet = JET.replace("| RG2 | Seconde |", "| RG3 | Seconde |").replace("| RG2 |", "| RG3 |")
        self.assertEqual(self.forme(jet), ["la numérotation des RG a un trou ou un désordre : [1, 3]"])

    def test_un_desordre_dans_la_numerotation_des_criteres_est_releve(self):
        jet = JET.replace("| CA1 |", "| CA9 |").replace("| CA2 |", "| CA1 |")
        self.assertIn("la numérotation des CA a un trou ou un désordre : [9, 1]", self.forme(jet))

    def test_un_critere_qui_ne_nomme_aucune_regle_est_releve(self):
        jet = JET.replace("**Alors** c | RG2 |", "**Alors** c | |")
        constats = self.forme(jet)
        self.assertIn("CA2 ne nomme aucune RG dans sa dernière colonne", constats)
        self.assertIn("RG2 n'est prouvée par aucun CA", constats)

    def test_une_regle_citee_dans_le_scenario_ne_prouve_rien_seule_la_derniere_colonne_compte(self):
        jet = JET.replace("**Alors** c | RG2 |", "**Alors** c RG2 | |")
        constats = self.forme(jet)
        self.assertIn("CA2 ne nomme aucune RG dans sa dernière colonne", constats)

    def test_un_critere_qui_nomme_une_regle_inconnue_est_releve(self):
        jet = JET.replace("**Alors** c | RG2 |", "**Alors** c | RG2, RG7 |")
        self.assertEqual(self.forme(jet), ["CA2 nomme RG7, qui n'existe pas"])

    def test_un_critere_peut_prouver_plusieurs_regles(self):
        jet = JET.replace("**Alors** c | RG1 |", "**Alors** c | RG1, RG2 |")
        self.assertEqual(self.forme(jet), self.RIEN)

    def test_un_critere_sans_ses_trois_temps_en_gras_est_releve(self):
        jet = JET.replace("**Lorsque** b ", "Lorsque b ", 1)
        self.assertEqual(self.forme(jet), ["CA1 n'a pas ses trois temps en gras, *Étant donné / Lorsque / Alors*"])

    def test_les_trois_temps_se_lisent_avec_ou_sans_majuscule(self):
        self.assertEqual(self.forme(JET.replace("**Lorsque**", "**lorsque**").replace("**Alors**", "**alors**")), self.RIEN)

    def test_une_regle_que_aucun_critere_ne_prouve_est_relevee(self):
        jet = JET.replace("| RG2 | Seconde |\n", "| RG2 | Seconde |\n| RG3 | Troisième |\n")
        self.assertEqual(self.forme(jet), ["RG3 n'est prouvée par aucun CA"])

    def test_les_regles_non_prouvees_se_listent_dans_l_ordre_numerique(self):
        regles = "".join(f"| RG{i} | r |\n" for i in range(3, 12))
        jet = JET.replace("| RG2 | Seconde |\n", "| RG2 | Seconde |\n" + regles)
        constats = self.forme(jet)
        self.assertEqual(constats[:3], ["RG3 n'est prouvée par aucun CA", "RG4 n'est prouvée par aucun CA", "RG5 n'est prouvée par aucun CA"])
        self.assertEqual(constats[-1], "RG11 n'est prouvée par aucun CA")

    def test_un_ticket_cite_nu_est_releve_un_ticket_cite_en_lien_ne_l_est_pas(self):
        lie = "[OOTS-12](https://linear.app/pole-api/issue/OOTS-12)"
        self.assertEqual(self.forme(JET.replace("Du contexte.", f"Voir {lie}.")), self.RIEN)
        constats = self.forme(JET.replace("Du contexte.", f"Voir {lie} et OOTS-13, puis OOTS-13."))
        self.assertEqual(len(constats), 1)
        self.assertIn("OOTS-13 est cité nu quelque part", constats[0])

    def test_une_url_nue_dans_la_prose_est_relevee(self):
        constats = self.forme(JET.replace("Du contexte.", "Voir https://example.org/page pour le détail."))
        self.assertEqual(constats, ["URL nue dans la prose : https://example.org/page"])

    def test_une_url_en_lien_entre_chevrons_en_code_ou_dans_un_bloc_n_est_pas_nue(self):
        for contexte in ("[page](https://example.org/a)", "<https://example.org/b>", "`https://example.org/c`",
                         "```\nhttps://example.org/d\n```"):
            self.assertEqual(self.forme(JET.replace("Du contexte.", contexte)), self.RIEN, contexte)

    def test_les_urls_nues_relevees_se_bornent_a_dix(self):
        urls = " ".join(f"https://example.org/{i:02d}" for i in range(15))
        constats = self.forme(JET.replace("Du contexte.", urls))
        self.assertEqual(len(constats), 10)


class Regles(Essai):
    SCH = """<sch:pattern>
<sch:rule context="rs:Request">
  <sch:assert id="R-EDM-REQ-C001" role="fatal" test="count(a) = 1">un</sch:assert>
  <sch:assert id='R-EDM-REQ-S052' role='warning' test="b">deux</sch:assert>
</sch:rule>
<sch:rule context="rs:Response">
  <sch:assert id="R-EDM-ERR-C010" role="fatal" test="c or d">trois</sch:assert>
  <sch:assert role="fatal" test="sans identifiant">quatre</sch:assert>
</sch:rule>
</sch:pattern>
"""

    def schematron(self, version="2.0.1", contenu=None):
        self.ecrit(f".schematron/{version}/sch/regles.sch", contenu or self.SCH)

    def regles(self, texte):
        return self.joue(JET.replace("Du contexte.", texte)).section("RÈGLES")

    def test_une_regle_citee_se_lit_avec_son_role_son_contexte_et_son_test(self):
        self.schematron()
        self.assertEqual(self.regles("Voir R-EDM-REQ-C001."),
                         ["R-EDM-REQ-C001 @ 2.0.1 — fatal — contexte `rs:Request` — test `count(a) = 1`"])

    def test_les_attributs_entre_apostrophes_se_lisent(self):
        self.schematron()
        self.assertEqual(self.regles("Voir R-EDM-REQ-S052."),
                         ["R-EDM-REQ-S052 @ 2.0.1 — warning — contexte `rs:Request` — test `b`"])

    def test_chaque_regle_vient_avec_le_contexte_de_sa_propre_regle_schematron(self):
        self.schematron()
        self.assertIn("contexte `rs:Response`", self.regles("Voir R-EDM-ERR-C010.")[0])

    def test_les_regles_se_rendent_dans_l_ordre_ou_le_jet_les_cite(self):
        self.schematron()
        lignes = self.regles("D'abord R-EDM-REQ-S052 puis R-EDM-ERR-C010 puis R-EDM-REQ-C001.")
        self.assertEqual([l.split(" ")[0] for l in lignes], ["R-EDM-REQ-S052", "R-EDM-ERR-C010", "R-EDM-REQ-C001"])

    def test_une_forme_courte_garde_la_place_de_la_regle_complete_qui_l_a_deja_citee(self):
        self.schematron()
        lignes = self.regles("Voir R-EDM-REQ-C001, R-EDM-REQ-S052, puis `C001`.")
        self.assertEqual([l.split(" ")[0] for l in lignes], ["R-EDM-REQ-C001", "R-EDM-REQ-S052"])

    def test_la_famille_d_une_forme_courte_est_celle_de_la_derniere_citation_complete(self):
        self.schematron()
        lignes = self.regles("R-EDM-REQ-C001, puis R-EDM-ERR-C010, puis encore R-EDM-REQ-C001, puis `S052`.")
        self.assertEqual([l.split(" ")[0] for l in lignes], ["R-EDM-ERR-C010", "R-EDM-REQ-C001", "R-EDM-REQ-S052"])

    def test_l_arbre_schematron_se_trouve_depuis_un_sous_dossier_du_depot(self):
        self.schematron()
        os.makedirs(os.path.join(self.racine, "sous"))
        s = self.joue(JET.replace("Du contexte.", "R-EDM-REQ-C001"), depuis="sous")
        self.assertEqual(s.section("RÈGLES"), ["R-EDM-REQ-C001 @ 2.0.1 — fatal — contexte `rs:Request` — test `count(a) = 1`"])

    def test_une_regle_citee_deux_fois_ne_se_rend_qu_une_fois(self):
        self.schematron()
        self.assertEqual(len(self.regles("R-EDM-REQ-C001 puis encore R-EDM-REQ-C001.")), 1)

    def test_une_regle_qui_est_dans_deux_versions_se_rend_dans_chacune(self):
        self.schematron("1.2.5")
        self.schematron("2.0.1")
        lignes = self.regles("Voir R-EDM-REQ-C001.")
        self.assertEqual([l.split(" — ")[0] for l in lignes], ["R-EDM-REQ-C001 @ 1.2.5", "R-EDM-REQ-C001 @ 2.0.1"])

    def test_une_regle_qui_n_est_nulle_part_est_signalee(self):
        self.schematron()
        self.assertEqual(self.regles("Voir R-EDM-REQ-C999."), ["R-EDM-REQ-C999 n'est dans aucun `.sch` de .schematron/2.0.1/sch"])

    def test_un_assert_sans_identifiant_n_est_la_regle_de_personne(self):
        self.schematron()
        self.assertNotIn("sans identifiant", "\n".join(self.regles("Voir R-EDM-REQ-C001.")))

    def test_sans_arbre_schematron_le_script_dit_comment_le_remplir(self):
        self.assertEqual(self.regles("Voir R-EDM-REQ-C001."),
                         ["R-EDM-REQ-C001 n'est dans aucun `.sch` de .schematron/, absent : `scripts/validate_schematron.sh 2.0.1` le remplit"])

    def test_une_forme_courte_prend_la_famille_de_la_regle_complete_qui_la_precede(self):
        self.schematron()
        lignes = self.regles("Voir R-EDM-ERR-C010, puis `C001` et `S052`.")
        self.assertEqual([l.split(" ")[0] for l in lignes], ["R-EDM-ERR-C010", "R-EDM-ERR-C001", "R-EDM-ERR-S052"])

    def test_une_forme_courte_sans_regle_complete_avant_elle_n_est_pas_lue(self):
        self.schematron()
        self.assertEqual(self.regles("Voir `C001`."), ["aucune règle Schematron citée"])

    def test_une_forme_courte_n_est_lue_qu_entre_apostrophes_inverses(self):
        self.schematron()
        self.assertEqual([l.split(" ")[0] for l in self.regles("Voir R-EDM-REQ-C001 puis C010 et S052.")], ["R-EDM-REQ-C001"])

    def test_un_jet_sans_regle_citee_le_dit(self):
        self.assertEqual(self.regles("Rien de tel."), ["aucune règle Schematron citée"])

    def test_la_ligne_un_deux_cinq_sans_son_sch_dans_le_depot_est_signalee(self):
        self.schematron("2.0.1")
        constats = self.regles("Cette règle vient de la ligne 1.2.5.")
        self.assertEqual(len(constats), 1)
        self.assertIn("le jet cite la ligne 1.2.5, dont le `.sch` n'est pas dans le dépôt", constats[0])

    def test_la_ligne_un_deux_cinq_avec_son_sch_dans_le_depot_n_est_pas_signalee(self):
        self.schematron("1.2.5")
        self.assertEqual(self.regles("Cette règle vient de la ligne 1.2.5."), ["aucune règle Schematron citée"])

    def test_le_test_d_une_regle_est_coupe_a_cent_soixante_caracteres(self):
        self.schematron(contenu=f'<sch:rule context="x"><sch:assert id="R-EDM-REQ-C001" role="fatal" test="{"t" * 200}">m</sch:assert></sch:rule>')
        self.assertTrue(self.regles("R-EDM-REQ-C001")[0].endswith("test `" + "t" * 160 + "`"))


class Depot(Essai):
    def depot(self, texte):
        return self.joue(JET.replace("Du contexte.", texte)).section("DÉPÔT")

    def test_un_chemin_qui_existe_se_rend_comme_a_relire(self):
        self.ecrit("docs/a.md", "une\n")
        self.assertEqual(self.depot("Voir `docs/a.md`."), ["`docs/a.md` existe — ce que le jet en dit se relit dedans"])

    def test_un_chemin_qui_n_existe_pas_est_releve(self):
        self.assertEqual(self.depot("Voir `app/models/absent.rb`."), ["`app/models/absent.rb` n'existe pas dans le dépôt"])

    def test_une_ligne_citee_dans_le_fichier_passe_la_derniere_ligne_aussi(self):
        self.ecrit("docs/a.md", "une\ndeux\ntrois\n")
        self.assertEqual(self.depot("Voir `docs/a.md:3`."), ["`docs/a.md` existe — ce que le jet en dit se relit dedans"])

    def test_une_ligne_au_dela_de_la_fin_du_fichier_est_relevee(self):
        self.ecrit("docs/a.md", "une\ndeux\ntrois\n")
        self.assertEqual(self.depot("Voir `docs/a.md:4`."), ["`docs/a.md:4` : le fichier n'a que 3 lignes"])

    def test_une_plage_de_lignes_se_juge_sur_sa_premiere_ligne(self):
        self.ecrit("docs/a.md", "une\ndeux\ntrois\n")
        self.assertEqual(self.depot("Voir `docs/a.md:2-9`."), ["`docs/a.md` existe — ce que le jet en dit se relit dedans"])

    def test_une_ligne_citee_sur_un_dossier_ne_se_verifie_pas(self):
        self.ecrit("docs/sous/a.md", "x\n")
        self.assertEqual(self.depot("Voir `docs/sous:500`."), ["`docs/sous` existe — ce que le jet en dit se relit dedans"])

    def test_un_lien_github_vers_un_fichier_du_depot_se_lit_comme_un_chemin(self):
        self.ecrit("docs/a.md", "x\n")
        lien = "https://github.com/numerique-gouv/oots-france/blob/main/docs/a.md"
        self.assertEqual(self.depot(f"Voir [a]({lien})."), ["`docs/a.md` existe — ce que le jet en dit se relit dedans"])
        self.assertEqual(self.depot("Voir [b](https://github.com/numerique-gouv/oots-france/blob/main/docs/b.md)."),
                         ["`docs/b.md` n'existe pas dans le dépôt"])

    def test_seuls_les_chemins_du_depot_en_code_sont_lus(self):
        self.assertEqual(self.depot("Voir `autre/chemin.md`, docs/nu.md et `https://x.org/docs/a.md`."), ["aucun chemin du dépôt cité"])

    def test_chaque_dossier_de_premier_niveau_du_depot_est_reconnu(self):
        racines = ["app", "config", "db", "docs", "features", "lib", "scripts", "spec", ".schematron", ".claude"]
        texte = " ".join(f"`{r}/absent`" for r in racines)
        self.assertEqual(len(self.depot(texte)), len(racines))

    def test_les_chemins_se_rendent_tries(self):
        self.ecrit("docs/b.md", "x\n")
        self.ecrit("docs/a.md", "x\n")
        self.assertEqual([l.split("`")[1] for l in self.depot("`docs/b.md` puis `docs/a.md`")], ["docs/a.md", "docs/b.md"])


class Voisins(Essai):
    def voisins(self, texte):
        return self.joue(JET.replace("Du contexte.", texte)).section("VOISINS")

    def test_chaque_ticket_cite_se_rend_une_fois_dans_l_ordre_numerique(self):
        self.assertEqual(self.voisins("OOTS-100, OOTS-9, OOTS-100 et [OOTS-12](https://linear.app/pole-api/issue/OOTS-12)."),
                         ["OOTS-9", "OOTS-12", "OOTS-100"])

    def test_sans_ticket_cite_le_script_le_dit(self):
        self.assertEqual(self.voisins("Rien."), ["aucun ticket cité"])


class Base(Essai):
    def depart(self):
        """Trois commits : la base, un qui touche docs/a.md, un qui touche un autre fichier. Rend la base."""
        self.ecrit("docs/a.md", "a\n")
        base = self.commit("base")
        self.ecrit("docs/a.md", "a2\n")
        self.commit("touche a")
        self.ecrit("docs/b.md", "b\n")
        self.commit("touche b")
        return base

    def base(self, jet, *options):
        return self.joue(jet, *options).section("BASE")

    def avec_base(self, base, citation="Voir `docs/a.md`."):
        return JET.replace("Du contexte.", f"Spécifié contre `main` à `{base}`. {citation}")

    def test_sans_base_le_script_dit_que_rien_ne_dira_ce_qui_a_bouge(self):
        self.assertEqual(len(self.base(JET)), 1)
        self.assertIn("aucune base : le jet ne porte pas « Spécifié contre `main` à `<commit>` »", self.base(JET)[0])

    def test_une_base_inconnue_du_depot_est_signalee(self):
        self.depart()
        self.assertEqual(self.base(self.avec_base("abcdef0")), ["la base `abcdef0` n'est pas un commit connu du dépôt"])

    def test_la_base_se_compte_en_commits_et_se_filtre_sur_les_chemins_cites(self):
        base = self.depart()
        lignes = self.base(self.avec_base(base))
        self.assertEqual(lignes[0], f"2 commit(s) sur `main` depuis `{base}`")
        self.assertRegex(lignes[1], r"^sur les chemins cités : [0-9a-f]{7,} touche a$")

    def test_aucun_commit_sur_les_chemins_cites_se_dit_rien(self):
        base = self.depart()
        self.ecrit("docs/c.md", "c\n")
        lignes = self.base(self.avec_base(base, "Voir `docs/c.md`."))
        self.assertEqual(lignes[1], "sur les chemins cités : rien")

    def test_plusieurs_commits_sur_les_chemins_cites_se_separent_par_des_points_virgules(self):
        base = self.depart()
        lignes = self.base(self.avec_base(base, "Voir `docs/a.md` et `docs/b.md`."))
        self.assertRegex(lignes[1], r"^sur les chemins cités : [0-9a-f]+ touche b ; [0-9a-f]+ touche a$")

    def test_une_base_qui_est_la_tete_n_a_rien_a_filtrer(self):
        self.depart()
        tete = self.git("rev-parse", "--short=7", "HEAD")
        self.assertEqual(self.base(self.avec_base(tete)), [f"0 commit(s) sur `main` depuis `{tete}`"])

    def test_sans_chemin_cite_seul_le_compte_est_rendu(self):
        base = self.depart()
        self.assertEqual(self.base(self.avec_base(base, "Rien de cité.")), [f"2 commit(s) sur `main` depuis `{base}`"])

    def test_l_option_base_l_emporte_sur_le_jet(self):
        base = self.depart()
        lignes = self.base(self.avec_base("abcdef0"), "--base", base)
        self.assertEqual(lignes[0], f"2 commit(s) sur `main` depuis `{base}`")

    def test_la_base_se_lit_avec_ou_sans_apostrophes_inverses(self):
        base = self.depart()
        jet = JET.replace("Du contexte.", f"Spécifié contre `main` à {base}.")
        self.assertEqual(self.base(jet)[0], f"2 commit(s) sur `main` depuis `{base}`")


class Langue(Essai):
    def test_un_texte_sans_tic_ne_releve_rien(self):
        self.assertEqual(self.langue("Le service affiche la liste des démarches."), ["rien de relevé"])

    def test_un_verbe_rare_est_releve_avec_sa_ligne(self):
        self.assertEqual(self.langue_seule("Une phrase.\nEngendrez votre clé ici.\n"),
                         ["jet.md: ligne 2 : « Engendrez » — Engendrez votre clé ici."])

    def test_chaque_verbe_rare_se_releve_dans_plusieurs_formes(self):
        formes = ["engendre", "engendrent", "engendré", "engendrait", "engendrant", "scelle", "scellent", "scellons", "remettez", "remettent",
                  "remets", "retire", "retirez", "retirés", "porte", "portait", "portez"]
        for forme in formes:
            self.assertEqual(len(self.langue_seule(f"On {forme} la clé.\n")), 1, forme)

    def test_un_verbe_commun_voisin_n_est_pas_releve(self):
        for phrase in ("On crée la clé.", "On transporte la clé.", "On supporte la clé.", "On retiendra la clé.", "On sceau la clé.",
                       "On reporte la clé."):
            self.assertEqual(self.langue_seule(phrase + "\n"), [], phrase)

    def test_porter_sur_au_sens_de_traiter_de_n_est_pas_releve(self):
        self.assertEqual(self.langue_seule("Le ticket porte sur la clé.\n"), [])
        self.assertEqual(self.langue_seule("Le ticket porte que sur la clé.\n"), [])
        self.assertEqual(len(self.langue_seule("Le ticket porte la clé.\n")), 1)

    def test_l_exception_de_porter_sur_ne_couvre_pas_un_mot_qui_commence_par_sur(self):
        self.assertEqual(len(self.langue_seule("Le ticket porte surtout la clé.\n")), 1)

    def test_l_exception_de_porter_sur_ne_couvre_pas_les_autres_verbes(self):
        self.assertEqual(len(self.langue_seule("On engendre sur la clé.\n")), 1)

    def test_les_tournures_renversees_de_textes_md_sont_relevees(self):
        for phrase in ("C'est elle qui décide.", "C'est tout ce que je sais.", "On le sait, qui que ce soit."):
            self.assertEqual(len(self.langue_seule(phrase + "\n")), 1, phrase)

    def test_une_regle_de_textes_md_qui_n_est_ni_la_premiere_ni_la_troisieme_n_est_lue(self):
        self.ecrit(".claude/rules/textes.md", TEXTES.replace("*engendrer*, ", ""))
        self.assertEqual(self.langue_seule("Engendrez la clé.\n"), [])

    def test_sans_textes_md_seules_les_tournures_se_relevent(self):
        os.remove(os.path.join(self.racine, ".claude/rules/textes.md"))
        self.assertEqual(self.langue_seule("Engendrez la clé.\n"), [])
        self.assertEqual(len(self.langue_seule("Honnêtement, on fait ça.\n")), 1)

    def test_l_antithese_deux_points_il_est_relevee(self):
        sortie = self.langue_seule("Le script ne juge pas : il montre ce qu'il trouve.\n")
        self.assertEqual(len(sortie), 1)
        self.assertIn("tournure (antithèse) « ne juge pas : il »", sortie[0])

    def test_l_antithese_deux_points_se_releve_avec_plus_jamais_et_deux_mots_apres_ne(self):
        for phrase in ("Il ne dit plus rien : il agit.", "Il ne ment jamais : il montre.", "Il ne se fait pas : il se dit.",
                       "Il ne dit pas : elle dit.", "Ils ne disent pas : ils font.", "Il ne dit pas : on voit.",
                       "Il ne dit pas : c'est fait.", "Il ne dit pas : ce sont des faits."):
            self.assertEqual(len(self.langue_seule(phrase + "\n")), 1, phrase)

    def test_l_antithese_n_est_pas_x_c_est_y_se_releve_aussi_avec_ne_sont_pas_et_mais(self):
        for phrase in ("Ce ne sont pas des règles, ce sont des repères.", "Ce n'est pas un jugement, mais une aide.",
                       "Ce n'est pas un jugement, c'est une aide.", "Ce ne sont pas des règles, c'est tout.", "Ce ne sont pas des règles, mais des repères."):
            self.assertEqual(len(self.langue_seule(phrase + "\n")), 1, phrase)

    def test_l_antithese_ce_que_se_lit_aussi_avec_une_apostrophe(self):
        self.assertEqual(len(self.langue_seule("Ce qu'il ne fait pas, c'est décider.\n")), 1)

    def test_l_antithese_n_est_pas_x_c_est_y_est_relevee(self):
        sortie = self.langue_seule("Ce n'est pas un jugement, c'est une aide.\n")
        self.assertEqual(len(sortie), 1)
        self.assertIn("tournure (antithèse)", sortie[0])

    def test_non_pas_est_releve(self):
        self.assertEqual(len(self.langue_seule("On lit non pas le texte mais le code.\n")), 1)

    def test_ce_que_x_ne_fait_pas_c_est_est_releve(self):
        self.assertEqual(len(self.langue_seule("Ce que le script ne fait pas, c'est décider.\n")), 1)

    def test_honnetement_et_pour_etre_franc_sont_releves(self):
        self.assertEqual(len(self.langue_seule("Honnêtement, ça marche.\n")), 1)
        self.assertEqual(len(self.langue_seule("Pour être franc, ça marche.\n")), 1)

    def test_de_qui_et_a_qui_suivis_d_un_verbe_sont_releves(self):
        self.assertEqual(len(self.langue_seule("On sait de qui lance le travail.\n")), 1)
        self.assertEqual(len(self.langue_seule("On sait à qui l'ouvre.\n")), 1)

    def test_de_qui_sans_ce_verbe_n_est_pas_releve(self):
        self.assertEqual(self.langue_seule("On sait de qui il s'agit.\n"), [])

    def test_une_phrase_avec_trois_tirets_est_relevee_deux_tirets_passent(self):
        self.assertEqual(self.langue_seule("Le script — celui d'hier — marche.\n"), [])
        sortie = self.langue_seule("Le script — celui d'hier — marche — enfin.\n")
        self.assertEqual(len(sortie), 1)
        self.assertIn("tournure (tirets)", sortie[0])

    def test_trois_tirets_repartis_sur_deux_phrases_passent(self):
        for fin in (".", "!", "?"):
            self.assertEqual(self.langue_seule(f"Le script — celui d'hier — marche{fin} Il lit — vite.\n"), [], fin)

    def test_l_extrait_d_une_phrase_a_tirets_est_coupe_a_soixante_caracteres(self):
        phrase = "Le script — celui d'hier soir, relu deux fois — marche — enfin, la plupart du temps."
        sortie = self.langue_seule(phrase + "\n")
        self.assertIn(f"tournure (tirets) « {phrase[:60]} »", sortie[0])

    def test_une_phrase_qui_nie_sans_opposer_n_est_pas_relevee(self):
        for phrase in ("Le script ne juge pas, il montre.", "Il ne faut pas oublier le jet.", "Cela n'est pas fini."):
            self.assertEqual(self.langue_seule(phrase + "\n"), [], phrase)

    def test_chaque_ligne_est_numerotee_et_coupee_a_cent_caracteres(self):
        sortie = self.langue_seule("ok\n\n" + "Engendrez " + "x" * 200 + "\n")
        self.assertEqual(len(sortie), 1)
        self.assertTrue(sortie[0].startswith("jet.md: ligne 3 : « Engendrez » — Engendrez xxx"))
        self.assertEqual(len(sortie[0].split(" — ", 1)[1]), 100)

    def test_l_option_langue_ne_rend_que_la_langue_et_rien_pour_un_texte_propre(self):
        s = self.joue("Une phrase simple.\n", "--langue")
        self.assertEqual((s.code, s.texte), (0, ""))

    def test_l_option_langue_marche_sur_un_texte_qui_n_est_pas_un_ticket(self):
        s = self.joue("# Un titre\n\nOn engendre une clé.\n", "--langue", nom="pr.md")
        self.assertEqual(s.texte, "pr.md: ligne 3 : « engendre » — On engendre une clé.\n")

    def test_la_section_langue_du_rapport_complet_rend_les_memes_constats(self):
        constats = self.langue(JET.replace("Du contexte.", "On engendre une clé."))
        self.assertEqual(constats, ["ligne 9 : « engendre » — On engendre une clé."])


if __name__ == "__main__":
    unittest.main()
