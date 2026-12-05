# PlantQuest 探植记

面向小学中高年级儿童的植物探索与花园应用。当前应用入口为 `PlantQuestApp` → `V6AppRoot`；需求基准是 [V6 PRD](Docs/PlantQuest-V6-PRD.md)。

## 本地准备

- macOS 与已完成初始化、包含 iOS SDK 的 Xcode；工程使用 iOS 18 起的应用目标，部分测试目标有更高系统要求。
- 用 Xcode 打开 `PlantQuest.xcodeproj`，选择共享 Scheme `PlantQuest`。本地 Swift Packages 位于 `Packages/`。
- 真实识别依赖 `PlantQuest/Models/` 下的 `PQSpecies.mlpackage`、`PQPlantGate.mlpackage`、`PQOrgans.mlpackage` 和 `recognition-contract.json`。模型包及原始权重不在 Git 中；须先取得对应版本的权重，再按 [模型说明](PlantQuest/Models/README.md) 转换和校验。缺失时不能将教学示例视为真实识别成功。
- 真机安装需要自己的签名配置。编译检查可关闭签名，不需要启动设备。

## 验证入口

在项目根目录运行：

```sh
sh scripts/verify-local-content.sh
python3 scripts/verify-local-state.py
python3 scripts/verify-local-state.py --competition
python3 scripts/verify-local-state.py --onboarding
python3 scripts/verify-local-state.py --seasons
python3 scripts/verify-local-state.py --audit-fixes
python3 scripts/verify-image-preprocessing.py
```

这些检查在 macOS 上执行内容、实际存储逻辑和图像预处理，不启动模拟器，不等同于应用 UI、真机相机或模型识别准确率验收。

通用 iOS 编译（不运行 App）：

```sh
xcodebuild -project PlantQuest.xcodeproj -scheme PlantQuest \
  -destination 'generic/platform=iOS' \
  -derivedDataPath /private/tmp/plantquest-build \
  CODE_SIGNING_ALLOWED=NO build
```

## 内容和开发范围

- 植物与任务目录：`PlantQuest/Resources/Content/`。
- 存档、奖励、照片规则：[本地内容说明](Docs/PlantQuest-local-content.md)、[照片与登录](Docs/PlantQuest-photo-storage-and-login.md)。
- 当前工程问题与比赛模式边界：[工程审计](Docs/PlantQuest-工程审计与比赛模式.md)。
- 代码复扫后的缺陷修复与回归：[修复记录](Docs/PlantQuest-代码复扫修复记录.md)。
- 本地体验支持离线使用。云端账号和同步服务的配置见 [后端说明](backend/README.md)。

## 花园季节

顶部状态栏显示春季、夏季、秋季或冬季，分别从立春、立夏、立秋、立冬的北京时间当天 00:00 起切换；按年使用节气日期，不以固定公历月日或农历正月初一代替。页面停留时每分钟刷新，比赛花园使用快进后的日期，其他模式使用实际日期。季节展示不改变成长、照料和奖励规则。

离线日期来自[香港天文台公历与农历对照表](https://www.hko.gov.hk/tc/gts/time/conversion1_text.htm)，范围 1901—2100 年，支持无网络和无开发者账号运行。超出日期表范围显示“—”；需要更远的模拟年份时须先扩充数据。`--seasons` 检查四季边界、年份日期变化、北京时间、闰年、快进、重启和重置隔离，不启动设备。
