# language: fr
@bout_en_bout
Fonctionnalité: Raccorder un portail de démarche par le kit serveur Node

  Le kit serveur Node publie la clé d'un portail de démarche français, génère
  ses jetons, reçoit le justificatif, ou le récupère auprès de la France, qui
  le garde vingt-quatre heures dans tous les cas, quand il ne l'a pas reçu faute
  d'adresse de réception, ou parce que celle-ci l'a refusé ; l'exemple « sans le kit » fait la même
  chose avec la seule bibliothèque jose. Ces scénarios jouent les deux serveurs
  d'exemple, chacun inscrit comme fournisseur de service, puis le premier lancé
  une seconde fois avec l'identifiant et la clé du fournisseur de service de
  test, qui n'est jamais inscrit. Tout passe par une vraie passerelle Domibus.
  Les scénarios tiennent la place du navigateur de l'usager, qui demande le
  jeton au portail puis le présente à la France. docs/test_e2e.md dit comment démarrer les trois
  serveurs.

  Plan du scénario: le portail bâti <serveur> reçoit le justificatif du dossier de l'usager
    Étant donné un portail de démarche français bâti <serveur>, inscrit comme fournisseur de service
    Et un usager connecté sur ce portail sous une identité FranceConnect+ de niveau "eidas2", pour le dossier "DOSSIER-A"
    Quand le portail génère le jeton de l'usager
    Et ce jeton est présenté à la France pour la démarche "00"
    Alors la France accepte la demande
    Et la France refuse le même jeton présenté une seconde fois, de code "invalid_token"
    Et le journal des échanges contient l'usager tel que FranceConnect+ l'a nommé
    Et le portail reçoit le justificatif pour le dossier de l'usager
    Et le portail lit l'état de l'échange, qui contient la référence "DOSSIER-A"
    Quand l'usager envoie son dossier au portail
    Alors le dossier de l'usager contient le justificatif une seule fois

    Exemples:
      | serveur     |
      | avec le kit |
      | sans le kit |

  Plan du scénario: le portail bâti <serveur> ne génère un jeton d'appel que pour un échange du dossier de la session
    Étant donné un portail de démarche français bâti <serveur>, inscrit comme fournisseur de service
    Et un usager connecté sur ce portail sous une identité FranceConnect+ de niveau "eidas2", pour le dossier "DOSSIER-B"
    Et un jeton de l'usager présenté à la France pour la démarche "R1"
    Quand le portail génère un jeton pour l'échange que la France a ouvert
    Alors ce jeton contient l'échange, et la France répond l'état de cet échange à qui le présente
    Et le portail refuse de générer un jeton pour cet échange à la session d'un autre dossier, de statut "403"
    Et le portail refuse de générer un jeton pour cet échange sans session, de statut "401"

    Exemples:
      | serveur     |
      | avec le kit |
      | sans le kit |

  Plan du scénario: le portail bâti <serveur> récupère le justificatif que la France garde pour lui <inscription>
    Étant donné un portail de démarche français bâti <serveur>, inscrit comme fournisseur de service <inscription>
    Et un usager connecté sur ce portail sous une identité FranceConnect+ de niveau "eidas2", pour le dossier "DOSSIER-C"
    Et un jeton de l'usager présenté à la France pour la démarche "00"
    Alors l'état de l'échange, lu par le portail, contient l'instant avant lequel récupérer le justificatif
    Et la France répond le justificatif à qui présente le jeton que le portail génère pour cet échange
    Quand l'usager envoie son dossier au portail
    Alors le portail a récupéré le justificatif pour le dossier de l'usager
    Et l'état de l'échange, lu par le portail, contient encore l'instant avant lequel récupérer le justificatif

    Exemples:
      | serveur     | inscription                                              |
      | avec le kit | sans adresse de réception                                |
      | sans le kit | sans adresse de réception                                |
      | avec le kit | avec une adresse de réception qui refuse le justificatif |

  Scénario: le portail lancé avec l'identifiant et la clé de test, que personne n'a inscrit, récupère le justificatif que l'usager a accepté
    Étant donné un faux FranceConnect+ lancé à côté du scénario
    Et un portail de démarche français bâti avec le kit, lancé avec l'identifiant et la clé du fournisseur de service de test
    Et un usager connecté sur ce portail sous l'identité de test "dk-substantial" du faux FranceConnect+, pour le dossier "DOSSIER-D"
    Quand le portail demande pour l'usager un justificatif pour la démarche "00", en acceptant que l'usager le voie d'abord
    Et que le portail confirme la prévisualisation avec un nouveau jeton de l'usager
    Et que l'usager ouvre l'espace de prévisualisation par le lien que le portail lui présente
    Et que l'usager s'identifie sur l'espace de prévisualisation avec l'identité de test "dk-substantial"
    Et que l'usager choisit "Utiliser ce document dans ma démarche" et valide son choix
    Alors l'état de l'échange, lu par le portail, contient l'instant avant lequel récupérer le justificatif
    Quand l'usager envoie son dossier au portail
    Alors le portail a récupéré le justificatif pour le dossier de l'usager
