# PlantQuest V6 F02 AI 相机模型任务文档

## 模型流程概览

```mermaid
flowchart LR
    A[输入<br/>照片、目标区域、可选辅助信息] --> B[模型]
    B --> C[输出<br/>照片质量、植物部位、物种、状态、识别依据]
    C --> D{结果是否可靠}
    D -->|可靠| E[确认识别结果]
    D -->|照片不合格| F[学生重新拍摄]
    F --> A
    D -->|证据不足| G[输出一个补充问题]
    G --> H[学生补拍或补答]
    H --> I[更新输入]
    I --> B
    D -->|无法继续补充| J[保存为待确认发现]
```

## 1. PRD 原文

> - **现在：** 支持现场拍摄和相册导入。一次流程中判断物种、粗略生长阶段、当季状态，并分别记录可见的叶、花、果等依据。拍得够清楚就直接给结果；证据不足时引导补拍或口头、文字描述；仍不可靠就保存为“待确认发现”。
> - **之后：** 扩大可识别物种和相近物种的覆盖，依据真实照片评测改善端侧判断。

本文将 F02 所需能力视为一个完整的模型接口，只定义模型接收什么、返回什么，以及必须完成什么功能。具体使用几个模型、选用何种模型、是否组合不同类型的模型，均由实现者根据实际效果自行决定，但最终必须遵守本文规定的输入、输出和功能要求。

## 2. 模型要完成的功能

### 2.1 检查照片是否可用于识别

每张照片必须先检查质量，再进行植物识别。至少判断以下问题：

- 明显模糊；
- 过暗；
- 过亮；
- 目标植株过小；
- 目标被严重遮挡；
- 学生选择的目标区域无效；
- 照片没有提供足够的植物视觉信息。

质量合格时输出 `passed`。质量不合格时输出 `retake` 和一个主要问题，不再对这张照片输出物种结论。

### 2.2 判断照片中的植物部位

对每张质量合格的照片，判断其主要展示的植物部位：

| 标签 | 含义 |
| --- | --- |
| `wholePlant` | 整株、树冠或整体株形 |
| `leaf` | 叶片、叶序或枝叶连接 |
| `flower` | 花、花苞或花序 |
| `fruit` | 果实、果序或种子结构 |
| `barkStem` | 树皮、枝或茎 |
| `mixed` | 两类以上部位均清晰可见 |
| `unknown` | 无法可靠判断 |

部位结果用于融合多张照片，并用于判断还缺少哪类观察证据。

### 2.3 识别具体物种

模型需要融合一次识别流程中同一株植物的全部照片，输出具体物种。

物种识别必须满足：

- 至少稳定识别银杏、香樟、栾树、月季和荷花；
- 现有模型能够可靠识别更多物种时，应保留这些能力；
- 最终结果必须具体到物种，不能只确认到属或科；
- 不要求区分亚种、变种或园艺品种；
- 优先同时输出中文名和学名；
- 暂无可靠中文名时，可以只输出学名；
- 无法确认、低置信度或非植物输入不能被强行归入某个物种。

置信度不足时，输出最多五个个物种候选、各自置信度，以及区分这些候选需要观察的关键特征。候选结果不能作为最终物种结论。

### 2.4 判断五种重点植物的当前状态

以下五种植物必须完整输出状态：

| 产品名称 | 学名 |
| --- | --- |
| 银杏 | *Ginkgo biloba* |
| 香樟 | *Cinnamomum camphora* |
| 栾树 | *Koelreuteria paniculata* |
| 月季 | *Rosa chinensis* Jacq. |
| 荷花 | *Nelumbo nucifera* |

现有模型能够稳定判断更多物种的状态时，可以返回相同结构的结果。

#### 粗略生长阶段

| 标签 | 含义 |
| --- | --- |
| `seedlingOrSprout` | 幼苗或萌芽 |
| `juvenile` | 幼株 |
| `established` | 成株 |
| `undetermined` | 无法判断 |

模型不估算精确年龄。能够稳定输出更细阶段时，可以增加细分类，但必须同时映射到上述基础类别。

#### 叶色

| 标签 | 含义 |
| --- | --- |
| `tenderGreen` | 嫩绿 |
| `green` | 绿色 |
| `yellowGreen` | 黄绿 |
| `yellow` | 黄色 |
| `redOrange` | 红色或橙色 |
| `brown` | 褐色 |
| `noLeafDetected` | 没有发现叶片 |
| `undetermined` | 无法判断 |

