# PlantQuestContracts 0.3

`PlantQuestContracts` 是 PlantQuest V2 五个领域模块唯一共享的契约模块。它只包含统一 ID、值类型、领域事件、命令、查询、只读快照和稳定错误码；不包含 UI、SwiftData 模型、状态对象或具体业务实现。

当前冻结版本为 `0.3.0`，由 `ContractVersion.current` 表示。

## 模块接口

- 图鉴与知识：证据提交、审核目录、分项进度、唯一记忆树、掌握汇总与 `KnowledgeUnitUnlocked`。
- 经验与积分：`ExperienceProgressProviding`、`PointBalanceProviding`、`PointSpending`、`StudentLevelIncreased`。
- 徽章：`BadgeSummaryProviding`、`BadgeCollectionProviding`、完整徽章进度快照、`BadgeUnlocked` 及各事件处理接口。
- 记忆花园：`GardenPreviewProviding`、`GardenPlantInstancesProviding`、`GardenPlantPlacing`、`GardenPlantCultivating`。
- 学生主页与公开设置：公开设置、公开主页投影与 `StudentPublicProfileAccessAuthorizing`。

`StudentPublicProfileSnapshot` 故意不包含积分或余额字段。公共主页的调用方无法从该只读快照取得私密积分。

## 事件语义

事件采用“至少一次投递＋幂等消费”，不承诺 exactly-once：

1. 领域状态与 outbox 记录必须在同一事务中持久化。
2. 持久化成功后才投递事件。
3. 消费方必须持久化已处理的 `eventID`。
4. 重放相同事件时返回 `DomainEventHandlingOutcome.duplicateIgnored`，不能重复发奖或累计进度。

每个事件都是独立 `struct`。新增事件时新增类型和小型处理接口，不建立巨型事件枚举，也不向已有协议追加 requirement。

## 花园扣分语义

花园不能采用“查询余额 → 自行扣分”，也不能在创建植物前调用不可撤销的单步 `spend`。`PointSpending` 固定为三阶段：

1. `reserve`：经验积分模块原子检查余额并预留积分。
2. 花园持久化待提交的本地变更，并同时保存后续 `commit` 使用的 `CommandID`。
3. `commit`：将预留转为唯一积分流水。
4. 若 `commit` 抛出网络、进程或存储异常，其结果是不确定的；必须用完全相同的请求和 `CommandID` 重试，直到得到 `.committed` 或明确 `.rejected`，不能直接假定未扣分。
5. 明确 `.rejected` 时回退待提交变更；花园持久化失败、资格变化或用户取消时调用 `cancel`。
6. `.committed` 后以 receipt 激活同一条待提交变更并写入 outbox。激活过程必须可恢复、可重复，待提交记录不得对学生可见。

三个命令都使用不同且需要持久化的 `CommandID`，并要求幂等。相同 `CommandID` 的重试必须返回原结果；相同 ID 携带不同请求内容必须返回 `duplicateCommandConflict`。

这是一条可恢复的本地 saga，不宣称跨模块分布式 ACID。它通过“先写可恢复的待提交植物，再最终扣分”消除“已经扣分但植物从未创建”的顺序；若未来实现要求跨两个独立数据库的同步强原子性，需要另行引入同一事务协调器或已提交流水冲正契约。

## 编译器隔离前提

五个实现各自是独立 Swift Package/Target；唯一可以同时导入多个功能模块的是
`PlantQuestIntegration` 组合根：

```text
PlantQuest App → PlantQuestIntegration
                   ├── PlantQuestKnowledge ─┐
                   ├── PlantQuestRewards ───┤
                   ├── PlantQuestBadges ────┼──> PlantQuestContracts
                   ├── PlantQuestGarden ────┤
                   └── PlantQuestProfile ───┘
```

任何功能 Package 的 manifest 都不得声明兄弟功能依赖。事件处理注册、持久化恢复和主页聚合均在
`PlantQuestIntegration` 完成。

## 本地验证

```bash
swift package describe --package-path Packages/PlantQuestContracts
swift test --package-path Packages/PlantQuestContracts
swift build --package-path Packages/PlantQuestContracts -c release
```

0.1 的原始协作规则见 `Docs/PlantQuestContracts-0.1-协作说明.md`；本次冻结与请求处置见
`Docs/PlantQuestContracts-0.2-集成决议.md`。
