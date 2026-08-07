#set document(
  title: "探植记 PlantQuest 详细设计文档",
  author: ("谢天泓", "章涵越"),
  keywords: ("自然教育", "校园植物", "探究式学习", "ARKit", "SwiftUI"),
)

#let forest = rgb("#244D33")
#let moss = rgb("#4F7A42")
#let sprout = rgb("#9BC45A")
#let sunlight = rgb("#EDB847")
#let sky = rgb("#38878F")
#let iris = rgb("#6E5CA6")
#let terracotta = rgb("#BD6138")
#let ink = rgb("#17351F")
#let muted = rgb("#55615A")
#let field = rgb("#F5F2E6")
#let parchment = rgb("#FFF9EB")
#let paper = rgb("#F2EBCF")
#let line-color = rgb("#D9D8C5")
#let pale-green = rgb("#EDF3E2")
#let pale-blue = rgb("#E7F2F0")
#let pale-orange = rgb("#F7E8DC")
#let danger = rgb("#A74438")

#set page(
  paper: "a4",
  margin: (top: 20mm, bottom: 19mm, x: 19mm),
  fill: rgb("#FBFAF4"),
  header: context [
    #set text(font: "PingFang SC", size: 8pt, fill: muted)
    #grid(
      columns: (1fr, auto),
      [探植记 PlantQuest · 详细设计文档],
      [当前实现基线 · 2026.08],
    )
    #v(3pt)
    #line(length: 100%, stroke: 0.45pt + line-color)
  ],
  footer: context [
    #line(length: 100%, stroke: 0.45pt + line-color)
    #v(4pt)
    #grid(
      columns: (1fr, auto),
      align: (left, right),
      text(font: "PingFang SC", size: 8pt, fill: muted)[同济大学 · feelody],
      text(font: "SF Pro Text", size: 8pt, fill: muted)[#counter(page).display("1")],
    )
  ],
)

#set text(
  font: ("PingFang SC", "SF Pro Text"),
  size: 9.2pt,
  fill: ink,
  lang: "zh",
  region: "CN",
)
#set par(justify: true, leading: 0.64em)
#set heading(numbering: "1.1")
#show heading.where(level: 1): it => {
  v(7pt)
  block(
    width: 100%,
    inset: (left: 10pt, y: 5pt),
    fill: pale-green,
    radius: 6pt,
    stroke: (left: 3pt + moss),
  )[
    #set text(font: "Songti SC", size: 18pt, weight: "bold", fill: forest)
    #it
  ]
  v(3pt)
}
#show heading.where(level: 2): it => {
  v(5pt)
  text(font: "PingFang SC", size: 13pt, weight: "bold", fill: forest)[#it]
  v(1.5pt)
}
#show heading.where(level: 3): it => {
  v(3pt)
  text(font: "PingFang SC", size: 10.5pt, weight: "bold", fill: moss)[#it]
}
#show emph: set text(fill: forest)
#show strong: set text(fill: ink)
#set list(indent: 14pt, body-indent: 5pt, spacing: 2.5pt)
#set enum(indent: 14pt, body-indent: 5pt, spacing: 2.5pt)
#set table(inset: 4.5pt, stroke: 0.55pt + line-color)

#let tag(label, color: moss, background: pale-green) = box(
  inset: (x: 7pt, y: 3pt),
  radius: 999pt,
  fill: background,
  stroke: 0.6pt + color.transparentize(65%),
  text(size: 8pt, weight: "bold", fill: color)[#label],
)

#let card(title, body, accent: forest, background: parchment) = block(
  width: 100%,
  inset: 11pt,
  radius: 10pt,
  fill: background,
  stroke: 0.7pt + accent.transparentize(72%),
)[
  #text(size: 11pt, weight: "bold", fill: accent)[#title]
  #v(4pt)
  #set text(size: 9pt, fill: ink)
  #body
]

#let callout(title, body, accent: terracotta) = block(
  width: 100%,
  inset: 11pt,
  radius: 9pt,
  fill: accent.transparentize(88%),
  stroke: (left: 3pt + accent),
)[
  #text(size: 10pt, weight: "bold", fill: accent)[#title]
  #v(3pt)
  #text(size: 9pt, fill: ink)[#body]
]

#let metric(value, label, accent: forest) = box(
  width: 100%,
  inset: 9pt,
  radius: 9pt,
  fill: accent.transparentize(90%),
  stroke: 0.6pt + accent.transparentize(72%),
)[
  #align(center)[
    #text(font: "SF Pro Rounded", size: 19pt, weight: "bold", fill: accent)[#value]
    #linebreak()
    #text(size: 8.5pt, fill: muted)[#label]
  ]
]

#let flow-step(number, title, detail, color: moss) = block(
  width: 100%,
  inset: 8pt,
  radius: 8pt,
  fill: color.transparentize(91%),
  stroke: 0.55pt + color.transparentize(72%),
)[
  #grid(
    columns: (24pt, 1fr),
    gutter: 7pt,
    align: (center, left),
    box(width: 22pt, height: 22pt, radius: 999pt, fill: color)[
      #align(center + horizon, text(size: 8pt, weight: "bold", fill: white)[#number])
    ],
    [
      #text(size: 9.5pt, weight: "bold", fill: color)[#title]
      #linebreak()
      #text(size: 8pt, fill: muted)[#detail]
    ],
  )
]

#let status-row(name, state, evidence, next, color, background) = (
  [#strong[#name]],
  [#tag(state, color: color, background: background)],
  [#evidence],
  [#next],
)

// Cover
#set page(header: none, footer: none, margin: 0mm)
#block(width: 100%, height: 297mm, fill: field)[
  #place(top + right, dx: -13mm, dy: 13mm,
    circle(radius: 43mm, fill: sprout.transparentize(85%)))
  #place(bottom + left, dx: 9mm, dy: -9mm,
    circle(radius: 55mm, fill: sunlight.transparentize(88%)))
  #place(top + left, dx: 19mm, dy: 21mm)[
    #tag("启迪赛道 · 复赛开发版", color: terracotta, background: pale-orange)
  ]
  #align(center + horizon)[
    #image("../PlantQuest/Assets.xcassets/AppIcon.appiconset/app-icon-light.png", width: 43mm)
    #v(8mm)
    #text(font: "Songti SC", size: 34pt, weight: "bold", fill: forest)[探植记]
    #v(1mm)
    #text(font: "New York", size: 20pt, weight: "semibold", fill: moss)[PlantQuest]
    #v(7mm)
    #text(size: 14pt, weight: "bold", fill: ink)[移动端校园自然探究学习系统]
    #v(2mm)
    #text(size: 10pt, fill: muted)[详细产品、交互、视觉与技术设计文档]
    #v(13mm)
    #box(width: 132mm, inset: 12pt, radius: 11pt, fill: white.transparentize(25%), stroke: 0.7pt + line-color)[
      #grid(
        columns: (34mm, 1fr),
        row-gutter: 5pt,
        text(size: 9pt, weight: "bold", fill: muted)[文档版本], [v1.0 · 当前实现基线],
        text(size: 9pt, weight: "bold", fill: muted)[代码基线], [codex/brand-auth-profile-polish · eea70d0],
        text(size: 9pt, weight: "bold", fill: muted)[设计设备], [iPhone 15 Pro · 竖屏优先],
        text(size: 9pt, weight: "bold", fill: muted)[团队], [feelody · 谢天泓 / 章涵越],
        text(size: 9pt, weight: "bold", fill: muted)[院校 / 指导], [同济大学 · 朱宏明],
        text(size: 9pt, weight: "bold", fill: muted)[更新日期], [2026 年 8 月 7 日],
      )
    ]
  ]
  #place(bottom + center, dy: -14mm)[
    #text(size: 8.5pt, fill: muted)[“不是告诉学生答案，而是让学生知道自己为什么这样判断。”]
  ]
]

