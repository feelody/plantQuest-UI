# PlantQuestIntegration

PlantQuest V2 五个领域模块的唯一组合根。只有本 Package 同时依赖 Knowledge、Rewards、Badges、
Garden、Profile；五个功能 Package 仍各自只依赖 `PlantQuestContracts`。

`PlantQuestRuntime` 提供：

- `makeInMemory`：测试与 Preview 使用；
- `makePersistent`：使用各模块自己的持久化实现；
- `route(_:)`：路由外部 outbox 投递或重放的统一领域事件；
- `flushPendingEvents()`：启动恢复或投递失败后排空各模块 outbox。

当前路由：

```text
KnowledgeUnitUnlocked ──> Rewards ──> StudentLevelIncreased ──> Badges
                     └────────────────────────────────────────> Badges
GardenPlantPlaced / GardenPlantCultivated ───────────────────> Badges
BadgeUnlocked ───────────────────────────────────────────────> terminal publisher
```

所有消费者按 `eventID` 幂等。若一个消费者成功、后续消费者失败，源 outbox 重试相同事件；已成功
消费者返回 `duplicateIgnored`，不会重复发奖或累计徽章。

## 验证

```bash
swift test --package-path Packages/PlantQuestIntegration
```
