# 罗马文明重做 —— 实现规格

> 本文档是交给实现方的规格书。设计决策已定稿，**不要重新设计**；标注「待定」的条目需要回问设计方，不要自行填数。
> 
> **路径约定**：`<MOD>` = 和而不同（Harmony in Diversity）mod 仓库根目录（游戏侧目录名可能与仓库名不同，历史上坑过 `Constants.DDS_FOLDERS`）。`<PEDIA>` = HDCivilopedia 生成器仓库根目录。`<MAYA>` = 与 `<MOD>` 同级的 `mayaRework`（MayaRework_LongCount），启动栏 UI 的照抄来源。本文所有路径均为相对前缀形式。

---

## 0. 背景与目标

罗马现有四件套是原厂未动件：UA「条条大路通罗马」（建城/占城送贸易站、首都贸易范围内自动修路、国内商路过自家贸易站 +1 金），UD「水渠」只是蓄水池的数值加强版（造价 48 对 60、额外 +2 住房 +1 宜居、内部建筑 +100% 建造速度），UU 军团有修路能力。

诊断：

1. **被动、无操作面**，玩家整局不因罗马改变任何决策；
2. **缺数据能力**（科技、文化），国力过剩，与罗马历史上的文化地位不符；
3. 道路/贸易站这个主题被蒙古、波斯、印加、西班牙切得更尖；
4. 四件套指向四个方向，互不咬合。

重做目标：给罗马**数据能力**与一套**只有罗马才需要做的分配决策**，历史内核取"扩张性的公民共同体"——罗马唯一独特的能力是它有一个"谁算罗马人"的答案，而这个答案有层次且不断扩大。

重做对象：新UA - Orbis Romanus 罗马共同体（详细描述见下） ；UD水渠增强（可以照抄Horse里的实现）

---

## 1. 设计总览

引入**城市等级系统**：罗马的每座城市有一个城市等级，等级由玩家用有限名额主动授予，**继承制**（高等级拥有全部低等级的效果，同时占用全部低等级的名额），**不可撤回**。

```
Municipium 自治市（默认级，无名额限制；自建与占领的城市一律为此级）—— 给"速率"
      ↓ 消耗特许市名额，手动晋升
Colonia 特许市（名额 = ceil(城市总数 / 2)）—— 给"结构"
      ↓ 消耗都会名额，手动晋升
Metropolis 都会（名额由政体层级解锁）—— 给"系数"
      ↓
Urbs 罗马（唯一，仅首都，天然拥有全部三级）—— 给"突破规则的独特机制" 显示罗马作为“那座城”的唯一地位
```

设计原则（实现时如遇取舍，按此判断）：

- **价值随时间衰减的效果放低等级，价值随时间增长的效果放高等级。** 节奏顺畅，避免空转。
- **结构性给予（区域位、槽位）一旦给出永久保留**，绝不可因升级而收回，破坏玩家体验。
- **百分比只出现在都会与罗马（≤4 座城）。** 特许市及以下只能用固定值与事件触发——挂小额多份百分比是性能雷区（见 §7.3）。

---

## 2. 各级定义

### 2.1 Municipium 自治市

|     |                             |
| --- | --------------------------- |
| 入口  | 罗马自建的城市**建立即为此级**；征服的城市也为此级 |
| 名额  | 无限                          |
| 门槛  | 无                           |

主题：**区域地基与改良**——刚落地的城市要起人口、锤区域、修地块。

效果：

1. 本城建造区域（含非专业化区域）时，**立即完成 20% 的建造进度**。
2. 本城每人口 **+0.4** 食物和生产力，建成 3 个区域后翻倍。（实现上**不含市中心**、包括非专业化区域 —— 12-19 玩家决定；此前含市中心）
3. **解锁「后勤补给」之后**，在本城领土内开始回合的单位 +1 移动力。

> 「后勤补给」是 HD 给 `CIVIC_DEFENSIVE_TACTICS` 改的显示名。**CivicType 是原版的**，
> 所以 `Gameplay/RRW_Ranks.lua` 的 `HasCivic` 判定两种环境写法相同。
>
> **但显示名不是靠覆盖 tag 实现的。** HD 走的是
> `update Civics set Name = 'LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME'`
> （`Civ6HarmonyInDiversity/Texts/HD_Tags_Texts.sql:56`）——**换指针，不改原 tag**。
> `LOC_CIVIC_DEFENSIVE_TACTICS_NAME` 在 HD 下原封不动仍是「防御战术 / Defensive Tactics」，
> 只是没有 UI 再读它了。
>
> 所以文案里写 `{LOC_CIVIC_DEFENSIVE_TACTICS_NAME}`，在 HD 下会显示成旧名字（0.2.9 实机翻车）。
> 修法在 `Texts/Text_HD.sql` 末段：HD 态把**本 mod 自有 tag 里**的这个占位符
> 整体 `replace` 成 `{LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME}`。正文仍只在 `Texts/Texts.sql`
> 写一份，以后照常写原版占位符即可，会被自动覆盖到。

### 2.2 Colonia 特许市

|     |                           |
| --- | ------------------------- |
| 名额  | `ceil(城市总数 / 2)`，**向上取整** |
| 门槛  | 无（纯名额 + 手动晋升）             |

主题：**建筑与商路**——发展中的城市，把锤子换成建筑，把容量铺向罗马。

效果：

1. +1 贸易路线容量。
2. 本城建筑建成时，获得相当于其**生产力消耗 25%** 的金币；
   **分别在本城拥有 3 个专业化区域、以及解锁「公会」后翻倍**
   —— 合计三档：25% / 50% / 100%。
   （奇观不返金，`IncludeWonder = 0`，否则奇观城滚雪球。）

> 0.2.9 之前这一级还有 +1 区域位，已上移到都会。理由见 §2.3。
>
> **0.2.11**：第二档的门槛从「本城 7 人口」改为「本城 3 个专业化区域」，并新增
> 「解锁公会」的第三档。见 §2.5 的对称表。

### 2.3 Metropolis 都会

|     |                               |
| --- | ----------------------------- |
| 名额  | 由**政体层级**解锁（见 §3.1）；**首都也消耗** |
| 门槛  | 无（纯名额 + 手动晋升）                 |

主题：**区域位与相邻加成**——成熟的大城，靠区域规划吃饭。

效果：

1. 本城 **+1 区域位**。**结构性，永久保留。**
2. 本城**专家额外 +1 所在区域的对应产出**；本城达到 **10 人口**后再 +1。
   「对应产出」是 HD 的术语，**1 份**的数值由 HD 的 `DistrictCorrespondingYieldType_HD`
   定义：商业中心 / 港口 3 金币，学院 / 圣地 / 剧院广场 / 军营 / 工业区各 1 份对应产出。
   HD 态直接从那张表派生；原版态用同样的数值兜底。