#pagebreak()
#set page(
  margin: (top: 20mm, bottom: 19mm, x: 19mm),
  header: context [
    #set text(font: "PingFang SC", size: 8pt, fill: muted)
    #grid(columns: (1fr, auto), [探植记 PlantQuest · 详细设计文档], [当前实现基线 · 2026.08])
    #v(3pt)
    #line(length: 100%, stroke: 0.45pt + line-color)
  ],
  footer: context [
    #line(length: 100%, stroke: 0.45pt + line-color)
    #v(4pt)
    #grid(
      columns: (1fr, auto),
      text(font: "PingFang SC", size: 8pt, fill: muted)[同济大学 · feelody],
      text(font: "SF Pro Text", size: 8pt, fill: muted)[#counter(page).display("1")],
    )
  ],
)

= 文档说明

#grid(
  columns: (1fr, 1fr, 1fr),
  gutter: 9pt,
  metric("20", "当前本地植物条目", accent: moss),
  metric("3", "可复用任务模板", accent: terracotta),
  metric("3", "可完整演示案件", accent: sky),
)

#v(8pt)

#card([文档目的], [
  本文档以当前 SwiftUI 工程为事实来源，统一说明产品目标、学生端与教师端信息架构、现场探究流程、AR 行为、内容系统、数据持久化、视觉规范、隐私与验收标准。它既用于团队继续开发，也用于复赛答辩时解释“为什么这样设计”。
])

#v(7pt)

#callout([状态口径], [
  *已实现*表示代码中已有完整入口和本地状态闭环；*部分实现*表示已有可运行原型，但仍需真机、内容或后端增强；*规划*表示本文件规定了目标行为，当前代码尚未提供完整实现。文档不把演示素材、静态种子数据或未来能力描述为已上线服务。
])

== 阅读对象

#table(
  columns: (28mm, 1fr, 1fr),
  table.header([*对象*], [*主要关注章节*], [*使用方式*]),
  [产品 / 参赛团队], [1–7 章], [统一价值主张、演示故事和功能边界],
  [视觉 / 交互设计], [5、8、9 章], [作为页面层级、控件状态和动效基线],
  [iOS 开发], [6、10–13 章], [作为状态机、模型、权限和验收依据],
  [教师 / 评委], [2–7、14 章], [理解学习过程、创新点与可行性],
)

== 事实来源

- 2026 年初赛《探植记 PlantQuest 作品说明文档》。
- 当前工程的 SwiftUI、ARKit、RealityKit、MapKit、SwiftData 与本地内容代码。
- 当前离线内容目录、20 种校园植物资料和 3 类任务模板。
- iPhone 15 Pro 演示基线与 iPhone 17 Pro 模拟器视觉回归结果。

#pagebreak()

= 目录

#outline(title: none, depth: 3, indent: auto)

#pagebreak()

= 产品定义

== 一句话定义

#block(width: 100%, inset: 14pt, radius: 12pt, fill: forest)[
  #align(center)[
    #text(font: "Songti SC", size: 17pt, weight: "bold", fill: white)[
      把真实校园变成一间可观察、可比较、可解释的自然探究教室
    ]
  ]
]

探植记不是“拍照识花工具”的儿童版。识别只负责缩小候选范围，学生必须通过叶形、叶缘、叶序、叶脉、树皮、花果、环境与时间等可观察证据，提出假设、比较候选、排除干扰并说明依据。移动设备的价值不是替代自然，而是提供现场取景、空间标记、过程记录、即时反馈和长期复访。

== 核心问题

#grid(
  columns: (1fr, 1fr),
  gutter: 10pt,
  card([现实问题], [
    - 学生对校园植物有好奇心，却缺少持续观察方法。
    - 传统识别工具直接给名称，容易“查完即走”。
    - 科普内容常为单向展示，手机没有成为现场工具。
    - 教师难以快速发布可执行、可评价的自然观察任务。
  ], accent: terracotta, background: pale-orange),
  card([设计回应], [
    - 先提出临时假设，再收集身份印记。
    - 每条证据都要求学生描述与判断。
    - AR 标记、相机取景与传感器反馈服务现场行动。
    - 模板与本地知识库共同生成可扩展任务。
  ], accent: moss, background: pale-green),
)

== 产品公式

#grid(
  columns: (1fr, auto, 1fr, auto, 1fr),
  gutter: 7pt,
  align: horizon,
  card([可控知识库], [20–30 种校园高频植物；每项资料必须可在现场观察。], accent: moss),
  text(size: 17pt, weight: "bold", fill: sunlight)[×],
  card([探究任务模板], [固定观察步骤与反馈逻辑，植物和故事线作为内容参数。], accent: terracotta),
  text(size: 17pt, weight: "bold", fill: sunlight)[×],
  card([移动端现场工具], [相机、AR、定位、触觉和本地记录形成行动闭环。], accent: sky),
)

#align(center)[#text(size: 18pt, weight: "bold", fill: forest)[↓]]
#align(center)[#tag("形成可解释的探究过程，而非一次答案", color: forest, background: pale-green)]

== 设计原则

#table(
  columns: (26mm, 38mm, 1fr),
  table.header([*原则*], [*禁止的捷径*], [*界面与交互要求*]),
  [过程优先], [识别后直接显示正确答案], [必须经过观察、描述、比较和解释，结果页展示证据链。],
  [现场优先], [用长篇文字替代真实观察], [每一步给出明确动作、距离、对象和完成条件。],
  [假设可逆], [一次点击锁死答案], [候选、排除与证据关系均可修改，直到提交结论。],
  [移动增强], [AR 仅作装饰动画], [AR 必须改变学生在现场的观察位置、尺度或顺序。],
  [儿童安全], [诱导提供实名或公开照片], [默认本地身份、本地照片、本地进度；危险植物明确禁止触碰。],
  [降级可用], [无权限或无 LiDAR 时无法继续], [AR→普通相机→现场笔记→离线演示，核心学习目标保持一致。],
)

