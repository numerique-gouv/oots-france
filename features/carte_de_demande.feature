# language: fr
@javascript
Fonctionnalité: Demander un justificatif depuis la carte de demande posée dans un portail

  Un portail de démarche pose la carte de demande dans sa page, autour de son
  propre champ de fichier, par le chargeur qu'OOTS-France sert : la carte,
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

  Scénario: la carte prend la place du champ de fichier et nomme le justificatif et son fournisseur
    Quand l'usager ouvre la page du portail de test
    Alors la carte de demande affiche "Proof of tertiary education diploma/certificate/degree"
    Et la carte de demande nomme le justificatif "Diploma" et son fournisseur "Ministère de l’Éducation"
    Et la page du portail de test n'affiche pas son champ de fichier

  Scénario: la demande part avec l'exigence et le justificatif que la carte nomme
    Étant donné l'usager sur la page du portail de test
    Quand l'usager demande le document depuis la carte
    Alors le contrat reçoit une demande pour l'exigence et le justificatif que la carte nomme
    Et la route de jeton du portail de test reçoit une demande de jeton du bénéficiaire
    Et le formulaire du portail de test contient l'échange ouvert dans "oots_echange"

  Scénario: le document reçu est annoncé à l'usager et au portail
    Étant donné l'échange ouvert par la carte réglé par un document
    Et l'usager sur la page du portail de test
    Quand l'usager demande le document depuis la carte
    Alors la carte de demande affiche "Document récupéré avec succès"
    Et la page du portail de test reçoit l'événement "oots:recu"

  Scénario: le document que la France garde s'ouvre depuis la carte, tel qu'il est arrivé
    Étant donné l'échange ouvert par la carte réglé par un document que la France garde
    Et l'usager sur la page du portail de test
    Quand l'usager demande le document depuis la carte
    Et l'usager ouvre le document depuis la carte
    Alors la France reçoit la demande du document sous le jeton que le portail de test scelle pour l'échange ouvert
    Et la nouvelle fenêtre affiche le document que la France garde

  Scénario: le document que la France garde s'enregistre depuis la carte sous l'intitulé de son type
    Étant donné l'échange ouvert par la carte réglé par un document que la France garde
    Et l'usager sur la page du portail de test
    Quand l'usager demande le document depuis la carte
    Et l'usager enregistre le document depuis la carte
    Alors le fichier enregistré se nomme d'après l'intitulé du type de justificatif, avec l'extension du format remis
    Et le fichier enregistré contient le document que la France garde

  Scénario: un pays sans fournisseur rend au portail son champ de fichier
    Étant donné un pays "FI" qui ne déclare aucun fournisseur pour le justificatif
    Et l'usager sur la page du portail de test
    Quand l'usager choisit le pays "FI" dans la carte
    Alors la carte de demande affiche "ne déclare aucun fournisseur pour ce justificatif"
    Et la page du portail de test affiche son champ de fichier
    Et la page du portail de test reçoit l'événement "oots:sans-document" avec "indisponible"

  Scénario: sans jeton du portail, rien ne part et la carte dit OOTS indisponible
    Étant donné l'usager sur la page du portail de test
    Et la session du portail de test expirée
    Quand l'usager demande le document depuis la carte
    Alors la carte de demande affiche "OOTS n'est pas disponible"
    Et le contrat ne reçoit aucune demande