3. **解锁「行政部门」**后，本城的专业化区域**从每个相邻区域获得额外的标准相邻加成（+1）**。

> **区域位为什么从特许市上移到这里**（0.2.9，设计方裁定）：HD 环境下区域位远比原版金贵，
> 不能像原版那样随便发。上移之后削的是**整个文明的中层**（特许市名额是 `ceil(城市数/2)`，
> 发得早且多），罗马因为继承制仍然拿得到；同时把小城推向非专业化区域与单位。
>
> 第 3 条让「提拔哪座城当都会」从**看名额**变成**看地图**——相邻加成高度依赖地形，
> 有山有河的城收益是平原城的好几倍。这是四级里唯一需要玩家比较城市地形的一级。
>
> **0.2.11**：这一条原本的门槛是「本城 5 个专业化区域」，改为「解锁行政部门」。
> 理由见 §2.5：三级的第三格统一成「某个市政解锁后开启」。

### 2.4 Urbs 罗马

|     |                      |
| --- | -------------------- |
| 名额  | 唯一，**仅限首都**，天然拥有全部三级 |

主题：**唯一**。

效果：

1. **每条以罗马为终点的国内贸易路线，罗马 +3% 科技值与 +3% 文化值。**
2. **以罗马为终点的国内贸易路线，额外获得罗马作为国际目的地时的产出**（收益归起点城市）。
3. 随游戏进程颁布五部罗马法（每次二选一），见 §5.5。（0.2.x 的四个城市项目已在 0.3.0删除，见 §5.4。）

计数口径必须写死三条，否则数字再准也会跑：

- 只数**国内**贸易路线；
- 只数**以罗马为终点**的；
- HD 现有规则本来就是 1 对 1 单向限 1，故每对城市**限 1 条**自动成立。

> **第 1、2 条原本属于都会，0.2.9 整体移交罗马并从都会删除。**
> 理由：等级是继承制，罗马**本来就有**都会的一切，「把都会的能力给罗马」是空操作；
> 要让罗马成为**唯一**的商路中心，只能让都会**不再**有。
> 风味上这也更正——「条条大路通罗马」正是该文明特性的名字。
>
> 连带口径变化：以罗马为终点的国内商路条数上限 = 城市数，所以这条效果的强度
> **随铺城数线性增长**，走宽的罗马收益大于走高的。特许市的 +1 商路容量不再是
> 「喂给都会」，而是「让更多城市有余力派一条去罗马」。
>
> **0.2.9 删除**：原第 1 条「同级建筑特效继承」（旧 §5.1–§5.3）整套移除，见 §5。

### 2.5 三格对称（0.2.11）

设计方定稿：**自治市、特许市、都会各有三格，且三格的性质相同**。

| 级 | 立即解锁 | 立即解锁、后续翻倍 | 后续由市政解锁 |
|---|---|---|---|
| 自治市 | 区域立即完成 20% | 每人口 +0.4 粮锤（3 区域后翻倍） | 「后勤补给」后境内单位 +1 移动 |
| 特许市 | +1 商路容量 | 建筑返金 25%（3 个专业化区域后翻倍） | 「公会」后再翻倍（第三档 100%） |
| 都会 | +1 区域位 | 专家 +1 对应产出（10 人口后翻倍） | 「行政部门」后额外标准相邻加成 |

特许市的第三格与第二格是**同一个效果的第三档**，不是独立的第四条效果。

三个市政的时代递进（后勤补给 → 公会 → 行政部门）让三级各自的「后段」在游戏进程中
错开解锁，而不是全部堆在同一个时间点。

四级的因果链：

> 自治市让城长起来 → 特许市把锤子换成金币、把商路容量铺出去 →
> 容量把商路拉向罗马 → 罗马把商路换成科技文化系数 →
> 都会在中途提供区域位与相邻加成，让那些城市自己也立得住。

## 3. 名额规则

### 3.1 都会名额：绑政体层级，不要绑具体市政

**这是一个实现陷阱**：每个政体层级有多个平行政体，前置市政各不相同。

| 层级       | 平行政体                      | 前置市政                                                                  |
| -------- | ------------------------- | --------------------------------------------------------------------- |
| （无 Tier） | 酋邦                        | —                                                                     |
| Tier1    | 独裁统治 / 寡头政体 / 古典共和        | `CIVIC_POLITICAL_PHILOSOPHY`                                          |
| Tier2    | 君主制 / 神权政体 / 商人共和国        | `CIVIC_CIVIL_SERVICE` / `CIVIC_REFORMED_CHURCH` / `CIVIC_EXPLORATION` |
| Tier3    | 法西斯主义 / 共产主义 / 民主主义       | `CIVIC_TOTALITARIANISM` / `CIVIC_CLASS_STRUGGLE` / `CIVIC_SUFFRAGE`   |
| Tier4    | 团体自由意志主义 / 数字化民主 / 合成专家统治 | 同名市政                                                                  |

**必须按 `Governments.Tier` 判定**，绑 `CIVIC_CIVIL_SERVICE` 会让走神权政体或商人共和国的罗马少一个名额；绑 `CIVIC_SUFFRAGE` 会漏掉法西斯与共产。

名额表：

| 解锁条件        | 都会名额累计 | 预期用途            |
| ----------- | ------ | --------------- |
| 开局（酋邦）      | 1      | 首都 = 罗马         |
| Tier1（政治哲学） | 2      | 一分（梁城，奇观核心）     |
| Tier2       | 3      | 二分（平城，数据核心）     |
| Tier3       | 4      | 三分（后续大城，瑞纳或维克多） |
| Tier4       | 5      | 四分（后续大城，瑞纳或维克多） |

### 3.2 特许市名额

`ceil(城市总数 / 2)`。首都也消耗。向上取整是必须的：向下取整时开局只有罗马会算出 0，破坏基石链。都会也视为特许市，保留升级前占用的特许市名额。

### 3.3 自治市

无名额限制。

---

## 4. 晋升与降级

### 4.1 晋升

- **手动**，入口为城市面板上方的按钮，点一下晋升到下一级。（按钮实现参考HD里的辐射产出按钮，以及美国UA的买人口按钮；icon复用单位升级的icon）
- **不消耗生产力、金币或任何资源。** 决策成本来自"名额有限 + 不可撤回"：选哪几座城，以及要不要为可能更好的城留着名额。
- 名额耗尽时按钮不可用，并显示原因（名额不足 / 已是最高级）。
- UI 实现参考：`<MOD>/UI/Additions/` 下已有替换与扩展城市及单位面板的先例。

### 4.2 不可撤回

晋升后不可降级。**这是设计意图，不是待办项。**

### 4.3 城市的初始等级

**罗马拥有的每座城市默认为自治市，无论自建还是占领。** 自治市无名额限制，所以不需要任何事件钩子去"授予"它——没有更高等级记录的城市就按自治市处理即可。占领的城市与自建的城市没有区别。