#pagebreak()

= 用户、角色与使用场景

== 学生角色

#grid(
  columns: (1fr, 1fr),
  gutter: 10pt,
  card([主要用户 · 中小学生], [
    *目标：*在校园里完成一次像侦探一样的自然调查，并知道自己的判断依据。\
    *能力差异：*对植物术语不熟悉，注意力容易被结果和奖励吸引。\
    *设计策略：*短句、一步一动作、图像优先、可撤销、即时反馈，不要求真实姓名和手机号。
  ], accent: moss),
  card([共同使用者 · 家长 / 同伴], [
    *目标：*把散步、公园游玩变成有目标的共同探索。\
    *设计策略：*不依赖竞争排名；允许复访同一植物；通过本地记录讨论“哪里变了、为什么”。
  ], accent: sky),
)

== 教师角色

#card([科学教师 / 自然教育组织者], [
  *目标：*建立班级、发布适合本校植物的任务、查看学生的观察与证据、按过程给出反馈。教师需要看到学生“观察了什么、依据是什么”，而不只是最后答案。当前版本已实现本机课堂、任务发布、提交版本和四维度评分原型；跨设备实时同步属于后续服务端能力。
], accent: terracotta, background: pale-orange)

== 典型场景

#table(
  columns: (24mm, 28mm, 1fr, 34mm),
  table.header([*场景*], [*触发者*], [*关键行为*], [*成功标志*]),
  [课堂任务], [教师], [发布案件→学生加入班级→到指定地点观察→提交调查档案→教师评价], [证据链完整、过程可复盘],
  [校园自由观察], [学生], [选择 AR / 相机 / 笔记→提出临时假设→记录特征→保存或复访], [没有任务也能积累自然手账],
  [比赛演示], [讲解者], [显式选择 AR 演示或离线演示；跳过拍照但不跳过观察与推理], [示例照片不泄漏到普通模式],
  [家庭散步], [家长 / 学生], [在公园记录一株植物，之后按季节重访], [能比较两次记录的变化],
)

== 儿童使用边界

- 不以公开社区、陌生人互动或连续签到维持活跃。
- 不要求真实姓名、手机号、精确家庭地址。
- 不鼓励采摘、攀爬、入口尝或触摸未知植物。
- 位置仅用于展示调查点和估算距离，不持续追踪或上传。
- 相机默认只保存经过隐私处理的本地证据照片。

#pagebreak()

= 信息架构

== 角色入口

#grid(
  columns: (1fr, 12pt, 1fr),
  gutter: 8pt,
  card([学生端], [
    *探案*：当前委托、校园地图、班级任务、存档。\
    *记录*：自由观察、复访、调查档案、等级与徽章。\
    *图鉴*：20 种校园植物与已发现状态。\
    *我的*：身份、班级、头像、设置、数据管理。
  ], accent: moss),
  align(center + horizon)[#text(size: 18pt, fill: sunlight)[↔]],
  card([教师端], [
    *课堂*：班级码、参与人数、进行中与已结束任务。\
    *任务*：从模板化任务库发布案件。\
    *作品*：查看提交版本和过程档案。\
    *我的*：教师资料、设置与本地数据管理。
  ], accent: terracotta),
)

== 顶层导航约束

- 一个 App 内区分身份，不拆分学生版与教师版。
- 当前身份决定根 TabView；退出后必须回到身份选择，不得静默登录上次账号。
- 设置入口位于“我的”的导航区，不独占首页主视觉。
- “输入班级码”只出现在班级管理流程；未加入班级时首页不展示不存在的课堂任务。
- 任务与自由观察分离：自由观察不增加“已完成案件”，任务示例素材不进入自由观察。

== 关键对象关系

#grid(
  columns: (1fr, 18pt, 1fr, 18pt, 1fr),
  gutter: 5pt,
  flow-step("A", [身份], [学生或教师；本地保存，可显式切换与删除。], color: iris),
  align(center + horizon)[#text(fill: muted)[→]],
  flow-step("B", [内容], [植物知识库、任务模板、案件与证据。], color: moss),
  align(center + horizon)[#text(fill: muted)[→]],
  flow-step("C", [过程记录], [会话、照片、观察、推理、提交与复访。], color: terracotta),
)

#v(7pt)

#callout([导航防御性要求], [
  页面推进时仅目标页面从右侧覆盖，当前页面保持静止；返回时仅当前页面向右退出。转场底层持续显示当前页面或同色渐变，不允许闪白、暴露其他页面或出现无响应的伪设置图标。
], accent: iris)

#pagebreak()

= 学生端完整体验

== 首次启动与身份

#grid(columns: (1fr, 1fr), gutter: 9pt,
  flow-step("1", [品牌开屏], [仅在实际初始化期间显示；无需加载时快速通过。], color: forest),
  flow-step("2", [横向介绍], [每屏一个价值点；最后一屏“接受委托”。单屏不纵向滚动。], color: moss),
  flow-step("3", [创建学生资料], [头像、昵称、年级均可选；一屏完成并支持跳过。], color: sky),
  flow-step("4", [进入探案首页], [显示快速开始、当前案件与明确下一步。], color: terracotta),
)

账号是“保存在本机的使用身份”，不是云账号。用户可保存多个学生 / 教师资料、切换资料、退出登录、删除本地身份；删除身份不得隐式删除调查存档，删除存档则需要单独确认。

== 学生首页

#table(
  columns: (32mm, 1fr, 1fr),
  table.header([*区域*], [*显示逻辑*], [*主要操作*]),
  [品牌与等级], [Logo、昵称、当前等级；设置不喧宾夺主], [打开个人页或等级说明],
  [主案件卡], [根据未接受 / 进行中 / 已归档动态改变文案], [接受委托、继续调查、查看档案],
  [校园探索地图], [地图点状态随案件变化；拒绝定位仍可使用预置地点], [选择调查点、查看距离与状态],
  [课堂任务], [仅加入班级且教师已发布任务时出现], [查看要求并进入同一调查流程],
  [后续委托], [展示可用模板化案件，不重复主操作], [查看任务简介],
)

== 自由观察模块

自由观察位于“记录”Tab，是任务之外的长期自然手账。它的核心产物是“我在某时某地观察到什么”，不是被系统判定为正确的物种答案。

