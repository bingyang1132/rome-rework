# 罗马重做：罗马共同体 —— 改动日志

本文件记录本 mod 相对上一版本的全部改动。每个任务（T0–T7）交付时记一行。

版本号约定：`主版本.次版本.修订`，与 `RomeRework.modinfo` 里的整数 `version` 相互独立
（modinfo 的 `version` 是给游戏看的加载序号，从 1 起）。

---

## 0.1.0

### T0 骨架

- 建立独立 mod 骨架：`RomeRework.modinfo`（GUID `461776bf-30be-4cdc-a5b1-74902b79c058`、
  `Expansion2` / `HD_Adapt` 两条 criteria、Phase 1 全部文件的 LoadOrder 登记）、
  规格书 §12 全量文本（中英双写）、自定义表与 `MODIFIER_*` 注册、
  `Configs/PlayerItems.sql` 的 UA 文本重定向、README / CHANGELOG / LICENSE。

### T5 图标

- `Art/build_icons.py`：从 `Art/icon_raw.png` 抠背景（梯度屏障泛洪）、裁切留边、
  Lanczos 缩放（预乘 alpha + 钳位）、输出无压缩 BGRA + 完整 mip 链的 DDS。
- `Textures/RRW_Icons_{32,40,50,100,256}.dds`（2×2 图集：Index 0 通知、Index 1 城市按钮）
  与 `Textures/RRW_LaunchBar.dds`；`Icons/Icons.xml` 注册图集与图标。

### T1 城市等级体系

- 四栋等级虚拟建筑 + 继承制授予 / 易主剥夺 / 幂等重建。
- 名额：特许市 `ceil(城市总数 / 2)`、都会按**政体层级**（非具体市政）查表，实时派生不存量。
- `GameEvents.RRW_PromoteCity`（UI→Gameplay 晋升入口）与 `RRW.CanPromote`
  （城市按钮与总览面板共用的唯一判定函数）。
- 自治市三条：区域建造自动完成 33%、每人口 +0.3 食物/生产力（3 区域后翻倍）、
  领土内单位 +1 移动力（动态能力增删）。
- 移除罗马旧 UA 的三条原版修饰符（保留 TraitType 本身）。
- HD 适配：四栋 + 翻倍门控建筑注册进 `HD_DUMMY_BUILDINGS`。

### T2 都会系数

- 每条以本城为终点的国内贸易路线 +3% 科技 / 文化：Lua 统计 + 自研二进制折叠下发，
  SQL 侧 14 条位修饰符（覆盖 0–127%），去抖刷新。
- 国内贸易路线额外获得本城作为国际目的地时的产出（移植自 Horse 并按建筑作用域重挂，
  补 `REQUIREMENT_CITY_HAS_DISTRICT` 以保留原有的「按该城区域累加」口径）。
- 都会 +50% 伟人点。

### T4 界面

- 城市面板晋升按钮（`/InGame/CityPanel/ActionStack`）：名额不足 / 已是最高级时灰显并给出原因，
  城市不归罗马时整个隐藏；全程用城市对象与 ID，不碰城市名。
- 启动栏图标 + 总览面板：单次挂载守卫、仅罗马且为人类玩家时挂载、`[ICON_New]` 角标
  （名额没用完就常亮，主要防呆手段）、每城一横条 + 升序四格等级条、表头常驻名额预算、
  按等级分组排序、「仅显示可晋升」过滤、滚动条。
- 面板内的晋升按钮与城市按钮**共用同一个 `CanPromote` 判定**，不存在第二份逻辑。
- 通知类型 `NOTIFICATION_ROME_RANK_AVAILABLE`（`ExpiresEndOfTurn = 0`，名额没用掉不会在回合结束消失）。
- 晋升音效 `Confirm_Dedication`（UI context）。

### T3 UD 水渠

- 新增「可立即建造完成」（Lua，移植自 Horse），注册在自治市 33% 之后，先加进度再补满。
- 浴场描述三态追加「可立即建造完成」（原版 / HD / 区域扩展），带幂等护栏。
- 修正 `update EnglishText` 的误用：`EnglishText` 是视图，只能 `insert or replace`，
  追加式改写必须走 `LocalizedText` + `Language = 'en_US'`。

---

## 0.1.1 —— 首次实机后的修复

### 致命：gameplay 脚本之间根本没共享到命名空间

- **Civ6 的每个 gameplay 脚本跑在自己独立的 Lua state 里**，全局变量不跨文件。
  原来的写法 `RRW = RRW or {}` 让每个文件各建了一张互不相干的表，
  结果 `RRW_Metropolis.lua` 在 main chunk 就崩（`attempt to index a nil value`），
  `RRW_Ranks.lua` / `RRW_Ranks_HD.lua` 的自检判定 RRW 为 nil、直接放弃初始化 ——
  **整个等级体系一行都没跑起来**。实机现象：城市等级恒为自治市、自治市三条效果全无、
  城市面板没有晋升按钮、通知不弹、特许市名额点不动。
- 改为每个文件统一 `ExposedMembers.RRW = ExposedMembers.RRW or {}; RRW = ExposedMembers.RRW;`
  （HD 在它每个 gameplay 脚本顶部重复 `ExposedMembers.DLHD.Utils` 正是这个原因）。

### 致命：政体层级读不到

- `player:GetCulture():GetCurrentGovernment()` 是 **UI context 专有 API**，
  gameplay state 里是 nil，抛 `function expected instead of nil`。
  实机现象：解锁政治哲学后都会名额仍是 0。
- 改为玩家 property 缓存 + `Events.GovernmentChanged` 维护（事件参数是 gameplay 侧
  唯一能拿到当前政体的地方）。

### 图拉真与凯撒的领袖能力文本被覆盖

- `Configs/PlayerItems.sql` 误把文明能力写进了 `LeaderAbilityName/Description` 列。
  实际上配置库的 `CivilizationAbilityName/Description` **本来就指向 trait 的 LOC tag**，
  这条 update 既写错了列也完全不必要。整条删除。

### 图标尺寸未命中图集档位

- 城市按钮改用 `ICON_UNITCOMMAND_PROMOTE`（原版单位晋升命令图标，spec §4.1 的原意），
  尺寸 38 —— 该图集只有 38/50/80 三档。
- 面板行尾按钮改用 `ICON_PROMOTION` @22（ICON_ATLAS_STATS 有 16/22/32/45/55）。
- 启动栏图标从散装贴图改走图集 `ICON_RRW_LAUNCHBAR` @40，修掉「50x50 贴图塞进
  35x35 Image」导致的偏移与裁切。

### 文本

- UA 描述换成 spec §12.1 的新版（首句改为「每级城市的容量随游戏进程而上升」，
  Urbs 句去掉尾巴）；英文同步改写（spec 本轮只改了中文，英文为实现方对齐，待复核）。
- 「Orbis Romanus」的中文名由「罗马秩序」改为「罗马共同体」，全仓库 12 处。
- 水渠的「可立即建造完成」从**末尾追加**改为**插入到第一个 `[NEWLINE]` 之前**，
  即成为第二句：原版水渠描述本就冗长，追加到末尾会把罗马 UD 唯一的特性埋掉。

## 0.1.2 —— 面板重做与第二轮实机修复

### 「罗马共同体」面板按设计稿重做

- 四区信息架构：标题区（中文大标题 + 拉丁副标题 + 摘要 + 铭文分割线）、
  徽章式预算卡两张、轻量 toggle 工具条、等级轨道列表，外加底部状态图例。
- 状态三色收敛为罗马紫 / 金 / 蓝白高亮 + 暗灰蓝，并各配一个字形
  （✓ / ↑ / ⊘），色觉障碍下也能读。
- Urbs 行特殊化：更深底色 + 四条金边、名前 [ICON_Capital]、名下副标题、
  第四格放金桂冠、右列「唯一首都」徽章。
- **格子改为只读**，动作唯一入口是右列按钮（设计方要求「显示与触发分离」）。
- 新增 21 组面板文案（中英双写，拉丁文按碑铭写法 V 代 U）。

### 面板不动态刷新

- 病因：脏标志在**点击那一帧**置位，而 `UI.RequestPlayerOperation` 是异步的；
  点击本身引发的一批无关 gamecore 事件的 `GameCoreEventPublishComplete`
  抢先到达，按旧状态重画一次就把标志吃掉了，等晋升真正落地已无人重画。
- 改为由 `Events.BuildingAddedToMap`（晋升 = 授予等级虚拟建筑）置脏 +
  `GameCoreEventPublishComplete` 统一 flush，并按地块归属过滤到本地玩家；
  另加一个上限 3 次的守望作为保险。不是轮询。

## 0.1.3 —— UI 收尾与文档体系

### 面板
- 删掉标题下的摘要句与标题两侧的桂冠装饰（设计方要求，画面更干净）。
- 右上角原来的 `SENATVS POPVLVSQVE ROMANVS` 溢出格子且与面板内容无关，
  换成两行「罗马，世界之都。/ Roma caput mundi」，中文在上拉丁在下。
- 背景压暗层从 60/140 调到 40/90（离线量过这张背景：原图顶部 240 行均值 47.6，
  60/140 会压到 29.9 把天际线闷掉，40/90 保留 35.4）。

### 文档
- 新增 `AGENT_PLAYBOOK.md` —— 实现者的第一份材料，汇总本项目实机换来的全部教训：
  独立 Lua state、UI/gameplay API 分野、图标图集三坑、`EnglishText` 是视图、
  离线验证手段、架构约定、已查实的数据层事实。
- README 加文档索引。

### 实机确认工作的机制（玩家验收）
百分比科技/文化、商路产出继承、区域建造 33% 自动进度、领土内单位 +1 移动力、
每人口 +0.3 食物与生产力、3 区域后翻倍 —— 全部正常。

## 0.1.4 —— 修 0.1.3 的回归，补静态验证

### 选择领袖界面 / 加载界面的文本退回原版（P0）

0.1.3 那一轮改文本用的脚本带了「找不到精确串就用正则回退匹配」的兜底，
回退时匹配到了**中文块的第一行**，把

    LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME         罗马共同体
    LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION  （UA 全文）

两行覆盖成了面板格言。中文侧没了这两个 tag，游戏就回落到原版的
「条条大路通罗马」—— 选择领袖界面、加载界面、总览面板标题全都跟着退回去。
英文侧完好，所以只有中文玩家看得见。数据库一个字都没报错。

- 从 `409af5c` 取回原文复位；中英两块现在 50 / 50 逐 tag 对齐。
- 新增 `Tools/verify.py` 的 `check_text_parity`：中英 tag 集合不一致就红。

### 面板

- 右上角「罗马，世界之都」压到金边上：**R 锚点的 Offset 正数是往里、负数是往外**，
  之前写的 `-26` 是把它又往外推了 26。改成 `30`，并把中文与拉丁合成一行
  （中文在左、拉丁在右），拉丁那段用行内 `[COLOR:r,g,b,a]` 压暗，
  单控件右对齐，不依赖运行时尺寸计算。
- 删掉右下角的 `A MAIORI GLORIA ROMAE` 页脚格言，`LOC_ROME_RANK_PANEL_MOTTO` 一并退役。
- 同一类符号错误顺手纠正：两张预算卡的「已用/总量」数值、滚动条也都写了负数偏移，
  数值原本是溢出到卡片外面的。
- 清掉 0.1.3 删标签时留下的两行游离属性文本（`FontStyle="Stroke" .../>`）。
  XML 仍然良构、Civ6 直接无视文本节点，所以上一轮的检查器全绿。

### 新增 `Tools/verify.py`

一条命令跑完全部静态检查：

    python Tools/verify.py

与上一轮临时脚本的区别：**SQL 不再拿桩表空库跑，而是灌进游戏自己构建出来的
真库副本里执行**（`Cache/DebugGameplay.sqlite` / `DebugLocalization` /
`DebugConfiguration`），列名、外键、视图与触发器全是真的。
另加三项新检查，对应本轮三个病灶：中英文本对齐、UI XML 里的游离文本节点、
R/B 锚点的负偏移。已知告警：T7 的项目文案先于代码落地，暂时无人引用。


## 0.2.0 —— Phase 2 / T6：Urbs 同级建筑特效

### 数据侧 `Database/Urbs_Dummies.sql` @ LoadOrder 20020（生成式，原版态与 HD 态同一段 SQL）

- 互斥组 = `MutuallyExclusiveBuildings` 的连通分量。该表**不对称**（270 行里 12 行缺反向），
  所以先补对称、再用自连接做传递闭包（不用 `WITH RECURSIVE`，不确定 Civ6 内置的
  SQLite 版本认不认），组代表取组内字典序最小者。
- 对每栋通过 spec §5.2 过滤的建筑生成一栋 `BUILDING_RRW_URBS_<X>`，
  Name / Description 直接指向源建筑的 LOC tag（零新增文本）。
  **拆到每栋而不是每组**，因为 spec §5.1 的「已解锁」要逐栋判（兵营是青铜铸造、
  马厩是驯马术），一组一个 dummy 表达不了。
- 修饰符**复用源建筑的 ModifierId**。实库已核：同一个 ModifierId 挂多栋建筑是原版
  常规写法（70 个这么用，最多的挂 19 栋），所以不需要深拷贝那棵树。
- §5.2 的九条过滤逐条落到 WHERE。其中「一次性奖励不继承」用 `Modifiers.RunOnce = 0`
  实现 —— 实库里它精确且只命中那 5 条送单位的修饰符。**这一条是必须的**：
  幂等重建会反复授予虚拟建筑，RunOnce 的授予会被反复触发，等于无限刷单位。
- 顺带按 localization-plan §6.2 推导 `RRW_BuildingTiers`（给 T7 用，Urbs 本身不需要它 ——
  「同级」由互斥组直接给出）。推导写成「Tier = 前置里最高的 Tier + 1」跑四遍，
  **不能写成分级 UPDATE**：那样第一遍就会把大学和研究实验室一起压成 tier2，
  三级建筑整层消失。与 HD 自己的 `HD_BuildingTiers` 对照，177 栋共同建筑里只差 3 栋。

### HD 适配 `Database/HD_Adapt_Urbs.sql` @ LoadOrder 20021

- 虚拟建筑是生成式的，12500 的 `HD_Adapt_Early.sql` 那会儿还不存在，只能在这里
  登记进 `HD_DUMMY_BUILDINGS`。排 20021 是安全的：HD 的 tier 扫描在 16001
  （那时它们还没生成，所以根本不会被评 tier，正是我们要的），
  而会碰到它们的辐射扫描(25000)与 `HD_Last`(30000)都在之后。
- 辐射产出继承：HD 的辐射不走 Modifier，走 `HD_BuildingRegionalYields` /
  `HD_BuildingRegionalRange` 两张表，所以单独抄一遍（`RequiresPower` 原样保留）。
- `RRW_BuildingTiers` 里剔除 `HD_DUMMY_BUILDINGS`。

### 运行时 `Gameplay/RRW_Urbs.lua`

- 严格幂等重建：算出当前应有的整套 dummy 集合，把城市调整成那个集合，先减后加。
  发电站的转换项目与退役项目因此不需要任何特判。
- 早退：集合签名写在城市 property 上，没变就一栋都不碰。
- 重入保护：我们自己 `CreateBuilding` 出来的 dummy 同样会触发
  `Events.BuildingAddedToMap`，不挡就是无限递归。