### 4.4 界面

三处，按优先级排列。

#### （1）城市晋升按钮 —— 必做

放在城市面板上，**图标用单位晋升的图标**。

`<MOD>/UI/Custom/` 下已有四个同类实现可直接照抄：`CityButton_Magnanimous`、`CityButton_Misc`、`CityButton_RegionalYields`、`CityButton_ResourceClassification`（各含 `.lua` + `.xml`）。新建 `CityButton_RomeRank.lua/.xml` 即可。

> **「玩家改城市名会不会 link 错城」这个顾虑可以排除。** `CityButton_RegionalYields.lua` 用的是 `UI.GetHeadSelectedCity()`，拿到的是**城市对象**，后续一律用 `city:GetOwner()` / `city:GetID()`，全程不碰城市名。总览面板同理，用 `player:GetCities()` 枚举对象。改名不影响任何一处。
> 
> 所以按钮放城市上是设计选择（动作属于那座城），不是技术妥协。

#### （2）启动栏图标 + 总览面板 —— 必做

**照抄 `<MAYA>` = `Mods/mayaRework`（MayaRework_LongCount）的长纪历实现**，它就是设计方说的那个先例，模板完整且可直接搬。

挂到左上角启动栏的做法（`<MAYA>/UI/Additions/GreatPeopleMRLCPopup_Button.lua` 的 `AttachLaunchButton()`）：

```lua
local buttonStack = ContextPtr:LookUpControl("/InGame/LaunchBar/ButtonStack");
ContextPtr:BuildInstanceForControl("<你的Instance名>", instanceTable, buttonStack);
instanceTable.<你的Button>:RegisterCallback(Mouse.eLClick, TogglePopup);
buttonStack:CalculateSize();
ContextPtr:LookUpControl("/InGame/LaunchBar/LaunchBacking"):SetSizeX(buttonStack:GetSizeX() + 116);
ContextPtr:LookUpControl("/InGame/LaunchBar/LaunchBackingTile"):SetSizeX(buttonStack:GetSizeX() - 20);
LuaEvents.LaunchBar_Resize(buttonStack:GetSizeX());
```

XML 侧是一个 `<Instance>`（见 `GreatPeopleMRLCPopup_Button.xml`），结构照搬：`Texture="LaunchBar_Hook_GreatPeopleButton"` 的 Button、内嵌一张 `<Image>` 作图标、外加一个 **`<Label String="[ICON_New]" Hidden="1">` 的角标**。

挂载时机与守卫也照抄：只在 `Players[localPlayer]:IsHuman()` 且玩家确实是罗马时挂；用一个 `m_LaunchButtonLocked` 布尔保证只挂一次；挂在 `Events.LocalPlayerTurnBegin` 上，成功后把自己移除。

**面板内容**：每座城市当前等级 + 每个等级的名额余量。玛雅那边用 `player:GetProperty()` 存 `..._Points` 与 `..._PointsUsed` 两个数，罗马同理存已用/总量；城市一律用 `player:GetCities()` 枚举对象。按钮点击走 `LuaEvents.<X>_TogglePopup()`，Panel 文件监听。

**面板布局**：每座城市一横条，左侧城市名，右侧四格等级条。

- **顺序用升序：自治市 → 特许市 → 都会 → 罗马（左到右）。** 设计方原案是罗马在左，但那样"已覆盖"会从右往左填，反直觉；升序排列时整行就是一条进度条。
- 四格里**永远只有一格是可晋升的**（等级严格顺序 + 继承制），所以这实质是"进度条 + 一个动作格"。据此简化视觉：已覆盖=实心，下一级=高亮描边且可点，更高=暗格不可点。四格全保留是对的，悬停任意一格显示该级的效果与要求。
- **表头固定显示名额预算**，例如「特许市 4/6 · 都会 2/3」。扫城市列表时预算必须始终可见——这才是分配决策真正需要的信息。
- **按等级分组排序**（罗马在最上、然后是都会、然后特许市、然后自治市），再加一个「仅显示可晋升」过滤。20 多座城时玩家关心的是塔尖和"下一个提谁"，不是字母序；纯滚动条解决不了这个。
- 配色：若启动栏图标走紫色，面板里"已覆盖"也用紫色系+黄色描边更统一（如果没有这种细节接口，用罗马特色的黄色），蓝色留给"可晋升"。

**面板里也放晋升按钮是合理的**——比较城市的地方正是做决定的地方。但**面板按钮与城市按钮必须共用同一个「能否晋升」判定函数**，否则两处迟早会漂移出不一致的启用状态。

`.modinfo` 里要注册三处（见 `<MAYA>/MayaRework_LongCount.modinfo`）：`<ImportFiles>` 列全部四个文件、`<AddUserInterfaces>` 且 `<Context>InGame</Context>` 只列两个 `.xml`、`<Files>` 再列一遍。

> **`[ICON_New]` 角标才是真正的防呆，比通知更靠谱。** 玛雅的逻辑是 `points > points_used` 就显示角标、否则隐藏——**名额没用完它就一直挂在启动栏图标上**，而通知会被玩家划掉。两者都要做，但角标是主要手段。

注意加滚动条 玩家城市可能高达20-30个

#### （3）新名额到手时的通知 —— 必做

用玛雅那种**简单通知**即可，不需要布达拉宫那套三件套（布达拉宫之所以要 `NotificationPanel_Potala.lua`，是因为点它要打开一个自定义选择面板；罗马这条只是告知）。

发送就一个函数（`<MAYA>/UI/Additions/GreatPeopleMRLCPopup_Button.lua` 的 `SendNotification_MRLC`）：

```lua
local tNotificationData = {}
tNotificationData[ParameterTypes.MESSAGE] = Locale.Lookup('LOC_NOTIFICATION_ROME_RANK_AVAILABLE_MESSAGE')
tNotificationData[ParameterTypes.SUMMARY] = Locale.Lookup('LOC_NOTIFICATION_ROME_RANK_AVAILABLE_SUMMARY', <等级名>, <新增名额数>)
NotificationManager.SendNotification(playerID, DB.MakeHash('NOTIFICATION_ROME_RANK_AVAILABLE'), tNotificationData)
```

数据侧两处，照抄 `<MOD>/UpdateDataBase/HD_NotificationDefinations.sql`：

- `Types` 加 `('NOTIFICATION_ROME_RANK_AVAILABLE', 'KIND_NOTIFICATION')`
- `Notifications` 加一行，参照布达拉宫的 `('NOTIFICATION_POTALA_EXTRA_BELIEF', 'MID', 0, 0, 0)`。**`ExpiresEndOfTurn = 0`** 很重要：名额没用掉通知就不会在回合结束时消失。