同一株植物可以同时返回多种主要叶色。能够稳定输出更细颜色时，可以增加细分类，但必须映射到基础类别。

#### 花朵状态

| 标签 | 含义 |
| --- | --- |
| `noFlowerDetected` | 没有发现花 |
| `bud` | 花苞 |
| `open` | 开放 |
| `fading` | 凋谢中 |
| `undetermined` | 无法判断 |

#### 果实状态

| 标签 | 含义 |
| --- | --- |
| `noFruitDetected` | 没有发现果实 |
| `developing` | 发育中 |
| `mature` | 成熟 |
| `decliningOrFalling` | 衰败或脱落中 |
| `undetermined` | 无法判断 |

“没有发现”表示当前提交的照片中没有检测到相应部位。模型可以请求学生补充照片或描述，不能只根据季节推断照片中没有出现的叶、花或果实。

### 2.5 融合多张照片和学生描述

一次识别可以包含一张或多张同一株植物的照片。模型需要：

- 分别分析每张照片；
- 根据照片质量和部位融合物种证据；
- 融合拍摄时间和大致位置提供的辅助信息；
- 读取学生口述转写或直接输入的文字描述；
- 从描述中提取叶形、叶缘、叶序、颜色、花果等特征；
- 区分照片证据和学生描述，记录每条依据的来源；
- 遇到高质量照片互相冲突时降低置信度，不通过平均分强行确认。

拍摄时间和位置只能作为辅助信息，不能代替视觉证据。

### 2.6 在证据不足时请求补充信息

模型需要判断当前缺少哪一项最有价值的证据，并且一次只输出一个补充要求：

- 重新拍摄当前照片；
- 补充整株照片；
- 补充叶片照片；
- 补充花朵照片；
- 补充果实照片；
- 补充树皮或茎的照片；
- 用文字描述某一项可观察特征。

补充要求需要包含适合小学高年级学生理解的简短问题。新增照片或描述加入输入后，模型重新输出完整结果。

如果没有足够证据确认到具体物种，并且已经无法提出有效的补充要求，或输入已经标明不再补充，模型必须返回 `pending`。

### 2.7 输出识别依据和解释

模型需要输出支持当前判断的可见特征，例如叶形、叶缘、叶序、花形、果实形态或树皮特征。

每条依据必须标明来源：

- 来自哪一张照片；
- 或来自学生明确提供的描述。

解释使用适合小学高年级学生的中文。模型不能引用照片和学生描述中都没有出现的特征，也不能把地点、月份或常见物候说成已经观察到的事实。

### 2.8 输出最终决策

模型最终只返回以下五种决策之一：

| 决策 | 含义 |
| --- | --- |
| `retake` | 当前照片质量不合格，需要重新拍摄 |
| `confirmed` | 已可靠确认到具体物种 |
| `needsEvidence` | 存在候选，但需要补充一项证据 |
| `pending` | 仍不能可靠确认，保存为待确认发现 |
| `notPlant` | 学生选择的目标不是植物 |

状态判断失败不应阻止物种确认。例如已经可靠识别为银杏，但无法判断生长阶段时，可以返回 `confirmed`，同时将阶段标为 `undetermined`。

本任务不输出病虫害、缺水、晒伤或其他健康问题判断。

## 3. 模型逻辑输入

本节描述完整识别流程能够接收的信息。JSON 仅作为统一字段示例，方便独立测试和后续接入；它不是 Core ML 模型文件必须直接接收的格式。Core ML 模型的图像和张量接口见第 5 节。

### 3.1 必需输入

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `sessionId` | String | 本次识别流程的随机唯一标识，不使用账号或设备标识 |
| `photos` | Array | 当前流程中同一株植物的全部照片，至少一张 |
| `photos[].photoId` | String | 照片唯一标识 |
| `photos[].image` | Binary／Path | 图片二进制数据，或独立运行时可读取的文件路径 |
| `photos[].targetBox` | Object／Null | 学生框选的目标区域；未框选时使用整张照片 |

`targetBox` 使用相对于原图宽高的 0～1 坐标，包含 `x`、`y`、`width` 和 `height`。

