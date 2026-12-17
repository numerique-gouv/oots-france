# language: fr
@javascript
Fonctionnalité: Tenir les démarches françaises depuis la console

  Un administrateur ajoute ou modifie une démarche française depuis la
  déclaration française de la console, et choisit les exigences sur lesquelles
  elle repose dans le catalogue de l'Evidence Broker. Le catalogue en compte
  trop pour une simple liste : une recherche le restreint dans le navigateur,
  sans perdre de vue ce qui est déjà coché. Enregistrer une démarche la publie
  aux annuaires, puis la liste la montre publiée ; les annuaires et la
  passerelle sont simulés.

  Contexte:
    Étant donné un Evidence Broker qui publie le catalogue des exigences
    Et un administrateur connecté à l'espace d'administration

  Scénario: la déclaration française mène aux démarches françaises
    Quand l'administrateur ouvre la déclaration française
    Et il suit la tuile "Démarches françaises"
    Alors il voit la liste des démarches françaises

  Scénario: une recherche restreint la liste des démarches françaises
    Quand l'administrateur ouvre la liste des démarches françaises
    Et il cherche "T1"
    Alors seule la démarche "T1" reste affichée, et le décompte le dit

  Scénario: une exigence cochée reste affichée quoi que l'administrateur cherche
    Quand l'administrateur ouvre le formulaire d'une démarche française
    Et il coche l'exigence "Proof of birth"
    Et il cherche "enrolment tertiary"
    Alors seules les exigences "Proof of birth" et "Proof of enrolment in academic tertiary education" restent affichées

  Scénario: Entrée dans la recherche n'enregistre pas la démarche
    Quand l'administrateur ouvre le formulaire de la démarche d'essai déjà publiée
    Et il cherche "enrolment"
    Et il appuie sur Entrée
    Alors le formulaire n'est pas envoyé

  Scénario: une démarche ajoutée est publiée aux annuaires, puis affichée dans la liste
    Étant donné une France qui publie aux annuaires une déclaration complète
    Et une passerelle qui accepte les soumissions
    Quand l'administrateur ouvre la liste des démarches françaises
    Et il clique sur "Ajouter une démarche française"
    Et il choisit le code "00"
    Et il saisit l'intitulé anglais "Procedure added by the scenario"
    Et il cherche "birth"
    Et il coche l'exigence "Proof of birth"
    Et il enregistre la démarche
    Alors il voit la page de la publication, qui affiche son message d'attente et un lien vers la liste des démarches
    Quand les Common Services reçoivent la soumission de la France
    Et ils répondent par un succès
    Alors l'administrateur voit, sans cliquer, la liste des démarches françaises
    Et la page affiche l'alerte "La publication aux annuaires a réussi"
    Et la liste affiche la démarche "00" intitulée "Procedure added by the scenario"
    Et les Common Services n'ont reçu qu'une soumission, partie après la lecture de la déclaration française
