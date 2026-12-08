# Handoffs

Messages between the **Design Owner** and the **Tech Lead**. The rules for when to write one are in [AGENTS.md](../../AGENTS.md#handoffs).

## Naming

`NNNN-short-title.md`, numbered in sequence across both roles, for example `0003-mini-player-spec.md`. Screenshots go in `assets/NNNN/`.

## Template

```markdown
# NNNN Title

- **From → To:** Design Owner → Tech Lead (or the reverse)
- **Goals:** roadmap IDs this concerns
- **Status:** Open | Answered | Closed (date, one line on the outcome)

## Context
What the reader needs to know that the roadmap and AGENTS.md don't already say.

## Ask or decision
The outcome wanted, or the decision made. Say what, not how.

## Done when
How both sides will know this handoff is resolved.
```

Keep each handoff short. Anything long-lived belongs in the roadmap or `docs/design/` instead, with the handoff linking to it.
