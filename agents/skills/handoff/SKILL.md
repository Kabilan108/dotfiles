---
name: handoff
description: Compact the current conversation into a handoff document for another agent to pick up.
argument-hint: "What will the next session be used for?"
---

Write a handoff document summarising the current conversation so a fresh agent can continue the work. 

Save it where the project already keeps handoffs, following the naming there: look for a `handoffs/` folder under the ticket's or topic's docs, starting with the one this session was picked up from. Moberg handoffs go in the dev-server checkout at `docs/<TICKET>*/handoffs/`. Use the OS temporary directory only when the project has no such place.

Include a "suggested skills" section in the document, which suggests skills that the agent should invoke (if relevant).

Do not duplicate content already captured in other artifacts (PRDs, plans, ADRs, issues, commits, diffs). Reference them by path or URL instead.

Redact any sensitive information, such as API keys, passwords, or personally identifiable information.

If the user passed arguments, treat them as a description of what the next session will focus on and tailor the doc accordingly.
