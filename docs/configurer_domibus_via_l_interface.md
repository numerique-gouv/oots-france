# Configurer Domibus via l'interface d'administration

> Ce document décrit pas à pas la configuration d'une passerelle neuve dans sa console : le compte d'accès pour l'API REST, les certificats et le PMode, puis la sécurisation des comptes d'administration. `scripts/configure_domibus.sh` fait les trois premières étapes en une commande, et c'est la voie normale : voir [Configurer Domibus en une commande](../README.md#configurer-domibus-en-une-commande). Le script configure aussi la notification vers l'application, qui n'a pas d'équivalent dans cette console. La sécurisation des comptes n'a pas d'équivalent scripté.
>
> | Pour… | Voir |
> | --- | --- |
> | installer l'environnement de développement, démarrer la pile | [README](../README.md) |
> | ce qu'est Domibus, son mode de sécurité et ses alias, le PMode d'exemple | [domibus_context.md](domibus_context.md) |
> | la version utilisée et ce qu'elle impose | [versions_domibus.md](versions_domibus.md) |

L'interface d'administration s'ouvre sur `http://localhost:[PORT_DOMIBUS]/domibus`, `PORT_DOMIBUS` étant la valeur du `.env`.

## Créer un compte d'accès pour l'API REST

Dans la colonne de gauche, cliquez sur « Plugin Users », puis sur le bouton « New ». Saisissez les informations du nouveau compte et choisissez le rôle `ROLE_ADMIN` pour lui donner les droits d'administrateur. Cliquez sur « OK », puis sur le bouton « Save » en bas à gauche.

> [!IMPORTANT]
> Le Plugin User s'appelle `oots_ci`, le nom avec lequel l'application se connecte (`DomibusClient::LOGIN`), et son mot de passe doit correspondre à la variable `DOMIBUS_PASSWORD` du fichier `.env.oots`.

## Configurer les certificats

Les certificats livrés avec l'image Docker Domibus sont publics et partagés par toutes les installations. Le script suivant les remplace par des certificats auto-signés fraîchement générés (identité `AP_FR_01`, valides dix ans) :

```sh
$ KEYSTORE_TRUSTSTORE_PASSWORD=… scripts/generate_certificates.sh
```

Le mot de passe doit être celui du `.env` avec lequel tourne la passerelle : le script ne lit pas ce fichier, et refuse de s'exécuter sans mot de passe pour ne pas prendre une valeur par défaut qui masquerait l'écart.

Il écrit deux fichiers PKCS#12 dans `domibus/keystores/` : `gateway_keystore.p12`, qui contient une seule clé privée sous l'alias `AP_FR_01`, et `gateway_truststore.p12`, qui contient son certificat sous le même alias. L'alias est imposé : c'est le nom de la partie au PMode, et [domibus_context.md](domibus_context.md) dit pourquoi la passerelle n'en veut pas d'autre.

Les mêmes certificats servent des deux côtés parce que le PMode d'exemple configure Domibus pour dialoguer avec lui-même : la passerelle doit donc faire confiance à ses propres certificats pour valider les messages qu'elle s'envoie.

Le script s'appuie sur `keytool` s'il est installé, sinon sur une image Docker contenant un JRE ; il refuse d'écraser un keystore et un truststore existants : pour régénérer les certificats, supprimez-les d'abord.

> [!WARNING]
> Ces certificats sont réservés au poste de développement : auto-signés et protégés par le mot de passe choisi dans `.env`, ils ne doivent jamais servir sur un environnement réel.

Domibus relit ces fichiers à chaque démarrage, à l'emplacement indiqué par `domibus.security.keystore.location` et son équivalent pour le truststore. Sur une passerelle déjà démarrée, copier les fichiers à cet emplacement ne suffit pas : téléversez-les, ce qui les installe et les réécrit à cet emplacement.

Dans la colonne de gauche de l'interface d'administration, cliquez sur « Truststores », puis sur « Domibus », enfin sur « Upload », et sélectionnez le fichier (type : PKCS12, mot de passe : celui de `KEYSTORE_TRUSTSTORE_PASSWORD`). Le keystore et le truststore se téléversent de la même façon. La copie sur le disque et le bouton « Reload KeyStore », nécessaires avec Domibus 5.0.4, ne servent plus.

> [!IMPORTANT]
> Le mot de passe du keystore et du truststore déposés doit rester celui du `.env` : la passerelle les rouvre avec cette valeur au démarrage suivant. Un écart n'apparaît qu'au redémarrage : l'échange fonctionne jusque-là, puis échoue en `SEND_FAILURE`.

## Charger un fichier de configuration PMode

Dans la colonne de gauche, cliquez sur « PMode », puis sur « Current ». Cliquez sur le bouton « Upload », sélectionnez un fichier de configuration (par exemple `exemples/configuration_PMode_Domibus.xml`) et ajoutez une description (par exemple « Configuration PMode initiale »).

Dans la colonne de gauche, cliquez sur « Connection Monitoring ». Une ligne s'affiche avec `AP_FR_01` comme « Sender Party » et « Responder Party ». Cliquez sur l'icône « avion en papier » à droite : le « Connection Status » passe au vert.

## Mettre le plugin WS en tête des filtres de message

Dans la colonne de gauche, cliquez sur « Message Filter ». `backendWSPlugin` doit être sur la première ligne : l'image installe aussi le plugin REST, dont le filtre sans critère prendrait sinon tous les messages entrants, et l'application ne serait plus notifiée — voir [versions_domibus.md](versions_domibus.md#le-plugin-rest-installé-et-pas-employé). S'il n'est pas en tête, sélectionnez-le, remontez-le en première position, puis enregistrez.

## Sécuriser les comptes d'administration

> [!IMPORTANT]
> Domibus est installé avec un identifiant et un mot de passe par défaut (`admin`/`123456`). Changez le mot de passe de ce compte dès le premier lancement.

Pour changer le mot de passe, cliquez dans la colonne de gauche sur « Users », puis sur l'icône « crayon » de la ligne du compte `admin`. Saisissez le nouveau mot de passe et sa confirmation, cliquez sur « OK », puis sur le bouton « Save » en bas à gauche.

> [!IMPORTANT]
> Sans ce dernier clic sur « Save », le mot de passe n'est pas mis à jour.

## Créer un utilisateur administrateur autre que l'utilisateur par défaut

Gardez le compte `admin` en réserve : il permet de débloquer le compte d'administration habituel en cas de fausse manœuvre.

Dans la colonne de gauche, cliquez sur « Users », puis sur le bouton « New ». Saisissez les informations du nouveau compte et choisissez le rôle `ROLE_ADMIN` pour lui donner les droits d'administrateur. Cliquez sur « OK », puis sur le bouton « Save » en bas à gauche.

> [!IMPORTANT]
> Sans ce dernier clic sur « Save », le nouvel utilisateur n'est pas créé.

Déconnectez-vous (lien « Logout » sous l'icône du menu en haut à droite) : vous pouvez maintenant vous reconnecter avec le nouveau compte.
