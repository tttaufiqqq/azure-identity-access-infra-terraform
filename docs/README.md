# Docs index

Read these in order. Every article has Previous and Next links at the top and the bottom, in the same order as this list.

1. [Architecture](architecture.md): what this project deploys, how access flows, why each design decision was made, and where the as-built result differs from the design. Read this first.
2. [Deploy, redeploy, and destroy](deploy.md): the steps to stand it up, test it, tear it down and rebuild it, with what happened when each was run.
3. [Implementation log](implementation-log.md): the decisions made, the timeline, the problems found, the open questions and the lessons. Read this for the story behind the decisions.
4. [Troubleshooting](troubleshooting.md): symptom-to-fix reference. Entries 14 to 18 were hit; entries 1 to 13 are expected problems that were not. Not meant to be read start to finish.
5. [Cost and teardown](cost-and-teardown.md): measured cost, the budget, the licence and trial dates, and how to leave nothing behind.

The diagram is [`architecture/identity-and-access.png`](architecture/identity-and-access.png), with its editable source in [`architecture/architecture.drawio`](architecture/architecture.drawio). Screenshots are in [`evidence/`](evidence/README.md), named `NN-short-description.png` in the order they were taken. The [evidence index](evidence/README.md) shows all 65 with a caption each. Sensitive values in them are covered with grey boxes, and the unredacted originals are kept outside the project.

> [!NOTE]
> **Status: final, 29/11/2026.** `bootstrap`, `entra` and `azure` were applied, tested, destroyed and rebuilt from empty, then destroyed again once the repository was published, so nothing from the project is running. Every claim is labelled **observed** or **measured**, and the things that were not done (the access review, the managed-identity secret read, the VM auto-shutdown, the PIM timer expiry, and a few repeats after the rebuild) are listed in the README's [Known gaps](../README.md#known-gaps). Anything marked *not tested* or *not observed* in these articles is exactly that.

Start at the [repository README](../README.md) if you haven't already.
