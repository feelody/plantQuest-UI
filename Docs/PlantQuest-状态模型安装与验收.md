# 状态模型就位与验收

App 已安装 `plantquest-state-20261104-v4`，支持首次识别后的状态建议、复访建议、人工确认、持续物候调度、历史天气补齐和提醒。原物种模型、图像路径、0.905 门槛和月季禁自动确认保持不变。`PQPlantState` 缺失或失败时返回未知，不阻断照片保存和原物种识别。

## 当前 v4 部署

- v4 的 105 个生产组合仍未通过验收，自动采信保持关闭。`bySpecies` 原样保留物种阈值及 present／absent 方向；不把 `candidateDirections` 升级为生产开关。
- 相机照片中的候选只显示为“照片状态待确认”。用户明确点击“现场确认”后，才写入原有人工观察字段、更新分身线索与复访起点。机器候选不能自动解锁阶段、生成变化事实或发放奖励。
- 物种识别完成后才运行独立的状态模型；状态分数从不参与物种确认。状态方向修正仅作用于 `V6PlantStateImage` 的新缓冲区，原 `V6ModelImage` 完全保留。
- 23 张真实图（含 2 组裁剪）的方向已纠正。PIL 与 ImageIO 的解码／缩放仍有数值差异，因此没有宣称已获得生产生物准确率。天气生产规则仍为空，继续现有地区日历与中性跟进。
- 本地权重、可恢复检查点、源码、原始阈值和照片夹具保存在 `model/plant-state-v4/`；Core ML 包在 `PlantQuest/Models/PQPlantState.mlpackage`。这两处沿用原项目的 Git 忽略规则，代码提交本身不包含二进制模型。

v4 重装命令（保留既有包时先审阅，替换需显式 `--replace`）：

```sh
/实际验收环境/bin/python scripts/install_state_model.py --release model/plant-state-v4/state --validate-only
/实际验收环境/bin/python scripts/install_state_model.py --release model/plant-state-v4/state --replace
```

安装器优先使用 `model-coreml-trace.pt`，支持 byte-representable NPY 参考张量和原 PNG／JPEG，逐物种比较候选与生产方向的转换决策。v4 的 75 组 FP32 对照最大误差为 `4.29e-5`，全部决策一致。App 包中的真实模型已通过原生加载验证，未启动模拟器或真机。

原三模型在 9 张真实照片上的 27 组对照最大误差为 `7.87e-6`；原识别代码、契约和三个模型共 12 个文件未改，14 项物种决策检查通过。云存档 69 项、复访节律 108 项及状态／确认／真实模型加载 34 项检查通过。以上为工程兼容性验证，不等于新增状态的实地准确率验收。

模型安装后，前台刷新会分批补充旧档案照片的状态，每次最多两张，保留原拍摄时间，不重复发放奖励。复访会比较同物种、同模型版本、两次都能判断的照片状态；未知不会被当成现象消失，结果只描述照片里看到的变化。人工纠正优先。

## 视觉模型交付文件

RTX 4060 机器回传目录沿用需求文档中的 `state/`。

- `model.pt` 必须为可在 CPU 加载的 TorchScript，输入 `[1,3,224,224]` RGB 0—1，ImageNet 通道归一化在图中执行。返回固定顺序的元组 `stateLogits [1,16]`、`visibilityLogits [1,6]`。
- `labels.json` 可直接使用交接包的 state-labels.json 结构，也可使用 `{"stateLogits":[16个有序ID],"visibilityLogits":[6个有序ID]}`。顺序必须与仓库 `PlantQuest/Models/plant-state-contract.json` 一致。
- `model-io.json` 沿用交接包的 state-io.json，注明版本、范围、归一化和输出语义。
- `thresholds.json` 使用下面的结构。每个标签都要给出 productionEnabled，关闭项的阈值可为 null。启用项的三个阈值必须是 0—1 的有限数，negative < positive。
- `reference-inputs/` 提供真实 PNG／JPEG，用于转换前后同图校验。训练、校准和独立测试报告仍按原需求回传。

```json
{
  "modelVersion": "填写本次唯一发布版本",
  "thresholds": {
    "flower.open": {
      "productionEnabled": false,
      "positive": null,
      "negative": null,
      "visibility": null
    }
  },
  "enabledLabelsBySpecies": {
    "helianthus_annuus": []
  }
}
```