图标在 `<MOD>/UI/Icons/HD_Icons_Notifications.xml` 加一行指向 `ATLAS_HD_Notifications` 的新 Index。

> **紫色分两处，一处能用代码、一处只能靠美术。**
> 
> - **启动栏图标可以代码染色。** XML 里那张 `<Image>` 支持 `SetColor(r,g,b,a)` / `SetColorByName(...)`——玛雅代码里就有一行被注释掉的 `MayaReworkLongCount_ItemIcon:SetColorByName('White')`。给一张灰度图标再染成紫色即可。
> - **右侧通知栏的图标颜色来自图集 art，代码改不了。** 布达拉宫与中国那几个通知的 Lua 和 SQL 里**没有任何颜色参数**。所以紫色通知图标要新画一张并占 `ATLAS_HD_Notifications` 的一个新槽位。这一项要排进美术需求。

#### （4）晋升的音效与特效 —— 建议做

**音效**：`UI.PlaySound("<名字>")`。

本 mod 里**没有任何调用单位晋升音效的地方**，所以那个名字要去基础游戏的音频库里找，属于未验证项。更合适的现成选择是 **`Confirm_Dedication`**——它已经用在 `<MOD>/UI/Custom/China_Panel.lua:350` 和 `<MOD>/UI/Replacement/HD_DedicationPopup.lua:238`，正是"确认一个不可撤回的内政选择"，和城市晋升的性质完全一致，而且是内政音不是军事音。备选 `Confirm_Bed_Positive`、`Click_Confirm`。

**特效**：用世界地图浮动文字，`Game.AddWorldViewText(playerId, text, x, y)`。

这是本 mod 既有的事件反馈手法，`<MOD>/Gameplay/CivilizationTraits.lua` 里有十几处（嬴政的时代得分、各种间谍晋升、买地等）。在被晋升城市的坐标弹出等级名即可：

```lua
Game.AddWorldViewText(playerId, "[COLOR:ResCultureLabelCS]" .. Locale.Lookup('LOC_ROME_TIER_METROPOLIS_NAME') .. "[ENDCOLOR]", city:GetX(), city:GetY());
```

需要更重的表现可以走 `HD_DedicationPopup` 那种弹窗，但对一个按城市触发的动作来说过重，不建议。

> **紫色的可行性要修正我之前的说法**：只有右侧通知栏的图标必须靠美术，其余三处都能在代码里解决。
> 
> | 位置          | 紫色怎么来                                                                     |
> | ----------- | ------------------------------------------------------------------------- |
> | 启动栏图标       | `Image:SetColor(r,g,b,a)` / `SetColorByName(...)` 代码染色（`<MAYA>` 里有注释掉的示例） |
> | 世界地图浮动文字    | `[COLOR:ResCultureLabelCS]`（文化色即紫色，mod 内已用 4 处），或直接写 `[COLOR:r,g,b,a]`    |
> | 面板与按钮文本     | 同上                                                                        |
> | **右侧通知栏图标** | **只能画图**，并占 `ATLAS_HD_Notifications` 一个新槽位                                |

---

## 5. 同级建筑特效（Urbs）—— **0.2.9 已整体移除**

原设计：「罗马」的每个专业化区域中的建筑，视为拥有其中所有已解锁同级建筑的特效。
实现方式是按互斥组生成虚拟建筑（64 栋 / 26 组），由 Lua 幂等授予。

**移除原因（设计方裁定）**：它在体感上是**纯数值**，不是「突破规则」。
互斥规则玩家当然知道，但这套实现里建筑是自己冒出来的——玩家从来没有经历过
一次「这里本来只能选一个」的瞬间，所以打破规则这件事**看不见**，
最终只剩下产出数字。

> 由此得到一条留给后来者的判据：**「突破感」不是效果的属性，是呈现的属性。**
> 同一个效果，玩家看得见规则被打破就是突破，看不见就是数值。

**代码全部删除**，历史完整保留在分支 `archive/urbs-building-inheritance`：
`Urbs_Dummies.sql`、`HD_Adapt_Urbs.sql`、`HD_Adapt_Urbs_Late.sql`、
`RRW_Urbs.lua`、`Texts_UrbsAlias.sql`、`Icons_UrbsAlias.sql`，约 830 行。

**唯一保留下来的是 tier 推导**，拆成了 `Database/BuildingTiers.sql` @ 20020 与
`Database/HD_Adapt_Tiers.sql` @ 20021。不能跟着删——`Gameplay/RRW_Projects.lua`
用 `RRW_BuildingTiers` 判定「罗马竞技会」的「娱乐中心拥有一级建筑」条件。

途中评估过、也一并否决的替代实现，写在这里免得有人再走一遍：

| 方案 | 否决原因 |
|---|---|
| 给虚拟建筑补本体产出/住房 | 方向本身可行（实测 `Building_CitizenYieldChanges` 在 dummy 上生效），但治标不治本——看不见的问题还在 |
| 给罗马做「可以自己造的真副本建筑」，绕过互斥 | 实机验过，三处 UI 污染无解：挂 `TraitType` 会进「文明-特征与能力」面板被当成 UB 并**挤掉 UA 自己的描述**；`InternalOnly = 0` 必然出现在科技树解锁图标里；互斥反向行会泄漏到**其他城市**真建筑的 tooltip |
| 罗马吃的辐射产出可叠加 | 取最高那一步写死在 HD 的 `RegionalYields.lua` 循环里，没有钩子；只能退而做接收侧乘区，而乘区仍是纯数值 |

**副产品（已验证，写进 playbook §4）**：`Buildings.Capital = 1` 对**非市中心建筑同样成立**，
非首都城市的生产列表里直接隐藏而不是灰显。全库只有宫殿用过这一列，零先例，实机验出来的。

### 5.4 罗马独有城市项目 —— **0.3.0已整体删除，由 §5.5 罗马法取代**

> 设计方 2026-12-18 决定：元老院确立、大竞技、凯旋仪式、百年祭四个项目**整体删除**，
> 玩法代码、界面、文本、百科、图标全部移除，不是「不可造」。原设计全文见 git 历史（0.2.22 及以前的本节与 §12.3）。
>
> 唯一残留：`Database/Legacy_ProjectsShim.sql` —— **旧存档兼容垫片**。只为让 0.2.x 存档能读，
> 留下四个 `PROJECT_RRW_*` 与四栋 `BUILDING_RRW_PROJ_*` 旗标建筑的最小隐藏定义
> （永不可造、不显示、不带效果和文本），以及两个不挂在任何地方的修饰符定义
> （存档里可能已有它们的实例）。读档时 `RRW_Leges.lua` 的 `MigrateLegacySave` 一次性摘掉旗标建筑，
> 并把「百年祭已完成、着力点待选」的旧状态转成百年祭敕令的待选状态。
>
> 百年祭的着力点选择弹窗与挂载代码被「百年祭敕令」复用，改名归到罗马法下
> （`UI/Custom/RRW_LegesCommemoration.*`、`RRW.GrantLawCommemoration`）。