- 触发点：`BuildingAddedToMap` / `ResearchCompleted` / `CivicCompleted` 即时重算，
  回合两头各兜一次。兜底是必需的 —— 引擎**没有** `Events.BuildingRemovedFromMap`
  （实查 `Base/Assets` 只有 `BuildingAddedToMap` 与 `BuildingChanged`），
  「退役发电厂」这类移除抓不到即时事件，靠回合边界收敛。
- 被劫掠的建筑不算「建了本组一栋」（`HasBuilding and not IsPillaged`，同 HD 的
  `RegionalYields.lua:64`）。

### 离线验证（未实机）

生成结果灌进游戏真库副本核对，八条断言全过：连通分量与互斥边一致、
RunOnce 零泄漏、玩家作用域零泄漏、发电类零泄漏、他国 UB 零泄漏、
非专业化区域零泄漏、虚拟建筑不带槽位、无空壳 dummy。
另外模拟了五个运行时场景（含发电站转换）与纯原版环境，行为均符合 spec。

**规模差异（设计方需要知道）**：装了 HD + JNR 时 44 个互斥组、67 栋可继承建筑，
罗马同时最多挂 39 栋；**纯原版只有 14 个组、12 栋可继承**，实际有意义的只有
兵营/马厩、两座博物馆、市政广场三层那几组 —— 原版态这条 UA 会明显单薄。
（spec §6.1 提到的「圣地三级各崇拜建筑」实际不走 `MutuallyExclusiveBuildings`，
原版靠 `EnabledByReligion` 约束，所以不在互斥组里。）


## 0.2.1 —— 总览面板按设计稿 v2 重排 + 项目美术

### 面板（`效果图_v2.png`）

- **标题区收紧**：标题 16→10、拉丁 56→48、分割线 108→78。原来拉丁与分割线之间空了 30px。
- **筛选开关并入名额行**：从独占一行挪到名额行右端（x=648, y=110，与两张 62 高的卡垂直居中），
  下面那行小字删掉，说明并进勾选框自己的 tooltip（tag 没变，信息没丢）。
  两张名额卡同时改成 300 宽、x=20 / x=332，把右端让出来。
- **新增「罗马专属项目」区**（y=160，高 86，占掉原来格言那一行）：
  左边是罗马的身份牌（徽记 + 名字 + 小字），右边是四格项目状态。
  完成 = 图标全彩 + 右下角金色 `[ICON_Checkmark]`；未完成 = 图标压暗、不打勾。
  （v2 稿画的是空心圆，改成压暗：游戏里更好认，也不用额外美术。）
  **百年祭是按时代判定的**，勾的含义是「本时代已做」，tooltip 里换了措辞说明这一点。
  还没有「罗马」时整块压得更暗，tooltip 换成「出现罗马后开放」。
- 罗马行的小字：`永恒之城 · 世界的首都` → **`永恒之城 · 世界之都`**。
- 删掉右上角的「罗马，世界之都 / Roma caput mundi」，`LOC_ROME_RANK_PANEL_CAPUT_MUNDI`
  两个 tag 一并退役。
- 列头带 232→254、列表 302→324（高 300→278），底部图例位置不变。

完成状态是**跨文件契约**：Gameplay 侧写玩家 property，UI 侧只读。
```
RRW_PROJECT_DONE_SENATUS / _LUDI_ROMANI / _TRIUMPHUS = 1
RRW_PROJECT_SAEC_ERA_<eraIndex>                      = 1
```
（UI context 读 player property 已核可行：HD 的 `UI/Additions/HD_UnitCommandDefs.lua:205` 同款。）

几何用离线脚本按锚点语义算了一遍绝对坐标并画成图核对：**0 个控件出界、顶层 0 处重叠**。

### 项目改名（设计方要求）

- `LOC_PROJECT_ROME_SPQR_NAME`：元老院与罗马人民 / Senatus Populusque Romanus
  → **元老院确立 / Senatus**；SHORT_NAME 由 `SPQR` 改为 `Senatus`。
- `LOC_PROJECT_ROME_LUDI_ROMANI_NAME`：大竞技 → **罗马竞技会**（拉丁名 Ludi Romani 不变）。
- **tag 名一个都没改**，所以引用处不用跟着动。

### 项目图标 `Art/build_project_icons.py`

设计方交付的四张 PNG 切成图集 `ATLAS_RRW_PROJECTS`（2×2，Index 0 元老院确立 /
1 罗马竞技会 / 2 凯旋仪式 / 3 百年祭），档位 **30/32/38/50/70/80/256** ——
与原版 `ICON_ATLAS_PROJECTS` 完全一致（实查 `Base/Assets/UI/Icons/Icons_Projects.xml`）。
生产栏用 32 档，但引擎别处还会按别的档位要图，少声明一档就是那个位置静默消失。

四张源图本身就是透明底 RGBA，**没有用 `build_icons.py` 的泛洪抠背景** ——
徽记内圈的深紫渐变梯度极低，泛洪会从桂冠叶片的缝隙钻进去把中心吃掉。
只做 alpha 裁切 + 4% 留边。

DDS 逐字段读回校验 7/7 通过（含「文件长度与 mip 链字节数逐字节吻合」「四格都有内容」
「每格外边界一圈全透明」），并逐档渲染成 PNG 目视确认。

**已知问题（交设计方决定，实现方没改）**：`Art/大竞技.png` 在 30/32 档可读性差。
主体是横向铺开的战车+双马+御者+背景拱廊，缺少能在 32px 存活的单一主导剪影，
且主体与背景同为金色、明度接近。生产栏用的正是 32 档，是玩家最常看到的尺寸。
其余三张在 32 上可接受（凯旋仪式的拱门剪影最好读）。


## 0.2.2 —— Phase 2 / T7：四个罗马专属城市项目

四个项目：**元老院确立 Senatus**（100 锤，政治哲学，市政广场 + 古典共和 -> 1 个总督头衔）、
**罗马竞技会 Ludi Romani**（200，游戏和娱乐，娱乐中心有一级建筑 + 斗兽场未被建成 ->
以后建斗兽场立即完成）、**凯旋仪式 Triumphus**（200，军事训练，军营 + 曾占领主要文明原始首都
-> 全军升一级）、**百年祭 Ludi Saeculares**（100 起，神学，圣地 + 已创立宗教 ->
额外选一个本时代着力点，每时代一次）。造价与解锁市政逐行照 spec §5.4，一个数没动。

### 两处偏离规格书的实现要点（都是查实后不得不改）

**1. 门槛不用 `UnlocksFromEffect` + requirement set，改用「旗标虚拟建筑 + `RequiredBuilding`」。**
`Projects` 表没有 `RequirementSetId` 列；而四个附加条件里有三个在 325 个 `KIND_REQUIREMENT`
里根本没有对应项（政体等于古典共和、曾占领主要文明原始首都、斗兽场尚未被任何文明建成），
也没有 `REQUIREMENT_PLAYER_PROPERTY_MATCHES` 能让 Lua 当中介。更要命的是
`AttachModifierByID` **没有反向操作**，而政体条件与斗兽场条件都是**会变回 false** 的。
改成 Lua 幂等增删一栋 `BUILDING_RRW_PROJ_*`，`RequiredBuilding` 指向它 ——
一个字段同时表达「只有罗马能做」+ 全部附加门槛，条件变化实时生效。
`RequiredBuilding` 是原版在用的字段（7 行 `PROJECT_GRANT_RESOURCE_*` 就靠它）。

**2. 「生产栏里可见但灰显 + 悬停说明缺什么」做不到，引擎不支持。**
`ProductionPanel.lua:2208` 对 Project 先跑排除测试，假就连 `table.insert` 都不执行，
灰显条目根本不生成；引擎给 Project 的软失败文案只有 `LOC_PROJECT_FAILED_PREREQ_PILLAGED`
与 `LOC_PROJECT_FAILED_RESOURCE_REQUIREMENT` 两条（对照：建筑有
`LOC_BUILDING_CONSTRUCT_REQUIRES_DISTRICT`，所以建筑缺区域确实是灰显，Project 没有对应物）。
原版行为一致：没有航天中心的城市看不到太空项目，不是灰显。
按当初定的退路，「还缺什么」改放到**总览面板的项目格 tooltip** 与**百科条目**里 ——
Gameplay 每次算门槛时把原因写成 LOC tag 存进 `RRW_PROJECT_GATE_REASON_<KEY>`
（存 tag 不存译文，玩家中途换语言不会固化），面板现查现译。

### 纯数据的两个效果

元老院确立的总督头衔（`MODIFIER_PLAYER_ADJUST_GOVERNOR_POINTS`，**参数名是 `Delta` 不是
`Amount`**）与凯旋仪式的全军升级（逐字照抄兵马俑的
`MODIFIER_PLAYER_UNITS_ADJUST_GRANT_EXPERIENCE` + `Amount = '-1'`）都走原版
`ProjectCompletionModifiers` 表，没写 Lua。两条都是 `RunOnce = 1`。

### 百年祭

着力点弹窗 `UI/Custom/RRW_CommemorationPicker.*`，听 `Events.CityProjectCompleted`
（**确认是真事件**，签名 `(playerId, cityId, projectId)`，gameplay 与 UI 两个 context 都有；
HD 的 gameplay 脚本挂了 5 处。只 grep `Base/Assets` 会漏，原版那一处在 `DLC/Expansion2/` 下）。
**不做 HD 中国那种「时代切换时重挂上时代着力点」** —— 规格写的是「本时代的着力点」，
应当与原版着力点同寿命。

### 其它

- `city:IsOriginalCapital()` 是 UI 专有方法，包成 `RRW.UI_PlayerHasCapturedOriginalCapital`
  放进 `UI/Custom/RRW_Bridge.lua`（桥函数就该住在桥里；modinfo 把 RRW_Bridge.xml
  排在 AddUserInterfaces 最前，所以 gameplay 第一次调用时它一定就绪）。
- 四栋旗标虚拟建筑登记进 `HD_DUMMY_BUILDINGS`（`HD_Adapt_Urbs.sql` @ 20021，
  与 Urbs 那批同理：12500 那会儿它们还不存在）。
- 百科 `Database/Civilopedia.xml` 填了四个项目 × 2 段。

### 未验证项（未实机，逐条列出）

1. **`COST_PROGRESSION_PREVIOUS_COPIES` 对 Project 是否生效** —— spec §11 的待定项，
   **仍未查实**。实库 16 个用 cost progression 的 Project 全是 `COST_PROGRESSION_GAME_PROGRESS`；
   引擎二进制里这些字符串散列过，扫 164 个 dll/exe 零命中。
   **没有走「`NO_PROGRESSION_MODEL` + Lua 调价」的退路，因为 Lua 那一半做不出来**：
   gameplay 侧没有任何 API 能改 Project 造价，唯一的数据层杠杆
   `MODIFIER_PLAYER_CITIES_ADJUST_PROJECT_PRODUCTION` 是百分比，凑不出「每次 +100 定额」。
   所以退路的实机表现（造价恒 100）与「PREVIOUS_COPIES 不生效」完全一样，二选一没有下风。
   **实机一分钟可证**：做完一次百年祭，看下个时代造价是 200 还是 100。
2. 着力点修饰符会不会随时代结束失效 —— 只有读 HD `ChinaGameEraChanged` 的推断。
   若实机发现不失效（罗马着力点变永久增益），那是超出设计的加强；引擎没有
   `DetachModifier`，届时只能改成 requirement set 门控的静态修饰符，属于重做，要先回问设计方。
3. `FinishProgress()` 用在奇观（罗马斗兽场）上 —— T3 已证对区域可用，对奇观是推断。
4. `ProjectCompletionModifiers` + 玩家级集合 —— 有原版旁证，没实机。
5. `RequiredBuilding` 单独用（`PrereqDistrict` 留 NULL）—— 原版那 7 行都是两者并用。
6. UI 桥在凯旋仪式门槛这个调用点是否总是就绪；AI 罗马的该门槛是否能正确判定。

## 0.2.3 —— 简版项目图标 + 百年祭造价一律 100

### 项目图标换成简版

设计方重画了四张（`Art/*_简版.png`）：背景压成低对比的平紫、主体收成单一剪影。
`Art/build_project_icons.py` 改指新源图并重跑，七档全部重出。
**旧的四张留在 `Art/` 里没删**，想回退把 `SOURCES` 换回不带 `_简版` 的名字即可。

逐档目视复核（30/32/38/50 四档放大对照）：**上一版点名的问题解决了** ——
罗马竞技会在 32 档现在能看出是「马 + 战车」的剪影，背景拱廊退成平紫不再与主体抢。
四张在 30/32 上互相区分清楚：元老院是卷轴+神庙、罗马竞技会是马车、
凯旋仪式是拱门、百年祭是火盆。

（交付文件名 `罗马经济会_简版.png` 把「竞技」写成了「经济」，原样引用没改文件名，
管线注释里记了一笔。）

### 百年祭造价：一律 100，取消递增（设计方 2026-09-18 裁定）

原设计是「首次 100，每完成一次 +100」。落地时这条是 spec §11 唯一的待定项，
`COST_PROGRESSION_PREVIOUS_COPIES` 对 Project 到底认不认**查不实**，
而且**退路也做不出来** —— gameplay 侧没有任何 API 能改 Project 造价
（`GetProjectCost` 是 UI 专有只读），唯一的数据层杠杆
`MODIFIER_PLAYER_CITIES_ADJUST_PROJECT_PRODUCTION` 是百分比，凑不出定额递增。
设计方据此取消递增，问题随之消失。

落地改动：`Projects.sql` 改成 `NO_PROGRESSION_MODEL` / 0；
`LOC_PROJECT_ROME_LUDI_SAECULARES_DESCRIPTION` 与百科正文删掉递增那一句（中英各一处）。

**规格书与方案书一并同步了**（§5.4 表格与实现要点、§11、§12.3；方案书 §6.3、§13），
改动处都标了裁定日期。规格书平时是只读的，这次是设计方本人改的决定 ——
留着旧数值不同步，只会让下一个人按旧规格去「修」代码。

**spec §11 的待定项至此清空。**


## 0.2.4 —— 实机三处修复

### Urbs 虚拟建筑吃不到辐射产出（P0，实机报告）

玩家实测：罗马造神龛后确实拿到了祭坛的效果（城市作用域的继承是好的），
但**「罗马」自己和范围内的分城都吃不到辐射**。

病因是两个静默失败叠在一起，外加一个潜伏的崩溃：

1. `HD_Adapt_Urbs.sql` 在 LoadOrder **20021** 抄 `HD_BuildingRegionalYields` /
   `HD_BuildingRegionalRange`，而 **HD 是在 25000 才往这两张表填数据的**
   （`UpdateDataBase/HD_Regional_Yields.sql`：`from Buildings where RegionalRange > 0`）。
   20021 时两张表都是空的，`join ... on r.BuildingType = u.SourceBuilding`
   一行都匹配不上 —— 抄了 0 行，不报错、不进日志。
2. 就算匹配上也插不进去：`HD_BuildingRegionalYields` 有外键
   `YieldType references HD_BuildingRegionalYieldTypes`，那张类型表同样 25000 才填，
   **外键失败会让整条语句被静默丢弃**。
3. 潜伏崩溃：我们的虚拟建筑 `PrereqDistrict` 是 NULL，而 HD 的
   `Gameplay/RegionalYields.lua` 第 90/93/100/188 行**不判空**就
   `.. data.PrereqDistrict ..`（第 71 行那处反而判了）。
   所以 (1)(2) 单独修好之后，我们的 dummy 一进 `RegionalBuildingList`
   就会让 HD 的辐射刷新抛异常 —— **连别人的辐射一起死**。