上面省略了其余十五个标签，完整文件必须全部提供。启用矩阵按“具体物种 × 标签”填写经过独立评估的组合。只通过向日葵开花测试时，不会自动为月季、绣球开放该能力。

## Mac 安装命令

```sh
uv venv --python 3.11 .venv-coreml
uv pip install --python .venv-coreml/bin/python -r scripts/requirements-state-export.txt
.venv-coreml/bin/python scripts/install_state_model.py --release /实际回传目录/state --validate-only
.venv-coreml/bin/python scripts/install_state_model.py --release /实际回传目录/state
```

已有 `.venv-coreml` 时复用环境即可。安装工具先在临时目录转换、核对输出形状和有限性，要求同输入 FP32 最大绝对误差不超过 1e-4，并检查阈值判断一致，再安装 `PQPlantState.mlpackage` 与匹配契约。已有包必须显式加 `--replace`。转换失败保留原包，安装替换失败尝试恢复原包与契约。

Core ML 的 ImageType 在像素入口执行 1/255。图中执行 ImageNet 归一化，App 不重复归一化。新状态输出在 Swift 侧执行一次 sigmoid，旧物种模型仍使用原来已校准的 speciesScores。

当前测试环境实测为 Python 3.11.16、torch 2.7.1、coremltools 9.0、numpy 2.4.6、Pillow 12.3.0。Core ML Tools 会提示 torch 2.7.1 尚未列入官方测试版本，转换工具因此保留每次交付的实际数值和决策校验。最终真实模型仍需运行这一步。

## 物候参数交付文件

回传的 `phenology/rules.json` 采用 `plantquest-phenology-v1`，包含 releaseVersion 与 rules。默认空列表可运行。每条规则具有 id、taskID、speciesID、city、windowID、thermal、validation。

- 日历修正的 windowID 必须引用 v6-tasks.json 中相应城市的真实窗口。
- 从上次状态出发的跟进规则使用 `windowID="evidence"`，另填 observedStageID，例如 bud。必须引用该主题已经支持的状态。不同起始状态分别校准。
- thermal 包括 version、calibrated、sourceURLs、startMonthDay、baseTemperature、lowerDegreeDays、upperDegreeDays。可选 direction 为 warming 或 cooling，默认 warming。可选 maximumDaylightHours 限制日长。证据跟进从上次照片日期起算，startMonthDay 只用于日历规则。
- validation 包括 baselineIntervalScore、modelIntervalScore、heldOutYears、heldOutSites、sampleCount、report。要求至少 50 个测试事件，模型区间分数至少改善 10%，附留出年份、地点与报告文件。区间分数与门槛沿用原需求，不能用更宽窗口虚增命中率。
- 每个组合单独验证。图像模型的高置信度不能代替物候参数的回测。没有通过的组合使用原地区日历或中性跟进。

```sh
python3 scripts/install_phenology_rules.py --release /实际回传目录/phenology --validate-only
python3 scripts/install_phenology_rules.py --release /实际回传目录/phenology
```

安装工具核对物种、城市、主题、起点、参数和报告文件，再原子替换规则 JSON。启动时无规则或规则不可用会回退日历。当前客户端支持经验证的积温／冷量累计与可选日长限制。其他预测模型先保持未启用，需先提供等价的客户端可计算版本并通过相同验收。

天气按城市共享本地缓存，补齐上一自然年起的历史网格天气，并区分再分析与近期预报来源。历史缺日、温度缺失、预报覆盖不足或未达上下阈值时回退日历，保留未知。新天气会更新原邀请窗口，任务身份不变。长期无新观察时继续中性跟进，年度窗口每年重新计算。

## 无模型验证与就位验证

```sh
python3 scripts/verify-local-state.py --state-model
python3 scripts/verify-local-state.py --phenology
python3 scripts/verify-local-state.py --rhythm
sh scripts/verify-local-content.sh
python3 scripts/verify-image-preprocessing.py
xcodebuild -project PlantQuest.xcodeproj -scheme PlantQuest -destination generic/platform=iOS CODE_SIGNING_ALLOWED=NO build
```

这些检查不会启动模拟器。状态检查默认验证正式新模型缺失的路径，以及使用注入测试输出的入档、纠正、持久化和模型故障路径。测试图只放临时目录，用于验证转换与真实 Core ML 加载接口，不进入 App 或训练数据。

实际模型安装后，还需使用其真实 reference-inputs 完成转换校验，并检查目标 iPhone 性能和独立生物标签评测。此次未进行模拟器或真机运行。