### 5.5 罗马法 Leges（V1 铜表四择，0.3.0；0.4.0 重排）

设计稿：`DESIGN_LEGES.md` §3 V1（作者本地保管，未随仓库公开）。设计方 2026-12-18 的裁定优先于设计稿；
2026-12-20 的定稿（0.4.0）再优先：重排各阶，城界、殖民法、拉丁权、尤利乌斯法换效果，安东尼努斯敕令加强。
数据驱动：阶段与法律都在 `Database/Leges.sql`（表 `RRW_LawStages` / `RRW_Laws`），文案在 `Texts/Texts_Leges.sql`。

**五个颁布时刻**，每个时刻从两部法律里**二选一，颁布后不可更改**；已开放的时刻不会因退回低层政体而收回。

| 阶 | 开放条件 | 第 1 项 | 第 2 项 |
|---|---|---|---|
| 铜表 | 完成市政「法典」 | 城界 Pomerium | 晋升阶梯 Cursus honorum |
| 第一阶 | 首次采用一级政体 | 殖民法 Coloniae | 百年祭敕令 Ludi Saeculares |
| 第二阶 | 首次采用二级政体 | 拉丁权 Ius Latii | 尤利乌斯市政法 Lex Julia Municipalis |
| 第三阶 | 首次采用三级政体 | 安东尼努斯敕令 Constitutio Antoniniana | 新罗马 Nova Roma |
| 第四阶 | 首次采用四级政体 | 罗马和平 Pax Romana | 四帝共治 Tetrarchia |

第四阶是尾盘的一次选择；表里是推荐组 A，另有两组候选写在实现说明 `LEGES_IMPL.md`（作者本地保管，未随仓库公开），**待设计方定**。
换组只改 `Leges.sql` 的两行和 `Texts_Leges.sql`（效果代码按 LawType 分支，新组需要补代码）。

**效果**（数值由设计方定，不要改）：

- **拉丁权**（0.4.0）：一次性永久 +2 特许市名额、+1 都会名额（`RRW_GP_Utils.lua` 的两个名额函数）。0.3.x 的效果（自治市 2 个专业化区域 +1 贸易路线容量，载体 `BUILDING_RRW_LAW_LATIN`）取消，载体只为旧档保留定义。
- **晋升阶梯**（两级，12-20 玩家决定）：城市在当前等级满 10 回合，该等级的翻倍要求降低一档（0.3.1 起，12-20 玩家决定；0.3.0 是「视为已满足」）：自治市 3 → 2 个区域（不含市中心）/ 特许市 3 → 2 个专业化区域（公会那档同样）/ 都会 10 → 7 人口（0.4.0；0.3.1–0.3.2 是 8）；满 20 回合，该等级靠市政解锁的那一格在本城也无需该市政（自治市后勤补给的 +1 移动力 / 特许市公会的返金翻倍 / 都会行政部门的额外相邻加成）。只对这座城生效，玩家拿到市政后照常全国生效。
  资历起点 = max(颁布晋升阶梯的回合, 获得该等级的回合)（0.3.1，12-20 玩家决定；`RRW.GetSeniorityStart`）。获得等级的回合是城市属性 `RRW_RANK_SINCE_<level>`，授予等级时写，0.2.x 存档没有记录时按读档回合补记；颁布回合是玩家属性 `RRW_LAW_ENACTED_TURN_<阶>`，颁布时写，0.3.0 存档没有记录时按读档后第一个回合开始补记（不追溯）。
  特许市与都会的降档走载体建筑 `BUILDING_RRW_SENIOR_COLONIA` / `_METROPOLIS`：特许市是「3 专业化 或 载体」（TEST_ANY 包装）再与「2 专业化」同在外层 TEST_ALL；都会是载体自带一份门槛为「区域类型 且 本城 7 人口」的 `_2` 专家授予。自治市在 Lua 翻倍判定里按资历取 2 或 3（`RRW.GetMuniDoublingThreshold`）。
- **城界**（0.4.0）：罗马城（首都）+5% 食物、生产力、金币、科技、文化、信仰（载体 `BUILDING_RRW_LAW_POMERIUM`，只在首都）。0.3.x 的「都会名额 +1」取消。
- **殖民法**（0.4.0）：特许市名额 +1，此后每首次采用更高一级政体再 +1，最多 +3（= min(3, 曾经达到的最高政体层级)），玩家自由授予；开拓者 +25% 生产力；颁布后亲手建立的城市 +1 人口（占领的不算）。0.3.x 的「前 3 座自建城市成为特许市且不占名额」取消。
- **百年祭敕令**：选一个**古典时代**的着力点（0.4.0 起固定古典，不看当前时代），永久获得其黄金时代效果，任何时代都生效；与时代转换时选的同一着力点叠加。
  实现：`Last.sql` 为每条 `OwnerRequirementSetId = PLAYER_HAS_GOLDEN_AGE` 的着力点修饰符生成去掉门槛的 `RRW_PERM_` 复制品，颁布后挂到玩家身上。AI 直接拿古典时代第一个着力点。
- **尤利乌斯市政法**（0.4.0，取代尤利乌斯公民权法）：每个专业化区域每回合给本城对应类型的伟人点，自治市 +2、特许市 +3、都会 +4、罗马 +5；剧院广场给大作家、大艺术家、大音乐家各一份。
- **安东尼努斯敕令**：全部城市立即成为特许市，以后获得的也是；特许市名额取消。0.4.0 起另外让罗马城的商路系数每条 3% → 4%。
- **新罗马**：指定 1 座都会（非罗马城），获得与罗马城相同、单独计数的商路系数，以它为终点的国内商路也额外获得它作为国际目的地时的产出（罗马城的 14 条位修饰符和 `RRW_METRO_INTL_DEST_*` 修饰符都复制到载体建筑 `BUILDING_RRW_LAW_NOVA_ROMA`，设计方 12-18 确认“和罗马一样”）。失去都会等级或易主后可重新指定。
- **罗马和平**：以罗马城（及新罗马 / 共治之都）为终点的每条国内商路的系数在当前数值上翻倍（基础系数下每条 6%；同时颁布了安东尼努斯敕令时罗马城每条 8%），总系数上限是二进制折叠的 255%（0.3.0 起 8 位；8% 时 32 条封顶）。
- **四帝共治**：最多指定 2 座都会为共治之都，规则同新罗马（系数和国际目的地产出都复制，载体建筑 `BUILDING_RRW_LAW_TETRARCHIA`）。

**入口**（两个，都打开同一个颁布弹窗 `UI/Custom/RRW_LegesPopup.*`）：

