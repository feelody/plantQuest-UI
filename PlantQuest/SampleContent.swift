import Foundation

enum SampleContent {
    private static let fallbackFlagshipQuest = Quest(
        id: "case-leaf-edge",
        caseNumber: "案件 01",
        title: "叶缘失踪案",
        hook: "谁咬了这片叶子？",
        template: .identityAndDamage,
        symbol: "leaf.fill",
        briefing: "今天上午，林荫道旁发现了一片边缘残缺的叶子。没有目击者，只留下了几处不完整的痕迹。",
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
        ],
        inferences: [
            EvidenceInference(
                evidenceID: "edge",
                suspectID: "caterpillar",
                expectedRelation: .conflicts,
                feedback: "毛毛虫常留下方向多变的参差啃痕；这里连续、平滑的圆弧不太吻合。"
            ),
            EvidenceInference(
                evidenceID: "underside",
                suspectID: "caterpillar",
                expectedRelation: .conflicts,
                feedback: "叶背没有虫体、虫卵或虫粪，削弱了毛毛虫正在取食的解释。"
            ),
            EvidenceInference(
                evidenceID: "ground",
                suspectID: "caterpillar",
                expectedRelation: .uncertain,
                feedback: "湿润和近地位置不能单独判断是否为毛毛虫，需要结合叶缘形状。"
            ),
            EvidenceInference(
                evidenceID: "control",
                suspectID: "caterpillar",
                expectedRelation: .uncertain,
                feedback: "完整对照叶只能说明缺口是后来形成的，不能区分是哪种动物。"
            ),
            EvidenceInference(
                evidenceID: "edge",
                suspectID: "beetle",
                expectedRelation: .conflicts,
                feedback: "甲虫取食更常见孔洞或参差缺刻，这里的边缘连续而平滑。"
            ),
            EvidenceInference(
                evidenceID: "underside",
                suspectID: "beetle",
                expectedRelation: .uncertain,
                feedback: "没有发现甲虫只能说明当前未见目标，不能完全排除它曾经取食。"
            ),
            EvidenceInference(
                evidenceID: "ground",
                suspectID: "beetle",
                expectedRelation: .uncertain,
                feedback: "近地且湿润不是甲虫特有的活动条件，区分力有限。"
            ),
            EvidenceInference(
                evidenceID: "control",
                suspectID: "beetle",
                expectedRelation: .uncertain,
                feedback: "对照叶证明发生过损伤，但不能单独指向甲虫。"
            ),
            EvidenceInference(
                evidenceID: "edge",
                suspectID: "slug",
                expectedRelation: .supports,
                feedback: "平滑而连续的缺口与软体动物取食相符，但还需要环境证据共同支持。"
            ),
            EvidenceInference(
                evidenceID: "underside",
                suspectID: "slug",
                expectedRelation: .uncertain,
                feedback: "没有发现虫卵不能直接证明是软体动物，这条证据目前只能帮助排查其他可能。"
            ),
            EvidenceInference(
                evidenceID: "ground",
                suspectID: "slug",
                expectedRelation: .supports,
                feedback: "近地损伤与湿润环境同时出现，使软体动物取食的解释更合理。"
            ),
            EvidenceInference(
                evidenceID: "control",
                suspectID: "slug",
                expectedRelation: .supports,
                feedback: "完整对照叶说明缺口不是这种植物原本的叶形，支持“后来发生取食”的判断。"
            ),
            EvidenceInference(
                evidenceID: "edge",
                suspectID: "mechanical",
                expectedRelation: .conflicts,
                feedback: "风折或踩踏通常形成尖锐撕裂和折痕，不像这里平滑的圆弧缺口。"
            ),
            EvidenceInference(
                evidenceID: "underside",
                suspectID: "mechanical",
                expectedRelation: .uncertain,
                feedback: "叶背没有虫迹既不能证明机械损伤，也不能排除短暂停留的取食者。"
            ),
            EvidenceInference(
                evidenceID: "ground",
                suspectID: "mechanical",
                expectedRelation: .uncertain,
                feedback: "近地叶片可能被碰撞，但湿润环境也适合软体动物活动，需要继续比较痕迹。"
            ),
            EvidenceInference(
                evidenceID: "control",
                suspectID: "mechanical",
                expectedRelation: .uncertain,
                feedback: "完整对照叶说明损伤是后天形成的，但没有说明是碰撞还是取食。"
            )
        ],
        reasoningPrompt: "谁最可能留下这些痕迹？",
        recommendedSuspectID: "slug",
        confidence: "较高",
        conclusionEvidence: [
            ConclusionEvidence(text: "缺口边缘相对平滑", isSupporting: true),
            ConclusionEvidence(text: "损伤集中在近地叶片", isSupporting: true),
            ConclusionEvidence(text: "周围环境较湿润", isSupporting: true),
            ConclusionEvidence(text: "未发现明显虫粪", isSupporting: false)
        ],
        hostCandidateIDs: ["chinese-elm", "plane-tree", "ginkgo"],
        recommendedHostPlantID: "chinese-elm",
        plantIDs: ["chinese-elm", "plane-tree"],
        completionAchievementID: "leaf-detective"
    )

    private static let fallbackSpringQuest = Quest(
        id: "case-early-spring",
        caseNumber: "案件 02",
        title: "提前到来的春天",
        hook: "为什么只有一棵树先发芽？",
        template: .seasonalRevisit,
        symbol: "sun.max.fill",
        briefing: "同一条路上的两棵植物，一棵已经抽出新芽，另一棵却仍在休眠。它们的春天为什么不同步？",
        location: "科学楼南侧",
        duration: 3,
        evidence: [
            Evidence(
                id: "bud-position",
                title: "芽的位置",
                instruction: "观察新芽位于枝条顶端还是侧面，并记录分布。",
                finding: "新芽集中在向南一侧的枝条末端。",
                symbol: "camera.macro"
            ),
            Evidence(
                id: "bud-scale",
                title: "芽鳞状态",
                instruction: "靠近观察芽鳞是否松开，避免触碰嫩芽。",
                finding: "芽鳞已经张开，内部嫩叶清晰可见。",
                symbol: "viewfinder"
            ),
            Evidence(
                id: "sun-direction",
                title: "光照方向",
                instruction: "比较两棵树上午和中午获得阳光的位置。",
                finding: "先发芽的植株南侧无遮挡，日照时间更长。",
                symbol: "sun.max.fill"
            ),
            Evidence(
                id: "spring-control",
                title: "同种对照",
                instruction: "寻找附近同种植物，对照芽鳞和枝条状态。",
                finding: "遮阴处的同种植株芽鳞仍紧闭。",
                symbol: "square.on.square"
            )
        ],
        suspects: [
            Suspect(id: "sunlight", name: "光照差异", subtitle: "朝南且无遮挡的位置升温更快", symbol: "sun.max.fill"),
            Suspect(id: "different-species", name: "植物种类不同", subtitle: "不同物种的萌芽时间可能不同", symbol: "leaf.fill"),
            Suspect(id: "watering", name: "浇水更多", subtitle: "水分会影响生长，但需要现场痕迹支持", symbol: "drop.fill"),
            Suspect(id: "damage", name: "枝条受损", subtitle: "损伤通常会延迟而不是提前萌芽", symbol: "bolt.fill")
        ],
        inferences: [
            EvidenceInference(
                evidenceID: "bud-position",
                suspectID: "sunlight",
                expectedRelation: .supports,
                feedback: "新芽集中在向南一侧，方向分布与光照差异相符。"
            ),
            EvidenceInference(
                evidenceID: "bud-scale",
                suspectID: "sunlight",
                expectedRelation: .uncertain,
                feedback: "芽鳞张开能确认植株已经萌动，但单凭这一点不能判断触发萌芽的原因。"
            ),
            EvidenceInference(
                evidenceID: "sun-direction",
                suspectID: "sunlight",
                expectedRelation: .supports,
                feedback: "无遮挡位置日照更久，是支持光照差异的直接现场证据。"
            ),
            EvidenceInference(
                evidenceID: "spring-control",
                suspectID: "sunlight",
                expectedRelation: .supports,
                feedback: "同种植物在遮阴处仍未萌芽，排除了“只是物种不同”的解释。"
            )
        ],
        reasoningPrompt: "什么最能解释萌芽时间的差异？",
        recommendedSuspectID: "sunlight",
        confidence: "较高",
        conclusionEvidence: [
            ConclusionEvidence(text: "新芽集中在向南枝条", isSupporting: true),
            ConclusionEvidence(text: "无遮挡位置日照更久", isSupporting: true),
            ConclusionEvidence(text: "遮阴对照植株仍未萌芽", isSupporting: true),
            ConclusionEvidence(text: "未发现持续浇水痕迹", isSupporting: false)
        ],
        hostCandidateIDs: [],
        recommendedHostPlantID: nil,
        plantIDs: ["ginkgo", "magnolia"],
        completionAchievementID: "season-keeper"
    )

    private static let fallbackLookalikeQuest = Quest(
        id: "case-lookalike-leaves",
        caseNumber: "案件 03",
        title: "长得很像的陌生人",
        hook: "两片常绿叶真的来自同一种树吗？",
        template: .lookalikeComparison,
        symbol: "square.on.square",
        briefing: "花园边发现了两片外形相似的常绿叶。只看颜色很难判断，需要从叶序、叶脉和质感逐项排除。",
        location: "图书馆花园",
        duration: 3,
        evidence: [
            Evidence(
                id: "leaf-arrangement",
                title: "叶序",
                instruction: "沿着枝条观察叶片是互生、对生还是轮生。",
                finding: "样本 A 叶片互生，样本 B 叶片对生。",
                symbol: "point.3.connected.trianglepath.dotted"
            ),
            Evidence(
                id: "leaf-margin",
                title: "叶缘",
                instruction: "逆光观察叶片边缘，寻找锯齿或全缘特征。",
                finding: "样本 A 近全缘，样本 B 具有细小锯齿。",
                symbol: "viewfinder"
            ),
            Evidence(
                id: "leaf-vein",
                title: "叶脉",
                instruction: "从叶柄向叶尖追踪主脉和侧脉走向。",
                finding: "样本 A 基部可见明显三出脉。",
                symbol: "lines.measurement.horizontal"
            ),
            Evidence(
                id: "leaf-texture",
                title: "叶片质感",
                instruction: "只用目测比较厚度与表面光泽，不采摘叶片。",
                finding: "样本 B 叶片更厚，边缘略向内卷。",
                symbol: "eye.fill"
            )
        ],
        suspects: [
            Suspect(id: "camphor-osmanthus", name: "香樟与桂花", subtitle: "香樟常见三出脉，桂花叶缘常具细锯齿", symbol: "leaf.fill"),
            Suspect(id: "same-camphor", name: "都是香樟", subtitle: "若为同种，叶序和叶脉应基本一致", symbol: "equal.circle.fill"),
            Suspect(id: "same-osmanthus", name: "都是桂花", subtitle: "桂花通常对生，叶缘特征也应接近", symbol: "equal.circle"),
            Suspect(id: "privet-loquat", name: "女贞与枇杷", subtitle: "叶片质感相近，但叶序与叶脉并不吻合", symbol: "questionmark.diamond.fill")
        ],
        inferences: [
            EvidenceInference(
                evidenceID: "leaf-arrangement",
                suspectID: "camphor-osmanthus",
                expectedRelation: .supports,
                feedback: "香樟通常互生、桂花通常对生，这项差异支持它们来自两个物种。"
            ),
            EvidenceInference(
                evidenceID: "leaf-margin",
                suspectID: "camphor-osmanthus",
                expectedRelation: .supports,
                feedback: "近全缘与细锯齿的差异，符合香樟和桂花的常见叶缘特征。"
            ),
            EvidenceInference(
                evidenceID: "leaf-vein",
                suspectID: "camphor-osmanthus",
                expectedRelation: .supports,
                feedback: "样本 A 的三出脉是香樟的重要线索，使这组身份更可信。"
            ),
            EvidenceInference(
                evidenceID: "leaf-texture",
                suspectID: "camphor-osmanthus",
                expectedRelation: .supports,
                feedback: "两片叶的厚度与卷曲程度不同，与前面的叶序和叶脉差异相互印证。"
            )
        ],
        reasoningPrompt: "哪一组身份最符合全部对照证据？",
        recommendedSuspectID: "camphor-osmanthus",
        confidence: "较高",
        conclusionEvidence: [
            ConclusionEvidence(text: "样本 A 互生并具有三出脉", isSupporting: true),
            ConclusionEvidence(text: "样本 B 对生且叶缘有细锯齿", isSupporting: true),
            ConclusionEvidence(text: "两片叶的质感与厚度不同", isSupporting: true),
            ConclusionEvidence(text: "仅凭绿色和轮廓无法判断同种", isSupporting: false)
        ],
        hostCandidateIDs: [],
        recommendedHostPlantID: nil,
        plantIDs: ["camphor", "osmanthus", "privet", "loquat"],
        completionAchievementID: "detail-finder"
    )

    private static let fallbackQuests = [
        fallbackFlagshipQuest,
        fallbackSpringQuest,
        fallbackLookalikeQuest
    ]

    private static let fallbackPlants: [PlantProfile] = [
        PlantProfile(
            id: "chinese-elm",
            name: "榆树",
            scientificName: "Ulmus parvifolia",
            summary: "卵形叶 · 不对称叶基 · 锯齿叶缘",
            leafShape: "卵形至椭圆形",
            leafMargin: "单锯齿",
            leafArrangement: "互生",
            leafVein: "羽状脉，侧脉直达锯齿",
            leaf: "小型卵形叶，叶基常略不对称，边缘有明显锯齿。",
            bark: "老树树皮会呈片状剥落，露出灰褐相间的斑纹。",
            flowerFruit: "小花不显眼，秋季可见扁平翅果。",
            season: "春季展叶，秋季部分叶片转黄。",
            habitat: "校园道路与庭院中常见，耐修剪。",
            comparison: "容易与朴树混淆，可比较叶基和叶脉。",
            observationTip: "先看叶基左右是否对称，再沿叶缘数一段锯齿。",
            symbol: "leaf.fill",
            imageName: "PlantChineseElm",
            relatedQuestIDs: ["case-leaf-edge"]
        ),
        PlantProfile(
            id: "plane-tree",
            name: "悬铃木",
            scientificName: "Platanus × acerifolia",
            summary: "掌状叶 · 球形果序 · 斑驳树皮",
            leafShape: "宽卵形，掌状分裂",
            leafMargin: "粗齿或浅裂",
            leafArrangement: "互生",
            leafVein: "掌状脉",
            leaf: "叶片较大，掌状分裂，主脉从叶柄附近向外展开。",
            bark: "树皮片状脱落，形成灰绿、乳白和褐色斑块。",
            flowerFruit: "春季开花，秋冬常悬挂球形聚合果。",
            season: "春季展叶，秋冬常见悬挂的球形果序。",
            habitat: "常作为校园林荫道树种。",
            comparison: "可与枫树比较叶序；悬铃木通常互生。",
            observationTip: "不用抬头太久，先找地面落叶，再核对树皮。",
            symbol: "tree.fill",
            imageName: "PlantPlaneTree",
            relatedQuestIDs: ["case-leaf-edge"]
        ),
        PlantProfile(
            id: "ginkgo",
            name: "银杏",
            scientificName: "Ginkgo biloba",
            summary: "扇形叶 · 二歧叶脉 · 秋季金黄",
            leafShape: "扇形",
            leafMargin: "全缘或浅裂",
            leafArrangement: "长枝互生，短枝簇生",
            leafVein: "二歧分叉脉",
            leaf: "叶片扇形，叶脉从叶柄向外反复二分。",
            bark: "灰褐色，老树纵向裂纹明显。",
            flowerFruit: "春季形成雌雄生殖结构，秋季种子外被肉质。",
            season: "春季新叶浅绿，秋季集中转为金黄色。",
            habitat: "校园道路、广场与庭院常见。",
            comparison: "幼叶裂刻深浅不同，但二歧叶脉始终很有辨识度。",
            observationTip: "逆光观察叶脉，寻找一次次分叉而非网状连接。",
            symbol: "fan.fill",
            imageName: "PlantGinkgo",
            relatedQuestIDs: ["case-early-spring"]
        ),
        PlantProfile(
            id: "magnolia",
            name: "玉兰",
            scientificName: "Yulania denudata",
            summary: "大型芽 · 先花后叶 · 叶片全缘",
            leafShape: "倒卵形至椭圆形",
            leafMargin: "全缘",
            leafArrangement: "互生",
            leafVein: "羽状脉",
            leaf: "叶片倒卵形或椭圆形，边缘平滑。",
            bark: "树皮灰白，枝条上可观察到明显芽体。",
            flowerFruit: "早春先叶开白花，秋季形成蓇葖聚合果。",
            season: "早春花芽膨大，常在展叶前开花。",
            habitat: "校园庭院与建筑入口附近常见。",
            comparison: "与广玉兰相比，玉兰多落叶且花期更早。",
            observationTip: "冬末到早春重点记录芽鳞松开程度，不触碰花芽。",
            symbol: "camera.macro",
            imageName: "SpringBudBaseline",
            relatedQuestIDs: ["case-early-spring"]
        ),
        PlantProfile(
            id: "camphor",
            name: "香樟",
            scientificName: "Cinnamomum camphora",
            summary: "互生叶 · 三出脉 · 叶片全缘",
            leafShape: "卵状椭圆形",
            leafMargin: "近全缘，略波状",
            leafArrangement: "互生",
            leafVein: "离基三出脉",
            leaf: "椭圆形常绿叶，基部附近常见三条明显主脉。",
            bark: "树皮灰褐，纵裂较细密。",
            flowerFruit: "春季开黄绿色小花，秋季结紫黑色核果。",
            season: "春季换叶，嫩叶常带红褐色。",
            habitat: "校园道路与开阔绿地常见。",
            comparison: "可与桂花比较叶序和叶缘；香樟多互生且近全缘。",
            observationTip: "从叶柄向上找三条明显叶脉，这是重要线索。",
            symbol: "leaf.fill",
            imageName: "PlantCamphor",
            relatedQuestIDs: ["case-lookalike-leaves"]
        ),
        PlantProfile(
            id: "osmanthus",
            name: "桂花",
            scientificName: "Osmanthus fragrans",
            summary: "对生叶 · 革质 · 细锯齿",
            leafShape: "椭圆形至披针形",
            leafMargin: "细锯齿或近全缘",
            leafArrangement: "对生",
            leafVein: "羽状脉",
            leaf: "椭圆形革质叶，通常对生，部分品种叶缘具细锯齿。",
            bark: "树皮灰褐，表面较粗糙。",
            flowerFruit: "秋季常开芳香小花，果实成熟时呈蓝黑色。",
            season: "秋季常开小型芳香花，部分品种多季开花。",
            habitat: "校园花坛、庭院与建筑周边常见。",
            comparison: "与女贞均可对生，需继续比较叶缘和花果。",
            observationTip: "沿枝条确认两片叶是否成对出现，不要只看单叶。",
            symbol: "camera.macro",
            imageName: "PlantOsmanthus",
            relatedQuestIDs: ["case-lookalike-leaves"]
        ),
        PlantProfile(
            id: "privet",
            name: "女贞",
            scientificName: "Ligustrum lucidum",
            summary: "对生叶 · 叶缘全缘 · 深色果实",
            leafShape: "卵形至卵状披针形",
            leafMargin: "全缘",
            leafArrangement: "对生",
            leafVein: "羽状脉",
            leaf: "叶片对生，椭圆形，表面有光泽，叶缘通常平滑。",
            bark: "树皮灰色，随树龄增加形成浅裂纹。",
            flowerFruit: "夏季开白色圆锥花序，秋冬结蓝黑色果实。",
            season: "夏季开白花，秋冬可见蓝黑色果实。",
            habitat: "校园道路、庭院和绿篱附近常见。",
            comparison: "与桂花比较时重点观察叶缘是否具有细锯齿。",
            observationTip: "同时找一段枝条和果序，单片落叶不足以判断。",
            symbol: "tree.fill",
            imageName: "PlantPrivet",
            relatedQuestIDs: ["case-lookalike-leaves"]
        ),
        PlantProfile(
            id: "loquat",
            name: "枇杷",
            scientificName: "Eriobotrya japonica",
            summary: "大型厚叶 · 粗锯齿 · 叶背有绒毛",
            leafShape: "倒披针形至长椭圆形",
            leafMargin: "粗锯齿",
            leafArrangement: "互生，枝端密集",
            leafVein: "羽状脉，侧脉显著",
            leaf: "叶片大型而厚，倒披针形，叶缘有粗锯齿。",
            bark: "树皮灰褐色，幼枝常有绒毛。",
            flowerFruit: "秋冬开白花，春末至初夏结橙黄色果实。",
            season: "秋冬开花，春末夏初结果。",
            habitat: "校园庭院、食堂周边或温暖避风处常见。",
            comparison: "与常绿小叶树种相比，枇杷叶更大、更厚，叶脉凹凸明显。",
            observationTip: "观察叶背颜色和绒毛时只看不摘，避免损伤植物。",
            symbol: "leaf.fill",
            imageName: "PlantLoquat",
            relatedQuestIDs: ["case-lookalike-leaves"]
        )
    ]

    private static let catalog =
        LocalContentCatalog.load()
        ?? ContentCatalog(
            schemaVersion: LocalContentCatalog.supportedSchemaVersion,
            quests: fallbackQuests,
            plants: fallbackPlants
        )

    static let allQuests = catalog.quests
    static let plants = catalog.plants

    static let flagshipQuest =
        quest(id: fallbackFlagshipQuest.id)
        ?? fallbackFlagshipQuest
    static let springQuest =
        quest(id: fallbackSpringQuest.id)
        ?? fallbackSpringQuest
    static let lookalikeQuest =
        quest(id: fallbackLookalikeQuest.id)
        ?? fallbackLookalikeQuest

    static func quest(id: String) -> Quest? {
        allQuests.first(where: { $0.id == id })
    }
}
