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

  Scénario: une exigence cochée reste affichée quoi que l'administrateur cherche, et le décompte le dit
    Quand l'administrateur ouvre le formulaire d'une démarche française
    Alors le décompte des exigences affiche "53 exigences"
    Quand il coche l'exigence "Proof of birth"
    Et il cherche "enrolment tertiary"
    Alors seules les exigences "Proof of birth" et "Proof of enrolment in academic tertiary education" restent affichées
    Et le décompte des exigences affiche "2 exigences sur 53"
    Et l'étiquette de l'exigence "Proof of birth" s'affiche sous le filtre
    Quand il vide le filtre des exigences
    Alors le décompte des exigences affiche "53 exigences"

  Scénario: la croix de l'étiquette d'une exigence la décoche
    Quand l'administrateur ouvre le formulaire d'une démarche française
    Et il coche l'exigence "Proof of birth"
    Et il retire l'étiquette de l'exigence "Proof of birth"
    Alors l'exigence "Proof of birth" n'est plus cochée, et son étiquette ne s'affiche plus

  Scénario: un mot de l'intitulé trouve le code de la démarche, et Entrée le choisit sans envoyer le formulaire
    Étant donné la liste des démarches publiée avec les TDD
    Quand l'administrateur ouvre le formulaire de la démarche d'essai déjà publiée
    Et il tape "naiss" dans le code de la démarche
    Alors seul le code "R1" est proposé
    Quand il appuie sur Entrée dans le code de la démarche
    Alors le code de la démarche affiche "R1 — Demander une attestation d’enregistrement d’une naissance"
    Et le formulaire de la démarche d'essai n'est pas envoyé

  Scénario: chaque mot tapé restreint les codes proposés
    Étant donné la liste des démarches publiée avec les TDD
    Quand l'administrateur ouvre le formulaire d'une démarche française
    Et il tape "PERMIS conduire" dans le code de la démarche
    Alors seul le code "V5" est proposé
    Quand il tape "passeport" dans le code de la démarche
    Alors aucun code n'est proposé, et la liste affiche "Aucune démarche ne correspond à cette recherche."

  Scénario: choisir un code reprend ses intitulés de la liste des démarches, sans écraser un intitulé saisi
    Étant donné la liste des démarches publiée avec les TDD
    Quand l'administrateur ouvre le formulaire d'une démarche française
    Et il choisit le code "AM1"
    Alors le code de la démarche affiche "AM1 — Reconnaissance de qualifications professionnelles, y compris l’enseignement et la formation professionnels"
    Et l'intitulé anglais affiche "Recognition of professional qualifications, including vocational education and training", repris pour "AM1"
    Et l'intitulé français affiche "Reconnaissance de qualifications professionnelles, y compris l’enseignement et la formation professionnels", repris pour "AM1"
    Quand il saisit l'intitulé anglais "Professional qualifications"
    Alors l'intitulé anglais n'affiche plus d'indice
    Quand il choisit le code "R1"
    Alors l'intitulé anglais affiche "Professional qualifications"
    Et l'intitulé français affiche "Demander une attestation d’enregistrement d’une naissance", repris pour "R1"
    Quand il choisit le code "00"
    Alors l'intitulé anglais affiche "Professional qualifications"
    Et l'intitulé français est vide

  Scénario: la modification d'une démarche montre ses exigences en étiquettes, et un autre code remplace l'intitulé repris de la liste
    Étant donné la liste des démarches publiée avec les TDD
    Quand l'administrateur ouvre la modification de la démarche "T1" déjà publiée
    Alors l'étiquette de l'exigence "Proof of enrolment in academic tertiary education" s'affiche sous le filtre
    Quand il choisit le code "R1"
    Alors l'intitulé anglais affiche "Requesting proof of registration of birth", repris pour "R1"
    Et l'intitulé français affiche "Demander une attestation d’enregistrement d’une naissance", repris pour "R1"

  Scénario: vider le champ du code ne laisse aucun code choisi, ni les intitulés qu'il avait repris
    Étant donné la liste des démarches publiée avec les TDD
    Quand l'administrateur ouvre le formulaire d'une démarche française
    Et il choisit le code "AM1"
    Et il vide le code de la démarche
    Alors aucun code de démarche n'est choisi
    Et l'intitulé anglais est vide
    Et l'intitulé français est vide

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