1. 右侧通知栏 `NOTIFICATION_ROME_LAW_AVAILABLE`：不阻塞结束回合、不自动消失；每个开放的阶发一条，按阶顺序。
2. 总览面板顶部一排五块铜表格：已颁布的写法律名，可颁布的高亮，需要指定都城 / 选着力点的也高亮，点开弹窗或着力点选择。

每部法律的选项卡片带一张 128 px 配图（图集 `ATLAS_RRW_LAWS`，图标 `ICON_RRW_LAW_<KEY>`）。0.3.0 起是正式图（代码生成管线在 `Art/`，由作者本地保管，不进仓库）。

**AI**：阶段开放即颁布该阶第 1 项；需要指定都城时自动挑系数最高的都会。城市等级的自动授予按 `DESIGN_PROJECTS.md` §6（`Gameplay/RRW_AI.lua`）。

**特许市照旧开局即可授予，不需要等「法典」**（DESIGN_LEGES §5 的 S0：等级系统的阶段性解锁不改）。

---

## 6. 商路系数的实现

> **0.2.9：本节描述的两条效果已从都会移交罗马**（挂载点从
> `BUILDING_RRW_RANK_METROPOLIS` 全部改为 `BUILDING_RRW_RANK_URBS`，见 §2.4）。
> 下文凡是写「都会」的地方，语义现在都是「罗马」；实现手法一字未改，
> 二进制折叠、逐城求值的性能红线、计数口径全部照旧。


### 6.1 为什么不能用"每座 X 级城市 +N%"这种写法

`MODIFIER_PLAYER_CITIES_ADJUST_CITY_YIELD_CHANGE` 这类按数量堆的百分比修饰符会被逐城求值。现成的反面教材是政策卡「超级大国」（`POLICY_SUPERPOWER`，"每一种最高级建筑为所有城市 +1 科技和文化"），它挂了 **120 多条修饰符**，正是设计方指出的卡顿来源。

**开销来自被求值的 Modifier 行数，与数值大小无关。**

### 6.2 正确做法：Lua 算总数 + 二进制折叠下发

`<MOD>/Gameplay/BinaryCompress.lua` 已提供：

```lua
Utils.BinaryCompress(amount, plot, key)
```

它把整数按二进制位写入地块属性；SQL 侧按 `Exp` 建一组修饰符（`Amount` = 1/2/4/8/16/32/64），**7 条修饰符覆盖 0–127%**。位数上限由 `GlobalParameters.HD_BINARY_COMPRESS_MAX_EXP` 控制。（实现：本 mod 用自己的 `RRW_BINARY_COMPRESS_MAX_EXP`，0.3.0 起取 7，即每种产出 8 条、覆盖 0–255%，不碰 HD 的参数。）

现有用例可直接参照：辐射产出整套（`<MOD>/UpdateDataBase/HD_Regional_Yields.sql` 末段）、工坊、动物园、竞技场、沙龙、温泉浴场（`<MOD>/UpdateDataBase/DL_Buildings.sql`）。

流程：

1. 在 Lua 中统计每座都会（含罗马）**以本城为终点的国内商路条数** `n`；
2. 计算 `pct = 3 * n`；
3. `Utils.BinaryCompress(pct, 都会的市中心地块, 'HD_PLOT_BINARY_COMPRESS_ROME_METROPOLIS_SCIENCE')`，文化同理；
4. SQL 侧为科技与文化各建 7 条位修饰符。

`BinaryCompress` 开头有 `pre_total == amount` 早退，数值未变时直接跳过，所以每回合重算几乎零成本。

刷新时机：商路建立/到期、城市等级变化、城市增减。可参照 `<MOD>/Gameplay/RegionalYields.lua` 末尾 `Initialize()` 里那一整套 pending-refresh 事件挂载写法。

### 6.3 系数数值

**每条抵达的国内商路 +3% 科技值、+3% 文化值。**

设计方的定标依据：本 mod 里除特化文明外，国内商路是主流，国际商路基本只用于给平城提供基础瓶琴；玩罗马时商路会几乎全部用于拉系数，所以按"全是国内商路"估算。政治哲学期约 4 城、Tier2 约 8 城、Tier3 约 16 城，对应商路容量约 4–6 / 8–12 / 20–30 条。3 这个数字另有风味考虑（三巨头、三神）。

---

## 7. 其他改动

### 7.1 UD 水渠

保留现有全部效果，**新增：可立即建造完成。**

现状（`Districts` 表，`DISTRICT_BATH`）：造价 48（蓄水池 60）、`Housing = 2`、`Entertainment = 1`、内部建筑 +100% 建造速度；其余与蓄水池相同（+1 食物自相邻、邻山 +1 生产力、邻/位于地热裂缝 +1 科技）。罗马独有的修饰符只有 `AQUEDUCT_ADDAMENITIES` 与 `BATH_ADJUST_INSIDE_BUILDINGS_PRODUCTION_SPEED` 两条；`TRAIT_CIVILIZATION_DISTRICT_BATH` 本身挂零条修饰符。

**与自治市自动完成进度的兼容不需要特殊处理**：`Utils.CityAddProgressPercentage(playerId, cityId, percentage, {AddViewText, WonderOnly})` 的算法是 `min(成本 × 百分比 / 100, 剩余成本)`，文档明确不会产生溢出锤；水渠走 `BuildQueue:FinishProgress()` 直接完成。先加百分比再立即完成不浪费任何东西。

### 7.2 UU 军团

**本次不改。**

### 7.3 领袖

**本次不改。**

---

## 8. 需要改动的表与文件

### 8.1 新增自定义表（建表写在 `<MOD>/UpdateDataBase/HD_TableDefinations.sql`，参照其中现有自定义表的写法）

- 城市等级记录：城市 → 等级。运行时状态建议走 `city:SetProperty()`，静态定义（等级名、消耗、解锁条件）走自定义表。
- 都会名额与政体层级的对应表。

### 8.2 需要改动的现有文件

| 文件                                             | 改动                                                                                              |
| ---------------------------------------------- | ----------------------------------------------------------------------------------------------- |
| `<MOD>/UpdateDataBase/HD_TableDefinations.sql` | 新增自定义表定义                                                                                        |
| `<MOD>/Gameplay/CivilizationTraits.lua`        | 罗马 UA 主逻辑；`GameEvents.CityConquered` / `Events.CityAddedToMap` 挂钩（同文件内波斯、马其顿、西班牙、腓尼基、苏美尔的写法可照抄） |
| `<MOD>/Gameplay/RegionalYields.lua`            | 仅 Phase 2 需要动                                                                                   |
| `<MOD>/UpdateDataBase/` 新增 SQL                 | 虚拟建筑与其修饰符、都会系数的位修饰符、水渠立即建成、罗马法                                                               |
| `<MOD>/Texts/` 对应 `.sql`                       | 全部文本                                                                                            |
| `<MOD>/UI/Additions/`                          | 城市面板晋升按钮                                                                                        |
| `<MOD>/Changelog/<你的分支名>.txt`                  | 按现有约定记录（一句一行，`[]` 包可链接内容，`version X.Y.Z` 声明）                                                    |

