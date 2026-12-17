# language: fr
@javascript
Fonctionnalité: Tenir les démarches françaises depuis la console

  Un administrateur ajoute ou modifie une démarche française depuis la
  déclaration française de la console, et choisit les exigences sur lesquelles
  elle repose dans le catalogue de l'Evidence Broker. Le catalogue en compte
  trop pour une simple liste : une recherche le restreint dans le navigateur,
  sans perdre de vue ce qui est déjà coché.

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
