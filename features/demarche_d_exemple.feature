# language: fr
@javascript
Fonctionnalité: Fournir son diplôme sur le formulaire de la démarche d'exemple

  La démarche d'exemple de la démonstration publique est le portail d'une DREETS fictive, où un diplômé d'un autre pays de l'Union demande la reconnaissance de ses qualifications. Pour son diplôme, le visiteur choisit de déposer un fichier ou de le faire récupérer par OOTS, sur la carte de demande que le portail pose comme n'importe quel fournisseur de service.

  Ces scénarios demandent un navigateur sans tête, et rien de plus : les annuaires et le contrat sont doublés.

  Contexte:
    Étant donné le faux FranceConnect+ déclaré par la France
    Et un visiteur identifié sur la démarche d'exemple

  Scénario: le visiteur passe du dépôt à la récupération, puis revient au dépôt
    Quand le visiteur choisit "Je dépose mon diplôme"
    Alors le formulaire affiche le champ du diplôme et aucune carte de demande
    Quand le visiteur choisit "Je le récupère auprès d'un pays de l'Union européenne"
    Alors le formulaire pose la carte de demande, sans le champ du diplôme
    Quand le visiteur choisit "Je dépose mon diplôme"
    Alors le formulaire affiche le champ du diplôme et aucune carte de demande

  Scénario: le visiteur dépose son diplôme, dont seul le nom est envoyé
    Quand le visiteur remplit sa profession et son adresse
    Et que le visiteur choisit "Je dépose mon diplôme"
    Et que le visiteur joint le fichier "diplome-infirmier.pdf" comme diplôme
    Et que le visiteur dépose le dossier
    Alors la page du dossier déposé affiche "diplome-infirmier.pdf"

  Scénario: au retour de l'espace de prévisualisation, le visiteur retrouve sa profession et son adresse
    Quand le visiteur remplit sa profession et son adresse
    Et que le visiteur revient de l'espace de prévisualisation sur le formulaire
    Alors le formulaire a toujours sa profession et son adresse
    Et la récupération par OOTS est choisie
    Et la page s'ouvre sur la carte de demande

  Scénario: refusé faute de diplôme récupéré, le visiteur retrouve sa saisie au retour de l'espace de prévisualisation
    Quand le visiteur remplit sa profession et son adresse
    Et que le visiteur choisit "Je le récupère auprès d'un pays de l'Union européenne"
    Et que le visiteur dépose le dossier
    Alors le formulaire dit que le diplôme n'a pas encore été récupéré
    Quand le visiteur revient de l'espace de prévisualisation sur le formulaire
    Alors le formulaire a toujours sa profession et son adresse