### 8.3 本地化约定

每个 `Texts/*.sql` 需要同时写两块：`insert or replace into EnglishText (Tag, Text) values` 与 `insert or replace into LocalizedText (Language, Tag, Text) values` 中 `zh_Hans_CN` 的部分。**不要只写中文**——本 mod 的英文缺口是已知问题。

术语表（中英对照，四级用拉丁语作为英文名）：

| 中文  | 英文         |
| --- | ---------- |
| 自治市 | Municipium |
| 特许市 | Colonia    |
| 都会  | Metropolis |
| 罗马  | Urbs       |

沿用既有术语：辐射产出 = regional yield，本体产出 = base yield，辐射范围 = regional range tile。

### 8.4 版本号

`<MOD>/Changelog/` 下各文件的版本号互不一致且 git 历史被压缩过，**活动版本号无法从仓库推断**。请询问设计方，或留一条待合并时调整的说明。

---

## 9. 验收检查

1. 自建与占领的城市一律为自治市，无需任何特殊流程。
2. 特许市名额 = `ceil(城市总数 / 2)`，首都不占名额；1 城时名额为 1。
3. 都会名额随政体**层级**增长；分别切换到君主制、神权政体、商人共和国三种 Tier2 政体后名额相同（这是最容易漏的一条）。
4. 晋升后不可降级；区域位在后续晋升中不被回收。
5. 都会科技/文化系数 = 3% × 抵达的国内商路条数；国际商路与从本城出发的商路不计入。
6. 罗马在建成大学后同时获得城市学校的特效；**不获得**其专家槽位；**不获得**领事馆/外交部的使者与影响力；**不获得**未建造发电厂的资源转换。
7. 用 `<PEDIA>` 跑一次 `Main audit` 并对比基线——本 mod 一侧的改动会改变百科产物。**注意本项目链路上的任何环节都不会大声失败，要验证产物而不是看日志。**
8. 城市改名后，晋升按钮与总览面板仍指向正确的城市（两处都应使用城市对象而非名称）。
9. 特许市或都会名额增加的那一回合，右侧通知栏出现提示；名额未用完时通知不会在回合结束时消失。
10. 晋升时播放音效并在该城坐标弹出紫色的等级名浮动文字。
11. 性能：开一局到工业时代，确认回合间隔没有明显退化。特别检查自治市那三条效果里没有任何百分比产出修饰符被逐城挂载。

---

## 10. 分期建议

**Phase 1**（已完成）：等级系统本体（四级 + 名额 + 晋升按钮 + 征服流程）、商路系数两条、水渠立即建成、文本。

**Phase 2**（已完成）：罗马独有城市项目四个（§5.4）；0.3.0删除，由罗马法（§5.5）取代。
原本还包括 Urbs 同级建筑特效，已于 0.2.9 整体移除，见 §5。

**0.2.9**：四级效果按设计定稿重排（§2）。分层是
区域地基与改良 → 建筑与商路 → 区域位与相邻加成 → 唯一。

---

## 11. 待定清单（需回问设计方，不要自行填数）

1. ~~`COST_PROGRESSION_PREVIOUS_COPIES` 是否对 Project 生效~~ —— **已关闭（2026-09-18）**。
   查不实：实库 16 个用了 CostProgression 的 Project 全部是 `COST_PROGRESSION_GAME_PROGRESS`，本机 12 个 mod 也没有一个把 PREVIOUS_COPIES 用在 Project 上；引擎二进制里这些字符串散列过，扫 164 个 dll/exe 零命中。
   「改 Lua 调价」这条退路**做不出来** —— gameplay 侧没有任何 API 能改 Project 造价，唯一的数据层杠杆是百分比修饰符，凑不出定额递增。
   **设计方裁定：百年祭造价一律 100，取消递增。** 问题随之消失，§5.4 与 §12.3 已同步。

---

## 12. 文本

> **0.2.9 起，本节不再是文本的来源。**
>
> **唯一来源是 `Texts/Texts.sql`。**
>
> 原来这里逐条抄了一份中英对照，结果是设计一改就有两处要同步，而人只会记得改代码——
> 0.2.9 实机时就发现本节、UA 描述、四级描述、项目名四处各自停在不同的版本上。
> 现在本节只保留 **tag 清单与写法约定**，具体串一律以 `Texts/Texts.sql` 为准。
>
> 同一个教训在代码里的对应做法：能引用就不要复制。项目名、市政名这类会被改的词，
> 在文案里写 `{LOC_XXX}` 嵌套引用而不是字面量，改名自动跟随（playbook §1.7）。

下面表格里的「内容」列**仅供理解设计意图**，与实际串可能已经不同步；
实现与校对都以 `Texts/Texts.sql` 为准（`Tools/verify.py` 会检查中英 tag 对齐）。

每个 tag 都要同时写 `EnglishText` 与 `LocalizedText`（`zh_Hans_CN`）两块，约定见 §8.3。

### 12.1 文明特色能力

**沿用现有 TraitType `TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME`，只替换这两行文本。** 保留 TraitType 可以避免改动 `CivilizationTraits` 表，也不会破坏百科侧对它的引用。