### 3.2 可选输入

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `capturedAt` | String／Null | 拍摄时间，ISO 8601 格式 |
| `location` | Object／Null | 用户选择提交时才提供的位置对象 |
| `location.city` | String／Null | 城市名称 |
| `location.latitude` | Number／Null | 纬度 |
| `location.longitude` | Number／Null | 经度 |
| `studentDescription` | String／Null | 学生口述转写或直接输入的文字 |
| `evidenceRound` | Integer | 当前已经进行的补充轮次 |
| `evidenceExhausted` | Boolean | 是否不再继续补充照片或描述 |

经纬度、城市、精确拍摄时间、学生描述，以及图片中可能包含的 EXIF 信息均为可选信息。用户没有主动选择提交时，这些字段应省略或传入 `null`。模型必须能够只依靠照片完成识别流程，不能因为缺少上述信息而拒绝识别，也不能要求照片保留 EXIF 信息。

### 3.3 输入示例

```json
{
  "sessionId": "session-001",
  "photos": [
    {
      "photoId": "photo-001",
      "image": "samples/ginkgo-whole.jpg",
      "targetBox": {
        "x": 0.12,
        "y": 0.08,
        "width": 0.72,
        "height": 0.84
      }
    },
    {
      "photoId": "photo-002",
      "image": "samples/ginkgo-leaf.jpg",
      "targetBox": null
    }
  ],
  "capturedAt": null,
  "location": null,
  "studentDescription": "叶子像一把小扇子，边缘有一点波浪。",
  "evidenceRound": 1,
  "evidenceExhausted": false
}
```

## 4. 模型逻辑输出

本节描述完整识别流程应返回的结果。一个或多个模型可以分别产生其中一部分结果，再按照相同字段含义组成最终输出。Core ML 模型本身可以直接返回命名张量，不要求在模型内部生成 JSON。

### 4.1 输出字段

| 字段 | 类型 | 说明 |
| --- | --- | --- |
| `decision` | Enum | `retake`、`confirmed`、`needsEvidence`、`pending` 或 `notPlant` |
| `photoResults` | Array | 每张照片的质量与部位判断 |
| `species` | Object | 最终物种结果和候选物种 |
| `observedState` | Object／Null | 粗略阶段、叶色、花朵和果实状态 |
| `evidence` | Array | 支持判断的照片或学生描述依据 |
| `nextRequest` | Object／Null | 下一项补充要求 |
| `explanation` | String／Null | 面向学生的识别解释 |

### 4.2 每张照片的结果

`photoResults` 中每项至少包含：

- `photoId`；
- `quality.passed`；
- `quality.issue`；
- `quality.confidence`；
- `organ.label`；
- `organ.confidence`。

`quality.issue` 使用以下枚举：

```text
none
blurry
tooDark
tooBright
targetTooSmall
severelyOccluded
invalidTargetBox
insufficientPlantDetail
```

### 4.3 物种结果

`species` 至少包含：

- `confirmedSpeciesId`；
- `chineseName`；
- `scientificName`；
- `confidence`；
- `candidates`。

未确认到具体物种时，`confirmedSpeciesId`、`chineseName` 和 `scientificName` 为 `null`。`candidates` 中每项包含候选物种名称、置信度和需要核对的特征。

### 4.4 状态结果

`observedState` 至少包含：

- `growthStage`；
- `leafColors`；
- `flowerState`；
- `fruitState`。

非重点物种且模型没有可靠状态能力时，`observedState` 为 `null`。每个状态结果包含基础标签、可选细分类和置信度。

### 4.5 识别依据

`evidence` 中每项至少包含：

- `sourceType`：`photo` 或 `studentDescription`；
- `photoIds`：依据来自照片时填写；
- `feature`：观察到的具体特征；
- `supportsSpeciesIds`：该特征支持的候选物种；
- `confidence`。

### 4.6 下一项补充要求

`nextRequest` 至少包含：

- `action`：`retakePhoto`、`addPhoto`、`describeTrait` 或 `none`；
- `requestedOrgan`：需要补充的植物部位；
- `requestedTrait`：需要学生描述的特征；
- `question`：面向学生的简短问题；
- `reason`：该证据能够区分哪些候选。

### 4.7 完整输出示例

