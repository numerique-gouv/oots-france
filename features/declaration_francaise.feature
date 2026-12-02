# language: fr
@javascript
Fonctionnalité: Tenir la déclaration française depuis la console, en partant de l'exigence

  La France ne crée pas d'exigence : elle déclare ce qui répond en France à
  chacune de celles que l'Evidence Broker publie. Ces scénarios éprouvent ce que
  le navigateur décide — la recherche qui restreint le choix des exigences, et
  les trois gestes courants qui tiennent chacun en un enregistrement sans
  quitter la page de l'exigence.

  Ils demandent un navigateur sans tête, et rien de plus : ni passerelle, ni
  annuaire réel. docs/test_e2e.md les situe parmi les configurations de la
  suite.

  Contexte:
    Étant donné un Evidence Broker qui publie le catalogue des exigences
    Et la déclaration française de l'exemple
    Et un administrateur connecté à l'espace d'administration

  Scénario: trois lettres restreignent le choix des exigences
    Quand l'administrateur ouvre l'exigence "Proof of birth" de la déclaration
    Et il ouvre le formulaire d'un nouveau justificatif
    Et il recherche "mil" parmi les exigences
    Alors le formulaire n'offre que l'exigence "Proof of military/civilian service"

  Scénario: chacun des trois gestes courants tient en un enregistrement et ramène à l'exigence
    Quand l'administrateur déclare sur l'exigence "Proof of birth" un nouveau justificatif "Birth certificate" au format PDF
    Alors la page de l'exigence "Proof of birth" affiche "Birth certificate"
    Quand il déclare sur l'exigence "Proof of nationality" que le justificatif "Statut étudiant" y répond
    Alors la page de l'exigence "Proof of nationality" affiche "Statut étudiant"
    Quand il déclare sur l'exigence "Proof of disability" qu'aucun justificatif français n'y répond
    Alors la page de l'exigence "Proof of disability" affiche "Aucun justificatif français n'y répond"
