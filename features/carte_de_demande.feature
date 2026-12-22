# language: fr
@javascript
Fonctionnalité: Demander un justificatif depuis la carte de demande posée dans un portail

  Un portail de démarche pose la carte de demande dans sa page, autour de son
  propre champ de fichier, par le script de chargement qu'OOTS-France sert : la carte,
  servie d'une autre origine que le portail, prend la place du champ, nomme le
  justificatif et son fournisseur, demande le document sous le jeton que la
  route de jeton du portail lui donne, et dit ce qu'il en advient. Le portail
  apprend ce qui se passe par le champ caché que la carte ajoute à son
  formulaire et par les événements qu'elle émet ; son champ de fichier ne
  revient que quand aucun document ne viendra.

  Ces scénarios demandent un navigateur sans tête, et rien de plus : le contrat
  et les annuaires sont doublés, et le portail est le portail de test
  qu'OOTS-France sert en développement. docs/test_e2e.md les situe parmi les
  configurations de la suite.

  Contexte:
    Étant donné le contrat doublé derrière la carte de demande
    Et un portail de test inscrit sous la démarche "T1"

  Scénario: l'échange que la carte ouvre est inscrit dans le formulaire du portail
    Étant donné l'usager sur la page du portail de test
    Quand l'usager demande le document depuis la carte
    Alors le formulaire du portail de test contient l'échange ouvert dans "oots_exchange"

  Scénario: la carte s'ouvre sur le pays que le portail indique, et l'usager en choisit un autre
    Quand l'usager ouvre la page du portail de test qui indique le pays "BE"
    Alors la carte de demande affiche le pays "BE"
    Quand l'usager choisit le pays "DE" dans la carte
    Alors la carte de demande affiche le pays "DE"

  Scénario: un pays sans fournisseur rend au portail son champ de fichier
    Étant donné un pays "FI" qui ne déclare aucun fournisseur pour le justificatif
    Et l'usager sur la page du portail de test
    Quand l'usager choisit le pays "FI" dans la carte
    Alors la carte de demande affiche "ne déclare aucun fournisseur pour ce justificatif"
    Et la page du portail de test affiche son champ de fichier
    Et la page du portail de test reçoit l'événement "oots:no-document" avec "unavailable" et la cause "nothing_to_ask"

  Plan du scénario: un document que la carte n'a pas pu charger est dit dans son bloc, ses liens laissés pour réessayer
    Étant donné l'échange ouvert par la carte réglé par un document que la France garde
    Et le document reçu sur la carte de la page du portail de test
    Et la demande du document <issue>
    Quand l'usager <geste> le document depuis la carte sans l'obtenir
    Alors la carte de demande affiche "Le document n'a pas pu être chargé. Vous pouvez réessayer."
    Et la carte de demande offre encore d'ouvrir et d'enregistrer le document
    Et la carte de demande annonce le message sans ôter le focus du lien choisi
    Et aucune nouvelle fenêtre ne reste ouverte

    Exemples:
      | issue                      | geste      |
      | refusée par le statut 503  | ouvre      |
      | refusée par le statut 503  | enregistre |
      | refusée par le statut 404  | ouvre      |
      | coupée avant toute réponse | ouvre      |

  Scénario: sans jeton du portail, le document reçu reste offert et le portail n'apprend rien de plus
    Étant donné l'échange ouvert par la carte réglé par un document que la France garde
    Et le document reçu sur la carte de la page du portail de test
    Et la session du portail de test expirée
    Quand l'usager ouvre le document depuis la carte sans l'obtenir
    Alors la carte de demande affiche "Le document n'a pas pu être chargé. Vous pouvez réessayer."
    Et la carte de demande offre encore d'ouvrir et d'enregistrer le document
    Et la page du portail de test n'affiche pas son champ de fichier
    Et la page du portail de test ne reçoit pas l'événement "oots:no-document"
    Et le formulaire du portail de test contient l'échange ouvert dans "oots_exchange"

  Scénario: un nouvel essai qui obtient le document l'ouvre et efface le message
    Étant donné l'échange ouvert par la carte réglé par un document que la France garde
    Et le document reçu sur la carte de la page du portail de test
    Et la demande du document refusée par le statut 503
    Quand l'usager ouvre le document depuis la carte sans l'obtenir
    Et l'usager ouvre le document depuis la carte
    Alors la nouvelle fenêtre affiche le document que la France garde
    Et la carte de demande n'affiche pas "Le document n'a pas pu être chargé"

  Scénario: un document effacé depuis ne s'offre plus, sans autre message
    Étant donné l'échange ouvert par la carte réglé par un document que la France garde
    Et le document reçu sur la carte de la page du portail de test
    Et le document que la France garde effacé depuis
    Quand l'usager ouvre le document depuis la carte sans l'obtenir
    Alors la carte de demande n'offre plus d'ouvrir ni d'enregistrer le document
    Et la carte de demande affiche "Document récupéré avec succès"
    Et la carte de demande n'affiche pas "Le document n'a pas pu être chargé"
    Et aucune nouvelle fenêtre ne reste ouverte

  Scénario: la carte en anglais dit en anglais le document qu'elle n'a pas pu charger
    Étant donné l'échange ouvert par la carte réglé par un document que la France garde
    Et le document reçu sur la carte de la page anglaise du portail de test
    Et la demande du document refusée par le statut 503
    Quand l'usager ouvre le document depuis la carte sans l'obtenir
    Alors la carte de demande affiche "The document could not be loaded. You can try again."

  Scénario: une page d'une origine qu'aucune inscription de la démarche ne déclare apprend aussitôt pourquoi la carte ne s'affiche pas
    Quand l'usager ouvre la page du portail de test sous la démarche "R1"
    Alors la page du portail de test reçoit l'événement "oots:no-document" avec "unavailable" et la cause "origin_not_registered"
    Et la page du portail de test affiche son champ de fichier
    Et la carte de demande n'offre pas de demander le document

  Scénario: une route de jeton qui ne rend pas de jeton à la demande est dite au portail
    Étant donné l'usager sur la page du portail de test
    Et la session du portail de test expirée
    Quand l'usager demande le document depuis la carte
    Alors la page du portail de test reçoit l'événement "oots:no-document" avec "unavailable" et la cause "token_route_failed"
    Et la page du portail de test affiche son champ de fichier

  Scénario: le portail apprend que le document attend l'accord de l'usager, puis qu'il ne l'attend plus
    Étant donné le fournisseur qui demande que l'usager voie d'abord le document
    Et l'usager sur la page du portail de test
    Quand l'usager demande le document depuis la carte
    Alors la carte de demande affiche "Votre document attend votre accord"
    Et la page du portail de test reçoit l'événement "oots:state" avec "awaitingUser"
    Quand le fournisseur transmet le document
    Alors la page du portail de test reçoit l'événement "oots:state" avec "delivered", sans "awaitingUser"
