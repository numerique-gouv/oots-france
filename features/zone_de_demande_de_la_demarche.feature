# language: fr
@javascript
Fonctionnalité: Demander un justificatif depuis la démarche de démonstration dans un navigateur

  La page des justificatifs pose une carte de demande par exigence, comme un
  portail la pose : servie d'une autre origine que la page, la carte est
  l'endroit de la démarche où le navigateur décide le plus par lui-même.
  L'attente prend la place du bouton avant qu'aucune réponse ne soit revenue,
  l'état de la demande est relu tant qu'elle court, une seule relecture à la
  fois, et une suite d'échecs fait renoncer la carte en offrant de la
  recharger. Deux cartes cliquées coup sur coup y suivent chacune sa propre
  demande, quel que soit l'ordre dans lequel les réponses reviennent, et la
  page relue les reprend sur leurs échanges ; une carte sans demande revient,
  elle, à ce qu'elle offrait d'abord. Le choix du pays fournisseur s'y joue
  aussi : la carte nomme ce que le pays choisi publie, et la demande part vers
  lui ; un choix resté sans réponse laisse la carte dans son pays et le dit à
  côté de la liste. Une carte ajoutée depuis le catalogue de l'Evidence Broker
  se tient sous celles de la démarche, change de pays, se demande et se retire
  comme elles. La liste des pays d'une carte, et celle des combinaisons quand
  elle en offre une, sont désactivées tant que la demande court ou que son
  justificatif est remis. Le choix du type de justificatif s'y joue de même,
  quand le pays en publie plusieurs pour l'exigence : rien n'est choisi à la
  place de l'usager, la carte se résout sur le type qu'il choisit, et la
  demande part avec lui. La question que le Data Service Directory pose avant
  de pouvoir désigner le fournisseur s'y pose aussi, dans la forme que son
  type demande : la réponse de l'usager résout la carte, et la demande part
  avec elle. Une réponse différée du fournisseur s'y dit avec sa date, et le
  justificatif ne se redemande que sur un clic. Le document que la France garde
  s'ouvre et s'enregistre depuis la carte ; sans identité attestée, rien ne
  part.

  Ces scénarios demandent un navigateur sans tête, et rien de plus : ni
  passerelle, ni annuaire réel, ni FranceConnect+ réel. docs/test_e2e.md les
  situe parmi les configurations de la suite.

  Contexte:
    Étant donné les annuaires et le contrat de la démarche doublés
    Et un utilisateur ProConnect connecté à l'espace d'administration
    Et l'usager identifié sur la page des justificatifs

  Scénario: l'attente prend la place du bouton avant qu'aucune réponse ne soit revenue
    Étant donné la soumission de la demande retenue devant le navigateur
    Quand l'usager clique sur "Demander le document"
    Alors la zone annonce qu'elle attend
    Et la page n'affiche aucun bouton de demande
    Et la liste des pays de la carte est désactivée
    Et la page des justificatifs est toujours affichée
    Et le contrat n'a reçu aucune demande
    Quand la soumission retenue est libérée
    Alors le contrat a reçu la demande
    Et la zone annonce qu'elle attend
    Et la liste des pays de la carte est désactivée

  Scénario: une interrogation qui dit la même attente ne remplace rien, et une seule court à la fois
    Étant donné une demande en cours
    Et la première interrogation laissée passer, la deuxième retenue devant le navigateur
    Alors la zone annonce qu'elle attend
    Quand la zone interroge son adresse
    Alors la zone annonce toujours la même attente
    Et aucune autre interrogation ne part
    Quand le justificatif est remis
    Et que l'interrogation retenue est libérée
    Alors la page affiche "Document récupéré avec succès"
    Et la page des justificatifs n'a pas été rechargée
    Et la zone n'a pas été remplacée, seulement son contenu
    Et aucune autre interrogation ne part

  Scénario: une page rechargée sur une demande en cours reprend l'attente d'elle-même
    Étant donné une demande en cours
    Quand l'usager recharge la page des justificatifs
    Alors la zone annonce qu'elle attend
    Et la page n'affiche aucun bouton de demande
    Quand le justificatif est remis
    Alors la page affiche "Document récupéré avec succès"
    Et la page des justificatifs n'a pas été rechargée
    Et la zone n'a pas été remplacée, seulement son contenu

  Scénario: deux interrogations sans réponse exploitable ne changent rien à l'écran
    Étant donné une demande en cours
    Et la première interrogation coupée, la deuxième répondue sans l'en-tête "Deferred-Fragment" devant le navigateur
    Quand deux interrogations de suite n'obtiennent aucune réponse exploitable
    Alors la zone annonce toujours la même attente
    Et la page n'affiche pas "Cette page n'a pas pu joindre le service."
    Quand le justificatif est remis
    Alors la page affiche "Document récupéré avec succès"

  Scénario: trois interrogations sans réponse font renoncer la zone, qui offre le retour à la page
    Étant donné une demande en cours
    Et les trois interrogations suivantes coupées devant le navigateur
    Quand la zone renonce à joindre le service
    Alors la page affiche "Cette page n'a pas pu joindre le service."
    Et la page affiche le lien "Rechargez la page"
    Et la page n'affiche pas "Demande du document en cours…"
    Et la page n'affiche aucun bouton de demande
    Et la liste des pays de la carte est désactivée
    Quand l'usager suit le lien "Rechargez la page"
    Alors la zone annonce qu'elle attend

  Scénario: une demande dont la réponse se perd est retentée par l'interrogation, jamais renvoyée
    Étant donné la soumission de la demande et les deux requêtes suivantes coupées devant le navigateur
    Quand l'usager clique sur "Demander le document"
    Alors la zone annonce qu'elle attend
    Et les essais qui suivent la soumission sont des interrogations
    Et le contrat n'a reçu aucune demande
    Quand la zone renonce à joindre le service
    Alors la page affiche "Cette page n'a pas pu joindre le service."
    Et la page affiche le lien "Rechargez la page"
    Et la page n'affiche pas "Demande du document en cours…"
    Et la page n'affiche aucun bouton de demande
    Quand l'usager suit le lien "Rechargez la page"
    Alors la page affiche le bouton "Demander le document"

  Scénario: la demande retenue n'est pas perdue par la réponse qui revient avant la sienne
    Étant donné les deux exigences de la démarche affichées
    Et la soumission de la demande retenue devant le navigateur
    Quand l'usager clique sur le bouton de la première carte
    Et que l'usager clique sur le bouton de la seconde carte
    Alors la zone de la seconde carte annonce qu'elle attend
    Et le contrat a reçu la demande de la seconde carte
    Quand la soumission retenue est libérée
    Alors les deux zones annoncent qu'elles attendent
    Quand l'usager recharge la page des justificatifs
    Alors les deux zones annoncent qu'elles attendent

  Scénario: deux soumissions retenues ensemble laissent chaque zone sur sa propre demande
    Étant donné les deux exigences de la démarche affichées
    Et les soumissions des deux cartes retenues devant le navigateur
    Quand l'usager clique sur le bouton de la première carte
    Et que l'usager clique sur le bouton de la seconde carte
    Et que les deux soumissions retenues sont libérées dans l'ordre des clics
    Alors les deux zones annoncent qu'elles attendent
    Quand l'usager recharge la page des justificatifs
    Alors les deux zones annoncent qu'elles attendent

  Scénario: la carte nomme ce que publie le pays choisi, et la demande part vers lui
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Alors la carte nomme le pays "Finlande (FI)"
    Et la carte annonce "Keha v. 2.0"
    Et la page affiche "Keha v. 2.0"
    Et la page des justificatifs n'a pas été rechargée
    Et le contrat n'a reçu aucune demande
    Quand l'usager clique sur "Demander le document"
    Alors le contrat a reçu la demande pour le pays "FI"

  Scénario: le pays choisi sur une deuxième carte nommée la résout sans recharger la page, et la demande part vers lui
    Étant donné les deux exigences de la démarche affichées
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la seconde carte
    Alors la seconde carte nomme le pays "Finlande (FI)"
    Et la seconde carte annonce "Keha v. 2.0"
    Et la première carte nomme le pays "France (FR)"
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager clique sur le bouton de la seconde carte
    Alors le contrat a reçu la demande pour le pays "FI"

  Scénario: un choix de pays resté sans réponse laisse la carte dans son pays et le dit, jusqu'au choix suivant qui aboutit
    Étant donné le choix du pays répondu en "502" sans l'en-tête "Deferred-Fragment", puis coupé, devant le navigateur
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Alors la carte affiche "Le pays n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la carte annonce "Le pays n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des pays de la carte affiche "France (FR)"
    Et la carte nomme le pays "France (FR)"
    Et la carte n'affiche plus de mise à jour
    Et la carte nomme le type "Dummy PDF - FI" et le fournisseur "Keha v. 2.0"
    Et la page affiche le bouton "Demander le document"
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Alors la carte affiche "Le pays n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des pays de la carte affiche "France (FR)"
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Alors la carte nomme le pays "Finlande (FI)"
    Et la page affiche "Keha v. 2.0"
    Et la page n'affiche pas "Le pays n'a pas pu être changé"
    Et la page des justificatifs n'a pas été rechargée
    Quand le choix suivant du pays est coupé devant le navigateur
    Et que l'usager choisit "Allemagne (DE)" dans la liste des pays de la carte
    Alors la carte affiche "Le pays n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des pays de la carte affiche "Finlande (FI)"
    Et la carte nomme le pays "Finlande (FI)"
    Quand l'usager clique sur "Demander le document"
    Alors la page n'affiche pas "Le pays n'a pas pu être changé"
    Et la liste des pays de la carte est désactivée
    Et le contrat a reçu la demande pour le pays "FI"

  Scénario: un choix de pays fait avant la réponse au précédent, resté sans réponse, ramène la liste sur le pays de cette réponse
    Étant donné le choix du pays retenu, puis le suivant coupé, devant le navigateur
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Et que l'usager choisit "Allemagne (DE)" dans la liste des pays de la carte
    Et que le choix retenu du pays est libéré
    Alors la carte affiche "Le pays n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des pays de la carte affiche "Finlande (FI)"
    Et la page affiche "Keha v. 2.0"
    Et la carte n'affiche plus de mise à jour

  Scénario: un pays choisi met la carte en attente à la place de ce qu'il remplace, boutons compris, jusqu'à sa réponse
    Étant donné le choix du pays retenu devant le navigateur
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Alors la carte affiche la mise à jour "Mise à jour en cours…"
    Et la carte ne nomme aucun fournisseur
    Et la page n'affiche aucun bouton de demande
    Et la liste des pays de la carte a gardé le focus
    Et la région d'annonce de la carte est un message de statut
    Et la carte annonce "Mise à jour en cours…"
    Et le contrat n'a reçu aucune demande
    Quand le choix retenu du pays est libéré
    Alors la carte n'affiche plus de mise à jour
    Et la page affiche "Keha v. 2.0"
    Et la carte annonce "Keha v. 2.0"
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager clique sur "Demander le document"
    Alors le contrat a reçu la demande pour le pays "FI"

  Scénario: deux pays choisis coup sur coup gardent la carte en attente jusqu'à la réponse au second
    Étant donné le choix du pays retenu deux fois devant le navigateur
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Et que l'usager choisit "Allemagne (DE)" dans la liste des pays de la carte
    Et que le choix retenu du pays est libéré
    Alors la carte affiche la mise à jour "Mise à jour en cours…"
    Et la page n'affiche aucun bouton de demande
    Et la carte annonce "Mise à jour en cours…"
    Quand le choix retenu du pays est libéré
    Alors la carte n'affiche plus de mise à jour
    Et la liste des pays de la carte affiche "Allemagne (DE)"
    Et la carte annonce "Keha v. 2.0"
    Quand l'usager clique sur "Demander le document"
    Alors le contrat a reçu la demande pour le pays "DE"

  Scénario: le cercle de la mise à jour bat au lieu de tourner quand le navigateur demande de réduire les animations
    Étant donné un navigateur qui demande de réduire les animations
    Et le choix du pays retenu devant le navigateur
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Alors le cercle de la mise à jour bat au lieu de tourner

  Scénario: la carte affiche sa mise à jour en anglais quand la page est en anglais
    Étant donné la page des justificatifs affichée en anglais
    Et le choix du pays retenu devant le navigateur
    Quand l'usager choisit le pays "FI" dans la liste des pays de la carte
    Alors la carte affiche la mise à jour "Updating…"

  Scénario: la liste des pays d'une carte dont la demande est refusée redevient active sans recharger la page
    Étant donné une demande en cours
    Alors la liste des pays de la carte est désactivée
    Quand le fournisseur refuse la demande
    Alors la page affiche le bouton "Redemander le document"
    Et la liste des pays de la carte est active
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Alors la page affiche "Keha v. 2.0"

  Scénario: la liste des pays d'une carte dont le justificatif est remis reste désactivée
    Étant donné une demande en cours
    Quand le justificatif est remis
    Alors la page affiche "Document récupéré avec succès"
    Et la liste des pays de la carte est désactivée
    Et la page des justificatifs n'a pas été rechargée

  Scénario: seule la carte dont la demande court a sa liste des pays désactivée
    Étant donné les deux exigences de la démarche affichées
    Quand l'usager clique sur le bouton de la première carte
    Alors la liste des pays de la première carte est désactivée
    Et la liste des pays de la seconde carte est active

  Scénario: une carte ajoutée se tient sous celles de la démarche, se demande dans son pays, se retire sans recharger la page, et revient dans ce pays
    Étant donné le catalogue de l'Evidence Broker offert sous les cartes de la démarche
    Quand l'usager ajoute la carte "(TEST) Test Requirement 2"
    Alors la carte "(TEST) Test Requirement 2" se tient sous celles de la démarche, avec le bouton "Retirer ce document"
    Et les cartes déjà affichées n'ont pas été rechargées
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte "(TEST) Test Requirement 2"
    Alors la carte "(TEST) Test Requirement 2" nomme le pays "Finlande (FI)"
    Et la carte "(TEST) Test Requirement 2" annonce "Keha v. 2.0"
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager clique sur le bouton de la carte "(TEST) Test Requirement 2"
    Alors le contrat a reçu la demande pour le pays "FI"
    Quand l'usager retire la carte "(TEST) Test Requirement 2"
    Alors la page n'affiche pas la carte "(TEST) Test Requirement 2"
    Et les cartes déjà affichées n'ont pas été rechargées
    Et la liste des exigences à ajouter est en ordre alphabétique
    Quand l'usager cherche l'exigence "test requirement"
    Alors la liste des exigences à ajouter ne montre que "(TEST) Test Requirement 2"
    Quand l'usager ajoute la carte "(TEST) Test Requirement 2"
    Alors la carte "(TEST) Test Requirement 2" nomme le pays "Finlande (FI)"

  Scénario: la section d'ajout d'une carte se déplie, trouve une exigence par un mot de son nom, et reste ouverte après l'ajout, qui retire la ligne sans recharger la page
    Étant donné le catalogue de l'Evidence Broker offert sous les cartes de la démarche
    Alors la section d'ajout d'une carte est repliée
    Quand l'usager ouvre la section d'ajout d'une carte
    Et l'usager cherche l'exigence "marriage"
    Alors la liste des exigences à ajouter ne montre que "Proof of dissolution of marriage/registered partnership" et "Proof of marriage/registered partnership"
    Et le décompte dit "2 résultats"
    Quand l'usager cherche l'exigence "MARRIAGE dissolution"
    Alors la liste des exigences à ajouter ne montre que "Proof of dissolution of marriage/registered partnership"
    Et le décompte dit "Un résultat"
    Quand l'usager cherche l'exigence "arriage"
    Alors la liste des exigences à ajouter est vide
    Quand l'usager cherche l'exigence "ajouter"
    Alors la liste des exigences à ajouter est vide
    Quand l'usager cherche l'exigence "naissance"
    Alors le décompte dit "Aucun résultat"
    Et la page affiche "Aucune exigence ne correspond. Les noms viennent de l'annuaire européen, en anglais."
    Quand l'usager vide la recherche d'une exigence
    Alors la page n'affiche pas "Aucune exigence ne correspond."
    Quand l'usager ajoute la carte "(TEST) Test Requirement 2"
    Alors la section d'ajout d'une carte est ouverte
    Et le champ de recherche d'une exigence a le focus
    Et les cartes déjà affichées n'ont pas été rechargées
    Et la page n'affiche pas "Aucune exigence ne correspond."
    Quand l'usager cherche l'exigence "test requirement"
    Alors la liste des exigences à ajouter est vide
    Et le décompte dit "Aucun résultat"

  Scénario: une carte ajoutée entre-temps depuis un autre onglet recharge la page sur cette carte
    Étant donné le catalogue de l'Evidence Broker offert sous les cartes de la démarche
    Quand l'usager ouvre la section d'ajout d'une carte
    Et l'usager cherche l'exigence "(TEST) Test Requirement 2"
    Étant donné la carte "(TEST) Test Requirement 2" ajoutée depuis un autre onglet
    Quand l'usager clique sur « Ajouter » dans la ligne "(TEST) Test Requirement 2"
    Alors la page des justificatifs a été rechargée
    Et la page affiche une seule carte "(TEST) Test Requirement 2"
    Et l'adresse de la page contient l'ancre de l'exigence "(TEST) Test Requirement 2"
    Et aucune ligne de la liste des exigences à ajouter n'est en attente
    Quand l'usager ouvre la section d'ajout d'une carte
    Et l'usager cherche l'exigence "test requirement"
    Alors la liste des exigences à ajouter est vide

  Scénario: un Evidence Broker qui cesse de répondre pendant l'ajout recharge la page, qui affiche une alerte
    Étant donné le catalogue de l'Evidence Broker offert sous les cartes de la démarche
    Quand l'usager ouvre la section d'ajout d'une carte
    Et l'usager cherche l'exigence "(TEST) Test Requirement 2"
    Étant donné un Evidence Broker qui ne répond pas
    Quand l'usager clique sur « Ajouter » dans la ligne "(TEST) Test Requirement 2"
    Alors la page des justificatifs a été rechargée
    Et la page affiche l'alerte "Les annuaires européens n'ont pas pu être joints"
    Et la page n'affiche aucune carte
    Et la page ne propose pas d'ajouter une carte

  Scénario: la carte offre les types que le pays publie, se résout sur celui que l'usager choisit, et la demande part avec lui
    Étant donné l'Autriche publiant deux types de justificatif pour l'exigence de la carte
    Et l'usager identifié sur la page des justificatifs d'un parcours en 1.2
    Quand l'usager choisit "Autriche (AT)" dans la liste des pays de la carte
    Alors la liste des combinaisons de la carte affiche "Sélectionnez un document"
    Et la liste des combinaisons de la carte offre "Test Evidence Austria (AT)" puis "Austrian Test Evidence Type without Reauthentication"
    Et la carte ne nomme aucun fournisseur
    Et la page n'affiche aucun bouton de demande
    Et la page n'affiche pas "Justificatif impossible à fournir"
    Quand l'usager choisit "Test Evidence Austria (AT)" dans la liste des combinaisons de la carte
    Alors la carte nomme le type "Test Evidence Austria (AT)" et le fournisseur "Test Evidence Provider Austria (AT)"
    Et la page affiche le bouton "Demander le document"
    Et la liste des combinaisons de la carte affiche "Test Evidence Austria (AT)"
    Et la liste des combinaisons de la carte n'offre plus "Sélectionnez un document"
    Et la carte annonce "Test Evidence Provider Austria (AT)"
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager choisit "Austrian Test Evidence Type without Reauthentication" dans la liste des combinaisons de la carte
    Alors la carte nomme le type "Austrian Test Evidence Type without Reauthentication" et le fournisseur "Test Evidence Provider Austria (AT)"
    Et la liste des combinaisons de la carte affiche "Austrian Test Evidence Type without Reauthentication"
    Et la page des justificatifs n'a pas été rechargée
    Et le contrat n'a reçu aucune demande
    Quand l'usager clique sur "Demander le document"
    Alors le contrat a reçu la demande pour le type "Austrian Test Evidence Type without Reauthentication"
    Et la liste des combinaisons de la carte est désactivée
    Quand l'usager recharge la page des justificatifs
    Alors la carte n'offre pas de liste des pays
    Et la carte n'offre pas de liste des combinaisons
    Et la carte nomme le pays "Autriche (AT)"
    Et la carte nomme le type "Austrian Test Evidence Type without Reauthentication" et le fournisseur "Test Evidence Provider Austria (AT)"

  Scénario: un type que personne ne fournit, ou dont le fournisseur ne parle pas la version du parcours, se choisit sans rendre l'exigence insatisfaisable
    Étant donné l'Autriche publiant deux types de justificatif pour l'exigence de la carte
    Et aucun fournisseur publié en Autriche pour "Austrian Test Evidence Type without Reauthentication"
    Quand l'usager choisit "Autriche (AT)" dans la liste des pays de la carte
    Et que l'usager choisit "Austrian Test Evidence Type without Reauthentication" dans la liste des combinaisons de la carte
    Alors la page affiche "Autriche ne déclare aucun fournisseur pour ce justificatif"
    Et la page n'affiche aucun bouton de demande
    Et la liste des combinaisons de la carte affiche "Austrian Test Evidence Type without Reauthentication"
    Et la page n'affiche pas "Justificatif impossible à fournir"
    Quand l'usager choisit "Test Evidence Austria (AT)" dans la liste des combinaisons de la carte
    Alors la page affiche "Ce fournisseur ne prend pas en charge OOTS 2.0"
    Et la page n'affiche aucun bouton de demande
    Et la liste des combinaisons de la carte affiche "Test Evidence Austria (AT)"

  Scénario: un choix de type resté sans réponse laisse la carte sur son type et le dit, jusqu'au choix suivant qui aboutit
    Étant donné l'Autriche publiant deux types de justificatif pour l'exigence de la carte
    Et le choix de la combinaison répondu en "502" sans l'en-tête "Deferred-Fragment", puis coupé, devant le navigateur
    Quand l'usager choisit "Autriche (AT)" dans la liste des pays de la carte
    Et que l'usager choisit "Test Evidence Austria (AT)" dans la liste des combinaisons de la carte
    Alors la carte affiche "Le document n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la carte annonce "Le document n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des combinaisons de la carte affiche "Sélectionnez un document"
    Et la carte ne nomme aucun fournisseur
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager choisit "Test Evidence Austria (AT)" dans la liste des combinaisons de la carte
    Alors la carte affiche "Le document n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des combinaisons de la carte affiche "Sélectionnez un document"
    Quand l'usager choisit "Test Evidence Austria (AT)" dans la liste des combinaisons de la carte
    Alors la carte nomme le type "Test Evidence Austria (AT)" et le fournisseur "Test Evidence Provider Austria (AT)"
    Et la page n'affiche pas "Le document n'a pas pu être changé"
    Et la page des justificatifs n'a pas été rechargée
    Quand le choix suivant de la combinaison est coupé devant le navigateur
    Et que l'usager choisit "Austrian Test Evidence Type without Reauthentication" dans la liste des combinaisons de la carte
    Alors la carte affiche "Le document n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des combinaisons de la carte affiche "Test Evidence Austria (AT)"
    Et la carte nomme le type "Test Evidence Austria (AT)" et le fournisseur "Test Evidence Provider Austria (AT)"

  Scénario: un choix de type fait avant la réponse au précédent, resté sans réponse, ramène la liste sur le type de cette réponse
    Étant donné l'Autriche publiant deux types de justificatif pour l'exigence de la carte
    Et le choix de la combinaison retenu, puis le suivant coupé, devant le navigateur
    Quand l'usager choisit "Autriche (AT)" dans la liste des pays de la carte
    Et que l'usager choisit "Test Evidence Austria (AT)" puis, sans attendre la réponse, "Austrian Test Evidence Type without Reauthentication" dans la liste des combinaisons de la carte
    Et que le choix retenu de la combinaison est libéré
    Alors la carte affiche "Le document n'a pas pu être changé : cette page n'a pas pu joindre le service."
    Et la liste des combinaisons de la carte affiche "Test Evidence Austria (AT)"

  Scénario: un type choisi met le pied de la carte en attente jusqu'à sa réponse, sous les deux listes
    Étant donné l'Autriche publiant deux types de justificatif pour l'exigence de la carte
    Et le choix de la combinaison retenu devant le navigateur
    Quand l'usager choisit "Autriche (AT)" dans la liste des pays de la carte
    Et que l'usager choisit "Test Evidence Austria (AT)" dans la liste des combinaisons de la carte, sans attendre la réponse
    Alors la carte affiche la mise à jour "Mise à jour en cours…"
    Et la carte ne nomme aucun fournisseur
    Et la liste des pays de la carte est active
    Et la liste des combinaisons de la carte est active
    Quand le choix retenu de la combinaison est libéré
    Alors la carte nomme le type "Test Evidence Austria (AT)" et le fournisseur "Test Evidence Provider Austria (AT)"
    Et la carte n'affiche plus de mise à jour

  Scénario: la carte pose la question du Data Service Directory, se résout sur la réponse de l'usager, et la demande part avec elle
    Étant donné la Grèce posant une question sur le fournisseur de "Projectathon test evidence"
    Quand l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Alors la carte pose la question "Projectathon test case" dans une liste ouverte sur "Sélectionnez une valeur"
    Et la question "Projectathon test case" offre "TC03 - Evidence request error flow due to Basic Registry error"
    Et la carte ne nomme aucun fournisseur
    Et la page n'affiche aucun bouton de demande
    Et la page n'affiche pas "Justificatif impossible à fournir"
    Et la carte n'offre pas de bouton pour répondre
    Et le Data Service Directory n'a reçu aucune réponse
    Quand l'usager répond "TC03 - Evidence request error flow due to Basic Registry error" à la question "Projectathon test case"
    Alors la carte nomme le type "Projectathon test evidence" et le fournisseur "Ministry of Digital Governance"
    Et la page affiche le bouton "Demander le document"
    Et la question "Projectathon test case" affiche "TC03 - Evidence request error flow due to Basic Registry error"
    Et la question "Projectathon test case" n'offre plus "Sélectionnez une valeur"
    Et la carte annonce "Ministry of Digital Governance"
    Et la page des justificatifs n'a pas été rechargée
    Et le Data Service Directory a reçu la réponse "TC03" à la question "Projectathon test case"
    Quand l'usager clique sur "Demander le document"
    Alors le contrat a reçu la demande avec la réponse "TC03" à la question "Projectathon test case"

  Scénario: sans liste de valeurs lisible, ni celle du Data Service Directory ni celle du Semantic Repository, la question est posée en texte, et un refus de la réponse se dit comme tout refus
    Étant donné la Grèce posant une question sur le fournisseur de "Projectathon test evidence"
    Et la liste des valeurs de la question injoignable, au Data Service Directory comme au Semantic Repository
    Et le Data Service Directory refusant la réponse "TC02" en "DSD:ERR:0001"
    Et le Data Service Directory refusant la réponse "TC04" en "DSD:ERR:0006"
    Quand l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Alors la carte pose la question "Projectathon test case" dans un champ texte
    Quand l'usager répond "TC02" à la question "Projectathon test case"
    Alors la page affiche "Grèce ne déclare aucun fournisseur pour ce justificatif"
    Et la page n'affiche aucun bouton de demande
    Et la question "Projectathon test case" affiche "TC02"
    Et la page n'affiche pas "Justificatif impossible à fournir"
    Quand l'usager répond "TC04" à la question "Projectathon test case"
    Alors la page affiche "Grèce n'a pas pu répondre pour ce justificatif"
    Et la page n'affiche aucun bouton de demande
    Quand l'usager répond "TC03" à la question "Projectathon test case"
    Alors la carte nomme le type "Projectathon test evidence" et le fournisseur "Ministry of Digital Governance"

  Scénario: la carte pose chaque question dans la forme que son type demande, et une exception sans question se dit comme un refus
    Étant donné la Grèce posant une question de chaque type sur le fournisseur de "Projectathon test evidence"
    Quand l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Alors la carte pose, dans l'ordre, les questions :
      | question               | forme            |
      | Projectathon test case | liste            |
      | Were you born abroad?  | "Oui" ou "No"    |
      | Your passport number   | champ texte      |
    Quand l'usager répond "TC03 - Evidence request error flow due to Basic Registry error" à la question "Projectathon test case"
    Et que l'usager répond "Oui" à la question "Were you born abroad?"
    Alors le Data Service Directory n'a reçu aucune réponse
    Quand l'usager répond "AB123456" à la question "Your passport number"
    Alors la carte nomme le type "Projectathon test evidence" et le fournisseur "Ministry of Digital Governance"
    Et le Data Service Directory a reçu la réponse "true" à la question "Were you born abroad?"
    Et le Data Service Directory a reçu la réponse "AB123456" à la question "Your passport number"
    Quand la Grèce ne pose plus que sa question sans classification
    Et que l'usager recharge la page des justificatifs
    Et que l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Alors la page affiche "Grèce n'a pas pu répondre pour ce justificatif"
    Et la carte n'offre aucune question

  Scénario: une réponse restée sans réponse laisse la carte comme elle était et le dit, jusqu'à la réponse suivante qui aboutit
    Étant donné la Grèce posant une question sur le fournisseur de "Projectathon test evidence"
    Et la réponse aux questions répondue en "502" sans l'en-tête "Deferred-Fragment", puis coupée, devant le navigateur
    Quand l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Et que l'usager répond "TC03 - Evidence request error flow due to Basic Registry error" à la question "Projectathon test case"
    Alors la carte affiche sous ses questions "La réponse n'a pas pu être envoyée : cette page n'a pas pu joindre le service."
    Et la carte annonce "La réponse n'a pas pu être envoyée : cette page n'a pas pu joindre le service."
    Et la question "Projectathon test case" affiche "TC03 - Evidence request error flow due to Basic Registry error"
    Et la carte ne nomme aucun fournisseur
    Et la carte n'affiche plus de mise à jour
    Et la page des justificatifs n'a pas été rechargée
    Quand l'usager répond "TC06 - Basic evidence request with reauthentication and preview" à la question "Projectathon test case"
    Alors la carte affiche sous ses questions "La réponse n'a pas pu être envoyée : cette page n'a pas pu joindre le service."
    Quand l'usager répond "TC03 - Evidence request error flow due to Basic Registry error" à la question "Projectathon test case"
    Alors la carte nomme le type "Projectathon test evidence" et le fournisseur "Ministry of Digital Governance"
    Et la page n'affiche pas "La réponse n'a pas pu être envoyée"
    Et la carte n'affiche plus de mise à jour
    Et la page des justificatifs n'a pas été rechargée

  Scénario: une réponse donnée met la ligne en attente à la place de ce qu'elle nomme, et la carte sans bouton, jusqu'à sa réponse
    Étant donné la Grèce posant une question sur le fournisseur de "Projectathon test evidence"
    Et le Data Service Directory refusant la réponse "TC06" en "DSD:ERR:0001"
    Quand l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Et que l'usager répond "TC03 - Evidence request error flow due to Basic Registry error" à la question "Projectathon test case"
    Alors la page affiche le bouton "Demander le document"
    Quand la réponse suivante aux questions est retenue devant le navigateur
    Et que l'usager répond "TC06 - Basic evidence request with reauthentication and preview" à la question "Projectathon test case"
    Alors la carte affiche la mise à jour "Mise à jour en cours…" à la place de ce que nomme la ligne
    Et la carte ne nomme aucun fournisseur
    Et la question "Projectathon test case" affiche "TC06 - Basic evidence request with reauthentication and preview"
    Et la page n'affiche aucun bouton de demande
    Quand la réponse retenue aux questions est libérée
    Alors la page affiche "Grèce ne déclare aucun fournisseur pour ce justificatif"
    Et la carte n'affiche plus de mise à jour

  Scénario: une réponse ne tient pas au rechargement, une demande la retient, et un autre pays la défait
    Étant donné la Grèce posant une question sur le fournisseur de "Projectathon test evidence"
    Quand l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Et que l'usager répond "TC03 - Evidence request error flow due to Basic Registry error" à la question "Projectathon test case"
    Alors la carte nomme le type "Projectathon test evidence" et le fournisseur "Ministry of Digital Governance"
    Quand l'usager choisit "Finlande (FI)" dans la liste des pays de la carte
    Et que l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Alors la carte pose la question "Projectathon test case" dans une liste ouverte sur "Sélectionnez une valeur"
    Quand l'usager recharge la page des justificatifs
    Alors la liste des pays de la carte affiche "France (FR)"
    Quand l'usager choisit "Grèce (EL)" dans la liste des pays de la carte
    Et que l'usager choisit "Projectathon test evidence" dans la liste des combinaisons de la carte
    Et que l'usager répond "TC03 - Evidence request error flow due to Basic Registry error" à la question "Projectathon test case"
    Et que l'usager clique sur "Demander le document"
    Et que l'usager recharge la page des justificatifs
    Alors la carte n'offre aucune question
    Et la carte nomme le type "Projectathon test evidence" et le fournisseur "Ministry of Digital Governance"

  Scénario: une réponse différée se dit avec sa date, sans rechargement, et la zone cesse d'interroger
    Étant donné une demande en cours
    Quand le fournisseur répond par une réponse différée au "2026-10-23T14:05:00+02:00"
    Alors la page affiche "Document annoncé pour plus tard"
    Et la page affiche "L'administration a annoncé le document pour le 23 octobre 2026 à 14:05 (UTC+02:00). Redemandez à partir de cette date pour lancer une nouvelle demande."
    Et la page affiche le bouton "Redemander le document"
    Et la page n'affiche pas "Demande du document en cours…"
    Et la page n'affiche pas "EDM:ERR"
    Et la carte n'a ni le contour du justificatif arrivé ni celui de l'exigence insatisfaisable
    Et la page des justificatifs n'a pas été rechargée
    Et la liste des pays de la carte est active
    Et aucune autre interrogation ne part
    Et le contrat a reçu une seule demande

  Scénario: une réponse différée sans date se dit sans date
    Étant donné une demande en cours
    Quand le fournisseur répond par une réponse différée sans date
    Alors la page affiche "L'administration a annoncé le document pour plus tard, sans dire quand. Redemandez plus tard pour lancer une nouvelle demande."
    Et la page affiche le bouton "Redemander le document"

  Scénario: une réponse différée reste dite à la page relue après l'échéance de l'écran, et la carte offre de nouveau ses listes
    Étant donné une demande en cours
    Et la carte demandée il y a plus de deux minutes
    Quand le fournisseur répond par une réponse différée au "2026-10-23T14:05:00+02:00"
    Et que l'usager recharge la page des justificatifs
    Alors la page affiche "Document annoncé pour plus tard"
    Et la page n'affiche pas "Pas encore de réponse"
    Et la carte offre de nouveau la liste des pays
    Et la carte nomme le pays "France (FR)"
    Et aucune autre interrogation ne part

  Scénario: redemander après une réponse différée ouvre un échange neuf, et la zone attend sa réponse
    Étant donné une demande en cours
    Quand le fournisseur répond par une réponse différée au "2026-10-23T14:05:00+02:00"
    Et que l'usager clique sur "Redemander le document"
    Alors la zone annonce qu'elle attend
    Et le contrat a reçu deux demandes, chacune sous son propre échange

  Scénario: la carte nomme le justificatif et son fournisseur avant toute demande
    Alors la carte nomme le type "Dummy PDF - FI" et le fournisseur "Keha v. 2.0"
    Et le contrat n'a reçu aucune demande

  Scénario: la demande part avec l'exigence et le justificatif que la carte nomme, sous l'identité que FranceConnect+ a attestée
    Quand l'usager clique sur "Demander le document"
    Alors le contrat reçoit une demande pour l'exigence et le justificatif que la carte nomme
    Et cette demande contient un jeton du bénéficiaire généré par la démarche de démonstration sur l'identité que FranceConnect+ a attestée

  Scénario: le document que la France garde s'ouvre depuis la carte, tel qu'il est arrivé
    Étant donné une demande en cours
    Quand le justificatif est remis et gardé par la France
    Et que l'usager ouvre le document depuis la carte
    Alors la France reçoit la demande du document sous le jeton que la démarche de démonstration génère pour l'échange ouvert
    Et la nouvelle fenêtre affiche le document que la France garde

  Scénario: le document que la France garde s'enregistre depuis la carte sous l'intitulé de son type
    Étant donné une demande en cours
    Quand le justificatif est remis et gardé par la France
    Et que l'usager enregistre le document depuis la carte
    Alors le fichier enregistré se nomme d'après l'intitulé du type de justificatif, avec l'extension du format remis
    Et le fichier enregistré contient le document que la France garde
    Et axe-core ne relève dans la carte de demande aucune violation des niveaux A et AA de WCAG 2.1

  Scénario: sans identité attestée, rien ne part et la carte dit OOTS indisponible
    Étant donné l'identité de l'usager effacée du navigateur
    Quand l'usager clique sur "Demander le document"
    Alors la page affiche "OOTS n'est pas disponible"
    Et le contrat n'a reçu aucune demande