#grid(columns: (1fr, 1fr, 1fr), gutter: 8pt,
  card([AR 空间观察], [锁定真实植物附近区域，放置观察钉，从轮廓、表面、环境中选择观察镜头。需要 ARKit 真机。], accent: sky),
  card([相机观察], [使用真实相机取景和设备变焦；照片用于候选与记录，不直接定名。], accent: terracotta),
  card([现场笔记], [无需相机权限，仍可提出假设、记录特征、地点和文字。], accent: moss),
)

#v(7pt)

自由观察流程：

#grid(columns: (1fr, 1fr), gutter: 7pt,
  flow-step("1", [选择方式], [明确权限、是否需要真机，以及不会使用示例照片。]),
  flow-step("2", [取得观察对象], [真实 AR / 相机 / 笔记，不允许在普通模式调用演示素材。]),
  flow-step("3", [提出临时假设], [从校园植物候选中选一项，也允许暂不确定。]),
  flow-step("4", [记录可见特征], [叶形、叶缘、叶序、叶脉等；每项附观察方法。]),
  flow-step("5", [补充地点与笔记], [记录环境、时间和未确定之处。]),
  flow-step("6", [保存 / 复访], [保存到本机；可从旧记录发起新观察，旧记录不被覆盖。]),
)

删除自由观察时同时删除其唯一照片文件；删除操作需要确认且不影响任务档案。

#pagebreak()

= 任务系统与学习过程

== 通用任务状态机

#grid(columns: (1fr, 1fr, 1fr), gutter: 7pt,
  flow-step("01", [接受委托], [知道委托人、角色、风险和调查方法。], color: terracotta),
  flow-step("02", [前往现场], [地图选择调查点；真实、AR 演示、离线演示路径清晰分开。], color: sky),
  flow-step("03", [认识植物], [照片仅生成候选；学生完成身份印记核对。], color: moss),
  flow-step("04", [逐条找线索], [每条线索对应现场动作、观察镜头和知识揭示。], color: forest),
  flow-step("05", [复核证据], [定位细节→用话描述→联系知识→留待推理。], color: iris),
  flow-step("06", [模板工作台], [按任务类型完成对照、季节变化或相似种比较。], color: terracotta),
  flow-step("07", [建立证据链], [选择候选，并将每条证据标为支持、冲突或不确定。], color: moss),
  flow-step("08", [空间结案], [回看现场关系，确认解释边界。], color: sky),
  flow-step("09", [生成档案], [保存证据、学生原话、推理与可再次观察的知识。], color: forest),
)

用户可以返回上一步且不丢失已记录证据；中途退出时提供“保存并离开”“离开但不保存”“继续调查”。新建存档不会删除旧存档，旧存档可在管理界面单独删除。

== 认识植物：先假设，再核对

#grid(columns: (1fr, 60mm), gutter: 10pt,
  [
    1. 上方完整显示取景照片，下方面板从照片底边开始，禁止覆盖关键观察区域。\
    2. 候选植物并排展示，标题为“暂时假设”，避免制造系统已识别成功的错觉。\
    3. 学生依次收集叶形、叶缘、叶序、叶脉四枚身份印记。\
    4. 每记录一项，候选匹配信息才发生变化；允许随时更换假设。\
    5. 完成四项后打开知识卡，要求学生说明选择依据。
  ],
  image("../PlantQuest/Assets.xcassets/PlantChineseElm.imageset/plant-chinese-elm.jpg", width: 100%, height: 50mm, fit: "cover"),
)

#callout([识别能力边界], [
  当前版本使用策展候选而非训练完成的通用植物识别模型。正式识别模块的输出也只能是 2–4 个候选及置信提示，不能绕过身份印记流程直接显示物种答案。
], accent: terracotta)

== 证据复核的四步结构

#table(
  columns: (24mm, 1fr, 1fr),
  table.header([*步骤*], [*学生动作*], [*系统反馈*]),
  [定位细节], [缩放或对准叶脉、叶柄、缺口、地面痕迹等区域], [说明应观察的对象，不评价结论],
  [用话描述], [从符合照片的描述中选择，或形成简短记录], [保存学生原话，错误选项说明观察差异],
  [联系知识], [理解该特征能支持什么、不能证明什么], [提供知识边界，防止单条证据过度推断],
  [留待推理], [把证据送入推理工作台], [不在现场阶段公布“正确嫌疑对象”],
)

== 推理工作台

推理不再用四个含义不明的“支持”按钮。每个候选对象都需要对每条线索作出一项可撤销判断：*支持*、*冲突*或*证据不足*。系统同时展示判断理由和矛盾提醒。只有选定一个当前最合理解释，并处理所有候选与关键证据后，才能提交证据链。

#grid(columns: (1fr, 1fr), gutter: 9pt,
  card([学生看到什么], [候选卡、行为特征、与四条现场证据的关系、仍然缺失的证据、当前解释摘要。], accent: moss),
  card([学生学到什么], [结论不是“票数最多”，而是能解释更多证据、产生更少冲突，同时承认不确定性。], accent: iris),
)

= 三类任务模板与故事线

== 模板 A：身份推理

#card([叶缘失踪案], [
  *委托人：*校园园艺师周老师　*角色：*痕迹调查员　*地点：*林荫道。\
  学生先确认宿主植物，再观察叶缘缺口、近地叶片、周围湿度和虫体线索，通过对照完整叶与受损叶，判断机械损伤、毛毛虫、甲虫、蜗牛或蛞蝓等解释的合理性。
], accent: terracotta, background: pale-orange)

固定步骤为“认宿主→找痕迹→做对照→验解释”。反馈规则是每条线索只改变候选可信度，不直接公布答案。旗舰演示包含 4 条证据、4 个候选和完整档案输出。

== 模板 B：季节变化

#card([提前到来的春天], [
  *委托人：*校园物候记录组　*角色：*季节记录员　*地点：*科学楼南侧。\
  学生寻找同种植物，记录芽鳞、嫩叶、朝向与微环境，并把本次照片和历史基线叠层比较。目标是区分物种差异、个体差异和环境造成的时间差。
], accent: sky, background: pale-blue)

固定步骤为“找同种→记芽叶→比方向→说变化”。必须先描述变化，再联系光照、温度和位置，避免从预设原因倒推证据。

== 模板 C：相似种辨认

#card([长得很像的陌生人], [
  *委托人：*植物社标本室　*角色：*身份核验员　*地点：*图书馆花园。\
  学生一次比较一项稳定特征，记录叶序、叶缘、叶脉和质感，逐步排除相似植物。颜色与大小只能作为提示，不能单独进入最终证据链。
], accent: iris)

固定步骤为“设样本→逐项看→排差异→讲依据”。轮廓叠层支持平移、旋转、缩放与拉伸，判定只在可见轮廓附近发生，不能把整个画布误判为有效轨迹。

== 模板扩展规范