修法两条：
- 辐射抄表挪进新文件 `Database/HD_Adapt_Urbs_Late.sql` @ **25010**，排在 HD 的 25000 之后。
  `HD_DUMMY_BUILDINGS` 的登记仍留在 20021（它不依赖 HD 表里已有的数据）。
- 虚拟建筑的 `PrereqDistrict` 改成**跟着源建筑走**。安全：dummy 的授予前提就是
  「罗马在那个区域里已经有本组的某一栋」，区域必然存在。先例：HD 的 287 栋虚拟建筑里
  102 栋 `PrereqDistrict` 非空，其中 `BUILDING_XHH_FESTIVAL_THEATER` /
  `BUILDING_FESTIVAL_*` 正是 Lua 用 `CreateBuilding` 授予的 InternalOnly 建筑。
  顺带让辐射从正确的区域格子发出，而不是从市中心。

**为什么之前的离线验证没抓到**：`Tools/verify.py` 把我们的 SQL 灌进「上一次启动
构建出来的快照」里跑，那份快照里 HD 的表早就填满了，所以怎么跑都正常。这一类错
只能靠比对 LoadOrder 判定。新增 `check_hd_table_order` 自动做这件事 ——
它读 HD 的 modinfo 与每个 .sql，算出每张 HD 表最早被 insert/update 的 LoadOrder，
再和我们读它的 LoadOrder 比。**把改动临时改回 20021 复跑，它准确报出了这三条。**

### 生产栏里的门槛红字不对（实机报告）

**顺带更正一条此前的错误结论。** T7 交付时判定「Project 的门槛一律落在
『不进列表』那一侧，`ProductionPanel.lua:2208` 先跑排除测试」，因此认为
spec §5.4 要的「可见但灰显 + 悬停说明缺什么」引擎做不到。
**实机证明：用 `RequiredBuilding` 表达门槛时，项目是可见 + 灰显 + 红字的。**
那个结论对 `RequiredBuilding` 不成立。

而那行红字的内容，就是 `RequiredBuilding` 指向的那栋建筑的 `Name` ——
原来复用的是项目自己的名字，于是红字读作「需要 元老院确立」，循环且毫无信息。

改法（设计方授权「完全可以把所有要求写到同一句里」）：四栋旗标虚拟建筑改用
专门的文案 `LOC_RRW_PROJ_GATE_NAME_*`，把全部要求写进一句短名词形式，
无论引擎拿什么模板包它都读得通：

| 项目 | 红字 |
|---|---|
| 元老院确立 | 「罗马」：市政广场 + 古典共和 |
| 罗马竞技会 | 「罗马」：娱乐中心（含一级建筑）+ 斗兽场尚未建成 |
| 凯旋仪式 | 「罗马」：军营 + 曾占领原始首都 |
| 百年祭 | 「罗马」：圣地 + 已创立宗教 |

总览面板项目格 tooltip 里那套动态「还缺什么」保留不动 —— 它给的是当前**具体**
缺哪一项，比红字更细。

### 百年祭机制简化（设计方裁定）

**200 锤、一次性、完成时获得 1 个万能政策槽位。** 原设计是「每时代一次 +
造价递增 + 完成时额外选一个本时代着力点」。

- 效果走 `ProjectCompletionModifiers` + `MODIFIER_PLAYER_CULTURE_ADJUST_GOVERNMENT_SLOTS_MODIFIER`
  （形状照抄紫禁城的 `FORBIDDEN_CITY_WILDCARD_GOVERNMENT_SLOT`）。
  **`RunOnce = 0`** —— 这是持续存在的槽位，不是一次性发放；写 1 的话槽位挂上那一瞬之后就没了。
- **「文化政策槽」在 Civ6 里不存在**：实库 `GovernmentSlots` 只有
  经济 / 军事 / 外交 / 伟人 / **万能** 五种。这里取万能槽（什么卡都能插，
  最接近「文化向」，也是紫禁城给的那种）。**若设计方本意是经济槽或外交槽，
  改 `Projects.sql` 第 4.3 节那一行的 `GovernmentSlotType` 即可，别处都不用动。**
- 拆掉的东西：「每时代一次」的状态机（`RRW_PROJECT_SAEC_ERA_<eraIndex>` /
  `RRW_PROJECT_SAEC_PENDING` 两个 property）、着力点选择弹窗
  `UI/Custom/RRW_CommemorationPicker.*`（文件删除并退登记）、
  `GameEvents.RRW_SelectCommemoration`、`Events.GameEraChanged` 的回调
  （它存在的唯一理由是重置那一格）、7 个弹窗文案 tag 与 2 个「本时代已完成」文案 tag。
- **风险一并消失**：「手动 attach 的着力点修饰符会不会随时代结束失效」原本是
  0.2.2 里没法离线验证的遗留项，现在这条路整个不存在了。

### 面板

城市列表里「罗马」那一行的小字改成**当前等级的拉丁名（Urbs）**，与其它城市一致。
「永恒之城 · 世界之都」只出现在上方项目区的身份牌里，不在列表里重复。

### 过程中自己制造又修掉的一个 bug（记在 playbook §5.6）

拆着力点那段代码时，第一版脚本用「往前找最近的分隔线、往后找下一个 function」
做边界，**一刀带走了同文件里 8 个事件处理函数**，而 `InitializeProjects` 里的注册
还留着 —— 等于 `Events.X.Add(nil)`。靠「每个 `.Add(X)` 的 X 都必须有定义」的
自检抓到，`git checkout` 还原后改成两端写死字符串 + 切之前 assert 重做。
playbook §5.6 已补这一条。


## 0.2.5 —— 百年祭定稿：永久着力点

**250 锤、一次性、选一个当前时代的着力点并永久获得其效果；可以暂不选择，留到之后的时代再选。**

设计意图（设计方原话）：让玩家攒到中世纪开永久的「翻译运动」——
1% 尤里卡约等于尾盘一万点总科技值。250 锤可能仍偏低，实机再调。

### 顺带查清了上一版着力点实现为什么「不够值」

**它在 HD 环境下只生效了一半。** HD 判断「玩家有没有某个着力点」走
`UI/Additions/HD_Utils.lua:87` 的 `PlayerHasCommemoration`，两步查：
先读玩家 property `HD_COMMEMORATION_HAS_<Index>`（HD 专门给「从时代系统之外
拿到着力点」留的钩子），再回落到 `Game.GetEras():GetPlayerActiveCommemorations`。

0.2.2 那版只挂了 `CommemorationModifiers`，**两条都不满足** ——
而 HD 里相当多着力点效果是 Lua 实现、靠这个 property 触发的
（整个 `Gameplay/Commemorations.lua`）。所以玩家花的锤子只换到了数据侧那一半。
现在两件都做：挂修饰符 + 置 `HD_COMMEMORATION_HAS_<Index>`
（HD 自己的中国就是这么置的，`CivilizationTraits.lua:202`）。

### 「过时代总弹窗」的根因与修法

上一版在 `Events.LocalPlayerTurnBegin` 上挂了「还欠着选择就再弹一次」，
本意是别让玩家误关丢奖励。实机后果：pending 一旦因为任何原因没清掉，
就变成**每个回合开始都弹**；玩家感知成「过时代就弹」，因为那时原版的
着力点弹窗也在弹，两个叠在一起。

现在：**只在项目完成那一刻自动弹一次**，回合开始的重弹整段删除。
关掉不丢 —— 总览面板的百年祭格子会显示「已完成 —— 尚有一个着力点待您选择，点击选取」
（暖金色、不打勾、可点），点它走 `LuaEvents.RRW_OpenSaecularesPicker` 重开。

这同时把「先不选、攒到更合适的时代再选」从漏洞变成了**正经玩法**。

### 两处有意的取舍

- **不排重。** 设计方明确允许选已经在用的着力点，弹窗只把它标注成「已在生效中」，
  不替玩家判断值不值（重复是否叠加未实测）。
- **有意不抄 HD 的 `HD_COMMEMORATION_CANNOT_SELECT_*` 两个 property。**
  HD 的中国选完会置它们，让 HD 自己的着力点界面把该项灰掉。我们不置：
  置了会连玩家在**正常时代转换**时的那次选择也一起挡掉，等于拿走一个本就属于他的选项。
- 挂载循环「把该着力点的所有 `CommemorationModifiers` 行都 attach 一遍」与
  HD 的 `ChinaSelectExtraCommemoration` 逐行一致，包括 HD 自己那套
  `X` / `X_ATTACH` / `X_ATTACH_EXTRA` 三连（翻译运动一个就有 24 行）。HD 也是全部照挂、不筛。

### 政策槽方案退役

`RRW_SAECULARES_WILDCARD_SLOT` 与它在 `ProjectCompletionModifiers` 的挂载一并删除。
百年祭的效果现在不在那张表里 —— 「让玩家自己挑一个」写不成修饰符。

顺带留档一条事实更正：设计方说的「文化政策槽」是 HD 把 `SLOT_DIPLOMATIC` 改名
（`Texts/HD_Text_Policies.sql:12/519`），原版叫「外交」；Civ6 没有独立的「文化」槽。

### `Tools/verify.py`

`check_loc_refs` 现在会先剥掉注释再找 LOC 引用。否则「我们**有意不用** HD 的
`LOC_XXX`」这类说明性注释会被当成引用，逼着人要么去定义一个根本不用的 tag、
要么不敢在注释里写出名字。加完做了双向验证：真代码里的假 tag 仍被抓到，
注释里的同一个 tag 被忽略。

## 0.2.6 —— Urbs 虚拟建筑的名字与图标；百年祭 UI 与文案

### 虚拟建筑的图标全是纪念碑（实机报告）

城市详情里的建筑图标名是引擎按 `"ICON_" .. BuildingType` 硬拼的（与通知图标同一套
规则，playbook §1.3(e)），所以它要找 `ICON_BUILDING_RRW_URBS_<X>` —— 没人定义过，
回落成了纪念碑。

**解法：整批别名到源建筑已有的图集格子上，一张图都不用画。**
`UpdateIcons` 除了 XML **也吃 .sql**（HD 有六个用例，如
`UI/Icons/HD_Icons_CityState_Resources.sql`），表是 `IconDefinitions(Name, Atlas, 'Index')`。
新增 `Icons/Icons_UrbsAlias.sql` @ LoadOrder 30000：

```sql
insert or replace into IconDefinitions (Name, Atlas, "Index")
select 'ICON_BUILDING_RRW_URBS_' || substr(Name, 15), Atlas, "Index"
  from IconDefinitions where Name like 'ICON_BUILDING_%' and Name not like 'ICON_BUILDING_RRW_%';
```

名字对得上是因为两边构造严格互补：虚拟建筑去掉 `BUILDING_` 前缀，图标别名去掉
`ICON_BUILDING_` 前缀。30000 是为了晚于所有加建筑图标的 mod。

### 虚拟建筑名字加「（来自「罗马」）」

之前虚拟建筑直接复用源建筑的 Name tag，城市详情里「神社」和继承来的「祭坛」
长得一模一样，玩家分不出哪个是自己造的。

文本库里没有 `Buildings` 表（那在 gameplay 库），跨库 join 做不到，所以同样走
**按 tag 名做字符串运算**：`Texts/Texts_UrbsAlias.sql` @ 30000 为每个建筑名生成
一条别名 tag，内容是 `{源 tag}（来自「罗马」）`；gameplay 侧把虚拟建筑的 `Name`
设成 `'LOC_RRW_URBS_' || 源建筑的 Name`。

靠 `{LOC_XXX}` 嵌套引用取源名字，所以**源名字被谁改过都自动跟随** ——
HD 把祖先厅改名成会议堂，我们这边一个字都不用动。

模式是 `LOC_BUILDING_%NAME%` 而不是 `%_NAME`：67 栋源建筑里有 5 栋的 Name tag
结尾是 `_NAME_UC_JNR`（JNR 给圆形剧场、两座博物馆、广播中心、研究实验室改过名），
写 `_NAME` 会漏掉它们。**这一条离线验证不到** —— `DebugLocalization.sqlite` 是
mod 合并之前的原版快照，里面一条 JNR tag 都没有。

### 百年祭文案

- 去掉 `**`（Civ6 文本不渲染 markdown，会原样显示）
- 去掉「完成后可以暂不选择，留到之后的时代再选」
- 开头改成「**完成后可随时在「罗马共同体」页面中选择**一个当前时代的着力点，
  并永久获得其效果」—— 把入口直接写进描述，比事后解释有效
- 百科正文同步

### 百年祭弹窗

1. **总览面板盖住弹窗**（实机）：两者原来都只是 `ContextPtr:SetHide(false)`，
   同一层里谁在上面取决于注册顺序，不可靠。改用原版的模态弹窗队列
   `UIManager:QueuePopup(ContextPtr, PopupPriority.High)` / 关闭时 `DequeuePopup`
   （实查 `Base/Assets/UI` 与 DLC 共 88 处 QueuePopup 用例）。
2. **去掉「✗ 已在生效中」标注**：设计上就允许叠加生效，标注反而像在说
   「这个别选」。候选列表现在只按时代窗口过滤，不看玩家已有什么
   （`GetActiveCommemorationSet` 整个函数删除）。
3. 去掉底部那行小字。
4. **对比度**（实机反馈「黄字蓝字和背景糊在一起」）：`WindowFrameHUD` 只是个
   半透明边框，底下直接是游戏世界。整窗加一层 `parent-26` 的深蓝底
   （alpha 225），列表条目内再压一层（alpha 150，**必须是第一个子控件**，
   同级控件按书写顺序自下往上叠），标题/副标题/条目文字全部给显式高对比色 + 描边。

### 面板：百年祭「可点」的视觉提示

只靠图标偏暖看不出来能点（实机反馈）。四格各加四条细边 Box，
「待选择」时染成与轨道上「可晋升」**同一个蓝**（`GetCellState('next').track`），
所以玩家在这个面板里只需要学一次「蓝色 = 可以点」。

### `Tools/verify.py`

以下划线结尾的 `LOC_*` 不再算引用 —— 那是字符串拼接用的前缀
（`'LOC_RRW_URBS_' || b.Name`），真 tag 不会以下划线收尾。

## 0.2.7 —— 百科里找不到四个项目

### 根因：页一直都在，只是**名字**不对

原版那条 `FROM Projects` 的 `CivilopediaPageQueries` 确实存在（实库 RowId 45，
源文件 `Base/Assets/Gameplay/Data/Civilopedia.xml:262`），HD 也没有替换百科 ——
它在 `DL_Civilopedia.xml` @ 16010 把 WONDERS 整段删了重建，**重建出来的项目那条
与原版逐字一致**，而且它替换的十一个页面脚本里没有 `CivilopediaPage_Project.lua`。
我们那 8 行正文也早就落库了。

真正的问题在 `CivilopediaSupport.lua:300-312`：页的标签名与页头取自
`FindPageTextKey(...)`，取不到才回落到 **`page.Name`**，而那条查询选出来的
`page.Name` 是 **`ShortName`**。

spec §12.3 刻意让四个项目的 `*_SHORT_NAME` 在中文下**保留拉丁原文**
（Senatus / Ludi Romani / Triumphus / Ludi Saeculares），而生产栏走的是 `Name`
（元老院确立 / 罗马竞技会 / 凯旋仪式 / 百年祭）。原版每个项目的中文
SHORT_NAME 与 NAME 都是同一串，百科这套取名约定就架在这个前提上 ——
**我们这四个是全库唯一的例外**。于是中文玩家在「奇观 → 项目」那 341 个页里
找「元老院确立」，摆在那儿的却是夹在一堆拉丁名之间的 "Senatus"。