| Tag                                                    | 语言  | 文本                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| ------------------------------------------------------ | --- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_NAME`        | zh  | 罗马共同体                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
|                                                        | en  | Orbis Romanus                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| `LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME_DESCRIPTION` | zh  | 您的城市拥有由您授予的城市等级，每级城市的容量随游戏进程而上升。[NEWLINE]「自治市」：建造区域时自动完成33%的建造进度；每 [ICON_CITIZEN] 人口+0.3 [ICON_FOOD] 食物和 [ICON_PRODUCTION] 生产力，本城建成3个区域后翻倍；在本城领土内开始回合的单位+1 [ICON_Movement] 移动力。[NEWLINE]「特许市」：+1区域位，+1 [ICON_TradeRoute] 贸易路线容量。[NEWLINE]「都会」：每条以本城为终点的国内 [ICON_TradeRoute] 贸易路线给本城提供+3% [ICON_SCIENCE] 科技值和 [ICON_CULTURE] 文化值；这些贸易路线额外获得本城作为国际目的地时的产出；本城+50% [ICON_GREATPERSON] 伟人点数。[NEWLINE]「罗马」：仅限 [ICON_Capital] 首都。每个专业化区域中的建筑，视为拥有其中所有已解锁同级建筑的特效。可进行罗马独有项目：元老院与罗马人民、大竞技、凯旋仪式、百年祭。                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
|                                                        | en  | Your cities hold a city rank that you grant. Grants are limited and cannot be revoked.[NEWLINE]Municipium: Districts automatically complete 33% of their production when construction begins; +0.3 [ICON_FOOD] Food and [ICON_PRODUCTION] Production per [ICON_CITIZEN] Citizen, doubled once the city has 3 districts; units that begin their turn in the city's territory gain +1 [ICON_Movement] Movement.[NEWLINE]Colonia: +1 district slot and +1 [ICON_TradeRoute] Trade Route capacity.[NEWLINE]Metropolis: +3% [ICON_SCIENCE] Science and [ICON_CULTURE] Culture in the city for each domestic [ICON_TradeRoute] Trade Route ending there; those Trade Routes also earn the yields the city would provide as an international destination; +50% [ICON_GREATPERSON] Great Person points.[NEWLINE]Urbs: The [ICON_Capital] Capital only. Buildings in each specialty district are treated as having the special effects of every unlocked building of the same tier there. Can undertake projects unique to Rome: Senatus Populusque Romanus, Ludi Romani, Triumphus and Ludi Saeculares, unlocked progressively as the game advances. |

### 12.2 四个等级

各级的详细效果走下列 tag，由城市面板的晋升按钮与百科共用（见 §8.3）。

| Tag                                    | 语言  | 文本                                                                                                                                                                                                                                                                                                                                                                                                              |
| -------------------------------------- | --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `LOC_ROME_TIER_MUNICIPIUM_NAME`        | zh  | 自治市                                                                                                                                                                                                                                                                                                                                                                                                             |
|                                        | en  | Municipium                                                                                                                                                                                                                                                                                                                                                                                                      |
| `LOC_ROME_TIER_MUNICIPIUM_DESCRIPTION` | zh  | 建造区域时自动完成33%的建造进度。[NEWLINE]每 [ICON_CITIZEN] 人口+0.3 [ICON_FOOD] 食物和 [ICON_PRODUCTION] 生产力，本城建成3个区域后翻倍。[NEWLINE]在本城领土内开始回合的单位+1 [ICON_Movement] 移动力。                                                                                                                                                                                                                                                              |
|                                        | en  | Districts automatically complete 33% of their production when construction begins.[NEWLINE]+0.3 [ICON_FOOD] Food and [ICON_PRODUCTION] Production per [ICON_CITIZEN] Citizen, doubled once this city has 3 districts.[NEWLINE]Units that begin their turn in this city's territory gain +1 [ICON_Movement] Movement.                                                                                            |
| `LOC_ROME_TIER_COLONIA_NAME`           | zh  | 特许市                                                                                                                                                                                                                                                                                                                                                                                                             |
|                                        | en  | Colonia                                                                                                                                                                                                                                                                                                                                                                                                         |
| `LOC_ROME_TIER_COLONIA_DESCRIPTION`    | zh  | +1区域位。[NEWLINE]+1 [ICON_TradeRoute] 贸易路线容量。                                                                                                                                                                                                                                                                                                                                                                     |
|                                        | en  | +1 district slot.[NEWLINE]+1 [ICON_TradeRoute] Trade Route capacity.                                                                                                                                                                                                                                                                                                                                            |
| `LOC_ROME_TIER_METROPOLIS_NAME`        | zh  | 都会                                                                                                                                                                                                                                                                                                                                                                                                              |
|                                        | en  | Metropolis                                                                                                                                                                                                                                                                                                                                                                                                      |
| `LOC_ROME_TIER_METROPOLIS_DESCRIPTION` | zh  | 每条以本城为终点的国内 [ICON_TradeRoute] 贸易路线给本城提供+3% [ICON_SCIENCE] 科技值和 [ICON_CULTURE] 文化值。[NEWLINE]以本城为终点的国内 [ICON_TradeRoute] 贸易路线，额外获得本城作为国际目的地时的产出。[NEWLINE]本城+50% [ICON_GREATPERSON] 伟人点数。                                                                                                                                                                                                                          |
|                                        | en  | +3% [ICON_SCIENCE] Science and [ICON_CULTURE] Culture in this city for each domestic [ICON_TradeRoute] Trade Route ending here.[NEWLINE]Domestic [ICON_TradeRoute] Trade Routes ending here also earn the yields this city would provide as an international destination.[NEWLINE]+50% [ICON_GREATPERSON] Great Person points in this city.                                                                     |
| `LOC_ROME_TIER_URBS_NAME`              | zh  | 罗马                                                                                                                                                                                                                                                                                                                                                                                                              |
|                                        | en  | Urbs                                                                                                                                                                                                                                                                                                                                                                                                            |
| `LOC_ROME_TIER_URBS_DESCRIPTION`       | zh  | 仅限 [ICON_Capital] 首都，且唯一。[NEWLINE]本城每个专业化区域中的建筑，视为拥有其中所有已解锁同级建筑的特效（含辐射产出）。[NEWLINE]可进行罗马独有项目：元老院与罗马人民、大竞技、凯旋仪式、百年祭，随游戏进程逐渐解锁。                                                                                                                                                                                                                                                                                   |
|                                        | en  | The [ICON_Capital] Capital only, and only one.[NEWLINE]Buildings in each specialty district of this city are treated as having the special effects of every unlocked building of the same tier in that district, including regional yields.[NEWLINE]Can undertake projects unique to Rome: Senatus Populusque Romanus, Ludi Romani, Triumphus and Ludi Saeculares, unlocked progressively as the game advances. |

### 12.3 四个项目 —— 0.3.0已删除

文本随项目一起删除（原表见 git 历史）。罗马法的全部文案在 `Texts/Texts_Leges.sql`，以那里为准，不在本节复制。

### 12.4 水渠

**只在现有描述末尾追加一句，不要重写整段**（`LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC`）：

| 语言  | 追加文本                                   |
| --- | -------------------------------------- |
| zh  | `[NEWLINE]可立即建造完成。`                    |
| en  | `[NEWLINE]Can be completed instantly.` |

### 12.5 界面字符串（晋升按钮）

| Tag                            | 语言  | 文本                          |
| ------------------------------ | --- | --------------------------- |
| `LOC_ROME_GRANT_RANK_BUTTON`   | zh  | 授予更高城市等级                    |
|                                | en  | Grant Higher City Rank      |
| `LOC_ROME_GRANT_RANK_NO_SLOTS` | zh  | 名额不足                        |
|                                | en  | No grants available         |
| `LOC_ROME_GRANT_RANK_MAXED`    | zh  | 已是最高等级                      |
|                                | en  | Already at the highest rank |

### 12.6 图标 token 约定（本 mod 现用法，勿自创）

区域位**不带图标**。总督头衔用 `[ICON_GOVERNOR]`，伟人点用 `[ICON_GREATPERSON]`，时代得分用 `[ICON_GLORY_NORMAL_AGE]`。