```json
{
  "decision": "confirmed",
  "photoResults": [
    {
      "photoId": "photo-001",
      "quality": {
        "passed": true,
        "issue": "none",
        "confidence": 0.97
      },
      "organ": {
        "label": "wholePlant",
        "confidence": 0.91
      }
    },
    {
      "photoId": "photo-002",
      "quality": {
        "passed": true,
        "issue": "none",
        "confidence": 0.98
      },
      "organ": {
        "label": "leaf",
        "confidence": 0.96
      }
    }
  ],
  "species": {
    "confirmedSpeciesId": "ginkgo_biloba",
    "chineseName": "银杏",
    "scientificName": "Ginkgo biloba",
    "confidence": 0.96,
    "candidates": [
      {
        "speciesId": "ginkgo_biloba",
        "chineseName": "银杏",
        "scientificName": "Ginkgo biloba",
        "confidence": 0.96,
        "traitsToCheck": []
      }
    ]
  },
  "observedState": {
    "growthStage": {
      "baseLabel": "established",
      "fineLabel": null,
      "confidence": 0.83
    },
    "leafColors": [
      {
        "baseLabel": "yellowGreen",
        "fineLabel": "greenWithYellowMargins",
        "confidence": 0.88
      }
    ],
    "flowerState": {
      "baseLabel": "noFlowerDetected",
      "fineLabel": null,
      "confidence": 0.92
    },
    "fruitState": {
      "baseLabel": "mature",
      "fineLabel": null,
      "confidence": 0.86
    }
  },
  "evidence": [
    {
      "sourceType": "photo",
      "photoIds": ["photo-002"],
      "feature": "叶片呈扇形",
      "supportsSpeciesIds": ["ginkgo_biloba"],
      "confidence": 0.95
    },
    {
      "sourceType": "studentDescription",
      "photoIds": [],
      "feature": "叶缘有轻微波浪",
      "supportsSpeciesIds": ["ginkgo_biloba"],
      "confidence": 0.78
    }
  ],
  "nextRequest": null,
  "explanation": "照片中的叶片呈扇形，你还观察到叶缘有轻微波浪，这些特征支持它是银杏。"
}
```

### 4.8 输出约束

- `retake`：只输出照片质量问题和重新拍摄要求，不输出确认物种；
- `confirmed`：必须包含具体物种、置信度和至少一条识别依据；
- `needsEvidence`：不输出确认物种，必须包含候选和一项 `nextRequest`；
- `pending`：不输出确认物种，不再强制生成补充要求；
- `notPlant`：不输出物种和植物状态；
- 完整识别流程组成的逻辑输出必须通过固定 JSON Schema 校验；
- 所有置信度使用 0～1 数值；
- 同一输出字段在不同模型交付中的含义必须保持一致。

## 5. 模型数量与文件要求

### 5.1 模型数量

不要求通过一个模型实现以上全部功能。在合适的情况下，可以拆分为多个模型完成照片质量、植物部位、物种和状态等任务；也可以使用一个具有多个输出的模型。具体使用几个模型、采用何种模型，由实现者根据准确率、模型大小和运行效果自行决定。

可以使用开源的大语言模型或领域专用模型等模型。

### 5.2 Windows 阶段的模型格式

本任务在 Windows 平台完成模型选型、训练或微调、测试与导出。为了便于后续转换为 Core ML，优先使用 PyTorch，并交付以下两类文件：

本任务不预先指定一个业务版本号，也不要求模型在输出中返回版本。如果使用现成模型，只需在交付说明中记录模型名称、权重标识和来源，便于复现结果。应用中的版本号与结果包装由后续接入时添加。

1. 可继续训练的源模型：模型结构代码、配置和 `.pth` 或 `.safetensors` 权重；
2. 面向 Core ML 转换的固定推理模型：优先交付由 `torch.jit.trace` 导出的 TorchScript `.pt`。