对得上的指纹：生产栏里**右键**项目走 `LuaEvents.OpenCivilopedia(ProjectType)`
→ `CivilopediaSearch` 的 **PageId 精确匹配**分支，所以右键一直能开到正确的页。
「右键能开、列表里找不到」正是「页在、名字不对」。

### 改法

- **`Texts/Texts_Pedia.sql`（新）@ UpdateText 20006** —— 定义
  `LOC_PEDIA_WONDERS_PAGE_<ProjectType>_{TAB_NAME,TITLE}` 共 8 个 tag。
  这是原版自带、**优先于 `page.Name`** 的覆盖点（`CivilopediaSupport.lua:598` 的
  `FindPageTextKey` 第一顺位模板，已逐字核对）。中文写成与生产栏**逐字相同**的那一串。
  只挂 InGameActions —— 主菜单没有百科。
- **`Database/Civilopedia.xml`** —— 加 8 行 `CivilopediaPageSearchTerms`
  （每页两条：拉丁原文 + `LOC_CIVILIZATION_ROME_NAME`）。页名换成中文后索引里
  不再有拉丁串，这一步是**防回归**，顺带让搜「罗马」能一次捞出四条。只引用已有 tag。
- **没有动 `*_SHORT_NAME`**：那是 spec 原文，而且 ShortName 还被
  `CivilopediaPage_Project.lua:24` 的前置项目列表用着。
- 与 HD 无关，两种环境同一套落地，不需要 HD 专属文件。

### `Tools/verify.py`

`LOC_PEDIA_*` 不再算「定义了没人引用」—— 这一类是**引擎按命名约定自己去探**的
（`Locale.HasTextKey`），代码里永远不会出现字面量。算进孤儿只会制造一条永远
消不掉的告警，然后大家就开始无视告警了。

### 未验证

**实机能不能显示出来没验过。** 百科是纯 UI 呈现，离线只能证明数据行在、
并且按引擎的查表逻辑重放会得到期望的字符串（子 agent 重放了
`CacheData_FetchData` 的全部 PageQueries + 三张 Excludes 表，以及 `FindPageTextKey`
的三段模板，全绿）。要看三件事：中文「奇观 → 项目」里是否出现四条中文条目、
点开后页头与两段正文是否正常、搜索框输「元老院确立」/「Senatus」/「罗马」是否命中。
另：全文搜索的分词行为没验证；百科右栏缩略图的图集档位没核（playbook §1.3b）。

---

## 0.2.8 —— 都会摘掉 +50% 伟人点

设计方要求。修饰符、`BuildingModifiers` 挂载、中英文案一并删除。

`Database/Requirements.sql` 里 `MODIFIER_CITY_INCREASE_GREAT_PERSON_POINT_BONUS`
的 `DynamicModifiers` 声明**保留**：它是实库里唯一能表达「本城伟人点 +N%」的类型
（任务书原本指定的 `MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT` 是给某类伟人
加定额点数，表达不了百分比），以后想加直接可用。

---

## 0.2.9 —— 城市等级阶梯重排；取消同级建筑继承

### 设计变更（设计方定稿）

分层改成 **区域地基与改良 → 建筑与商路 → 区域位与相邻加成 → 唯一**。

| 级 | 变化 |
|---|---|
| 自治市 | 区域建造 33% → **立即完成 20%**；每人口 0.3 → **0.4**；+1 移动力改为**解锁「后勤补给」后**才生效 |
| 特许市 | **移除 +1 区域位**（上移都会）；**新增**建筑建成返还其生产力消耗 25% 的金币，7 人口后再来一份 |
| 都会 | **接收 +1 区域位**；**新增**专家 +1 对应产出（10 人口后再 +1）；**新增** 5 个专业化区域后专业化区域每相邻区域 +1 相邻加成 |
| 罗马 | **独占**原都会的商路两条；**取消**同级建筑特效继承；四个项目保留 |

设计方对数值的说明（记下来免得以后又拿原版做基准）：
**不要拿原版产能衡量 HD。** 按 HD 区域地基 100 锤算，33%→20% 是一次性砍 13 锤，
而每人口 0.3→0.4 在 2 人口时约 +0.4/回合，要 30 回合才回本。

### 取消同级建筑特效继承（T6 整套移除）

原因：它在体感上是**纯数值**。互斥规则玩家当然知道，但这套实现里建筑是自己冒出来的，
玩家从来没有经历过一次「这里本来只能选一个」的瞬间——**打破规则这件事看不见**。

由此得到一条判据：**「突破感」不是效果的属性，是呈现的属性。**

删除约 830 行：`Urbs_Dummies.sql`、`HD_Adapt_Urbs.sql`、`HD_Adapt_Urbs_Late.sql`、
`RRW_Urbs.lua`、`Texts_UrbsAlias.sql`、`Icons_UrbsAlias.sql`。
历史完整保留在分支 **`archive/urbs-building-inheritance`**。

**保留并拆出** `Database/BuildingTiers.sql` @ 20020 与 `Database/HD_Adapt_Tiers.sql` @ 20021
—— `RRW_BuildingTiers` 不能跟着删，`Gameplay/RRW_Projects.lua` 用它判定
「罗马竞技会」的「娱乐中心拥有一级建筑」条件。

途中评估并否决的三条替代路线，连同否决理由写在 spec §5，不再赘述。

### 实现要点

- **专家产出没有任何修饰符能改**，只活在 `District_CitizenYieldChanges` 与
  `Building_CitizenYieldChanges` 两张表里。照抄马拉卡纳体育馆的做法：每个专业化区域
  一栋**绑定该区域**的 0 成本建筑携带 `Building_CitizenYieldChanges`，
  再用 `SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE` 授予。
  **绑定区域本身就完成了筛选**，不需要任何「这个区域是不是学院」的条件判断
  （马拉卡纳那 7 条 attach 的 `SubjectRequirementSetId` 全是 NULL，就是这个道理）。
- **让这类建筑不进生产列表的是 `MustPurchase = 1`，不是 `InternalOnly`**
  （`ProductionPanel.lua:2037` 的过滤条件就是 `not row.MustPurchase`），
  再挂一条永远拿不到的前置建筑把购买路径也堵死。
- **相邻加成用区域的相邻产出类型，不是专家产出类型**：港口的专家给食物，
  但它的相邻加成给金币。原版连 `LOC_DISTRICT_DISTRICT_1_FOOD` 都没有，正好印证。
- **四个项目摘掉 `Projects.PrereqCivic`**：填了它项目就会进市政树的解锁图标行，
  实机图标溢出。摘掉不放松门槛——市政判定本来就在 `RRW_Projects.lua` 的
  `EvaluateGate` 第 1 步，项目可否进行由 `RequiredBuilding` 的旗标决定。

### 文本

`Texts/Texts.sql` 从此是**唯一**文本来源，spec §12 降级为「仅供理解意图」。
0.2.9 实机时发现 spec §12、UA 描述、四级描述、项目名四处各自停在不同版本上。
会被改的词（项目名、市政名）一律改成 `{LOC_XXX}` 嵌套引用。
`LOC_ROME_RANK_PANEL_URBS_BADGE`：唯一首都 / Sole Capital → 罗马 / Rome。

### 工具

`Tools/verify.py` 新增 `_snapshot_is_usable`：`Cache/Debug*.sqlite` 若不是一次
**完整的 Expansion2 对局**留下的（实测退化后 `Buildings` 只剩 80 行、没有
`DISTRICT_DAM`），我们 `criteria = Expansion2` 的 SQL 会喷一屏假外键错。
认出这种快照就把 SQL 校验整体降级为告警并说明该怎么办。

### 未验证

特许市的建筑返金、都会的专家产出与相邻加成都只跑过真库干跑，**没有实机确认**。
其中专家产出最值得重点看——它走的是 dummy 建筑携带 `Building_CitizenYieldChanges`
这条路，虽有马拉卡纳作先例，但我们的授予方式与它不同（少一层 attach）。

---

## 0.2.10 —— 修都会专家产出；修 HD 态市政名；补打包

### 都会「专家 +1 对应产出」的基础那一份从来没生效

实机症状：10 人口以下毫无变化，10 人口之后**只有 +1 而不是 +2**。

根因：0.2.9 把 7 条授予**直接挂在等级建筑上**，`SubjectRequirementSetId` 为 NULL。
这样的修饰符**只在附加的那一瞬间求值一次** —— 也就是城市晋升都会的那一刻，
城里通常一个专业化区域都还没有，`GRANT_BUILDING_IN_CITY` 找不到地方放，
静默落空且永不重试。`_2` 那七条因为带了 10 人口需求集会被反复求值，
等到 10 人口时区域已经建好，所以偏偏只有它们生效。

改成**湿婆神庙**（`MEENAKSHI_DISTRICT_*_EXPERT`，单城作用域）的两层结构：

```
BUILDING_RRW_RANK_METROPOLIS
  └ MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER        逐区域 attach，新区域会被补上
      └ MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE
          OwnerRequirementSetId = DISTRICT_IS_DISTRICT_<X>_REQUIREMENTS
```

`_2` 的 10 人口判定与区域类型合成一个 `TEST_ALL` 集合放在同一列，
写法照抄 `DISTRICT_IS_HOLY_SITE_PRASAT_10_POP`（原版就是在区域主体上混放
区域判定与城市人口判定，可见城市级需求能从区域反查到城市）。

真库干跑逐列断言：外层与内层三列都与湿婆神庙完全一致。

**更正 0.2.9 的一条记录。** 那里写的「绑定区域本身完成了筛选，不需要条件判断
（马拉卡纳那 7 条 attach 的 `SubjectRequirementSetId` 全是 NULL）」是错的：
区域类型的筛选在**内层的 `OwnerRequirementSetId`** 上，当时只看了 Subject 那一列。
同一个错误本项目犯过两次（上一次是海港的「全国 +50%」），
已作为一条独立纪律写进 playbook §4。

### HD 态 UA 文案显示「防御战术」而不是「后勤补给」

HD 不覆盖 `LOC_CIVIC_DEFENSIVE_TACTICS_NAME`，而是
`update Civics set Name = 'LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME'` —— **换指针，不改原 tag**。
所以我们文案里的 `{LOC_CIVIC_DEFENSIVE_TACTICS_NAME}` 照样展开成旧名字。
CivicType 没变，`RRW_Ranks.lua` 的 `HasCivic` 判定一直是对的，只有显示错。

修在 `Texts/Text_HD.sql` 末段：HD 态把**本 mod 自有 tag 里**的该占位符整体 `replace`
成 HD 的 tag。正文仍只在 `Texts/Texts.sql` 写一份；`where` 限定自有前缀不扫全表；
替换后源串消失，故天然幂等。真本地化库干跑命中 4 行（中英 × 2 个 tag）。

### 发布准备

- **新增 `Tools/package.py`**：出 `dist/RomeRework-v<版本>.zip`。
  装包内容完全由 `RomeRework.modinfo` 的 `<Files>` 清单决定，不另列一份。
  出包前校验：清单文件存在且**大小写与磁盘一致**、Action 引用都在清单里、`verify.py` 通过。
  约 3 MB / 57 个文件（`Art/` 的 34 MB 设计稿不进包）。
- **`.modinfo` 的中英描述**还在宣传 0.2.9 已移除的「同级建筑特效继承」，重写。
  这是测试者在 mod 管理器里看到的第一段文字。
- **README 上半部分**（开头那张阶梯表、HD 适配清单、「§12 是唯一文本来源」）
  还停在 0.2.9 之前，一并对齐；新增「打包发给别人测试」一节。
- 顺手记一条解析坑：用正则找 `<Files>` 块**必须先去 XML 注释**——
  本项目 modinfo 的注释里就写着「必须出现在底部 `<Files>` 里」，
  不去注释会把那句当成开标签，把 `AddUserInterfaces` 的条目也算进清单。

### 仍未实机确认

- 本轮专家产出的新结构（改动已逐列比对过湿婆神庙，但没进过游戏）。
- 百年祭着力点是否永久生效；四个项目的中文百科条目。

---

## 0.2.11 —— 三级的第三格统一成「市政解锁」

### 设计（设计方定稿）

自治市、特许市、都会各有三格，**三格的性质对齐**：

| 级 | 立即解锁 | 立即解锁、后续翻倍 | 后续由市政解锁 |
|---|---|---|---|
| 自治市 | 区域立即完成 20% | 每人口 +0.4 粮锤（3 区域后翻倍） | 「后勤补给」后境内单位 +1 移动 |
| 特许市 | +1 商路容量 | 建筑返金 25%（3 个专业化区域后翻倍） | 「公会」后再翻倍 |
| 都会 | +1 区域位 | 专家 +1 对应产出（10 人口后翻倍） | 「行政部门」后额外标准相邻加成 |

罗马不变。两处删除：特许市的「7 人口翻倍」、都会的「5 个专业化区域」前置。

### 特许市返金改成三档 25% / 50% / 100%

落地方式与既有的翻倍一致：**不改 25 这个数，而是再挂一份**。

**两个条件的先后是不定的**（3 个专业化区域与「公会」谁先都可能），
所以必须为「两个都满足」单独再挂一份交叉项，四份各 25：

| 修饰符 | 百分比 | 门槛 |
|---|---|---|
| `RRW_COLONIA_BUILDING_REFUND` | 25 | 无 |
| `RRW_COLONIA_BUILDING_REFUND_BONUS` | 25 | A = `RRW_REQUIRES_CITY_HAS_3_SPECIALTY` |
| `RRW_COLONIA_BUILDING_REFUND_BONUS_2` | 25 | B = `PLAYER_HAS_CIVIC_GUILDS_REQUIREMENTS` |
| `RRW_COLONIA_BUILDING_REFUND_BONUS_AB` | 25 | A 且 B = `RRW_REQUIRES_3_SPECIALTY_AND_GUILDS` |

真值表：都没有 25%、只有 A 50%、只有 B 50%、两个都有 100% —— **与先后无关**。

**「同源挂多份会不会重复生效」已查证**：原版**拉美西斯**在同一个 Trait 上挂了两份
同类型返还（`+30 / IncludeWonder = 1` 与 `-15 / IncludeWonder = 0`），
净效果是奇观 +30%、普通建筑 +15% —— 引擎对同源多份是**各自求值后相加**，
不去重也不只取一份，正是我们要的。我们这四份 `RunOnce` / `NewOnly` / `Permanent`
全是 0（`RunOnce = 1` 才是「一次性奖励」的标记），`BuildingModifiers` 里各一行无重复。

> **本轮第一版写错过一次，设计方当场发现。** 当时拆成 25 / 25 / **50**，
> 那个 50 默认「A 已经吃上了」：公会先于 3 个专业化区域解锁时会直接跳到 75%。
>
> 教训：**分档只要有两个及以上互相独立的条件，加法拆分就必须把交叉项单独拆出来。**
> n 个条件要 2^n − 1 份。文案写「分别在 A 和 B 后翻倍」时，语义是
> 25 × 2^(满足数)，跟顺序无关 —— 实现必须还原这张真值表，而不是假定某个顺序。

### 都会相邻加成换门槛

7 条 `RRW_METRO_ADJ_*` 的 `OwnerRequirementSetId`：
`RRW_REQUIRES_CITY_HAS_5_SPECIALTY` → `PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS`。
「行政部门」就是原版的 `CIVIC_CIVIL_SERVICE`。

### 两条实现事实

