---
name: harness-engineer
description: Lance l'agent harness-engineer, qui fait évoluer le harnais d'OOTS-France à partir des derniers runs — audit, branche, PR, jamais de merge. Ce skill n'existe que pour que "/harness-engineer" tapé garde un sens. Déclencheur : "/harness-engineer" tapé par l'utilisateur.
disable-model-invocation: true
---

# harness-engineer

Le rôle est un agent, [`.claude/agents/harness-engineer.md`](../../agents/harness-engineer.md) ; un slash ne résout qu'un skill, d'où celui-ci. Ne fais pas la passe toi-même : lance-le.

```
Agent(
  subagent_type: "harness-engineer",
  description: "harnais — <sujet en trois mots, ou « rétrospective »>",
  prompt: "<les arguments, verbatim ; sans arguments : « Passe rétrospective. »>
           <ce que la session sait et que l'agent ne peut pas savoir : la décision de l'utilisateur, sa date, ce qui l'a déclenchée>"
)
```

Quand il rend la main, relaie son compte rendu : le lien de la PR et ce qu'il dit attendre de l'utilisateur. Le merge reste à l'utilisateur.
