# Lire et écrire dans Linear

Lu par tout rôle qui touche Linear, avant son premier appel. Le serveur MCP de Linear a changé ses outils entre le 2026-12-18 et le 2026-12-21 : `get_issue`, `list_issues`, `save_issue`, `list_comments`, `save_comment` n'existent plus, et le 2026-12-21, 12 appels sur 27 ont échoué sur la forme des filtres et des sélections. Les lectures, `CreateIssue`, `UpdateIssue` sur le statut et les liens, et `PostComment` sur un ticket ont répondu sans erreur le 2026-12-21 ; le patch de description, les relations et la réponse dans un fil suivent le schéma de l'outil sans avoir été joués. Les champs d'un type se lisent par `DescribeEntityTypes(types: ["Issue"])` plutôt que de se deviner : un champ inconnu est refusé.

| Geste | Appel |
| --- | --- |
| lire un ticket en entier, commentaires et relations compris | `RetrieveEntities(entities: [{type: "Issue", id: "OOTS-441"}], selectByType: {Issue: {identifier: true, title: true, status: true, priority: true, project: true, description: true, comments: {select: {id: true, body: true, createdAt: true, author: true}}, relations: true}})` — les réponses d'un fil sont dans `replies` ; le `id` rendu est l'UUID qu'attendent les écritures |
| lister les tickets de l'équipe | `ListIssues(view: {type: "Team", teamId: "ddd9cb84-86c0-4dcc-864a-9c97f9ce9f94", facet: "all"}, filter: {status: {$is: ["Todo"]}}, select: {identifier: true, title: true, status: true, priority: true}, limit: 50)` — `limit` va jusqu'à 50, `skip` pagine |
| lister les tickets d'un projet — celui du harnais est `8aefbbc1-e4ad-45a5-bd3b-90c92598d699` | `ListIssues(view: {type: "Project", projectId: "<uuid>"}, filter: {status: {$is: ["Backlog", "À compléter", "Todo", "In Progress", "In Review"]}}, limit: 50)` |
| chercher un ticket voisin, un projet | `SearchEntities(entityType: "Issue", queries: ["deux à cinq mots"])` ; `ListProjects` pour la liste des projets |
| lire les statuts de l'équipe | `RetrieveEntities(entities: [{type: "Team", id: "ddd9cb84-86c0-4dcc-864a-9c97f9ce9f94"}], selectByType: {Team: {issueStates: true}})` — l'`id` d'un statut est ce qu'attend `state` |
| créer un ticket | `CreateIssue(title: …, team: {key: "OOTS"}, project: {id: …}, priority: 4, state: {id: …}, description: …)` |
| modifier un ticket | `UpdateIssue(issue: {id: "<uuid>"}, state: {id: …}, description: [{type: "patch", value: "<diff v4a>"}], issueRelations: [{isBlockedBy: "<uuid>"}], links: [{url: …, title: …}])` — l'identifiant `OOTS-n` n'est pas accepté, seul l'UUID |
| commenter un ticket, répondre dans un fil | `PostComment(target: {type: "Issue", id: "<uuid>"}, body: …)` ; `target: {type: "Comment", id: "<uuid du commentaire>"}` pour répondre |

Quatre pièges relevés le 2026-12-21 : le filtre de statut s'écrit `status: {$is: [<noms>]}`, jamais `state` (« Unsupported filter field $.state ») ni `status: {type: …}` ; `status` se sélectionne par `true`, jamais par `{select: …}` (c'est une chaîne) ; l'auteur d'un commentaire est `author`, pas `user` ; et un statut se nomme par son `id`, jamais par `state: {type: "unstarted"}`, qui tombe sur `À compléter` et non sur `Todo`, les deux étant `unstarted`.