- **`PLAYER_HAS_CIVIC_GUILDS_REQUIREMENTS` 与 `PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS`
  都是原版现成的集合**，HD 与 JNR 都没有定义它们，所以 `criteria = Expansion2` 的文件
  可以直接引用，不会在纯风云变幻环境下丢行。用之前查过这一点 ——
  引用 HD 符号会静默丢行，是本项目的老坑。
- 「城市对象上测玩家级需求」两侧都有先例：Subject 侧 `MEKEWAP_HOUSING_WITHCIVILSERVICE`，
  Owner 侧 HD 马格努斯「横向一体化」。
  （**更正**：这里原先写的 Owner 侧先例 `CL_NAT_WONDER_ADJUST_GREATWORK_YIELD_GOLDEN`
  不是原版，是某个自然奇观 mod 的 58 条修饰符之一。另外「相邻加成那七条继续用 Owner 列」
  这个决定本身是错的，见 0.2.12。）

### 文本

中英各 4 处（特许市与都会的等级描述 + UA 整段里对应的两句）。
市政名一律写 `{LOC_CIVIC_GUILDS_NAME}` / `{LOC_CIVIC_CIVIL_SERVICE_NAME}` 嵌套引用。
已核 HD 只给「防御战术」和「博物学」换过 `Civics.Name` 指针，**这两个市政都没动**，
所以两种环境通用，不需要往 `Texts/Text_HD.sql` 里加东西。

### 一条踩坑

干跑时写了「`RRW_REQ_CITY_HAS_7_POPULATION` 已不存在」这种断言，结果假失败：
**`Cache/Debug*.sqlite` 里本来就有上一次开游戏时我们自己写进去的旧行**。
快照能判的是「跑完我们的 SQL 之后长什么样」，不是「我们的 SQL 写了什么」——
后者只能去源文件 grep。已写进 playbook §4。

### 未实机确认

返金的三档（真值表四种组合已干跑断言，从库里读门槛反推合计，不是复述源码假设）；
相邻加成的新门槛。

---

## 0.2.12 —— 都会相邻加成改用 attach 门槛

### 症状

实机：都会的「额外标准相邻加成」**开局就生效**，没有等「行政部门」。

### 根因

0.2.11 把 `PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS` 直接挂在
`MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY` 本体的 `OwnerRequirementSetId` 上。

需求集本身没问题 —— 它和 HD 马格努斯「横向一体化」用的
`PLAYER_HAS_CIVIC_CIVIL_SERVICE_REQUIREMENTS` **逐字段相同**
（同一个 `REQUIREMENT_PLAYER_HAS_CIVIC` / `CIVIC_CIVIL_SERVICE`，各标志位全 0）。
所以问题出在效果：**`EFFECT_DISTRICT_ADJACENCY` 不理会挂在它自己身上的 Owner 条件**。

旁证：全库所有 `EFFECT_DISTRICT_ADJACENCY` 用例里，没有一个原版用例把条件挂在本体
Owner 列上；唯一带条件的非我方用例（比萨斜塔）也是「前面一层 attach」。
由此推断 0.2.9 的「5 个专业化区域」门槛多半也从没真正拦住过它 ——
当时只在 5 个区域之后看过，看不出来。

### 修法（设计方建议：参考马格努斯的横向一体化）

```
BUILDING_RRW_RANK_METROPOLIS
  └ RRW_METRO_ADJ_ATTACH_<X>   MODIFIER_SINGLE_CITY_ATTACH_MODIFIER
      OwnerRequirementSetId = PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS
      └ RRW_METRO_ADJ_<X>      MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY   无任何条件
```

马格努斯的 `HD_GOVERNOR_MANAGER_LEFT_3_*_LATE` 就是 owner = 城市、
Owner 列挂「玩家有行政部门」、解锁后中途生效。我们把同样的门槛挪到
`EFFECT_ATTACH_MODIFIER` 这一层 —— 标准效果，条件会被正常求值与重估；
本体回到无条件形态，也就是它现在「生效太早」时的形态，这一点实机已证明能用。

真库干跑断言：都会挂载仍 22 条；7 组外层 = `SINGLE_CITY_ATTACH` + Owner 行政部门，
本体 = 无条件；门槛集合与马格努斯逐字段相同。返金真值表与专家链路回归通过。

### 更正两条写错的「先例」

- 0.2.11 写的 Owner 侧先例 `CL_NAT_WONDER_ADJUST_GREATWORK_YIELD_GOLDEN`
  **不是原版**，是某个自然奇观 mod 的。已改成马格努斯。
- 0.2.9 写的「`MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY` 是德国汉萨同款、156 处先例」
  也不对：除我们外只有城市学校（JNR）与比萨斜塔两个用户，都不是原版；
  原版常用的是玩家作用域版 `MODIFIER_PLAYER_CITIES_DISTRICT_ADJACENCY`（17 处）。

### 仍需实机确认

- 行政部门解锁**前**相邻加成不生效、解锁**后**生效。
- 特许市返金的第二、三档（门槛挂在 `GRANT_YIELD_PER_BUILDING_COST` 本体的 Subject 列上）。
  那是另一个效果，没有证据表明它也不理会条件；但如果实测发现也提前生效，
  同样的修法（前面加一层 attach）直接适用。

---

## 0.2.13 —— 都会专家「对应产出」按 HD 的定义；modinfo 误挂两行

### 症状

实机：都会的商业中心专家只多了 **1 金币**。

### 根因

「+1 对应产出」写成了字面上的 +1。但「对应产出」是 HD 的**术语**，
**1 份**的数值由 HD 的 `DistrictCorrespondingYieldType_HD` 定义
（`Civ6HarmonyInDiversity/UpdateDataBase/HD_CorrespondingYields.sql`，LoadOrder 16001；
百科「区域对应产出」一章逐条列出）：

| 区域 | 1 份对应产出 |
|---|---|
| 学院 / 圣地 / 剧院广场 | 1 科技 / 1 信仰 / 1 文化 |
| 军营 / 工业区 | 1 生产力 |
| **商业中心 / 港口** | **3 金币** |

港口还错得更多：之前给的是 1 **食物** —— 按原版「港口专家产食物」推的，
但那是专家的本体产出，不是「对应产出」。

### 修法

- **HD 态**：`Database/HD_Adapt.sql`（20010）从 `DistrictCorrespondingYieldType_HD`
  **派生**这 14 行，按每栋 dummy 自己的 `PrereqDistrict` 去表里找，不硬编码区域名。
  这正是 HD 自己的写法 —— 公交站、警署等「N 份对应产出」都是这么生成的。
  HD 以后调数值我们自动跟随。
- **原版态**：`Database/UA_Ranks.sql` 的兜底值改成与 HD 定义相同的数，两种环境文案一致。
- **英文**改用 HD 的术语：`Specialists provide +1 corresponding yield`
  （原来的 `+1 of their district's yield` 照字面读就是 1）。中文不动。

别拿马拉卡纳当口径：它那几栋 dummy 是原版自带的，HD 没改数值，商业中心 / 港口仍是
+4 金币，和 HD 自己的「+4 对应产出」文案其实对不上。

干跑断言：HD 态 14 栋 dummy 逐行等于 HD 表；原版兜底与 HD 态逐行相同；港口不再是食物。

### 顺带修：modinfo 里 20010 的 HD action 误挂了两个文件

0.2.9 删 T6 时，把 `BuildingTiers.sql` 与 `HD_Adapt_Tiers.sql` 两行粘进了
`RRW_DATABASE_HD`（20010）—— 缩进都是歪的。结果装了 HD 时两个文件**各跑两遍**，
其中一遍早于注释要求的时间点（20020「必须晚于所有 mod 往 Buildings 插完行」）。
两个文件都是幂等的，后一遍把前一遍的结果整体重建，所以最终结果碰巧是对的 ——
但这是实打实的「多次生效」隐患，删掉。现在每个 `Database/` 文件只属于一个 action（已断言）。

### 一条过程记录

第一版修改用正则替换，替换串经 shell heredoc 丢了分组引用，把 `UA_Ranks.sql` 四行改坏了；
`verify.py` 当场报错，已从 git 还原后改用 Write 写脚本、函数式替换重做。
（playbook §5 早有「heredoc 转义会坏」这条，这次又踩一遍。）

---

## 0.2.14 —— 特许市返金翻倍改用 attach 门槛

### 症状

实机：特许市返金的三种翻倍情况（只有 3 个专业化区域 / 只解锁公会 / 两者都有）
**全都没生效**，只有无条件那 25%。

### 根因

与 0.2.12 都会相邻加成**同一类问题，表现相反**。

0.2.11 把三档门槛直接挂在 `MODIFIER_SINGLE_CITY_GRANT_YIELD_PER_BUILDING_COST` 本体的
`SubjectRequirementSetId` 上。这个效果（`EFFECT_GRANT_CITY_YIELD_PERCENT_BUILDING_CREATED_COST`）
**本体上带了条件就不生效**：

- 全库所有非我方用例，本体上**都没有条件**（红衣主教、拉美西斯两份、大城府）；
- 唯一带条件的原版用例 —— 大城府 `MINOR_CIV_AYUTTHAYA_CULTURE_COMPLETE_BUILDING` ——
  把条件（`PLAYER_IS_SUZERAIN`，宗主身份随时变化）放在外层
  `MODIFIER_ALL_PLAYERS_ATTACH_MODIFIER` 上，内层返金无条件。
  这也证明外层 attach 上的条件会被动态重估。

### 修法

```
BUILDING_RRW_RANK_COLONIA
  ├ RRW_COLONIA_BUILDING_REFUND                 25%，无条件，直挂（本来就生效）
  └ RRW_COLONIA_REFUND_ATTACH_<X>               MODIFIER_SINGLE_CITY_ATTACH_MODIFIER
      OwnerRequirementSetId = 该档门槛（A / B / A且B）
      └ RRW_COLONIA_BUILDING_REFUND_<X>         25%，无条件
```

门槛写 Owner 列，与 0.2.12 都会相邻加成同构（那边已实机确认修好）。
四份拆分与顺序无关的真值表不变：25 / 50 / 50 / 100。

干跑断言：四份返金本体都不带条件；只有无条件那份直挂，其余三份走外层；
沿 attach 链读门槛算出的真值表四种组合全对；结构与大城府同构。
相邻加成、对应产出、专家链路三套回归通过。

### 全量审计

本 mod 所有「本体自带条件」的修饰符共 38 条，只落在三种（效果，列）组合上，
**每一种都有原版同列先例**：

| 效果 / 列 | 用在 | 原版同列先例 |
|---|---|---|
| `EFFECT_ADJUST_CITY_YIELD_MODIFIER` / Owner | 罗马商路系数 14 条 | 79 个，且自 Phase 1 起实机正常 |
| `EFFECT_ATTACH_MODIFIER` / Owner | 返金与相邻加成的外层门槛 10 条 | 93 个 |
| `EFFECT_GRANT_BUILDING_IN_CITY_IGNORE` / Owner | 都会专家 dummy 14 条 | 湿婆神庙等 15 个，已实机确认 |

所以同类第三个坑现在没有埋着。已把这条推广成 playbook §4 的通则。

---

## 0.2.15 —— 专家 dummy 按 HD 约定命名；**修：不装 HD 时都会 / 特许市部分效果静默失效**；verify 新增三项检查

### 1) 都会专家 dummy 出现在城市建筑列表里

城市总览「建筑」页**没有任何过滤**：`CitySupport.lua` 对每个区域调
`GetBuildingsAtLocation(区域格)`，`ViewPanelBreakdown` 原样渲染（原版与 HD 替换版都如此）。
专家 dummy 必须绑定区域才能让专家产出生效，所以必然显示。
「很多虚拟建筑本来就不显示」是 HD 城市政策子模组的过滤，它只处理**市中心**的 `InternalOnly` 建筑。

设计方裁定照 HD 的约定办：**不藏，起一个一看就懂的名字**（HD 对湿婆神庙 / 马拉卡纳 dummy 就是这么做的）。

- 名字：`[COLOR:Res<产出>LabelCS]专家产出已提升[ENDCOLOR]` / `Specialists yield bonus`（按产出着色）；
- 说明：`都会：专家额外+3 [ICON_Gold] 金币。`，10 人口那份写 `都会（10 人口）：……`；
  数值与 gameplay 里实际派生出的专家产出逐条比对过；
- `CivilopediaPageExcludes` 挡掉 14 栋的百科页（与 HD 对湿婆 / 马拉卡纳 dummy 相同）。
  已知局限同样相同：区域百科页的「建筑」清单另走 `InternalOnly ~= true` 过滤，不看排除表。

途中写过一版 `ReplaceUIScript` 串进 CityPanelOverview 替换链、按前缀隐藏的方案，
改走 HD 约定后删掉未注册。

### 2) 顺带修：15 栋专家 dummy 漏登记进 `HD_DUMMY_BUILDINGS`

等级载体与项目旗标都登记了，唯独 0.2.9 加的专家 dummy 漏了 —— HD 会把它们当真建筑：
进 HD 百科、计入「城市里的建筑数」（世宗等）、被辐射扫描当辐射源。现在本 mod 全部 24 栋虚拟建筑都已登记。

### 3) 严重：不装 HD 时，都会与特许市的部分效果静默失效

为 verify 的新检查找「原版先例」时，第一次拿**游戏安装目录的原版数据文件**核对，发现
我们 `criteria = Expansion2` 的文件里有 **11 个符号其实是 HD 定义的**：

| 符号 | 用在 | 没装 HD 时 |
|---|---|---|
| `MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER` | 14 条专家外层 attach | 类型未定义，**静默不生效** |
| `MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY` | 7 条相邻加成本体 | 类型未定义，**静默不生效** |
| `DISTRICT_IS_DISTRICT_<X>_REQUIREMENTS` ×7 | 专家授予的区域门槛 | 需求集不存在，外键违例 |
| `PLAYER_HAS_CIVIC_GUILDS_REQUIREMENTS` / `REQUIRES_PLAYER_HAS_CIVIC_GUILDS` | 返金公会档 | 需求集不存在，外键违例 |

也就是说**都会的专家产出与相邻加成、特许市的公会返金档，在纯风云变幻下全部不工作**。
离线快照永远装着 HD，`check_sql` 一直是绿的；装 HD 实机测试也一切正常 —— 所以一直没发现。

误判的原因：当初查「是不是原版」用的是「在 HD 源码里字面 grep 不到定义」。
但 HD 大量用字符串拼接生成 ID（`'DISTRICT_IS_' || DistrictType || '_REQUIREMENTS'`），
字面 grep 永远找不到。

修法：

- 两个修饰符类型：在 `Database/Requirements.sql` 照 HD `DL_Modifiers.sql` 的定义 `insert or ignore` 自行注册
  （Collection / Effect 名都是原版引擎自带的；装 HD 时 HD 先加载，这里自动跳过）。
  这与本文件对 `MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_CHANGE` 等的既有做法一致。
- 需求集：改用自建的 `RRW_DISTRICT_IS_<X>`、`RRW_PLAYER_HAS_CIVIC_GUILDS`，不依赖别人的命名。
  （行政部门的 `PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS` 核过是真原版，继续用。）

**模拟「没装 HD」干跑**：先从快照里抹掉 HD 对这些符号的定义，再只跑非 HD 文件并显式做外键检查。
修复后：外键违例 0、未定义类型 0，都会专家链 / 相邻加成 / 特许市四份返金全部完整。
对照组（修复前的代码）：**外键违例 8 条、未定义类型的修饰符 21 条**。