#table(
  columns: (30mm, 1fr, 1fr),
  table.header([*字段*], [*必填内容*], [*校验规则*]),
  [学习目标], [一句可观察、可解释的能力目标], [不能只写“认识某植物”],
  [故事框架], [委托人、学生角色、现场风险、结案语], [故事必须驱动观察动作],
  [四步 Playbook], [每步标题、图标、动作与完成条件], [顺序固定但内容可参数化],
  [证据任务], [故事节点、标记名、观察提示、知识揭示、推荐镜头], [每条证据都能独立复核],
  [候选与推理], [推荐候选、干扰候选、支持 / 冲突关系], [所有引用 ID 必须存在且双向有效],
  [降级路径], [AR、相机、笔记或演示替代], [降级不能删除核心推理步骤],
)

= AR、相机与传感器设计

== AR 的教育作用

AR 不是把三维叶子贴在镜头里，而是把“在哪里看、从什么尺度看、下一条线索在哪里”变成空间任务。学生必须移动身体、调整距离并主动标记真实对象。

#grid(columns: (1fr, 1fr, 1fr), gutter: 8pt,
  card([任务标记], [在真实调查区域锁定空间锚点，标明本轮调查范围。], accent: sky),
  card([观察钉], [学生在真实叶片、树皮或地面附近放置线索钉，记录“我在哪里发现”。], accent: terracotta),
  card([虚拟放大镜], [切换轮廓、表面和环境镜头，改变观察提示与知识揭示。], accent: moss),
)

== AR 状态机

#table(
  columns: (29mm, 1fr, 1fr),
  table.header([*状态*], [*画面提示*], [*进入下一状态条件*]),
  [寻找平面], [缓慢移动镜头，对准地面、树皮或纹理区域], [射线检测到稳定平面],
  [锁定区域], [轻点真实位置，放置调查标记], [空间锚点创建成功],
  [寻找线索], [沿光点方向转动；提示距离与方向], [学生放置本条观察钉],
  [调整距离], [#raw("> 1.15 m") 靠近；#raw("< 0.20 m") 后退；方向点积 #raw("< 0.72") 时转动], [距离和方向连续两个采样周期稳定],
  [选择镜头], [轮廓 / 表面 / 环境及其用途], [选择与证据任务匹配的观察镜头],
  [记录证据], [只截取指示框内区域并进入证据复核], [照片质量可用或学生选择重拍],
)

== LiDAR 与普通机型

- 支持 Scene Reconstruction 的设备启用网格；支持 Scene Depth / Smoothed Scene Depth 时启用深度语义。
- 当前深度信息用于追踪稳定与能力探测，尚不生成精确尺寸或科学测量结论。
- 普通机型使用平面检测、图像观察和人工判断完成同一任务。
- 所有 AR 页面必须提供恢复追踪、重新定位、普通相机和离线演示路径。

== 相机与证据取景

- 指示框是唯一证据裁切区域，不能错误截取屏幕顶部。
- 设备变焦必须落在相机支持范围内，界面缩放与实际镜头变焦一致。
- 照片质量检查覆盖曝光、清晰度与主体边界；反馈描述“哪里需要重拍”，不使用模糊的成功 / 失败。
- 隐私处理保留证据框内细节，弱化框外可能出现的人脸、文字和环境信息。

== 演示模式隔离

#callout([硬性规则], [
  只有用户明确选择“AR 演示任务”或“离线演示任务”时，QuestSession.usesPresetMedia 才能为 true。AR 演示仍需要真实锁定区域和放置观察钉，只在拍照节点载入示例证据；普通任务和自由观察永远不得访问示例照片。
], accent: danger)

#pagebreak()

= 教师端设计

== 教师工作台信息架构

#grid(columns: (1fr, 1fr), gutter: 9pt,
  card([课堂], [班级码、进行中任务、参与人数、提交总数、已结束任务和演示课堂入口。], accent: sky),
  card([任务], [从任务库选择案件并发布到当前班级；重复发布需要状态提示。], accent: terracotta),
  card([作品], [按任务查看学生提交，保留每次提交版本，进入过程档案。], accent: moss),
  card([我的], [教师头像与资料、设置、身份切换、删除教师资料与本地数据。], accent: iris),
)

== 班级与任务规则

1. 教师首次进入时创建或恢复一个本机班级，生成唯一班级码。
2. 学生只能在“我的→班级管理”输入班级码；成功加入后，教师发布的任务才出现在学生首页。
3. 发布任务时生成 ClassroomAssignment，包含班级、案件、发布者、代码、时间与 active / closed 状态。
4. 关闭任务不会删除历史提交；可重新开放。
5. “载入演示课堂”必须显式触发且幂等，生成的演示成员、任务和提交立刻可见。

== 作品与评价

#table(
  columns: (29mm, 1fr, 1fr),
  table.header([*评价维度*], [*教师检查内容*], [*四级量规含义*]),
  [观察], [是否描述了真实可见特征，而非直接写结论], [需要补充→基本完整→证据充分→推理出色],
  [证据], [照片、对照、位置和观察记录是否对应], [同左],
  [推理], [支持、冲突和不确定是否被解释], [同左],
  [评语], [指出下一次如何观察，而非只判断对错], [自由文本，保存复核时间],
)

每次重新提交生成新的 version，不覆盖旧版本。教师可以对某一版本评分，学生档案仍保留原始 QuestSession，以便回看当时的证据与推理状态。

== 当前边界

#callout([本机原型，而非线上课堂], [
  当前 ClassroomStore 使用 UserDefaults 保存班级、成员、任务、提交与评价，能够完成一台设备上的完整演示。真实多设备课堂仍需要身份认证、云数据库、邀请码校验、离线冲突合并和教师权限控制。
], accent: terracotta)

#pagebreak()

= 植物知识库设计

== 当前覆盖

当前运行时内容由 JSON 目录中的 8 种特色植物，加上 12 种校园补充植物组成，共 20 种，达到第一阶段 20–30 种高频植物的下限。特色植物配有正式照片；补充条目在学校尚未提供本地核验照片时使用明确的插画式占位，避免把通用照片冒充该物种。

#table(
  columns: (1fr, 1fr, 1fr, 1fr),
  table.header([*特色植物*], [*特色植物*], [*补充植物*], [*补充植物*]),
  [榆树], [悬铃木], [樱花], [垂柳],
  [银杏], [玉兰], [栾树], [紫叶李],
  [香樟], [桂花], [鸡爪槭], [雪松],
  [女贞], [枇杷], [水杉], [广玉兰],
  [], [], [海棠], [紫薇],
  [], [], [冬青], [夹竹桃],
)

== 单个植物资料字段

