import Foundation

enum SampleContent {
    static let flagshipQuest = Quest(
        id: "case-leaf-edge",
        caseNumber: "案件 01",
        title: "叶缘失踪案",
        hook: "谁咬了这片叶子？",
        location: "林荫道",
        duration: 5,
        evidence: [
            Evidence(
                id: "edge",
                title: "叶缘缺口",
                instruction: "靠近一点，观察缺口的轮廓和边缘。",
                finding: "缺口呈连续弧形，边缘相对平滑。",
                symbol: "viewfinder"
            ),
            Evidence(
                id: "underside",
                title: "叶片背面",
                instruction: "换一个角度，看看叶片背面藏着什么。",
                finding: "没有发现明显虫卵或成群幼虫。",
                symbol: "arrow.triangle.2.circlepath.camera"
            ),
            Evidence(
                id: "ground",
                title: "近地环境",
                instruction: "降低视角，调查植物根部与周围地面。",
                finding: "损伤集中在近地叶片，环境湿润。",
                symbol: "arrow.down.to.line.compact"
            ),
            Evidence(
                id: "control",
                title: "完整对照叶",
                instruction: "寻找同一株植物上一片相对完整的叶子。",
                finding: "对照叶形一致，排除了自然叶形缺刻。",
                symbol: "square.on.square"
            )
        ],
        suspects: [
            Suspect(id: "caterpillar", name: "毛毛虫", subtitle: "常留下不规则取食痕与虫粪", symbol: "ant.fill"),
            Suspect(id: "beetle", name: "甲虫", subtitle: "可能形成孔洞或参差缺刻", symbol: "ladybug.fill"),
            Suspect(id: "slug", name: "蜗牛或蛞蝓", subtitle: "偏好湿润环境，缺口常较平滑", symbol: "circle.hexagongrid.fill"),
            Suspect(id: "mechanical", name: "机械损伤", subtitle: "风折或踩踏常伴随撕裂痕迹", symbol: "wind")
        ]
    )

    static let journalEntries = [
        ("第一份证据", "今天", "checkmark.seal.fill"),
        ("叶片侦探", "等待解锁", "leaf.fill"),
        ("对照观察", "等待解锁", "square.on.square")
    ]

    static let plants = [
        ("银杏", "Ginkgo biloba", "扇形叶 · 二歧叶脉", "fan.fill"),
        ("香樟", "Cinnamomum camphora", "全缘叶 · 三出脉", "leaf.fill"),
        ("悬铃木", "Platanus × acerifolia", "掌状叶 · 斑驳树皮", "tree.fill"),
        ("桂花", "Osmanthus fragrans", "革质叶 · 细锯齿", "camera.macro")
    ]
}