### 4) `Tools/verify.py` 新增三项检查

| 检查 | 挡什么 | 反向测试 |
|---|---|---|
| `check_modifier_gates` | 效果本体上带了原版从没人这么带过的条件（0.2.12 相邻加成开局生效、0.2.14 返金三档不生效） | 对 0.2.11 的代码报 9 条（7 相邻 + 2 返金） |
| `check_modinfo_actions` | 一个 Database 文件挂进多个 UpdateDatabase 动作（0.2.13 的重复加载） | 对 0.2.13 之前的 modinfo 报 2 条 |
| `check_vanilla_deps` | 非 HD 文件引用了既非原版、也非我们定义的符号（本条第 3 节） | 对修复前的代码恰好报这 11 个，零误报 |

三项对当前代码全过。**「什么是原版」的判据是游戏安装目录的数据文件**（`verify.py` 的 `GAME` 常量，
playbook §2.1b），不是 ModifierId 前缀 —— 前缀黑名单在反向测试里漏过了 `MINOR_CIV_CSD_VIENNA_*`
（HD_CityStatesDiversity 的，长得像原版城邦），导致相邻加成那个真 bug 没被抓到，改掉了。

`check_modifier_gates` 有一张「已实机确认」白名单，目前只有一项：
`EFFECT_GRANT_BUILDING_IN_CITY_IGNORE` 的 Owner 列（都会专家 dummy 门槛，0.2.12 实机确认）——
这个写法原版没有先例，是 HD 湿婆神庙的写法。只有进过游戏确认过的才许加进白名单。

### 5) 更正

- **湿婆神庙 / 马拉卡纳的 dummy 写法是 HD 的，不是原版 / Firaxis 的**（HD `DL_Wonders.sql` 用拼接生成）。
  0.2.9 起多处写成了「Firaxis 模板」「原版先例」，代码注释与 playbook 已改。
- **0.2.14「全量审计」那张表的数字不对**：当时的「原版先例」按 ModifierId 前缀判断，把 mod 的行也算进去了。
  以安装目录为准：`EFFECT_ADJUST_CITY_YIELD_MODIFIER` / Owner 原版 **5** 个（不是 79）、
  `EFFECT_ATTACH_MODIFIER` / Owner 原版 **4** 个（不是 93）、
  `EFFECT_GRANT_BUILDING_IN_CITY_IGNORE` / Owner 原版 **0** 个（不是「湿婆神庙等 15 个」）。
  结论（三种组合都能用）不变，但第三种的依据是实机确认，不是原版先例。
- 代码注释里「因外键失败整条丢掉」的说法不准确：`Modifiers` 的外键是 DEFERRED 的，逐条执行不报错；
  `ModifierType` 根本没有外键，引用未定义类型的行照样插得进去，只是运行时不生效。已改注释。
- 其余引用过的原版先例逐个核过**确实是原版**：普拉桑 `DISTRICT_IS_HOLY_SITE_PRASAT_10_POP`、
  `MEKEWAP_HOUSING_WITHCIVILSERVICE`、大城府、拉美西斯、红衣主教、印度尼西亚相邻加成、`PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS`。

---

## 0.2.16 —— 修：选择领袖界面 UA 显示为空

### 根因

0.2.12 为了让 HD 态显示「后勤补给」，`Texts/Text_HD.sql` 把 UA 与自治市描述里的
`{LOC_CIVIC_DEFENSIVE_TACTICS_NAME}` 换成了 `{LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME}`。

`Text_HD.sql` 同时挂在**前端与游戏内**（criteria = HD_Adapt）。但 HD 只在**游戏内**加载那个 tag：
它定义在 `HD_Text_Civ_Tech_Descriptions.sql`（`DL_Text` 动作，LoadOrder 16020），
这个文件**不在 HD 的 `<FrontEndActions>` 里**。于是选择领袖界面上，UA 文案引用了一个不存在的 tag ——
**嵌套引用解析不到，整串显示为空**。游戏内 HD 已经加载了它，所以一切正常，只在前端看得出来。

### 修法

`Text_HD.sql` 在替换之前 `insert or ignore` 一份与 HD 逐字相同的兜底（Supply / 后勤补给）：

- 前端：HD 那条不存在，由兜底补上；
- 游戏内：HD 在 16020 已用 `insert or replace` 写入，兜底是空操作，**始终以 HD 的现值为准**。

UA 里其余嵌套引用（原版的公会 / 行政部门 / 防御战术市政名、我们的四个项目名）核过在前端都能解析：
原版文本在前端就有，项目文案 `Texts_Projects.sql` 本来就挂在前端。

### 新增 `check_frontend_text`

模拟前端：原版本地化快照 + 我们 `<FrontEndActions>` 里全部 UpdateText（含 HD_Adapt 那个）按 LoadOrder 灌入，
逐个展开我们每个 tag 的嵌套引用，解析不到就 FAIL。反向测试：对修复前的 `Text_HD.sql` 恰好报出
UA 与自治市描述 × 中英共 4 条；修复后 0 条。

别的 mod 在前端加载了什么这里看不到，所以只要引用了原版与我们都没提供的 tag 就判失败 —— 刻意保守。

---

## 0.2.17 —— 都会专家 dummy 的图标借用所属区域的图标

实机：「专家产出已提升」条目正常，但图标显示成纪念碑。

原因：城市总览「建筑」页的图标名是引擎硬拼的 —— `CitySupport.lua` 组装数据时写
`Icon = "ICON_"..BuildingType`。我们没定义 `ICON_BUILDING_RRW_EXPERT_*`，界面回落到默认建筑图标。

照 HD 的做法（`UI/Icons/DL_Icons_Buildings.xml:140` 起，给湿婆神庙 / 马拉卡纳 dummy 的定义）：
**借用所属区域自己的图标**，连带 `_FOW` 变体，共 28 行。索引不抄 HD 的数字，而是取原版
`Base/Assets/UI/Icons/Icons_Districts.xml` 的 `ICON_DISTRICT_<X>`（与 HD 一致），
图集 `ICON_ATLAS_DISTRICTS` / `_FOW` 是原版的，不装 HD 也能用。基础那栋与 10 人口那栋共用一个图标。

### 仍欠着的实机测试

- **关掉 HD、纯风云变幻开一局**：都会专家产出、相邻加成、特许市公会返金档（0.2.15 修的那 11 个 HD 依赖）。
- 特许市返金三档（25 / 50 / 50 / 100）。
- 选择领袖界面的 UA（0.2.16）。


---

## 0.2.18 —— UA 改为简版；等级悬停提示补名额规则

玩家反馈 UA 太长（中文 377 字 / 英文 176 词，原版文明 UA 中位数 67 字 / 32 词）。
各级的数值与翻倍条件在游戏内悬停提示里都已有，UA 只保留体系、名额规则与罗马的定位。

- `LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION`：中文为设计方定稿原文（约 140 字），英文对应翻译。
  UA 不再引用任何市政名，`Text_HD.sql` 的市政名替换对它成了空操作（自治市描述仍然需要）。
- 新 tag `LOC_ROME_TIER_{MUNICIPIUM,COLONIA,METROPOLIS}_QUOTA_RULE`：该级怎么拿到。
  `RRW_UI.BuildRankTooltip` 把它放在描述之后、「已用/总数」之前，
  覆盖面板表头、每一格与城市按钮三处悬停提示。
  罗马不加：它的描述本身以「仅限首都」开头。
  没有直接写进四级描述，因为等级建筑与自治市移动力能力也共用描述 tag。

---

## 0.2.19 —— 四个项目中文改名；举办大竞技会造价 200 → 260

| 项目 | 旧名 | 新名 |
|---|---|---|
| PROJECT_RRW_SENATUS | 元老院确立 | 成立共和国 |
| PROJECT_RRW_LUDI_ROMANI | 罗马竞技会 | 举办大竞技会（造价 200 → 260） |
| PROJECT_RRW_TRIUMPHUS | 凯旋仪式 | 举办凯旋仪式 |
| PROJECT_RRW_LUDI_SAECULARES | 百年祭 | 举办世纪祭典 |

- 显示名（`LOC_PROJECT_ROME_*_NAME`、百科页名 `*_TAB_NAME / *_TITLE`、面板 Lua 兜底）用完整的动宾短语；
  百科正文、世纪祭典弹窗标题与代码注释里当名词用的地方写「大竞技会 / 世纪祭典」。
- 英文名不变（拉丁原名）。百科中英两段里的造价数字同步改成 260。
- `Art/build_project_icons.py` 里的旧名是源图文件名，保留不动。

---

## 0.2.20 —— 总览面板：特效进度条 + 单城动态悬停提示（第一版，待实机看效果）

### 进度条

每格底部一条金色分段条。前三级固定 3 段（授予即生效 + 两个后续条件），罗马 5 段（授予即生效 + 四个项目，按**已完成**计）。

| 等级 | 第 1 段 | 第 2 段 | 第 3 段 |
|---|---|---|---|
| 自治市 | 授予即生效 | 本城 3 个区域（含市中心），看 `BUILDING_RRW_MUNI_DISTRICTS_3` 在不在 | 解锁后勤补给（`CIVIC_DEFENSIVE_TACTICS`） |
| 特许市 | 授予即生效 | 本城 3 个专业化区域 | 解锁公会 |
| 都会 | 授予即生效 | 10 人口 | 解锁行政部门 |

- 已拥有：满足的段亮金，未满足的是暗槽。
- 可晋升：暗金预览「授予后立即亮几段」，方便挑哪座城升级最划算。
- 未开放：不画。
- 位置写死在 `RomeRank_Panel.xml`（`RRW_Cell<N>Seg<k>`），Lua 的 `PaintSegments` 只染色与显隐。

### 动态悬停提示

`RRW_UI.BuildRankTooltip` 新增第 5 个参数 `city`。给了城市时，描述段换成 `RRW_UI.GetRankProgress` 的逐条清单：

- ✓ / ✗ 标出每个条件是否满足，未拥有时授予即生效的几条用圆点；
- 附当前数值：人口产出 +0.4/+0.8、返金 25/50/100%、专家 +1/+2、区域 n/3、人口 n/10、罗马的商路条数与加成、四个项目的状态。

进度条和提示用的是同一份数据。面板格子与城市按钮（`BuildPromoteTooltip`）用动态版，列头仍是静态版。非首都的罗马格退回静态版。

### 数据来源

- 新增 Gameplay 暴露函数 `RRW.CountDistrictsById(playerId, cityId)`，返回（全部已建成区域，其中专业化区域）。
  - 专业化口径对齐 `REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS`，只数 `RequiresPopulation` 的区域。
  - 这条只用于显示，与引擎是否一致要实机核：看「(n/3)」和实际返金对不对得上。
- 市政、人口由 UI 直接问引擎。
- 文本 15 对 `LOC_ROME_PROG_*`。市政名走嵌套引用，HD 下由 `Text_HD.sql` 自动换成「后勤补给」。

### 第一阶段只保证 HD

设计方定：第一阶段先适配 HD，原版（无 HD）第二阶段再做。

---

## v2 发布（modinfo version 2，对应 0.2.20）

实机测试通过（HD 环境）。相对 v1 的主要变化：

- **等级效果对称化**：三级都是「授予即生效 + 两个后续条件」（0.2.11–0.2.15）；
  特许市返金 25% 分两档翻倍，都会专家按 HD「对应产出」、10 人口翻倍，行政部门后额外相邻加成。
- **不装 HD 时部分效果静默失效**的问题已修（0.2.15）；选择领袖界面 UA 空白已修（0.2.16）。
- **UA 改为简版**，名额规则进悬停提示（0.2.18）。
- **四个项目中文改名**，举办大竞技会造价 260（0.2.19）。
- **总览面板特效进度条 + 单城动态悬停提示**（0.2.20）。

第一阶段只保证 HD；纯风云变幻的适配留到第二阶段。

### v2 发布前的文字修订

总览面板的动态悬停提示现在是能力文本的唯一完整出处，逐条改成完整的效果句（措辞对齐四级描述）：

- 后勤补给那条写全：「在本城领土内开始回合的单位+1移动力」，不再是笼统的「单位+1移动力」。
- 返金那条写明「获得数额等同于其生产力消耗25%的金币」，括号里是当前实际比例。
- 「含市中心」改用括号。每个翻倍条件都写明翻倍的是什么（人口产出 / 返还的金币 / 专家的额外产出）。
- 都会的相邻那条写全：「本城的专业化区域从每个相邻区域获得额外的标准相邻加成」。
- 罗马的商路那条补上「额外获得罗马作为国际目的地时的产出」；项目清单前加一行「可进行罗马特色项目：」。

---

## 0.2.21 —— 修：拉到罗马的国内商路产出翻了几倍

实机：前期拉到罗马的国内商路拿到 3 瓶科技，预期只有学院那 1 瓶。

### 根因

「额外获得罗马作为国际目的地时的产出」由 `District_TradeRouteYields` 逐行生成修饰符，每行配一个「本城拥有该区域」的 requirement。
缓存快照里这张表有 23 行，学院一类占三行：CAMPUS、SEOWON（朝鲜）、OBSERVATORY（玛雅），各 +1 科技。

`REQUIREMENT_CITY_HAS_DISTRICT` 看来把专属区域和它替代的基础区域当成同一种，于是罗马有学院时三条同时成立，1 + 1 + 1 = 3。

其它区域同理：

| 区域 | 修复前的份数 | 额外命中的专属区域 |
|---|---|---|
| 商业中心 | 3 份 | SUGUBA、SUK_FLOATINGMARKET |
| 港口 | 4 份 | 皇家海军船坞、COTHON |
| 军营 | 3 份 | IKANDA、THANH |
| 工业区 | 3 份 | HANSA、OPPIDUM |
| 剧院广场 | 3 份 | ACROPOLIS、XHH_FESTIVAL_THEATER |
| 圣地 | 2 份 | LAVRA |

### 修法

9 条 select 统一加一个过滤：跳过「替代了一个同样有这条产出的基础区域」的专属区域。
快照试跑：23 行变为 10 行，每类基础区域一行。基础区域没有这条产出的专属区域照旧保留。
这对应原版国际商路本来的算法：目的地的每个区域按它自己那一行给一次。

根因是从数字倒推的（3 瓶正好等于三行），修复后需要实机复核：学院应只给 1 瓶。

---

## 0.2.22 —— 修：解锁后勤补给后，自治市领土内的单位没有 +1 移动力

### 根因

`RRW.RefreshMunicipiumMovement` 调的是 `ability:AddAbilityCount` / `RemoveAbilityCount`，**这两个方法不存在**。
原版、DLC、全部已装 mod 的 Lua 里一次都没出现过；Firaxis 剧本和其它 mod 用的都是 `GetAbilityCount` / `ChangeAbilityCount(类型, ±n)`。
能力定义本身没问题：`CLASS_ALL_UNITS` 与原版大哥伦比亚「全军 +1 移动力」同款，后勤补给在 HD 下仍是 `CIVIC_DEFENSIVE_TACTICS`。

### 修法

改用 `GetAbilityCount` + `ChangeAbilityCount`，按计数置成 1 或收回到 0，保持幂等。
触发时机不变：回合结束按单位位置定好能力，下一回合恢复移动力时带上 +1；回合开始再兜底一次。

### 新增 `check_lua_methods`

我们 Lua 里的每个 `obj:Method(`，都必须在原版、DLC 或创意工坊（含 HD）的 Lua 里出现过，否则判 FAIL。
反向测试：对修复前的 `RRW_Ranks.lua` 恰好报出第 480、482 行两处；全仓库没有其它误报。