#table(
  columns: (30mm, 1fr, 1fr),
  table.header([*字段组*], [*内容*], [*使用位置*]),
  [身份], [中文名、学名、简要摘要、稳定图标], [候选卡、图鉴、调查档案],
  [叶片], [叶形、叶缘、叶序、叶脉、综合描述], [认识植物、相似种比较],
  [其他形态], [树皮、花果], [身份核对、季节任务],
  [时间环境], [季节、栖息地], [物候复访、环境解释],
  [比较学习], [易混种差异、下一次观察提示], [知识卡、任务反馈],
  [内容关联], [图片名、关联案件 ID], [资源加载、图鉴与案件互链],
)

== 内容质量规则

- 特征必须是学生在不采摘、不破坏植物的前提下可以观察的。
- 不把单一颜色作为稳定鉴定依据；颜色应与叶序、叶缘、叶脉等交叉验证。
- 有毒或刺激性植物必须在 observationTip 中给出明确安全规则。
- JSON schemaVersion 当前为 1；案件 ID 和植物 ID 必须存在且唯一。
- 案件引用的植物、嫌疑对象、证据推理关系必须有效；植物与案件关联必须双向一致。
- 本地目录验证失败时回退到内置安全内容，不向用户展示半成品条目。

== 扩展到 30 种的流程

1. 教师或团队选取本校高频植物，完成现场核验和安全审查。
2. 按字段模板撰写可观察特征，避免百科式长文。
3. 拍摄正面、背面、树皮、花果和整体生境照片并确认授权。
4. 将条目加入本地目录，运行唯一性、引用关系和完整性测试。
5. 至少绑定一个自由观察挑战；成熟后再绑定任务模板。

#pagebreak()

= 数据模型与持久化

== 核心模型

#table(
  columns: (36mm, 1fr, 1fr),
  table.header([*模型*], [*职责*], [*关键字段*]),
  [PlantProfile], [校园植物知识条目], [形态、季节、环境、比较、图片、案件关联],
  [Quest], [模板化案件内容], [模板、故事、植物、证据、嫌疑对象、推理关系],
  [QuestSession], [一次可恢复的调查过程], [阶段、证据、照片、学生原话、候选、推理、模式、时间],
  [PlantObservationRecord], [任务外的一次自由观察], [来源、临时假设、特征、笔记、地点、照片、复访来源],
  [ClassroomAssignment], [教师发布到班级的任务], [班级、案件、代码、发布者、状态],
  [ClassroomSubmission], [学生提交的不可覆盖版本], [任务、学生别名、完整会话、版本、教师评价],
  [InvestigatorProfile], [本机学生 / 教师身份], [角色、昵称、头像、年级等],
)

== 持久化架构

