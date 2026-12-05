# PlantQuestBadges

`PlantQuestBadges` is the isolated V2 badge domain package. It depends only on
`PlantQuestContracts` and owns:

- the versioned badge catalog;
- per-student badge progress;
- permanent unlock records;
- consumed domain event IDs;
- the transactional `BadgeUnlocked` outbox.

The package implements `BadgeSummaryProviding`,
`KnowledgeUnitUnlockedHandling`, `GardenPlantPlacedHandling`,
`GardenPlantCultivatedHandling`, and `StudentLevelIncreasedHandling`.

Profile visibility, hidden badges, and the pinned badge belong to
`PlantQuestProfile`; this package does not persist those settings.

Contracts 0.2 exposes earned-badge summaries but has no cross-module badge
progress DTO/query. The package persists progress internally; exposing it to UI
is covered by the contract request below instead of introducing a look-alike
public interface here.

Every consumed domain event is deduplicated by its global `eventID`. Progress,
the processed ID, an immutable unlock snapshot, and the `BadgeUnlocked` outbox
entry are persisted atomically before publication. A failed publication can be
retried after process restart with the same outgoing event ID, providing
at-least-once delivery without repeating progress.

Contracts 0.2 defines no badge write command. The proposed legacy backfill
command is therefore included in the contract request and must use `CommandID`
idempotency when introduced.

Contracts 0.2 does not yet contain source events for the classic badges,
knowledge import, review correction, or time-ghost completion. Those catalog
entries remain preserved but locked until the request in
`Docs/ContractChangeRequests/PlantQuestBadges-0.2-request.md` is accepted.

## Validation

```bash
swift test --package-path Packages/PlantQuestBadges
swift test --package-path Packages/PlantQuestContracts
```