### 实机复核

解锁后勤补给后，让一个单位在罗马领土内结束回合。下一回合它应多 1 点移动力，单位面板的能力列表里能看到「自治市」。

注意：单位要在领土内**结束一个回合**之后才会生效，刚解锁那一回合不会立刻加。

---

## v3 发布（modinfo version 3，对应 0.2.22）

实机测试通过（HD 环境）。相对 v2 的变化：

- **修：拉到罗马的国内商路产出翻了几倍**（0.2.21）。专属区域的行与基础区域的行一起生效，学院给 3 瓶、港口给 4 份金币；现在每类区域只按一次算。
- **修：解锁后勤补给后，自治市领土内单位的 +1 移动力从未生效**（0.2.22）。原因是调用了不存在的 API。
- 总览面板的特效分段条挪到轨道块下沿之外，不再压住罗马格的鹰徽。
- verify 新增 `check_lua_methods`，挡住调用不存在的引擎方法。

旧存档：以上修复读档后生效（设计方已实测）。

---

## v0.1 —— 首次公开发布（= v3，modinfo version 3）

游戏内容与 v3 完全相同。开源前的收尾：

- `Tools/verify.py` 去掉写死的本机路径，改为自动探测（Windows 从注册表找 Steam，再读 `libraryfolders.vdf`）。
  也可以用环境变量 `RRW_CIV6_GAME` / `RRW_CIV6_WORKSHOP` / `RRW_CIV6_CACHE` 指定；探测不到时相关检查降级为告警。
- 文档里的本机路径换成 `%LOCALAPPDATA%\...` / `<Steam 库>\...` 占位。
- README：
  - 安装改为推荐下载 Releases 发布包；
  - 写明实测范围：v0.1 只在装有「和而不同」的环境下完整实测；
  - 去掉残留的「马而不同」提醒；
  - 新增致谢（HD、Horse、Maya Rework）。

---

## 美术资源改为 CC BY-NC-ND 4.0；原图移出仓库与历史

- 新增 `LICENSE-ART`：全部美术资源（`Textures/` 下的贴图等图片）采用 CC BY-NC-ND 4.0。
  `LICENSE` 的 MIT 只覆盖代码与文本。发布包同时带上两份许可。
- `Art/` 下的原图、根目录早期的效果图与预览图（共约 32 MB 的 `.png`）从全部提交历史中移除，改由作者本地保管。
  `.gitignore` 忽略 `*.png`。`Art/build_*.py` 切图脚本保留，需要原图才能重新出图。
- 历史改写后提交哈希全部变化，v2 / v3 / v0.1 标签已重新指向对应的新提交。

---

## 0.3.0（测试版，2026-12-20）—— 罗马法 Leges V1 取代四个罗马项目

modinfo `version` 3 → 4。测试版：规则和数值可能还会调整；本版只在装有「和而不同」（HD）的环境下实测过约 21 回合，纯风云变幻尚未实测。

### 这一版有什么变化（玩家版）

- **罗马法**：完成市政「法典」后，以及首次采用一、二、三、四级政体时，罗马各颁布一部法律，每次二选一、颁布后不可更改，每部法律改写一条城市等级规则。共五部。右侧通知和总览面板顶部的铜表格都能打开颁布窗口。
- **正式美术**：图标、等级徽记、罗马法配图、总览面板与弹窗全部换成罗马风的正式图（象牙浮雕、深紫与金）。
- **百科页面**：游戏内百科「历史时刻」分区新增「罗马城市等级与罗马法」一组页面，可查四个城市等级和五阶罗马法的全部效果。
- **改名**：mod 名定为「罗马重做：罗马共同体 / Rome: Orbis Romanus」。
- **移除四个罗马项目**（成立共和国 / 举办大竞技会 / 举办凯旋仪式 / 举办世纪祭典），由罗马法取代。旧存档可以继续读，已经生效的项目效果保留；唯一的例外是「举办大竞技会」的「斗兽场立即完成」，没造斗兽场的会失去它（见下文「旧存档兼容」）。
- **自治市「3 个区域翻倍」不再算市中心**：数值不变，只是市中心不再计入；此前 2 个区域就能触发翻倍。
- **罗马的商路系数上限从 127% 提到 255%**，罗马和平的说明里不再写上限。
- **晋升阶梯分两级**：在当前等级满 10 回合，翻倍门槛视为已满足；满 20 回合，该等级靠市政解锁的那一格（后勤补给的移动力 / 公会的返金翻倍 / 行政部门的相邻加成）在这座城也不再需要市政。
- **总览面板显示晋升阶梯资历**：颁布「晋升阶梯」后，进度行会写明哪些条件已由资历满足、还差几回合。

以下是详细改动。设计稿 `DESIGN_LEGES.md` §3（作者本地保管，未随仓库公开）；设计方 2026-12-18 的裁定见 spec §5.5。

### 新增：罗马法（五个颁布时刻，每次二选一，颁布后不可更改）

| 阶 | 开放条件 | 可选法律 |
|---|---|---|
| 铜表 | 市政「法典」 | 拉丁权 / 晋升阶梯 |
| 第一阶 | 首次采用一级政体 | 城界 / 殖民法 |
| 第二阶 | 首次采用二级政体 | 百年祭敕令 / 尤利乌斯公民权法 |
| 第三阶 | 首次采用三级政体 | 安东尼努斯敕令 / 新罗马 |
| 第四阶 | 首次采用四级政体 | 罗马和平 / 四帝共治（候选组 A，设计方 12-18 确认） |

- 数据驱动：`Database/Leges.sql`（表 `RRW_LawStages` / `RRW_Laws`）+ `Gameplay/RRW_Leges.lua`；文案 `Texts/Texts_Leges.sql`（中英，先讲效果）。
- 入口两个：右侧通知栏一条不阻塞、不自动消失的通知（`NOTIFICATION_ROME_LAW_AVAILABLE`）；总览面板顶部五块铜表格。
  都打开同一个颁布弹窗 `UI/Custom/RRW_LegesPopup.*`。新罗马 / 四帝共治在弹窗里指定都城，以后也可从面板补选。
- 每部法律的卡片有 128 px 配图：`ATLAS_RRW_LAWS`（4×4，38 / 128），当时是占位图，本版后来已换成正式图（见下文「美术」）。
- 晋升阶梯：城市属性 `RRW_RANK_SINCE_<level>` 记录取得等级的回合，0.2.x 存档读档时补记为当前回合。
- 百年祭敕令：`Last.sql` 生成去掉黄金时代门槛的 `RRW_PERM_` 着力点修饰符；着力点选择弹窗沿用原世纪祭典的，改名 `RRW_LegesCommemoration`。
- 罗马和平：都会系数每条商路按两条算。新罗马 / 四帝共治的都城复制罗马城的全部系数位修饰符，以及“以本城为终点的国内商路额外获得本城作为国际目的地时的产出”（`RRW_METRO_INTL_DEST_*`），和罗马城一样。
- 殖民法判断「亲自建立」要用 `GetOriginalOwner`，gameplay 侧拿不到时隔桥问 UI（`RRW.UI_GetCityOriginalOwner`）。
- AI：阶段开放即颁布第 1 项，自动指定都城；城市等级自动授予按 `DESIGN_PROJECTS.md` §6（新文件 `Gameplay/RRW_AI.lua`）。
  AI 晋升不再给屏幕前的人类玩家放确认音和浮字。

### 删除：四个罗马项目（成立共和国 / 举办大竞技会 / 举办凯旋仪式 / 举办世纪祭典）

整体删除，不是「不可造」：

- 代码：`Gameplay/RRW_Projects.lua`；桥上的 `UI_PlayerHasCapturedOriginalCapital`（凯旋仪式用）。
- 数据：`Database/Projects.sql`、`Database/BuildingTiers.sql`（唯一用户是大竞技会）、`Database/HD_Adapt_Tiers.sql`、
  `RRW_TableDefinations.sql` 里的 `RRW_BuildingTiers` 建表。
- 界面：总览面板的项目区（四个项目格）换成罗马法铜表格；罗马格分段条从「四个项目」改为「五个颁布时刻」；`RRW_CommemorationPicker` 改名并去掉项目完成的触发。
- 文本与百科：`Texts/Texts_Projects.sql`、`Texts/Texts_Pedia.sql`、`Database/Civilopedia.xml`、`Texts.sql` 里的项目相关条目、`Text_HD.sql` 的项目条件。
- 图标：`ATLAS_RRW_PROJECTS` 与 `ICON_PROJECT_RRW_*`、`Textures/RRW_Projects_*.dds`、`Art/build_project_icons.py`。

### 旧存档兼容

- `Database/Legacy_ProjectsShim.sql`（新，**旧存档兼容垫片**）：四个 `PROJECT_RRW_*` 与四栋 `BUILDING_RRW_PROJ_*` 的最小隐藏定义，
  外加两个不挂在任何地方的修饰符定义（存档里可能有它们的实例）。永不可造、不显示，不带效果和文本。
- 读档时（每个玩家一次）摘掉「罗马」城里残留的项目旗标建筑；「世纪祭典已完成、着力点待选」转成百年祭敕令的待选状态。
- 已完成的「成立共和国」总督头衔、「举办凯旋仪式」的强化等级、已挂上的世纪祭典着力点都已发生，保留。
  **「举办大竞技会」的「斗兽场立即完成」随项目删除，旧存档里没造斗兽场的会失去它。**

### 其它

- HD 适配：`HD_Adapt_Dummies.sql` 取代 `HD_Adapt_Tiers.sql`，把罗马法载体建筑与旧存档旗标一并注册进 `HD_DUMMY_BUILDINGS`。
- verify：0 失败。

### 美术：全部换成正式图（代码生成）

- 新管线 `Art/rrw_glyphs.py` → `rrw_heights.py` → `rrw_render_blender.py`（Blender）→ `rrw_pack.py`，说明见 `Art/README.md`（整个 `Art/` 由作者本地保管，不进仓库）；
  取代 `Art/build_icons.py`、`build_panel_art.py`、`build_law_placeholders.py`（三者已删）。风格按定稿：
  象牙浮雕 + 加强明暗，第三色以金为主，红只用在罗马鹰下的军旗，每个图标最多一处第三色。
- 重画并替换：`RRW_Icons_*`（启动按钮 / 等级通知 = 金桂冠 + R；Index 2 新增罗马法通知 = 铜表 + 金铁笔）、
  `RRW_Ranks_*`（城门 / 军旗金星 / 金顶天际线 / 鹰与红军旗）、`RRW_Laws_38/128`（16 格正式配图）、`RRW_LaunchBar`、`RRW_Track`。
  格位、尺寸、DDS 格式与原来一致。
- `ICON_NOTIFICATION_ROME_LAW_AVAILABLE` 改指 `ATLAS_RRW_ICONS` Index 2（原来暂借月桂）。
- 罗马风 UI 套件：`RRW_UI_Marble.dds`（深色大理石底）、`RRW_UI_Frame.dds`（九宫格金线外框 + 角饰玫瑰花）、
  `RRW_UI_Meander.dds`（回纹条带）。总览面板、颁布弹窗、着力点弹窗改用它们（取代 `WindowFrameHUD` 与深蓝垫底）；
  照片背景 `RRW_PanelBG.dds` 与它的两层压暗遮罩删除。面板的信息结构与控件 ID 不变。
- 颁布弹窗卡片下方的「（占位图）」小字去掉，`LOC_RRW_LEGES_PLACEHOLDER_ART` 中英两条一并删除。

### 修：自治市「3 个区域」翻倍的显示与口径（21 回合实测反馈）

- 规则改动（12-19 玩家决定，数值不变）：自治市「每人口 +0.4 食物/生产力，满 3 个区域翻倍」的区域计数**不再算市中心**
  （按 `DistrictType` 排除 `DISTRICT_CITY_CENTER` 及替换它的特色区域；浴场、水渠、社区等非专业化区域照算）。
  `RRW.CountCompletedDistricts` 只有这一种用法（翻倍刷新与面板进度），不需要另开「含市中心」版本。
  文本、README、spec 与 SQL 注释里的「含市中心」全部改为「不含市中心」。
- 城市等级面板的进度行跟上「晋升阶梯」：自治市 3 区域、特许市 3 专业化区域、都会 10 人口三条翻倍，
  由资历（在本等级满 10 回合）满足时写明「已由晋升阶梯满足」，颁布了但资历未满时写还差几回合；
  特许市 / 都会的 ✓ 与当前数值也认资历建筑（此前只认条件本身，资历满足时显示 ✗ 但效果已生效）。
  新增只读查询 `RRW.GetSeniorityById`。

### 新增：百科「罗马共同体」页面组

- 「历史时刻」分区新增「罗马城市等级与罗马法」一组（和 HD 的中国着力点同一分区）：概览（文明特性、等级怎么来、名额、罗马法何时开放）、
  四个城市等级各一页、五阶罗马法各一页（每部法律一节：标题只写法律名称，正文依次是拉丁名与年份、效果、改写的规则、史实）。
  实机反馈法律标题「名称 · 拉丁名 · 年份 + 已颁布」太长、超出栏目，改为标题只写名称；百科不再标「已颁布」（颁布弹窗与总览面板的铜表格照旧标）。
  数据 `Database/Civilopedia.sql`，文案 `Texts/Texts_Pedia.sql`，版面脚本 `UI/Civilopedia/CivilopediaPage_RRW_OrbisRomanus.lua`
  （原版按 `CivilopediaPage_` 前缀自动加载，装不装 HD 同一套）。
- 入口：总览面板四个等级列头左键、铜表格右键、颁布弹窗左下角「在百科中查看」。

### 罗马商路系数上限 127% → 255%（12-20 玩家决定）

- 每条以罗马（及新罗马 / 四帝共治的都城）为终点的国内商路 +3%（罗马和平下 +6%）科技与文化，是按二进制位挂修饰符实现的。
  位数上限 `RRW_BINARY_COMPRESS_MAX_EXP` 6 → 7：科技、文化各从 7 条（1–64，合计 127%）加到 8 条（加一条 128，合计 255%）。
  `UA_Metropolis.sql` 手写补上 `_7` 一组：BuildingModifiers、Modifiers、ModifierArguments、Requirements、RequirementArguments、
  RequirementSets、RequirementSetRequirements，科技、文化各一套，共 18 行。新罗马 / 四帝共治的系数座从罗马那栋 select，自动跟上。
  只用本 mod 自己的参数行与键名，不往 HD 的 `HD_Binary_Compress_Keys` 插行，也不碰 HD 的参数；纯风云变幻下同样生效。
- 罗马和平效果文本里的「（合计上限 127%）」中英两句删除。

### 晋升阶梯改为两级（12-20 玩家决定）

- 第一级不变：在当前等级满 10 回合，该等级的翻倍门槛视为已满足。
- 新增第二级：满 20 回合，该等级「靠市政解锁的那一格」在本城也无需该市政，只对这座城生效：
  - 自治市「后勤补给后，在本城领土内开始回合的单位 +1 移动力」：`RRW.RefreshMunicipiumMovement` 改为按单位所在地块的城市判断，
    「玩家有后勤补给」或「该城自治市资历满 20 回合」（`RRW.IsCitySeniorFull`）。
  - 特许市「公会后返金翻倍」：`Leges.sql` §3.5 把 `RRW_PLAYER_HAS_CIVIC_GUILDS` 与 `RRW_REQUIRES_3_SPECIALTY_AND_GUILDS`
    里的「玩家有公会」换成嵌套的「公会 或 本城有 `BUILDING_RRW_SENIOR_COLONIA_FULL`」（`RRW_REQ_GUILDS_OR_SENIOR_FULL`）。
  - 都会「行政部门后专业化区域额外相邻加成」：七条 `RRW_METRO_ADJ_ATTACH_*` 的外层门槛从原版的 `PLAYER_HAS_CIVIL_SERVICE_REQUIREMENTS`
    改指自建的 `RRW_REQUIRES_CIVIL_SERVICE_OR_SENIOR_FULL`（行政部门 或 本城有 `BUILDING_RRW_SENIOR_METROPOLIS_FULL`）。原版集合不动。
