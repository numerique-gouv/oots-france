# language: fr
@javascript
Fonctionnalité: Consulter les pages des annuaires centraux dans un navigateur

  Deux pages de la console ne sont pas servies d'un bloc : elles arrivent avec
  leur titre et une zone de chargement, puis vont chercher leur liste. Et partout où
  une liste est longue, un champ de recherche la restreint dans le navigateur,
  sans repasser par le serveur. Ce que ces scénarios éprouvent est donc ce que
  le navigateur décide, et aucun d'eux ne prouve quoi que ce soit joué sans lui.

  Ils demandent un navigateur sans tête, et rien de plus : ni passerelle, ni
  annuaire réel. Par quelle commande ils se jouent et comment installer ce
  qu'elle demande est au README ; docs/test_e2e.md les situe parmi les
  configurations de la suite.

  Contexte:
    Étant donné un Evidence Broker qui publie le catalogue des exigences
    Et un utilisateur ProConnect connecté à l'espace d'administration

  Scénario: la liste des exigences arrive après la page, sous une zone de chargement
    Étant donné que le contenu de la page des exigences est retenu
    Quand l'utilisateur ProConnect ouvre la page des exigences
    Alors la zone de chargement annonce "Chargement de toutes les exigences publiées, veuillez patienter."
    Et son indicateur de chargement est affiché
    Quand le contenu est servi
    Alors la page affiche la liste des exigences, son décompte et son champ de recherche
    Et le décompte dit "53 résultats"
    Et la zone de chargement ne s'affiche plus, et annonce "Contenu chargé."

  Scénario: un annuaire injoignable s'affiche à la place de la liste
    Étant donné un Evidence Broker qui ne répond pas
    Quand l'utilisateur ProConnect ouvre la page des exigences
    Alors la page affiche l'alerte "Annuaire injoignable"
    Et la zone de chargement ne s'affiche plus, et annonce "Contenu chargé."
    Et la page n'affiche pas "Le contenu de cette page n'a pas pu être chargé."

  Scénario: une réponse que l'application n'a pas écrite n'est pas injectée
    Étant donné qu'une réponse sans l'en-tête "Deferred-Fragment" est fabriquée devant le navigateur
    Quand l'utilisateur ProConnect ouvre la page des exigences
    Alors la page n'affiche rien de cette réponse
    Et la zone de chargement annonce "Le contenu de cette page n'a pas pu être chargé. Rechargez la page pour réessayer."
    Et son indicateur de chargement n'est plus affiché

  Scénario: une requête du contenu qui n'obtient aucune réponse échoue de même
    Étant donné que la connexion est coupée avant que le contenu soit servi
    Quand l'utilisateur ProConnect ouvre la page des exigences
    Alors la zone de chargement annonce "Le contenu de cette page n'a pas pu être chargé. Rechargez la page pour réessayer."
    Et son indicateur de chargement n'est plus affiché

  Scénario: la recherche restreint la liste, quelles que soient la casse et les accents
    Étant donné la liste des exigences affichée
    Quand l'utilisateur ProConnect cherche "publiés nationalit"
    Alors seule l'exigence "Proof of nationality" reste affichée
    Et le décompte dit "Un résultat"
    Quand il cherche "PUBLIES NATIONALIT"
    Alors seule l'exigence "Proof of nationality" reste affichée
    Et le décompte dit "Un résultat"

  Scénario: une recherche qui ne correspond à aucune exigence le dit
    Étant donné la liste des exigences affichée
    Quand l'utilisateur ProConnect cherche "ES"
    Alors la page affiche "Aucune exigence ne correspond à cette recherche."
    Et le décompte dit "Aucun résultat"
    Quand il efface sa recherche
    Alors la page n'affiche pas "Aucune exigence ne correspond à cette recherche."

  Scénario: une carte affichée qui ne pèse rien n'est pas un écran vide
    Étant donné une exigence dont le seul pays fournisseur déclare ne délivrer aucun justificatif
    Quand l'utilisateur ProConnect ouvre la page de cette exigence
    Alors la carte du pays est affichée
    Et le décompte dit "Aucun résultat"
    Et la page n'affiche pas "Aucun type de justificatif ne correspond à cette recherche."
    Quand il cherche "naissance"
    Alors la carte du pays n'est plus affichée
    Et la page affiche "Aucun type de justificatif ne correspond à cette recherche."
    Quand il cherche "(FR)"
    Alors la carte du pays est affichée
    Et la page n'affiche pas "Aucun type de justificatif ne correspond à cette recherche."

  Scénario: chercher le code nu d'un pays ne garde que la carte de ce pays
    Étant donné une exigence que plusieurs pays satisfont, chacun avec plusieurs justificatifs
    Quand l'utilisateur ProConnect ouvre la page de cette exigence
    Et qu'il cherche "AT"
    Alors seule la carte du pays "Autriche (AT)" reste affichée
    Et le décompte dit "3 résultats"

  Scénario: le décompte est la somme des poids des cartes affichées
    Étant donné une exigence que plusieurs pays satisfont, chacun avec plusieurs justificatifs
    Quand l'utilisateur ProConnect ouvre la page de cette exigence
    Alors le décompte dit "9 résultats"
    Et aucune carte ne pèse ce nombre à elle seule
    Quand il cherche "AT"
    Alors le décompte dit "3 résultats"

  Scénario: le décompte des exigences de la déclaration française dit combien ont un justificatif français
    Étant donné une France qui publie un justificatif pour une seule exigence
    Quand l'utilisateur ProConnect ouvre la page des exigences de la déclaration française
    Alors le décompte dit "53 résultats, dont un avec un justificatif français renseigné"
    Quand il choisit "Sans justificatif déclaré par la France" à côté de la recherche
    Alors le décompte dit "52 résultats, dont aucun avec un justificatif français renseigné"
    Quand il choisit "Toutes les exigences" à côté de la recherche
    Et qu'il cherche "Test Requirement"
    Alors le décompte dit "2 résultats, dont un avec un justificatif français renseigné"

  Scénario: une session finie pendant l'attente mène à la connexion, puis à la page entière
    Étant donné que le contenu de la page des exigences est retenu
    Quand l'utilisateur ProConnect ouvre la page des exigences
    Et que sa session prend fin
    Et que le contenu est servi
    Alors la page de connexion s'affiche
    Et la page n'affiche pas "Le contenu de cette page n'a pas pu être chargé."
    Quand l'utilisateur ProConnect se reconnecte
    Alors la page des exigences s'affiche entière, avec son titre et sa liste
