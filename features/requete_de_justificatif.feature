# language: fr
@bout_en_bout
Fonctionnalité: Demander un justificatif à un autre État membre

  Ces scénarios traversent une vraie passerelle Domibus : la requête est
  construite, envoyée, transportée, reçue, traitée, et le justificatif revient
  jusqu'au portail de démarche. C'est ici, et ici seulement, qu'un PMode
  absent, un certificat expiré ou une enveloppe refusée se voient ; la suite
  unitaire simule tout ce transport.

  La France se répond à elle-même, sur l'unique passerelle du PMode d'exemple.
  Les annuaires centraux, eux, sont les vrais : la France est inscrite à
  l'acceptation, et chaque scénario y découvre l'exigence, le type de
  justificatif et le point d'accès. Un échec peut donc venir de l'acceptation
  plutôt que du dépôt ; docs/test_e2e.md dit comment faire la différence.

  Contexte:
    Étant donné un portail de démarche français déclaré dans l'annuaire des requêteurs
    Et que ce portail publie ses clés de signature

  Scénario: le justificatif revient du fournisseur jusqu'au portail
    Quand le portail demande un justificatif pour la démarche "00"
    Alors le portail reçoit tout de suite l'identifiant de l'échange
    Et le portail reçoit le justificatif
    Et le justificatif reçu est celui que le journal des échanges a consigné
    Et le justificatif reçu porte l'échange et la conversation que le 202 avait rendus
    Et le journal des échanges contient tout l'échange, de l'envoi de la requête à la remise du justificatif
    Et le journal des échanges contient le corps RegRep de chaque message, tel qu'il a circulé

  Scénario: le portail reçoit le justificatif dans le format qu'il a nommé
    Quand le portail demande un justificatif pour la démarche "00" en nommant le format "application/pdf"
    Alors le portail reçoit tout de suite l'identifiant de l'échange
    Et le portail reçoit le justificatif, sous "application/pdf"

  Scénario: un format que le Data Service Directory ne publie pas pour le type est refusé
    Quand le portail demande un justificatif pour la démarche "00" en nommant le format "application/json"
    Alors le portail reçoit tout de suite un refus, de statut "422"
    Et le portail ne reçoit aucun justificatif

  Scénario: le statut étudiant demandé en JSON revient au portail en JSON
    Quand le portail demande pour la démarche "T1" le statut étudiant de Martin Jacques, né à "75102", en nommant le format "application/json"
    Alors le portail reçoit tout de suite l'identifiant de l'échange
    Et le portail reçoit le justificatif, sous "application/json"

  Scénario: le portail demande le type de justificatif dont la résolution lui a nommé le fournisseur
    Quand le portail lit la résolution de la démarche "00" pour la France
    Alors la résolution nomme un fournisseur pour un type de justificatif de l'exigence demandée
    Quand le portail demande ce type de justificatif pour la démarche "00"
    Alors le portail reçoit tout de suite l'identifiant de l'échange
    Et le portail reçoit le justificatif

  Scénario: deux demandes d'un même usager forment une seule conversation
    Quand le portail demande deux justificatifs pour le même usager
    Alors les deux requêtes ont la même conversation et deux échanges distincts

  Scénario: le fournisseur annonce le justificatif pour une date ultérieure
    Quand le portail demande un justificatif pour la démarche "R1"
    Alors le portail reçoit tout de suite l'identifiant de l'échange
    Et l'échange passe à l'état "deferred"
    Et le portail apprend la date à laquelle le justificatif sera disponible
    Et le portail ne reçoit aucun justificatif
    Et le journal des échanges contient la réponse différée du fournisseur