- 新增两栋虚拟建筑 `BUILDING_RRW_SENIOR_COLONIA_FULL` / `_METROPOLIS_FULL`，由 `RRW.RefreshLawCity` 按 20 回合资历授予 / 摘除，
  进 `RRW.LAW_DUMMY_BUILDINGS`（城市易主一并摘掉）；HD 下由 `HD_Adapt_Dummies.sql` 的 `BUILDING_RRW_SENIOR_%` 自动登记。
- 常量 `RRW.SENIORITY_TURNS_FULL = 20`；`RRW.IsCitySenior` / `RRW.GetSeniorityById` 多一个可选回合参数。
- 总览面板：三个市政格的 ✓ 改为「有市政 或 资历满 20 回合」（特许市 / 都会看载体建筑，自治市用同一公式），
  资历满足时补一行「已由晋升阶梯解锁：在本等级满 20 回合，本城无需该市政」，颁布了未满时写还差几回合。
  新文本 `LOC_RRW_LEGES_SENIOR_FULL_MET` / `_WAIT` / `_LATER`（中英）。晋升阶梯的效果与改写规则文本同步改成两级。
- 百科：右栏等级列表的「名称 · 拉丁名」在两者本地化结果相同时只显示一次（英文下不再是「Municipium · Municipium」）。

---

## 0.3.1（测试版，2026-12-20）—— 晋升阶梯改为降档、从颁布起算；百科去掉「改写」

modinfo `version` 4 → 5。

### 这一版有什么变化（玩家版）

- **晋升阶梯的资历从颁布起算**：此前按城市获得等级的回合算，首都等早就是这一级的城市一颁布就满 10 / 20 回合。现在从「颁布晋升阶梯」与「获得该等级」中较晚的一回合起算，10 回合与 20 回合两档都是。0.3.0 的存档读档后，从下一个回合开始重新计算（已经生效的晋升阶梯效果会先撤掉，满回合后再生效）。
- **晋升阶梯第一档改为「翻倍要求降低一档」**：满 10 回合不再直接视为满足，而是自治市 3 个区域 → 2 个、特许市 3 个专业化区域 → 2 个、都会 10 人口 → 8 人口。满 20 回合那一档不变。总览面板的翻倍行显示当前实际要求。
- **晋升阶梯、拉丁权的说明文字精简**。
- **百科的罗马法页面去掉「改写：……」一段**：只保留效果与史实。颁布窗口的卡片不变。

### 实现

- 颁布任何一阶罗马法时记下回合：玩家属性 `RRW_LAW_ENACTED_TURN_<阶>`（`RRW_Leges.lua` 的 `EnactLawInternal`）。
- 资历起点单一来源 `RRW.GetSeniorityStart(city, level)` = max(颁布回合, `RRW_RANK_SINCE_<level>`)；
  `RRW.IsCitySenior` / `IsCitySeniorFull` / `GetSeniorityById` 都改用它，总览面板「还差 n 回合」随之变化。`RRW.GetRankSince` 语义不变（获得等级的回合）。
- 旧存档：已颁布但没有颁布回合的阶，由 `RRW.BackfillLawEnactedTurns` 在回合开始补记为当前回合（`RRW_Ranks.RefreshPlayer` 开头一次，`RRW_Leges` 回合开始刷新再兜底一次；保守、不追溯，与 `BackfillRankSince` 同一做法）。
  补记之前（读档当回合）起点按当前回合算，不会提前判满。
  例外：都会的专家翻倍是单向授予（`_2` 专家建筑，与 10 人口那份一样不回收），0.3.0 存档里已经由资历拿到的会保留。
- 晋升阶梯第一档降档（12-20 玩家决定），三处门槛：
  - 自治市：`RRW_Ranks.lua` 新增 `RRW.MUNI_DOUBLING_THRESHOLD_SENIOR = 2` 与 `RRW.GetMuniDoublingThreshold(city)`，
    `RefreshMunicipiumDoubling` 按资历取 2 或 3（不再「或资历」）。
  - 特许市：`Leges.sql` §3.2 新增 `RRW_REQ_CITY_HAS_2_SPECIALTY_DISTRICTS`（`REQUIREMENT_CITY_HAS_X_SPECIALTY_DISTRICTS`，Amount 2），
    加进 `RRW_REQUIRES_CITY_HAS_3_SPECIALTY` 与 `RRW_REQUIRES_3_SPECIALTY_AND_GUILDS` 两个 TEST_ALL 集合。
    原有的「3 专业化 或 资历建筑」（TEST_ANY）保留，合起来 = 「3 专业化 或（资历建筑 且 2 专业化）」；公会那档同样变成 2。
  - 都会：10 人口翻倍是 SQL（`_2` 专家授予的 `RRW_DISTRICT_IS_<X>_AND_CITY_10_POP`）。资历建筑自带的那份 `_2` 授予
    原来门槛只判区域类型，改为新建的 `RRW_DISTRICT_IS_<X>_AND_CITY_8_POP`（七个 TEST_ALL 集合，区域类型 + 新需求 `RRW_REQ_CITY_HAS_8_POPULATION`）。
- 面板（`RRW_UI_Utils.lua` `GetRankProgress`）：三条翻倍行显示当前实际要求，文本键 `LOC_ROME_PROG_MUNI_DOUBLE` / `_COLONIA_DOUBLE` / `_METRO_DOUBLE`
  的要求数字改成第二个参数 `{2_Num}`；特许市 / 都会的 ✓ 与「已降低」看资历载体建筑，自治市用 `GetSeniorityById` 的同一公式。
  要求被降低时下一行写「晋升阶梯：颁布后在本等级满 10 回合，要求已降低一档」，未满写还差几回合（`LOC_RRW_LEGES_SENIOR_MET` / `_WAIT` / `_LATER` 改写）。
- 文本：`LOC_RRW_LAW_CURSUS_HONORUM_EFFECT`、`LOC_RRW_LAW_IUS_LATII_EFFECT` 按玩家定稿精简（中英）；`LOC_RRW_LAW_CURSUS_HONORUM_RULE` 跟着改成降档的说法；
  面板的 `LOC_RRW_LEGES_SENIOR_FULL_MET` 写成「颁布后在本等级满 n 回合」。拉丁权规则不变，只改文字。
- 百科：`CivilopediaPage_RRW_OrbisRomanus.lua` 不再引用 `RuleTag`；概览「名额」一节与等级页里「改写了什么见各条法律页面」的说法改为「会改变这些规则，见各阶罗马法页面」。

---

## 0.3.2（测试版，2026-12-20）—— 面板标题位置、百科的晋升阶梯细节

modinfo `version` 5 → 6。

### 这一版有什么变化（玩家版）

- **总览面板标题下移**：「罗马共同体」不再压到面板顶边的金线。
- **百科的晋升阶梯页列出具体数字**：满 10 回合后各等级的翻倍要求（自治市 2 个区域、特许市 2 个专业化区域、都会 8 人口），以及满 20 回合后各等级免去的市政。法律本身的效果文字仍是短句。

### 实现

- `UI/Custom/RomeRank_Panel.xml`：标题 y 10 → 18，拉丁副标题 y 48 → 50。
- 百科法律页按约定探 `<法律>_PEDIA_DETAIL` 文本键（`Locale.HasTextKey`），有就插在效果与史实之间；目前只有晋升阶梯定义了。`Tools/verify.py` 不把 `_PEDIA_DETAIL` 后缀算作孤儿键。

---

## 0.4.0（测试版，2026-12-20）—— 罗马法重排：五阶十部，六部改效果

modinfo `version` 6 → 7。

调整罗马法体系，使之更符合历史，并改善平衡性。目前在和而不同（HD）下，罗马文明特色能力的强度定位为略弱于中国，强于绝大多数文明。

**0.3.x 的存档请开新局。** 各阶的法律换了位置、效果也变了，旧档能读、不会报错，但已颁布的法律和新的阶对不上：
记录的法律不属于那一阶时按「没颁布」处理，那一阶重新开放可颁布；0.3.x 里已经生效的一次性效果（殖民法授予的特许市等）不会撤回。

### 这一版有什么变化（玩家版）

| 阶 | 选项一 | 选项二 |
|---|---|---|
| 铜表（法典） | 城界（新效果，原在第一阶） | 晋升阶梯（都会降档改为 7 人口） |
| 第一阶（一级政体） | 殖民法（新效果） | 百年祭敕令（原在第二阶，只选古典时代的着力点） |
| 第二阶（二级政体） | 拉丁权（新效果，原在铜表） | 尤利乌斯市政法（取代尤利乌斯公民权法） |
| 第三阶（三级政体） | 安东尼努斯敕令（加强） | 新罗马（不变） |
| 第四阶（四级政体） | 罗马和平（只改文字） | 四帝共治（不变） |

- **城界**：首都 +5% 食物、生产力、金币、科技值、文化值和信仰值。原来的「首都不占都会名额」取消。
- **晋升阶梯**：满 10 回合后，都会的专家翻倍要求从 10 人口降到 **7** 人口（原为 8）。自治市、特许市的降档与满 20 回合那一档不变。
- **殖民法**：+1 特许市名额，此后每首次采用更高一级的政体再 +1，最多 +3，可以自由授予；建造开拓者 +25% 生产力；颁布后亲手建立的城市 +1 人口（占领的不算）。原来的「前 3 座自建城市成为特许市、不占名额」取消。
- **百年祭敕令**：候选固定为古典时代的着力点，不再看当前时代，晚选没有好处。仍与时代转换时选到的同一个着力点叠加。
- **拉丁权**：+2 特许市名额、+1 都会名额。原来的「自治市 2 个专业化区域 +1 贸易路线容量」取消。
- **尤利乌斯市政法**（Lex Julia Municipalis，公元前 45 年）：每个专业化区域每回合为本城提供其类型的伟人点数，自治市 +2、特许市 +3、都会 +4、罗马 +5；剧院广场的大作家、大艺术家、大音乐家点数各得一份。原来的尤利乌斯公民权法（人口 ≥ 8 的城市算特许市名额）取消。
- **安东尼努斯敕令**：原效果不变，另外以罗马城为终点的每条国内商路给罗马的科技值和文化值从 +3% 提高到 +4%。
- **罗马和平**：效果不变（每条商路的加成在当前数值上翻倍），文字不再写死数字。
- 罗马城的进度提示里的「每条商路 +x%」按实际数值显示（安东尼努斯敕令、罗马和平都会算进去）。
- README 的致谢只保留和而不同（HD）。
- 修复：自治市的人口粮锤翻倍在区域建成的那一回合就生效（原来要等下一回合）；浴场立即完成、占领已有区域的城市也一样。在别的城市重建宫殿后，城界当回合就移到新首都。

### 实现

- `Database/Leges.sql`：`RRW_Laws` 重排 Stage / Slot。
  - 城界：载体 `BUILDING_RRW_LAW_POMERIUM`（只在首都，迁都跟着走），六条 `MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER`（YieldType + Amount 5，
    照原版鲁尔山谷 `RUHRVALLEY_ADDPRODUCTIONYIELD`、基尔瓦 `KILWA_SINGLE_ADDSCIENCEYIELD`）。
  - 殖民法：`RRW_COLONIAE_SETTLER_PRODUCTION`（`MODIFIER_PLAYER_UNITS_ADJUST_UNIT_PRODUCTION`，照原版政策「殖民」，Amount 25）与
    `RRW_COLONIAE_NEW_CITY_POPULATION`（`MODIFIER_PLAYER_CITIES_ADD_POPULATION` + NewOnly + Permanent，照 HD 改写后的「此处有龙」，Amount 1；
    主体条件 `REQUIREMENT_CITY_IS_ORIGINAL_OWNER` = 亲手建立）。颁布时 `player:AttachModifierByID` 各挂一次（`RRW_COLONIAE_ATTACHED`）。
    名额加成 `RRW.GetColoniaeBonus` = min(3, 曾经达到的最高政体层级)。0.3.x 的 `RRW_COLONIA_EXEMPT` / `RRW_COLONIAE_GRANTED` 不再读写。
  - 尤利乌斯市政法：载体 `BUILDING_RRW_LAW_LEX_JULIA`（颁布后每座有等级的城市一栋），36 条 `MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT`
    （照原版神光 `DIVINE_SPARK_SCIENTIST_MODIFIER`，主体条件 =「本城有该区域」且「本城有该档等级建筑」；四档 +2 / +1 / +1 / +1 按继承叠加）。
    `REQUIREMENT_CITY_HAS_DISTRICT` 把专属区域视同基础区域，所以只按七种基础区域写。HD 的伟人点翻倍在 16008，碰不到这里。
  - 晋升阶梯：`RRW_REQ_CITY_HAS_8_POPULATION` → `RRW_REQ_CITY_HAS_7_POPULATION`（Amount 7），七个 `RRW_DISTRICT_IS_<X>_AND_CITY_8_POP` → `_7_POP`；
    面板 `RRW_UI_Utils.lua` 的 `METRO_POP_SENIOR` 8 → 7。
  - 拉丁权：名额写在 `RRW_GP_Utils.lua`（`GetColoniaQuota` +2、`GetMetropolisQuota` +1）。旧载体 `BUILDING_RRW_LAW_LATIN` 不再挂修饰符，
    定义保留给旧存档，刷新时从城市里摘掉。
- 商路系数：`RRW.GetRoutePctPerRoute(playerId, isUrbs)`（基础 3%，罗马城在安东尼努斯敕令下 4%，再乘罗马和平的 ×2），
  `RRW_Metropolis.lua` 写地块属性、面板进度行（`LOC_ROME_PROG_URBS_TRADE` 新增第三个参数）都问它。
  二进制折叠上限仍是 255%：罗马城每条 8% 时 32 条抵达罗马的国内商路封顶。
- 百年祭敕令：`RRW.CollectLawCommemorations` 与弹窗都固定取 `ERA_CLASSICAL`。
- 旧存档：`RRW.GetEnactedLaw` / `RRW_UI.GetEnactedLaw` 遇到不属于这一阶的记录返回 nil。
- 文本：十部法律的效果、规则、百科细节（`_PEDIA_DETAIL`：晋升阶梯、殖民法、尤利乌斯市政法）中英同步；尤利乌斯市政法换名、年份、史实。
- 生效时机（12-20 实测发现）：区域放下时有 `DistrictAddedToMap`，建成时没有，自治市翻倍只靠回合开始刷新会晚一回合。
  `RRW_Ranks.lua` 挂 `Events.CityProductionCompleted`（HD 的 gameplay 脚本也用它）重算本城翻倍；浴场 `FinishProgress()` 之后、
  `OnCityAddedToMap` 末尾也直接调 `RRW.RefreshMunicipiumDoubling`。`RRW_Leges.lua` 在生产完成时 `RRW.RefreshLawsForPlayer`，
  城界随宫殿当场移动。首都被占领、游戏自动迁都时仍在下一回合开始补上。
