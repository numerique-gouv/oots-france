# language: fr
@javascript
Fonctionnalité: Fournir son diplôme sur le formulaire du portail belge simulé

  Le portail belge simulé de la démonstration publique est la seconde démarche d'exemple : un diplômé français y demande la reconnaissance de ses qualifications en Belgique. Son formulaire est celui de la démarche d'exemple, avec ses propres professions. Ce que le visiteur a saisi sur un portail ne réapparaît pas sur l'autre.

  Ces scénarios demandent un navigateur sans tête, et rien de plus : les annuaires et le contrat sont doublés.

  Contexte:
    Étant donné le faux FranceConnect+ déclaré par la France
    Et un visiteur identifié sur le portail belge simulé

  Scénario: au retour de l'espace de prévisualisation, le visiteur retrouve sa profession et son adresse
    Quand le visiteur remplit sa profession et son adresse
    Et que le visiteur revient de l'espace de prévisualisation sur le formulaire
    Alors le formulaire a toujours sa profession et son adresse
    Et la récupération par OOTS est choisie
    Et la page s'ouvre sur la carte de demande

  Scénario: la saisie faite sur le portail belge simulé est gardée à part de celle de la démarche d'exemple
    Quand le visiteur remplit sa profession et son adresse
    Alors l'onglet garde la saisie pour ce portail seul

  Scénario: à l'arrivée sur le formulaire, la page s'ouvre en haut
    Alors la page s'ouvre en haut du formulaire