#grid(columns: (1fr, 16pt, 1fr, 16pt, 1fr), gutter: 5pt,
  card([视图层], [SwiftUI 页面只通过 ObservableObject 读取或修改状态。], accent: sky),
  align(center + horizon)[#text(fill: muted)[→]],
  card([状态层], [AppState、ProfileStore、ClassroomStore 维护业务不变量。], accent: moss),
  align(center + horizon)[#text(fill: muted)[→]],
  card([本地存储], [SwiftData 为主进度库，UserDefaults 为回退；照片存储在受保护文件路径。], accent: terracotta),
)

ProgressSnapshot 当前保存：已接受 / 已完成案件、证据数量、照片路径、发现植物、季节复访、完成会话、活动会话、保留存档和自由观察。解码对新增字段提供默认值，保证旧存档可以继续读取。

== 存档规则

- 同一案件只有一个当前活动会话，但可保留多个旧存档。
- 新建调查前可选择载入上次存档或创建新存档；新建不会删除旧存档。
- “离开但不保存”只丢弃本次未提交状态。
- 完成案件只奖励一次经验，重复查看档案不重复计数。
- 删除本地账号与删除调查数据是两个独立危险操作。
- 主存储失败时读取 / 写入 UserDefaults 回退，避免启动卡死。

== 未来服务端边界

云端同步只接管班级、任务、提交和可选备份，不改变离线优先原则。图片上传必须由学校 / 家长策略显式允许；服务端使用匿名学生 ID、任务级权限和最小化保留周期。

#pagebreak()

= 视觉设计系统

== 风格定义

视觉关键词为“自然调查档案、校园植物、温暖纸张、清晰工具”。背景不是纯白，也不使用大面积高饱和渐变；高饱和色只承担操作和状态强调。纸张纹理必须叠加在语义背景色上，深色模式不能被浅色位图覆盖。

== 色彩令牌

#table(
  columns: (28mm, 24mm, 1fr, 1fr),
  table.header([*令牌*], [*浅色值*], [*用途*], [*深色策略*]),
  [Forest], [#raw("#244D33")], [标题、主按钮、成功状态], [转为浅草绿文字；实心按钮仍保持稳定深绿],
  [Moss], [#raw("#4F7A42")], [次级操作、步骤进度], [提高明度至可读范围],
  [Sprout], [#raw("#9BC45A")], [成长、已完成、轻背景], [降低饱和并保持对比],
  [Sunlight], [#raw("#EDB847")], [当前步骤、提示、奖励], [保持暖黄，避免大面积铺底],
  [Sky], [#raw("#38878F")], [教师、空间与信息状态], [提升明度],
  [Iris], [#raw("#6E5CA6")], [特殊任务、比较工具], [提升明度],
  [Terracotta], [#raw("#BD6138")], [委托、关键提醒、演示入口], [转为更亮橙红],
  [Field Paper], [#raw("#F5F2E6")], [主背景、底部工作台], [转为 #raw("#1F261A") 附近深色纸面],
  [Ink], [#raw("#17351F")], [正文与关键数字], [转为暖白文字],
)

== 尺寸与间距

#grid(columns: (1fr, 1fr, 1fr), gutter: 8pt,
  metric("6·10·16·24·32", "基础间距序列（pt）", accent: moss),
  metric("18", "手机屏幕水平边距（pt）", accent: terracotta),
  metric("52", "主要控件最小高度（pt）", accent: sky),
)

- 常规卡片圆角 22pt，主操作圆角 18pt；大面板 26–30pt。
- iPhone 主内容列保持单列，iPad 最大内容宽度约 720pt。
- 点击目标至少 44×44pt；重要操作使用整行按钮。
- 图片与信息面板不得无意重叠。若采用上下结构，面板顶边必须不小于照片底边。
- 页面优先在一屏表达单个决策；内容较多时使用内部滚动，不把关键操作推到不可见位置。

== 字体层级

#table(
  columns: (28mm, 32mm, 1fr),
  table.header([*层级*], [*建议样式*], [*用途*]),
  [品牌 / 案件标题], [Serif / Rounded Bold，28–34pt], [增强叙事和自然档案感],
  [页面标题], [Title / Bold，24–28pt], [一屏一个明确问题],
  [卡片标题], [Headline / Bold，17–20pt], [动作对象与状态],
  [正文], [Body / Regular，15–17pt], [说明与观察记录],
  [标签], [Caption / Bold，11–13pt], [步骤、数量、状态，不承载长句],
)

== 图标与 Logo

- Logo 使用透明背景的品牌图形或代码绘制的矢量标记，不把带底色的位图当作透明 Logo。
- AR 入口使用清晰的取景框 / 空间标记符号，禁止在小尺寸按钮中使用细节密集、易糊成白块的图标。
- 图标必须与实际行为一致；无法点击的齿轮、分享或测试图标不得出现。
- 徽章采用扁平材质、清晰轮廓和少量高光，不使用伪 3D 金属堆叠。

= 动效与转场

== 动效令牌

#table(
  columns: (28mm, 25mm, 1fr),
  table.header([*名称*], [*时长*], [*用途*]),
  [Press], [0.15s], [按钮按压反馈，缩放不小于 0.985],
  [Selection], [0.24s], [候选、标签、单项状态切换],
  [Reveal], [0.39s], [知识卡、反馈与解释出现],
  [Page], [0.50s], [目标页面覆盖式推进与返回],
  [Entrance], [0.58s], [首屏或关键内容分层进入],
  [Interactive], [弹簧 0.52 / 阻尼 0.88], [手势跟随、可中断返回],
)

== 页面转场规范

- 前进：当前页面完全静止，目标页面从右侧覆盖进入；底层使用当前页面或连续渐变。
- 返回：仅当前目标页面向右退出，下层页面不发生反向平移。
- 左缘返回手势：从屏幕左侧向中间拖动，位置、透明度和速度随手指连续变化；松手后按位移 / 速度完成或取消。
- 禁止白闪、交叉暴露无关页面、动画结束后跳帧或重复触发。
- Reduce Motion 开启时改为 0.16s 淡入淡出，不依赖大范围位移表达状态。

== 微交互

- 选择候选：颜色、描边、勾选与轻触觉同时变化。
- 收集证据：观察钉落位→镜头选择→取景框稳定→快门→证据卡进入手账。
- 推理关系：支持 / 冲突 / 不确定切换时显示理由，不用无意义数字增长。
- 完成案件：先展示证据链，再展示经验和徽章；奖励不得抢在学习反馈之前。

#pagebreak()

= 隐私、安全与防御性设计

== 权限请求

#table(
  columns: (26mm, 1fr, 1fr),
  table.header([*权限 / 能力*], [*请求前说明*], [*拒绝后的可用路径*]),
  [相机], [用于记录植物线索；照片默认只保存在本机], [现场笔记、离线演示、稍后在设置开启],
  [位置], [仅显示附近校园调查点和估算距离], [预置校园地图与手动选择调查点],
  [AR], [需要移动镜头和锁定区域；不自动识别人], [普通相机观察或离线演示],
  [相册], [仅用户主动选择自定义头像时访问], [使用内置头像],
)

权限弹窗只能在用户点击相关功能后出现；首次启动不连续轰炸权限请求。

== 数据与身份

- 本地身份允许昵称和默认头像，不要求实名。
- 自定义头像、证据照片和观察笔记默认只存本机。
- 删除身份、删除存档、删除自由观察均有明确对象和不可逆提示。
- 教师资料删除按钮必须在自身容器内对齐，不得因安全区或动态字体错位。
- 设置中的操作音效、自然环境声和触觉反馈集中管理，不使用单独悬浮音频按钮。

== 现场安全

- 开始任务前用简短弹窗提示不采摘、不入口、不攀爬和注意道路环境；不把“守则”作为首页孤立大卡片。
- 对夹竹桃等有毒植物强制显示“只观察和拍照，禁止触摸、折取或闻尝”。
- AR 期间如果光线不足、移动过快、纹理不足、追踪中断或重定位，必须给出可执行建议。
- 相机或 AR 中断时，只取消未提交的实时取景，不清除已经保存的证据与推理。

== 无障碍

- 支持 Dynamic Type；无障碍字号下多列卡片转为单列。
- 支持 Reduce Motion、Reduce Transparency 与 Increased Contrast。
- 状态不可只靠颜色表达；同时使用文字、图标、形状或勾选。
- 图片提供功能性替代说明；装饰性植物图形隐藏于辅助技术。
- 可交互轮廓工具为旋转、重置等动作提供明确无障碍标签。

#pagebreak()

= 当前实现状态

#table(
  columns: (33mm, 22mm, 1fr, 1fr),
  table.header([*能力*], [*状态*], [*当前证据*], [*下一步*]),
  ..status-row([学生 / 教师身份], [已实现], [单 App 角色切换、多本地资料、退出与删除], [真机回归多个身份组合], moss, pale-green),
  ..status-row([学生四 Tab], [已实现], [探案、记录、图鉴、我的], [继续统一空状态和动态字体], moss, pale-green),
  ..status-row([自由观察], [已实现], [AR / 相机 / 笔记、临时假设、保存、复访、删除], [补充跨季节对比视图], moss, pale-green),
  ..status-row([模板化任务], [已实现], [3 模板、3 案件、完整会话状态机], [增加学校自定义内容工具], moss, pale-green),
  ..status-row([植物库], [已实现], [20 个离线条目，8 个正式照片资源], [补齐 12 个本校核验照片，扩展到 30 种], moss, pale-green),
  ..status-row([AR 现场], [部分实现], [平面锁定、观察钉、镜头、追踪恢复、能力降级], [iPhone 15 Pro 连续真机压力与户外校准], terracotta, pale-orange),
  ..status-row([LiDAR], [部分实现], [Scene Mesh / Depth 能力启用], [定义教育上有意义且不过度精确的深度反馈], terracotta, pale-orange),
  ..status-row([植物识别], [部分实现], [策展候选与人工特征核对], [接入校园 20–30 种端侧候选模型], terracotta, pale-orange),
  ..status-row([教师课堂], [本机原型], [班级、发布、提交版本、量规评价、演示种子], [建设跨设备认证与同步服务], iris, iris.transparentize(88%)),
  ..status-row([深色 / 无障碍], [已实现], [语义色、动态字体、减弱动态与透明度、高对比], [覆盖全部任务状态的视觉回归], moss, pale-green),
)

== 技术基线

- SwiftUI 应用，iOS 18.0 起；目标设备包含 iPhone 与 iPad，主体验竖屏。
- ARKit + RealityKit：空间追踪、平面检测、锚点、可选网格和深度。
- AVFoundation + Core Image：相机、变焦、质量检查、证据裁切和隐私处理。
- MapKit + CoreLocation：校园调查点和距离提示。
- SwiftData + UserDefaults：韧性本地进度；课堂原型使用 UserDefaults。
- Core Haptics / UIKit feedback + AVFAudio：语义触觉、操作音效和环境声。
- 当前自动化基线包含 69 个业务单元测试，以及关键导航、布局、设置、档案和任务流程 UI 测试。

== 明确不应声称的能力

- 当前没有覆盖所有植物的自动识别模型。
- 当前没有正式线上账号、云端班级或远程推送。
- 当前 LiDAR 不输出科学级尺寸、面积或虫害程度。
- 示例照片只服务显式演示，不代表现场实时识别结果。
- 补充植物没有全部配套正式照片和独立剧情任务。

#pagebreak()

= 测试与验收规范

== 功能验收

#table(
  columns: (35mm, 1fr),
  table.header([*范围*], [*通过条件*]),
  [首次使用], [介绍页不纵向滚动；创建资料一屏完成；跳过后可进入首页。],
  [账号], [退出后回到资料选择；可切换 / 新建；删除身份与删除进度互不混淆。],
  [任务存档], [可载入上次存档或新建；新建不删除旧档；可显式删除旧档。],
  [认识植物], [照片完整显示；观察面板从照片底边开始；四项特征可完成并可更换假设。],
  [证据复核], [四条旗舰证据均有独立交互，照片和提示对齐，无白屏。],
  [推理], [所有候选与线索可建立可撤销关系；提交前解释要求明确。],
  [自由观察], [普通模式无示例照片；记录、复访和删除照片文件完整闭环。],
  [课堂], [学生加入班级后才看见已发布任务；教师演示种子立即可见且不重复。],
)

== 视觉验收

- iPhone 15 Pro 默认字号逐页截图，不允许上 / 下白边、页面整体漂移、内容越界或错误安全区。
- 页面标题、返回 / 关闭按钮和状态栏互不重叠。
- 底部操作区覆盖安全区底色，不露出纯白系统背景。
- 横向候选卡保持紧跟分区标题，不吸收垂直剩余空间。
- 深色模式中正文、卡片和按钮达到可读对比，纸纹不将页面洗白。
- 至少在一个无障碍字号和 iPad 常规宽度复测主要页面。

== AR 真机验收

1. iPhone 15 Pro 连续启动 AR 调查 10 次，无黑屏。
2. 完整演示旗舰案件 20 次，无崩溃、无状态丢失。
3. 室内、树荫、阴天分别检查追踪、重定位和降级路径。
4. 验证指示框裁切区域与保存照片一致。
5. 检查 0.20–1.15m 距离提示与方向阈值在手持抖动下不闪烁。
6. 记录帧率、机身温度与耗电，并准备同版本备用演示视频。

== 回归门槛

- 构建、单元测试与关键 UI 流程必须通过后才能合并。
- 每个已修复的布局问题增加真实几何断言，不只断言文字存在。
- 新增内容必须通过 ID、引用关系、模板完整性和降级路径测试。
- 不允许以“模拟器没有 AR”为理由跳过普通相机和离线路径测试。

#pagebreak()

= 迭代路线图

== P0 · 复赛完整 Demo

- 在 iPhone 15 Pro 真机完成 AR 压力测试与全部关键截图。
- 补齐旗舰案件从委托、认识植物、AR 取证、证据复核、推理到档案的讲解脚本。
- 完成深色模式、动态字号、安全区和横竖屏防御性回归。
- 将 8 种特色植物的正式照片、观察提示和任务引用逐项核验。

== P1 · 过程学习增强

- 建立 20–30 种校园植物端侧候选模型，只输出候选和可观察差异。
- 自由观察增加“同一株植物复访时间线”和两次照片对照。
- 教师端报告强调观察与证据质量，而不是正确率排名。
- 为三个模板各补充 2–3 个参数化案件，验证模板复用成本。

== P2 · 课堂服务化

- 后端身份、学校与班级权限；邀请码一次性校验。
- 任务发布、离线完成、提交同步、版本冲突与教师评价。
- 学校级植物目录与照片审核，不向学生公开精确长期位置轨迹。

== P3 · 自然主题扩展

在植物框架稳定后，复用“知识库 + 模板 + 现场工具”扩展到昆虫、鸟类和季节物候。扩展前提是每个主题仍然能形成真实观察、可逆假设和可解释证据链，而不是简单增加识别类别。

#pagebreak()

= 附录 A：旗舰演示脚本

#table(
  columns: (10mm, 30mm, 1fr, 1fr),
  table.header([*序*], [*页面*], [*讲解重点*], [*评委应看到的操作*]),
  [1], [接受委托], [学生先知道问题与调查方法], [“叶缘失踪案”、委托人、四步方法],
  [2], [现场地图], [真实 / AR 演示 / 离线演示边界透明], [选择“AR 演示任务”],
  [3], [AR 锁定], [手机要求学生在真实空间行动], [锁定区域、放置观察钉、调整距离],
  [4], [认识植物], [照片只给候选], [提出榆树假设，逐项记录身份印记],
  [5], [四条证据], [每条线索都有观察方法与知识边界], [轮廓对齐、背面核对、地面 / 环境观察],
  [6], [对照工作台], [区别规则叶缘与偶发损伤], [平移、旋转、缩放 / 拉伸轮廓],
  [7], [证据链], [学生处理支持、冲突与不确定], [比较四种候选并说明选择],
  [8], [现场结案], [结论来自组合证据，不是一次识别], [生成调查档案],
  [9], [记录 / 教师], [过程可长期保存与评价], [查看档案、切到教师端查看提交],
)

== 演示话术原则

- 说“候选”“临时假设”“观察吻合”，不说“AI 已识别正确答案”。
- 先展示学生动作，再解释技术；AR 的价值必须对应一次移动或观察决策。
- 当使用示例照片时明确说明“只跳过拍照，不跳过观察、比较和推理”。
- 结案时展示学生原话和证据关系，不只展示动物名称与经验值。

= 附录 B：完成定义

当以下条件同时满足时，PlantQuest 的复赛 Demo 才算“完整”：

- 学生能在真实现场完成一次从植物身份到痕迹解释的完整探究。
- AR 至少改变一次观察位置、距离或镜头选择，而非纯视觉装饰。
- 每条证据都保留学生描述，并在推理页发挥明确作用。
- 自由观察在任务之外独立可用，且永不调用演示素材。
- 教师能发布任务、查看完整提交并按过程评价。
- 无相机、无定位、无 AR 或追踪中断时，用户仍能完成核心学习目标。
- 所有重要数据默认保存在本机，危险删除操作清晰可控。
- iPhone 15 Pro 真机上无白屏、白闪、越界、不可点击按钮或遮挡观察图片的问题。

#v(10pt)
#align(center)[
  #box(inset: (x: 18pt, y: 8pt), radius: 999pt, fill: forest)[
    #text(size: 10pt, weight: "bold", fill: white)[观察真实世界 · 形成自己的证据 · 讲清为什么]
  ]
]