如果所选模型不适合 TorchScript，可交付由 `torch.export.export` 生成并通过 `torch.export.save` 保存的 `.pt2`，同时提供导入与转换脚本。Core ML Tools 的直接 PyTorch 转换入口支持 TorchScript 和 `ExportedProgram`。[Apple：Core ML 支持的源模型格式](https://apple.github.io/coremltools/docs-guides/source/target-conversion-formats.html)

Windows 阶段不把 `.mlpackage` 作为必须交付物。Apple 官方文档仅列出 macOS 和 Linux 为 Core ML Tools 的安装平台，而 Xcode 验证也需要 macOS。因此，本阶段需要保证导出的 `.pt` 或 `.pt2` 具备清晰、固定、可复现的输入输出；Core ML 转换和 Xcode 验证在后续接入阶段完成。[Apple：Core ML Tools 安装平台](https://apple.github.io/coremltools/docs-guides/source/installing-coremltools.html)

ONNX 可作为额外中间文件，但不能代替 `.pt` 或 `.pt2` 作为唯一的转换交付物。

### 5.3 面向 Core ML 的输入约束

Windows 下导出的 PyTorch 图像模型使用固定尺寸的 RGB 张量输入：

| 输入名称 | PyTorch 形状 | 数据类型 | 要求 |
| --- | --- | --- | --- |
| `image` | `[1, 3, H, W]` | `float32` | H 和 W 由模型确定，交付后固定 |

H 和 W 可以是 `224 × 224`、`256 × 256` 或其他尺寸。每个模型必须在 `model-io.json` 和 `preprocess.json` 中写明：

- 输入名称与张量形状；
- 图像宽高与 RGB 通道顺序；
- 缩放系数、均值、标准差或其他归一化参数；
- 裁剪、缩放和填充方式。

后续转换时，用 Core ML Tools 的 `ImageType` 将该张量声明为名为 `image` 的 Core ML `Image` 输入，便于通过 Apple Vision 传入 `CVPixelBuffer`。[Apple：Core ML 图像输入](https://apple.github.io/coremltools/docs-guides/source/image-inputs.html)

经纬度、城市、精确时间、学生描述和 EXIF 等信息都是可选输入。图像模型必须能在只提供照片时运行。模型确实使用某项可选数值时，必须提供默认值和有效性掩码。

### 5.4 面向 Core ML 的输出约束

每个导出模型只需输出自己负责的分数张量。输出数量、顺序、名称和形状必须固定，并在 `model-io.json` 中完整记录。

| 输出名称 | 推荐形状 | 含义 |
| --- | --- | --- |
| `qualityScores` | `[1, 8]` | 照片质量类别分数 |
| `organScores` | `[1, 7]` | 植物部位类别分数 |
| `speciesScores` | `[1, N]` | 支持的 N 个物种分数 |
| `growthStageScores` | `[1, 4]` | 粗略生长阶段分数 |
| `leafColorScores` | `[1, 8]` | 叶色多标签分数 |
| `flowerStateScores` | `[1, 5]` | 花朵状态分数 |
| `fruitStateScores` | `[1, 5]` | 果实状态分数 |

`speciesScores` 的长度 N 由最终支持的物种数量决定。所有输出数组必须通过 `labels.json` 把索引映射到第 2 节定义的含义。如果拆分为多个模型，每个模型只包含对应输出；如果使用多任务模型，则在一个模型中保持多个固定输出。

### 5.5 Windows 阶段交付内容示例（也可以根据实际情况灵活调整）

```text
Models/
├── source/
│   ├── model-definition/
│   └── model.pth 或 model.safetensors
├── coreml-ready/
│   └── model.pt 或 model.pt2
├── scripts/
│   ├── export_coreml_ready.py
│   └── verify_export.py
├── environment.yml
├── model-io.json
├── labels.json
├── preprocess.json
├── reference-inputs/
└── reference-outputs.json
```

其中：

- `export_coreml_ready.py`：在 Windows 下从源权重重新导出 `.pt` 或 `.pt2`；
- `verify_export.py`：对同一组样例分别运行源模型和导出模型，检查输出差异；
- `environment.yml`：记录 Python、PyTorch 及其他必需依赖版本，用于在 Windows 下重建环境；
- `model-io.json`：记录每个模型的输入输出名称、顺序、类型、形状和含义；
- `labels.json`：记录每个输出索引对应的标签；
- `preprocess.json`：记录图像尺寸、颜色通道、缩放和归一化参数；
- `reference-inputs/`：提供能够直接运行的固定测试图片；
- `reference-outputs.json`：记录固定图片在源模型和导出模型中的参考结果。

如果有多个模型，每个模型分别提供上述文件，并使用独立目录和模型名称区分。

Windows 阶段交付前必须确认：

- 使用交付的脚本可以从源权重重新导出 `.pt` 或 `.pt2`；
- 导出模型可以在 Windows 下独立完成推理；
- 源模型与导出模型对固定样例的主要分类结果一致，数值差异在说明的容差内；
- 输入输出的名称、顺序、形状和标签顺序与说明文件一致；
- 只提供照片时仍可完成推理。
