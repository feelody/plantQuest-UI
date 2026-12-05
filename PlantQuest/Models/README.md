# PlantQuest V3 Core ML

当前固定使用 `model-species-v3.0.0` 的三个推理文件。训练权重不参与 App 构建。

## 本地转换

在 macOS、Python 3.12 环境运行：

```sh
uv venv .venv-coreml --python 3.12
uv pip install --python .venv-coreml/bin/python -r scripts/requirements-coreml.txt
.venv-coreml/bin/python scripts/convert_coreml.py --input-dir model --output-dir PlantQuest/Models
.venv-coreml/bin/python scripts/export_recognition_contract.py --model-repo /path/to/plantQuest-Model
.venv-coreml/bin/python scripts/verify_coreml.py --reference-dir /path/to/plantQuest-Model/Models/species/reference-inputs
```

生成 `PQSpecies.mlpackage`、`PQPlantGate.mlpackage`、`PQOrgans.mlpackage`，由 Xcode 编译并打包。模型包和原始权重保存在本机，不提交 Git。转换脚本拒绝覆盖现有包；升级时先归档旧版本，再重新生成。

## 输入与决策

- 三个模型统一使用 `image`，224×224 RGB；灰色 127 等比例补边。
- ImageNet 每通道归一化已嵌入模型。App 不再重复归一化。
- species 输出是已校准的 102 类概率，不重复 softmax，不重复模型内部双视角融合。
- 确认阈值 0.905；月季处于模型禁确认名单。多照片强冲突、非植物混入或补证耗尽均不能直接确认。
- 器官模型仅采用已验证类别的像素区域；具体叶形、叶脉不能声明已由模型核验。
- 儿童输入的观察描述存入档案，不作为机器判断已核验的证据。
- 真实识别按内容库中的显式模型 ID 映射解锁产品分组、奖励种子。日本晚樱（`prunus_serrulata`）连接樱花，鸡爪槭（`acer_palmatum`）和三角枫（`acer_buergerianum`）连接枫树；档案保留模型确认的具体名称、学名及证据，通用素材仍是产品组参考。其他未映射模型物种仅保存结果与照片，不新增图鉴格子或画稿。

首次银杏指引使用两张固定图片，复用同一请求/结果接口，演示一次补证再确认，不调用真实模型。

## 验证边界

三张模型均以 10 张参考图片完成 CPU Float32 对比；相同预处理张量的最大绝对误差为 `7.212162e-6`，小于 `1e-5`。
详见 `coreml-parity-summary.json`。这项检查验证模型图转换，不证明 iOS 图像缩放与 PIL 逐像素相同，也不代替真机相机与 Neural Engine 验证。

识别策略可在 macOS 单独验证，无需启动模拟器：

```sh
swiftc -module-cache-path /tmp/plantquest-module-cache PlantQuest/V6Rebuild/V6RecognitionPolicy.swift scripts/check_recognition_policy.swift -o /tmp/plantquest-policy-check
/tmp/plantquest-policy-check PlantQuest/Models/recognition-contract.json
```
