# Civ6 modding playbook —— 罗马重做项目的踩坑总结

> **这份文档是给实现者（含 subagent）看的第一份材料。** 下面每一条都是本项目实机翻车换来的，
> 不是从文档或经验里抄的。违反其中任何一条，你的代码**不会报错，只会静默失效**。
>
> 阅读顺序：§0 → §1（致命）→ §2（验证手段）→ 你的任务相关章节。
>
> **动手之前和提交之前，各跑一遍 `python Tools/verify.py`。**
>
> 配套文档：
> - `rome-rework-spec.md` —— 设计规格，已定稿，**不要重新设计**
> - `rome-rework-localization-plan.md` —— 本项目的工程方案（独立 mod + HD 适配）
> - `CHANGELOG.md` —— 每一轮改了什么

---

## 0. 一句话总纲

**Civ6 的 mod 链路上，几乎没有一个环节会大声失败。**

SQL 行被丢、Lua 文件加载失败、图集解析不到、跨 context 调用拿到 nil —— 绝大多数情况下
`Database.log` 干干净净、游戏正常进入，只是你的功能不在。

所以：**任何「我觉得应该能用」的东西，先去 §2 的离线库查实；任何改动，最终以实机产物为准，不以日志为准。**

---

## 1. 七条致命规则

### 1.1 每个 gameplay 脚本跑在自己独立的 Lua state 里

`AddGameplayScripts` 里列的每个 `.lua` 是一个独立 context。**全局变量不跨文件。**
在 A 文件里写 `RRW = RRW or {}`，B 文件里看到的 `RRW` 就是 nil。

判据：`Lua.log` 每一行都带 context 前缀（`RRW_GP_Utils:` / `RRW_Ranks:` / `RRW_Metropolis:`），
前缀不同 = 不同的 state。

**唯一的跨文件共享手段是 `ExposedMembers`。** 每个文件顶部固定写：

```lua
ExposedMembers.RRW = ExposedMembers.RRW or {};
RRW = ExposedMembers.RRW;
```

HD 在它**每一个** gameplay 脚本顶部都重复 `ExposedMembers.DLHD.Utils` 那三行，原因就在这里。
本项目第一轮照抄了这个形式却没理解实质，结果：`RRW_Metropolis.lua` 在 main chunk 就崩，
`RRW_Ranks.lua` 判定 RRW 为 nil 直接放弃初始化 —— **数据库全对、功能全死**。

### 1.2 UI context 与 gameplay context 是两套 API

同一个对象在两边暴露的方法**不一样**。在 gameplay 侧调用 UI 专有方法，直接抛
`function expected instead of nil`。

**已知的 UI 专有 API（gameplay 侧是 nil）：**

| API | 用途 | gameplay 侧怎么办 |
|---|---|---|
| `BuildQueue:GetBuildingCost / GetDistrictCost / GetUnitCost / GetProjectCost` | 取造价 | 绕道 UI 桥 |
| `BuildQueue:GetBuildingProgress / GetDistrictProgress / ...` | 取进度 | 绕道 UI 桥 |
| `City:GetTrade():GetIncomingRoutes()` | 商路列表 | 绕道 UI 桥 |
| `City:IsCapital()` | 首都判定 | 改用宫殿检测（见下） |
| `Player:GetCulture():GetCurrentGovernment()` | 当前政体 | 改用事件 + property 缓存（见下） |

**已确认在 gameplay 侧可用的：**
`city:GetBuildings():HasBuilding(idx)`、`city:GetBuildings():RemoveBuilding(idx)`、
`city:GetBuildQueue():CreateBuilding(idx)`、`:AddProgress(n)`、`:FinishProgress()`、
`:CurrentlyBuilding()`、`city:GetDistricts():GetNumDistricts()` / `:GetDistrictByIndex(i)`、
`plot:GetProperty/SetProperty`、`player/city:GetProperty/SetProperty`、
`player:AttachModifierByID(id)`、`Game.AddWorldViewText(...)`、`Locale.Lookup`、
`NotificationManager.SendNotification`。

**判据陷阱：目录名不代表 context。**
HD 的 `Gameplay/Temp_Interface.lua` 实际注册在 `<AddUserInterfaces>` 下，是 UI context。
抄一个 API 之前，去 `DL.modinfo` 里搜那个文件名，看它挂在 `AddGameplayScripts` 还是
`AddUserInterfaces`。本项目被这个骗过一次（商路计数）。

**绕道的标准做法**（HD 的 `UI/Additions/HD_Utils.lua` ↔ `Gameplay/HD_Common.lua` 同构）：
建一个**空 context** 承载 UI 侧包装，挂到共享表上，gameplay 隔着表调。
本项目的实现在 `UI/Custom/RRW_Bridge.lua` + `.xml`（`<Context Name="RRW_Bridge"/>` 一行）。
**跨 state 只传数字**（playerId / cityId / index），绝不让 userdata 跨 VM。

两个替代方案：
- **首都判定** → `city:GetBuildings():HasBuilding(GameInfo.Buildings['BUILDING_PALACE'].Index)`
  （HD `Gameplay/Misc.lua:202` 同款）
- **当前政体** → 钩 `Events.GovernmentChanged(playerId, governmentId)`，从**事件参数**算出层级
  写进 player property，读的时候读 property。gameplay 侧没有任何 API 能直接查当前政体。

### 1.3 图标：Filename 要带扩展名，Size 要命中已声明的档位

两个独立的坑，都会导致**图标静默消失或回落成别的图**，`Database.log` 一个字都不报。

**(a) 图集的 `Filename` 必须带 `.dds`。**
写成裸名 `"RRW_Icons_40"` 时整个图集解析不到 —— 启动栏图标变空白、通知图标回落成了
随便一个原版图标（玩家看到的是「鼓舞」）。HD 的 `ATLAS_HD_Notifications` 用的就是带扩展名的写法。

**(b) `<Image Icon="X" Size="W,H">` 的尺寸必须命中该图集声明过的 `IconSize`。**
没有那一档就解析不到。写之前先查：

| 图集 | 档位 |
|---|---|
| `ICON_ATLAS_UNIT_ACTIONS`（含 `ICON_UNITCOMMAND_PROMOTE`） | 38 / 50 / 80 |
| `ICON_ATLAS_STATS`（含 `ICON_PROMOTION`） | 16 / 22 / 32 / 45 / 55 |
| `ICON_ATLAS_DISTRICTS` | 22 / 32 / 38 / 50 / 80 / 128 / 256 |
| `ICON_ATLAS_BUILDINGS` | 32 / 38 / 50 / 80 / 128 / 256 |
| `ICON_ATLAS_NOTIFICATIONS` | 通知栏要 **40 与 100** 两档 |
| 本 mod `ATLAS_RRW_ICONS` | 32 / 40 / 50 / 100 / 256 |
| 本 mod `ATLAS_RRW_RANKS` | 32 / 40 / 50 / 100 |

**(c) 散装贴图（`Texture=`）不按控件 Size 缩放。** 50×50 的贴图放进 35×35 的 Image
会溢出且裁切不居中。要控制尺寸就走图集的 `Icon=`；非要用 `Texture=`，dds 的像素尺寸
必须**就是**控件尺寸（本项目：`RRW_PanelBG.dds` 834×664、`RRW_Track.dds` 120×34）。

**(d) `IconTextureAtlases` 必须排在 `IconDefinitions` 之前**，否则外键失败。

**(e) 通知图标名是引擎硬拼的**：`NOTIFICATION_FOO` → 图标必须叫 `ICON_NOTIFICATION_FOO`，
Lua 里没有任何地方能指定通知图标。三者（类型名 / 图标名 / 文本 tag）必须同名同源。

### 1.4 `EnglishText` 是视图，不是表

```sql
CREATE VIEW EnglishText AS SELECT ... FROM LocalizedText WHERE Language = 'en_US';
CREATE TRIGGER AddEnglishText INSTEAD OF INSERT ON EnglishText ...
```

只有 `INSTEAD OF INSERT`，**没有 `INSTEAD OF UPDATE`**。所以：

- `insert or replace into EnglishText (Tag, Text) values (...)` —— 可以（整行替换）
- `update EnglishText set Text = ...` —— **直接抛 `cannot modify EnglishText because it is a view`**

凡是「在上游原文里插入/追加一句」这类需求，英文侧必须写
`update LocalizedText set ... where Language = 'en_US' and Tag = '...'`。

### 1.5 R / B 锚点的 Offset：正数往里，负数往外

`Anchor="R,*"` 的 Offset **X 为正 = 向左（往父容器里面）**，为负是把控件推到外面去。
`Anchor="*,B"` 的 Offset Y 同理：正数向上。

这与「负数 = 向左」的直觉相反，而且**越界不裁切也不报错**，控件就那么压在边框上
或者飘到面板外面。本项目的面板右上角格言、两张预算卡的数值、滚动条三处
都写成了负数，实机表现是文字顶出金边。

判据（`Base/Assets/UI` 全量统计）：R 锚点的 Offset X 压倒性是 `0` 与小正数
（0 出现 139 次，其后是 5 / 4 / 10 / 3 / 6 …）。真要故意落到框外，
原版的写法是显式加 `AnchorSide="O,..."`，而不是给负偏移。

`Tools/verify.py` 的 `check_anchor_offsets` 守这一条。

### 1.6 读别的 mod 的表，要比它「填那张表」的 LoadOrder 晚

判断能不能在 LoadOrder X 读 HD 的某张表，**不能看表存不存在，要看它填没填**。
HD 的建表全在 `HD_TableDefinations.sql` @ 11000，但数据往往晚得多 ——
`HD_BuildingRegionalYields` / `HD_BuildingRegionalRange` /
`HD_BuildingRegionalYieldTypes` 三张表要到 `HD_Regional_Yields.sql` @ **25000** 才填。

本项目在 20021 抄这三张表，结果两处静默失败叠在一起，Urbs 一条辐射都吃不到：

1. 20021 时源表是空的，`join ... on r.BuildingType = u.SourceBuilding` 一行都匹配不上
   —— 抄了 0 行，不报错、不进日志；
2. 就算匹配上也插不进去 —— `HD_BuildingRegionalYields` 有外键
   `YieldType references HD_BuildingRegionalYieldTypes`，那张类型表同样 25000 才填，
   **外键失败会让整条语句被静默丢弃**。

**这一类错 §2 的离线验证抓不到。** `check_sql` 是把我们的 SQL 灌进「上一次启动
构建出来的快照」里跑的，那份快照里 HD 的表早就填满了，怎么跑都正常。
判定只能靠比对两边的 LoadOrder —— `Tools/verify.py` 的 `check_hd_table_order`
现在自动做这件事（它会去读 HD 的 modinfo 与每个 .sql，算出每张 HD 表最早被
insert/update 的 LoadOrder，再和我们的比）。

顺带一条：**给 HD 的辐射系统用的虚拟建筑，`PrereqDistrict` 不能是 NULL。**
HD 的 `Gameplay/RegionalYields.lua` 第 90 / 93 / 100 / 188 行**不判空**就
`.. data.PrereqDistrict ..`（第 71 行那处反而判了，属于它的疏漏）。
NULL 会让 HD 的辐射刷新抛异常，**连别人的辐射一起死**。

### 1.7 有一整类名字是引擎「按约定硬拼」出来的 —— 也因此可以整批别名

引擎在很多地方不查表、直接用命名约定拼出它要的键，拼不到就静默回落。
已经踩到的四处：

| 场景 | 引擎要的名字 | 拼不到的后果 |
|---|---|---|
| 通知图标 | `ICON_<NotificationType>` | 回落成随便一个原版图标（玩家看到「鼓舞」） |
| 建筑图标 | `ICON_<BuildingType>` | 回落成纪念碑 |
| 项目图标 | `ICON_<ProjectType>`（`ProductionPanel.lua:34` 的 `ICON_PREFIX`） | 同上 |
| 百科页名 | `LOC_PEDIA_<SectionId>_PAGE_<PageId>_TAB_NAME` / `_TITLE`（`CivilopediaSupport.lua:598` 的 `FindPageTextKey`，**优先于 `page.Name`**） | 回落到 `page.Name` |

**反过来用，这是个很省事的工具：既然名字是算出来的，就能整批「别名」。**
本项目拿它解决了两件本来要手工做几十遍的事，一张图没画、一条文案没写：

```sql
-- 图标：把每个建筑图标的图集格子原样复制一份，改个名
-- （UpdateIcons 除了 XML 也吃 .sql，HD 有六个用例）
insert or replace into IconDefinitions (Name, Atlas, "Index")
select 'ICON_BUILDING_RRW_URBS_' || substr(Name, 15), Atlas, "Index"
  from IconDefinitions where Name like 'ICON_BUILDING_%';

-- 文案：派生出「X（来自「罗马」）」，内容用嵌套引用指回源 tag
insert or replace into LocalizedText (Language, Tag, Text)
select Language, 'LOC_RRW_URBS_' || Tag, '{' || Tag || '}（来自「罗马」）'
  from LocalizedText where Tag like 'LOC_BUILDING_%NAME%';
```

两个配套事实：

- **`{LOC_XXX}` 嵌套引用是原版文本系统的能力**（`Base/Assets/Text` 里有
  `{LOC_MINOR_CIV_*_INFLUENCE_ENVOYS}` 等六处用例）。用它写派生文案的好处是
  **源文本被谁改过都自动跟随** —— HD 把祖先厅改名成会议堂，我们一个字不用动。
  它同时是**双模态命名**的解法：HD 把 `SLOT_DIPLOMATIC` 改名成「文化」，
  文案写 `{LOC_SLOT_DIPLOMATIC_NAME}` 就能原版显示「外交」、HD 显示「文化」。
- **gameplay 库、文本库、图标库是三个库，跨库 join 做不到。**
  所以别想「只给那 67 栋生成」—— 按名字做字符串运算给全量生成，
  多出来的那些没有对应对象、永远不会被查到，是无害的数据。


---

## 2. 验证手段（按可信度排序）

### 2.0 先跑 `Tools/verify.py`

```
python Tools/verify.py
```

下面 2.1–2.3 的手段已经打包在里面了：SQL **按 modinfo 的 LoadOrder 顺序**灌进
游戏真库的副本执行、Lua 走 lupa 真解析、XML 良构与游离文本节点、
中英文本 tag 对齐、LOC 引用双向比对、`<Files>` 与磁盘比对、
`Controls.X` 与 XML 的 ID 比对、图集档位、锚点偏移符号、BOM，
以及**我们读 HD 的表时的 LoadOrder 是否晚于 HD 填那张表**（§1.6）。

它自己也踩过几次假阳性/假阴性，都已修掉，改它之前先知道：
- 以注释开头的 SQL 语句曾被整条跳过 —— **检查器全绿而一条都没执行**；
- 注释里提到的 `LOC_*` 被当成引用（「我们有意不用 HD 的 LOC_XXX」这种说明）；
- 字符串拼接前缀（`'LOC_RRW_URBS_' || Tag`）被当成 tag。
  现在的规则：以下划线结尾的一律不是 tag；
- `LOC_PEDIA_*` 不算「定义了没人引用」—— 那一类是引擎按命名约定探的（§1.7），
  代码里永远不会出现字面量。

脚本头部列了每一条检查对应的历史事故。**不要删任何一条**，也不要在它红着的时候提交。
它只能证伪不能证明（§5.5），但它挡住的每一类错都真的发生过。

### 2.1 `DebugGameplay.sqlite` —— 离线查实，最可靠

```
%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Cache\DebugGameplay.sqlite
```

游戏**上次启动时构建出来的完整 Gameplay 数据库**（约 37 MB，含本体 + 全部已启用 mod 的最终合并结果）。

```python
import sqlite3
c = sqlite3.connect("file:" + path + "?mode=ro", uri=True)
c.execute("select count(*) from Types where Type=?", ('MODIFIER_XXX',)).fetchone()
```

**任何「这个 Modifier / Requirement 存在吗、参数叫什么、原版值是多少、我的行进去了吗」，先查这里。**

注意：
- 它是「上次启动启用了哪些 mod」的快照。要验「没有 HD 时是否成立」，得关掉 mod 重启再查。
- **同目录的 `DebugLocalization.sqlite` 与 `DebugConfiguration.sqlite` 是 mod 合并之前的快照**
  （实测 0 条 mod tag），只能当原版基线 + schema 参考。查 mod 文本要去上游源码。
  **推论：任何涉及别的 mod 的文本 tag 的改动，离线验证不到。**
  本项目的虚拟建筑改名就卡在这里 —— 67 栋源建筑里有 5 栋的 Name tag 是
  JNR 改过的 `_NAME_UC_JNR`，那份快照里一条都没有，模式写对没写对只能实机看。
- 配置库 `DebugConfiguration.sqlite` 里 `Players` 表分开存两套能力：
  `CivilizationAbilityName/Description`（UA）与 `LeaderAbilityName/Description`（LA）。
  **写错列会覆盖掉领袖能力文本**（本项目踩过）。而且重做若沿用原 TraitType，
  这两列本来就指向 trait 的 LOC tag，**根本不需要改**。

### 2.1b 游戏安装目录 —— 「什么是原版」的唯一判据

```
<Steam 库>\steamapps\common\Sid Meier's Civilization VI\
    Base\Assets\Gameplay\Data\   原版数据（XML / SQL）
    Base\Assets\UI\               原版 UI 脚本（CitySupport.lua、ProductionPanel.lua ……）
    DLC\<包名>\Data\              官方 DLC 数据（风云变幻在 DLC\Expansion2）
<Steam 库>\steamapps\workshop\content\289070\   创意工坊订阅的 mod
```

`DebugGameplay.sqlite` 是**全部已启用 mod 合并后**的结果，里面分不清哪行是原版、哪行是 mod。
要回答「这是不是原版」，只能看安装目录的数据文件。`Tools/verify.py` 的 `GAME` 常量指向这里，
`_vanilla_ids()` 扫一遍 `Base/Assets/Gameplay` 与 `DLC` 下的 `.xml` / `.sql`，出现过的标识符才算原版。

### 2.2 真 Lua 解析器

本机装了 `lupa`。**不要只数括号和 `end`**：

```python
import lupa
L = lupa.LuaRuntime()
probe = L.eval('function(src,name) local f,e = load(src,name); '
               'if f then return true,"" else return false,tostring(e) end end')
```

### 2.3 静态扫描脚本（本项目常备）

- SQL 逐语句切分（**引号感知**，因为文本里含分号）+ 带桩表的空库 `executescript`
- `insert ... values` 的每行值个数与列数一致
- XML / modinfo 用 `xml.dom.minidom` 校验良构
- modinfo 的 `<Files>` 与磁盘文件双向比对
- Lua 引用的每个 `Controls.X` / instance 成员在配对 `.xml` 里存在
- 代码引用的每个 `LOC_*` tag 在 `Texts/` 里有定义（反向也查：定义了没人用的）

### 2.4 实机日志

`%LOCALAPPDATA%\Firaxis Games\Sid Meier's Civilization VI\Logs\`
- `Database.log` —— 搜 `syntax error` / `Failed Validation` / `no such table` / `Invalid Reference`。
  `UNIQUE constraint failed: LocalizedText` 是本机既有噪音，基线见 `Mods/debug/`。
- `Lua.log` —— 搜你的前缀与 `Runtime Error`。**每行的 context 前缀就是 §1.1 的判据。**
- `Modding.log` —— 查哪些 mod 真的启用了、GUID 是多少。

### 2.5 产出 tooltip 是分行取整的

验证小数产出时**必须看总和，不能只看一行**。

实例：每人口 +0.3 食物，玩家看到「来自全体人民 +0.5」以为数值被吃掉了；
实际同一张 tooltip 里「人口消耗」从 -6.0 变成了 -5.9，两行合计正好 0.6 = 2 人口 × 0.3。
**数值一直是全额生效的，是显示分行取整造成的错觉。** 本项目为此空跑了一轮实验。

---

## 3. 本项目的架构约定

### 3.1 独立 mod + HD 适配

对标 `Mods/xhh-civ-bavaria`。声明式双模态，**没有任何运行时的「HD 装了吗」判断**：

```xml
<Criteria id="Expansion2"><RuleSetInUse>RULESET_EXPANSION_2</RuleSetInUse></Criteria>
<Criteria id="HD_Adapt"><ModInUse>521b8777-0977-4859-a5ee-3e411a732e5c</ModInUse></Criteria>
```

**纪律：不引用任何 HD 定义的符号，除非该引用位于 `criteria="HD_Adapt"` 的文件里。**
违反会在没装 HD 的环境里静默丢行。

LoadOrder 的硬约束见 `rome-rework-localization-plan.md` §4.3。两条最要命的：
- `HD_Adapt_Early.sql` @ 12500 —— 必须在 HD 的 tier(16001) / 辐射(25000) / `HD_Last`(30000) 扫描**之前**
  把我们的虚拟建筑注册进 `HD_DUMMY_BUILDINGS`，否则 HD 会把它们当真建筑处理
- `Urbs_Dummies.sql` @ 20020 —— 生成式 SQL 必须在所有 mod 往 `MutuallyExclusiveBuildings` 插完行之后

### 3.2 命名

SQL id / property / GameEvents / LuaEvents 一律 `RRW_` 前缀（不要用 `HD_ROME_`，那是 Horse 占了的）。
文本 tag **严格照抄 spec §12**，不加前缀。临时表加 `_Tmp_Rome` 后缀。

### 3.3 状态载体：虚拟建筑

城市等级用 `InternalOnly = 1` 的虚拟建筑承载，修饰符挂 `BuildingModifiers`（天然单城作用域），
存档天然持久。继承制 = 晋升时不撤低级建筑。**城市易主给非罗马时必须把全部虚拟建筑摘掉。**

### 3.4 UI → Gameplay 的唯一通道

```lua
-- UI 侧
UI.RequestPlayerOperation(Game.GetLocalPlayer(), PlayerOperations.EXECUTE_SCRIPT,
    { CityId = city:GetID(), OnStart = 'RRW_PromoteCity' })
-- Gameplay 侧
GameEvents.RRW_PromoteCity.Add(function(playerId, param) ... end)
```

`GameEvents.<任意名>` 不需要任何声明。**UI context 改不了游戏状态**，一切写操作走这条路。

### 3.5 UI 刷新：dirty + flush，不要轮询

`UI.RequestPlayerOperation` 是**异步**的。在点击那一帧置脏标志是错的 —— 点击本身引发的
一批无关 gamecore 事件的 `GameCoreEventPublishComplete` 会抢先到达，按旧状态重画一次
就把标志吃掉，等操作真正落地已经没人再画（本项目踩过，表现为「关掉重开才看得到」）。

正确做法：由**真正的状态变更事件**置脏（本项目用 `Events.BuildingAddedToMap`，
因为晋升的本质就是授予虚拟建筑），交给 `Events.GameCoreEventPublishComplete` 统一 flush。
这是原版 `CivicsChooser` / `CityBannerManager` 的写法，一批事件只重画一次。

### 3.6 性能红线

**开销来自被求值的 Modifier 行数，与数值大小无关。** 反面教材是政策卡「超级大国」挂了 120+ 条。

百分比产出不要逐城挂载。需要「按数量变化的百分比」时用**二进制折叠**：
Lua 把整数按位写进地块属性，SQL 侧按位挂 8 条修饰符（Amount = 1/2/4/8/16/32/64/128）覆盖 0–255%（0.3.0 前是 7 条、0–127%）。
实现见 `Gameplay/RRW_GP_Utils.lua` 的 `RRW.BinaryCompress`，配 `REQUIREMENT_PLOT_PROPERTY_MATCHES`。
开头的「数值未变则早退」不能绕过，那是每回合重算几乎零成本的唯一原因。

---

### 3.7 UI 的几条硬事实（都是实机换来的）

- **模态窗要压住别的面板，用 `UIManager:QueuePopup(ContextPtr, PopupPriority.High)`，
  关闭时 `DequeuePopup`。** 别靠 `<AddUserInterfaces>` 的注册顺序 —— 两个都只
  `SetHide(false)` 的 context 谁在上面不可控。原版与 DLC 共 88 处 QueuePopup 用例，
  优先级有 Current / Low / Medium / MediumHigh / High / Utmost。
- **同级控件按书写顺序自下往上叠。** 要在按钮里垫一层压暗的 `Box`，
  它必须是**第一个**子控件，写在后面会把图标和文字盖掉。
- **`Container` 没有 `RegisterCallback`。** 要让一块区域可点，
  在里面套一个铺满的透明 `Button`（把 `Container` 换成 `GridButton` 会牵动子控件布局）。
- **`WindowFrameHUD` 只是个半透明边框，底下直接是游戏世界。** 压在上面的文字
  会和花花绿绿的地图糊在一起，需要自己垫一层深色底。
- 需要「这里能点」的视觉提示时，**复用本面板已有的那个语义色**
  （本项目：轨道上「可晋升」的蓝）。玩家在一个界面里只该学一次颜色的含义。

## 4. 数据层的零碎事实（查过的，可直接用）

| 结论 | 出处 |
|---|---|
| 判定「玩家是某文明」用 `REQUIREMENT_PLAYER_TYPE_MATCHES` + 参数 `CivilizationType`。**`REQUIREMENT_PLAYER_HAS_CIVILIZATION_TYPE_MATCHES` 不存在** | 实库 |
| `+1 区域位` = `MODIFIER_SINGLE_CITY_EXTRA_DISTRICT`（玩家级是 `MODIFIER_PLAYER_CITIES_EXTRA_DISTRICT`） | HD 马格努斯右一 |
| 百分比产出 = `MODIFIER_SINGLE_CITY_ADJUST_CITY_YIELD_MODIFIER`，**参数名是 `Amount` 不是 `Percent`** | 实库 |
| 伟人点百分比 = `MODIFIER_CITY_INCREASE_GREAT_PERSON_POINT_BONUS`。**不要用 `MODIFIER_SINGLE_CITY_ADJUST_GREAT_PERSON_POINT`**，那个是给某一类伟人加定额点数 | 实库 |
| 每人口产出的小数（0.3）**引擎支持**，原版 `LIBRARY_POP_SCIENCE_MODIFIER` 就是 0.3；`ModifierArguments.Value` 是 TEXT 列 | 实库 |
| 政体层级：`Governments.Tier` 是文本 `'Tier1'..'Tier4'`（酋邦为 NULL），`GovernmentTiers(TierType, Sorting)` 给 1..4。十三个政体与 spec §3.1 的表逐行一致 | 实库 |
| `MutuallyExclusiveBuildings` 是**原版表**（现有 270 行，成对双向登记），HD / JNR 会往里加行。Urbs 的「互斥组」就是它 | 实库 |
| 原版**没有** building tier 概念。`HD_BuildingTiers` 是 HD 的；要独立实现就照它的算法用 `BuildingPrereqs` 递归推 | HD `HD_BuildingTiers.sql` |
| 用任何非原版 `MODIFIER_*` 之前，先在自己的 SQL 里注册 `Types(KIND_MODIFIER)` + `DynamicModifiers`，否则外键失败、整段静默丢弃 | 通则 |
| `Projects` 表**没有 `RequirementSetId` 列**，门槛只能靠 `PrereqTech/PrereqCivic/PrereqDistrict/RequiredBuilding/UnlocksFromEffect/MaxPlayerInstances` | 实库 |
| 生产栏是两段式：`CanProduce(hash, true)` 排除测试决定**进不进列表**，`CanProduce(hash, false, true)` 决定**灰不灰显**并给出失败原因 | `ProductionPanel.lua:2214` |
| **Project 用 `RequiredBuilding` 表达门槛时，是「可见但灰显 + 红字」，不是「不进列表」** ——实机确认。读 `ProductionPanel.lua:2208` 会以为 Project 门槛一律落在排除测试那一侧，那个结论对 `RequiredBuilding` 不成立。顺带：**那行红字的内容就是 `RequiredBuilding` 指向的那栋建筑的 `Name`**，所以让旗标虚拟建筑的 Name 指向一句「要求是什么」的文案，红字就自己对了 | 实机 |
| `Events.CityProjectCompleted(playerId, cityId, projectId)` **是真事件**，gameplay 与 UI 两个 context 都有（HD 的 gameplay 脚本挂了 5 处）。只 grep `Base/Assets` 会漏 —— 原版那一处在 `DLC/Expansion2/UI/Loaders/` 下 | HD 源码 + 实查 |
| `ProjectCompletionModifiers(ProjectType, ModifierId)` 是**原版表**（309 行），项目完成时挂修饰符。玩家作用域集合在这里能解析（`PROJECT_LAUNCH_MOON_LANDING` 用 `COLLECTION_PLAYER_CITIES`）。「完成时给点什么」优先走它，不要写 Lua | 实库 |
| `Projects` 没有 `RequirementSetId`。想表达「会变回 false」的复合门槛（政体是某个、某奇观还没被造），`UnlocksFromEffect` + `MODIFIER_PLAYER_ALLOW_PROJECT` 也不行 —— `AttachModifierByID` **没有反向操作**。可用的办法是 `RequiredBuilding` 指向一栋 Lua 幂等增删的旗标虚拟建筑（原版 7 行 `PROJECT_GRANT_RESOURCE_*` 就在用 `RequiredBuilding`） | 实库 |
| 325 个 `KIND_REQUIREMENT` 里**没有**：玩家级「政体等于某个具体政体」（只有比两个玩家的 `PLAYER_HAS_SAME_GOVERNMENT`）、玩家级「曾占领原始首都」（只有城市级 `CITY_IS_ORIGINAL_CAPITAL`）、「某奇观已被任何文明建成」（只有 `PLAYER_BUILT_WONDER` 看自己）。也**没有** `REQUIREMENT_PLAYER_PROPERTY_MATCHES` 可以让 Lua 当中介 | 实库 |
| `MODIFIER_PLAYER_ADJUST_GOVERNOR_POINTS` 的参数名是 **`Delta`** 不是 `Amount`；「全军升一级」是 `MODIFIER_PLAYER_UNITS_ADJUST_GRANT_EXPERIENCE` + `Amount = '-1'`（负一是引擎约定，不是笔误） | 实库 |
| HD 的 `HD_BuildingRegional*` 三张表 11000 建、**25000 才填**。「表存在」不等于「有数据」，读之前先确认对方填数据的 LoadOrder（见 §1.6） | 实库 + HD 源码 |
| 百科页的标签名与页头取 `FindPageTextKey`，取不到才回落到 `page.Name`；而**项目页的 `page.Name` 是 `ShortName` 不是 `Name`**。中文 SHORT_NAME 与 NAME 不同串时，百科里显示的就是 SHORT_NAME（原版每个项目两者同串，所以这个坑只有自己造项目时才踩得到） | `CivilopediaSupport.lua:300/598`、实库 |
| 生产栏里**右键**一个项目走 `LuaEvents.OpenCivilopedia(Type)` -> `CivilopediaSearch` 的 **PageId 精确匹配**分支。所以「右键能开到页、列表里却找不到」= 页在、名字不对 | `ProductionPanel.lua:2253`、`CivilopediaSupport.lua:873` |
| HD 判断「玩家有没有某个着力点」走 `PlayerHasCommemoration`：**先读 property `HD_COMMEMORATION_HAS_<Index>`**，再回落到 `Game.GetEras():GetPlayerActiveCommemorations`。**从时代系统之外授予着力点必须两件都做** —— 只挂 `CommemorationModifiers` 的话，HD 里大量用 Lua 实现的着力点效果一条都不触发 | HD `UI/Additions/HD_Utils.lua:87`、`CivilizationTraits.lua:202` |
| HD 把 `SLOT_DIPLOMATIC` 改名成「文化 / Cultural」（`Texts/HD_Text_Policies.sql:12/519`）。Civ6 一共五种槽（经济/军事/外交/伟人/万能），**没有独立的「文化」槽**。这类「HD 改过名」的东西在文案里要用 `{LOC_...}` 嵌套引用，别写死 | HD 源码 + 实库 |
| `Game.GetEras():ChangePlayerEraScore(playerId, n)` 在 **gameplay 侧可用**；但 **HD 环境下时代得分基本没有价值**（HD 把「普通时代给时代得分」那批分支都改掉了），别拿它当奖励 | HD `HD_Common.lua:176` + 设计方实机 |
| 引擎把「这栋建筑不能建」分成两类，分界线可以从失败提示串反推：**有提示串 = 灰显 + 红字**（缺前置建筑 / 缺区域 / 区域被污染占领劫掠 / 无合适位置 / 城墙待修，共 11 条 `LOC_BUILDING_CONSTRUCT_*`）；**没提示串 = 直接隐藏**（`TraitType` 不符、`Capital` 不符、互斥冲突、科技市政未解锁、已建造）。对应 `ProductionPanel.lua:2026` 的两次 `CanProduce`：带 `bExclusionTest` 的那次是可见性闸门，另一次只决定灰不灰。**要让一栋建筑在别的城市彻底看不见，门控必须落在隐藏类里** | 实查 `Base/Assets` + 实机 |
| `Buildings.Capital = 1` 对**非市中心建筑同样成立**：非首都城市的生产列表里直接隐藏，不灰显。全库只有宫殿用过这一列，原版与全部 DLC 零先例，但实机验过可用 | 实机（罗马首都 vs 奥斯蒂亚） |
| **别拿 `Buildings.TraitType` 当「只有某文明能建」的隐形门控。** 挂上之后这栋建筑会进「文明 - 特征与能力」面板被当成 UB 列出来，而且会**把该 trait 自己的 UA 描述条目挤掉**。想给某文明加隐形建筑，只能走 `InternalOnly = 1` + Lua 授予 | 实机翻车 |
| `InternalOnly = 0` 的建筑一定会出现在**科技树/市政树的解锁图标**里（按 `PrereqTech` / `PrereqCivic` 画）。不想污染解锁流程就只能用虚拟建筑 | 实机翻车 |
| `MutuallyExclusiveBuildings` 登记的**反向行会泄漏到对方的 tooltip**（"不能与 X 建在相同区域"），而且在**其他城市**也看得见。给隐藏建筑登记互斥时要想到这一点 | 实机翻车 |
| `InternalOnly = 1` 的建筑带 `Building_YieldChanges` **全库只有 1 个先例**（`BUILDING_ELECTRONICS_FACTORY`，HD 停用原版建筑后留下的残行，没有玩家真拥有它），所以先例不作数，虚拟建筑到底吃不吃本体产出只能实机验 | 实库 |
| **「在 HD 源码里字面 grep 不到定义」不等于「是原版」。** HD 大量用字符串拼接生成 ID（`'DISTRICT_IS_' || DistrictType || '_REQUIREMENTS'`、`'BUILDING_MARACANA_DUMMY_' || DistrictType` ……），字面 grep 永远找不到定义。本项目因此把 11 个 HD 符号当成原版直接引用（7 个 `DISTRICT_IS_DISTRICT_<X>_REQUIREMENTS`、`PLAYER_HAS_CIVIC_GUILDS_REQUIREMENTS` 等），**没装 HD 时都会专家产出、相邻加成、公会返金档全部失效**；还把 HD 的湿婆 / 马拉卡纳 dummy 记成了「Firaxis 模板」。**判断是不是原版，一律查游戏安装目录的数据文件**（见 §2.1b），`Tools/verify.py` 的 `check_vanilla_deps` 已固化这一条 | 实查安装目录（0.2.15）|
| **Modifiers 的外键是 DEFERRED 的，而且 `ModifierType` 根本没有外键。** `Modifiers.OwnerRequirementSetId / SubjectRequirementSetId -> RequirementSets` 只在提交时检查，逐条 `execute` 不会报错；`ModifierType` 引用一个没定义的类型，行照样插得进去，**运行时静默不生效**。干跑时要显式 `pragma foreign_key_check(Modifiers)`，并 `left join DynamicModifiers` 查未定义类型 | 实查 schema（0.2.15）|
| **虚拟建筑的图标名同样是引擎硬拼的**：城市总览「建筑」页用 `"ICON_"..BuildingType`，没定义就回落成默认建筑图标（实机显示纪念碑）。HD 的约定是**借用所属区域的图标**：`ICON_BUILDING_<dummy>` 指向原版 `ICON_ATLAS_DISTRICTS` 里该区域的格子，连带 `_FOW` 变体 | 实机翻车（0.2.17）+ HD `DL_Icons_Buildings.xml` |
| **城市总览「建筑」页没有任何过滤**：`CitySupport.lua` 对每个区域调 `GetBuildingsAtLocation(区域格)`，`CityPanelOverview.lua` 的 `ViewPanelBreakdown` 原样渲染（原版与 HD 替换版都如此）。绑定区域的 dummy（专家产出类）**必然会显示**。HD 城市政策子模组只隐藏**市中心**的 `InternalOnly` 建筑。HD 对同类 dummy 的约定是**不藏、起一个一看就懂的名字**：`[COLOR:Res<产出>LabelCS]专家产出已提升[ENDCOLOR]`，说明写来源与数值；再加 `CivilopediaPageExcludes` 挡百科。要真藏只能 `ReplaceUIScript` 串进 CityPanelOverview 的替换链 | 实查 `Base/Assets/UI` + HD 源码（0.2.15）|
| **「N 份对应产出」是 HD 的术语，1 份 ≠ 数值 1。** 定义在 HD 的 `DistrictCorrespondingYieldType_HD`（`UpdateDataBase/HD_CorrespondingYields.sql`，LoadOrder 16001；百科「区域对应产出」一章逐条列出）：商业中心 / 港口 / 娱乐中心 / 运河 / 航空港 **3 金币**，其余多为 1。英文术语是 **corresponding yield**。HD 自己写「N 份对应产出」的效果（公交站、警署）全都是 `select ... from DistrictCorrespondingYieldType_HD` 生成的 —— **照做，别硬编码**。别拿马拉卡纳当口径：它的 dummy 是原版的，HD 没改数值 | 实机翻车（0.2.12 都会专家产出）|
| 删改 `.modinfo` 时注意**别把 `<File>` 粘进错误的 action**。0.2.9 删 T6 时把 `BuildingTiers.sql` / `HD_Adapt_Tiers.sql` 两行粘进了 20010 的 HD action（缩进都是歪的），结果装 HD 时两个文件各跑两遍、其中一遍比设计时间点早；靠幂等才没出事。**校验：每个 `Database/` 文件应只属于一个 action**（`Tools/package.py` 只查清单与存在性，查不到这个） | 自己的错 |
| **不是每个效果都能在本体上带条件 —— 写条件之前，先查原版同效果、同一列有没有先例；没有就把条件挂到前面一层 `EFFECT_ATTACH_MODIFIER` 上，本体不带条件。** 本项目已踩两次，表现还相反：`EFFECT_DISTRICT_ADJACENCY` 是**条件被无视、开局就生效**（0.2.12）；`EFFECT_GRANT_CITY_YIELD_PERCENT_BUILDING_CREATED_COST`（建筑建成返还）是**带了条件就干脆不生效**（0.2.14）。两者的原版/唯一带条件用例都是「外层 attach 带条件、内层本体无条件」（比萨斜塔；大城府城邦宗主奖励 `PLAYER_IS_SUZERAIN`）。已固化为 `Tools/verify.py` 的 `check_modifier_gates`：对每条自带条件的 RRW_ 修饰符按（EffectType, 列）找**原版安装目录数据文件里出现过的**同列先例，找不到且不在「已实机确认」白名单里就 FAIL。以下是第一次踩坑时的原始记录 —— **`EFFECT_DISTRICT_ADJACENCY` 不理会挂在它自己身上的 `OwnerRequirementSetId`。** 0.2.11 把「解锁行政部门」直接挂在 `MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY` 的 Owner 列上，实机**开局就生效**。需求集本身没问题（与 HD 马格努斯用的逐字段相同）。要让相邻加成「某条件满足后才开启」，**门槛必须挂在前面一层 `EFFECT_ATTACH_MODIFIER` 上**（`MODIFIER_SINGLE_CITY_ATTACH_MODIFIER` + Owner 条件），本体不带任何条件。全库唯一带条件的非我方用例比萨斜塔也是「前面一层 attach」。**推论：一个效果「照着模板写了条件却不拦」时，先怀疑效果不理会条件，不要先怀疑条件写错** | 实机翻车（0.2.11 都会相邻加成）|
| **「分别在 A 和 B 后翻倍」用加法拆分时，必须把交叉项单独拆出来。** Civ6 里没有乘法叠加，只能挂多份加数。两个独立条件的正确拆法是**四份各 25**（无条件 / A / B / A且B），不是 25+25+50 —— 后者默认了「A 先达成」，B 先达成时会算出 75% 这种表里根本不存在的值。n 个独立条件要 2^n − 1 份。**校验方式：从库里读每份的门槛，对条件的每种组合算合计，比对真值表**，而不是照着源码复述一遍假设 | 实现翻车（0.2.11 特许市返金）|
| **`Cache/Debug*.sqlite` 里已经有本 mod 上一次开游戏写进去的行。** 干跑时它是基线的一部分，所以「某某行已经删掉了」这种断言**不能拿快照判**（旧行还在，会假失败/假通过），只能去源文件里 grep。快照能判的是「跑完我们的 SQL 之后长什么样」，不是「我们的 SQL 写了什么」 | 自己的错 |
| 「玩家解锁了某市政」用原版现成的 `PLAYER_HAS_<CIVIC>_REQUIREMENTS` 集合（`REQUIREMENT_PLAYER_HAS_CIVIC`，实库 187 处），**不用自己造**。它可以挂在城市对象上：`MODIFIER_SINGLE_CITY_*` 的 `SubjectRequirementSetId`（`MEKEWAP_HOUSING_WITHCIVILSERVICE`）或 `OwnerRequirementSetId`（HD 马格努斯「横向一体化」`HD_GOVERNOR_MANAGER_LEFT_3_*_LATE`，owner = 城市、挂 `PLAYER_HAS_CIVIC_CIVIL_SERVICE_REQUIREMENTS`）都有先例。**但前提是那个效果本身理会条件** —— `EFFECT_DISTRICT_ADJACENCY` 就不理会，见下一条。引用前先确认那个集合是原版的而不是 HD/JNR 加的 —— 我们 `criteria = Expansion2` 的文件引用 HD 符号会在纯风云变幻环境下静默丢行 | 实库 |
| **单位能力的 Lua API 是 `GetAbilityCount` / `ChangeAbilityCount(类型, ±n)` / `HasAbility`，没有 `AddAbilityCount` / `RemoveAbilityCount`。** 调不存在的方法只在那个分支真正执行时才出错，而且 Lua.log 里未必有报错。自治市的后勤补给移动力因此从来没生效过。**引擎没有 API 文档，新用一个方法名之前，先在原版 / DLC / 已装 mod 的 Lua 里找到用例。** `Tools/verify.py` 的 `check_lua_methods` 会逐个核对 | 实机翻车（0.2.22）|
| **`REQUIREMENT_CITY_HAS_DISTRICT` 把专属区域与它替代的基础区域视为同一种。** 对 `DISTRICT_SEOWON` / `DISTRICT_OBSERVATORY` 的「本城拥有该区域」判定，在只有学院的罗马身上也成立。所以按 `District_TradeRouteYields` 逐行生成「每个区域一条」的修饰符时，专属区域的行会和基础区域的行一起生效，同一个学院给三次。**按区域类型逐行生成修饰符时，先用 `DistrictReplaces` 去掉专属区域**（它的基础区域有同一产出时）。证据：实测 3 瓶 = 快照里学院类恰好 3 行 | 实机翻车（0.2.21，推断，待修复后实机复核）|
| **嵌套引用 `{LOC_X}` 解析不到时，整串显示为空。** 前端（选择领袖界面）与游戏内加载的文本**不是同一批**：HD 的 `HD_Text_Civ_Tech_Descriptions.sql`（市政改名 `LOC_CIVIC_*_HD_NAME` 所在）只在游戏内加载，不在 HD 的 `<FrontEndActions>` 里。我们的 `Text_HD.sql` 前端也跑，把 UA 里的市政名换成了那个 HD tag，结果选择领袖界面的 UA 一片空白，游戏内却一切正常。**凡是会在前端显示的文案，引用别的 mod 的 tag 前先确认那个 tag 在前端也加载**；不确定就 `insert or ignore` 一份逐字相同的兜底（游戏内对方先加载，兜底是空操作）。`Tools/verify.py` 的 `check_frontend_text` 模拟前端加载逐个展开 | 实机翻车（0.2.16）|
| **HD 改显示名的手法是「换 `Name` 列指向的 tag」，不是覆盖原 tag。** 例：`update Civics set Name = 'LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME'`（`HD_Tags_Texts.sql:56`），原版的 `LOC_CIVIC_DEFENSIVE_TACTICS_NAME` 一个字没动。所以**在文案里嵌套引用原版 `_NAME` tag 并不能自动跟随 HD 的改名**——它会老老实实显示旧名字。要跟随就得在 HD 态的文本文件里把占位符 `replace` 成 HD 的 tag（限定 `where Tag like` 本 mod 自有前缀，别扫全表；替换后源串消失，天然幂等）。同理：引用任何被 HD 改过名的东西之前，先 grep 一遍 HD 是改 tag 还是改指针 | 实机翻车 + `Texts/Text_HD.sql` 末段 |
| **专家产出改不了。** 全库没有任何 Effect 能调整专家产出，它只活在 `District_CitizenYieldChanges`（按区域类型，全局）与 `Building_CitizenYieldChanges`（按建筑）两张表里。要给某城的专家加产出，抄**湿婆神庙**（`MEENAKSHI_DISTRICT_*_EXPERT`，单城；马拉卡纳是它的玩家作用域版本）：每个专业化区域一栋**绑定该区域**的 0 成本建筑携带 `Building_CitizenYieldChanges`，**经 `MODIFIER_CITY_DISTRICTS_ATTACH_MODIFIER` 逐区域 attach**，内层 `MODIFIER_SINGLE_CITY_GRANT_BUILDING_IN_CITY_IGNORE` 的 **`OwnerRequirementSetId`** 放 `DISTRICT_IS_DISTRICT_<X>_REQUIREMENTS` 做区域类型筛选。**中间那层 attach 不能省，区域类型判定也不能省**（绑定只决定产出作用于谁，不做筛选） | `MEENAKSHI_*` / `MARACANA_*` + 实机翻车 |
| **没有需求集的修饰符只在附加的那一刻求值一次，之后永不重试。** `GRANT_BUILDING_IN_CITY` 要把建筑放进它 `PrereqDistrict` 指定的区域，那个区域**当时就得存在**。所以「城市一获得 X 就送一栋绑定某区域的建筑」这种写法，在区域还没建的城市里会**静默落空且永不补发**。带 `SubjectRequirementSetId` 的那些反而会被反复求值、后来补上 —— 于是出现「基础的那份没生效、带条件的那份生效了」这种反直觉症状。**凡是依赖「某个东西以后才会出现」的授予，一律走 attach 到对应集合**，让新成员自己触发一次 | 实机翻车（0.2.9 专家产出）|
| **城市级需求可以作用在「区域」主体上**，引擎会从区域反查它所属的城市。`DISTRICT_IS_HOLY_SITE_PRASAT_10_POP` 就是一个 `TEST_ALL`，里面同时放了 `REQUIREMENT_DISTRICT_TYPE_MATCHES`、`REQUIREMENT_CITY_HAS_X_POPULATION` 与 `REQUIREMENT_CITY_HAS_BUILDING`，而它挂在 `COLLECTION_PLAYER_DISTRICTS` 上 | `PRASAT_TOURISM_10_POPULATION` |
| 查一条修饰符的条件**必须两列都看**：`SubjectRequirementSetId` 与 `OwnerRequirementSetId`。只看 Subject 会得出「这条没有任何条件」的错误结论 —— 本项目已经因此栽过两次（海港的「全国 +50%」、专家 dummy 的区域筛选） | 自己的错 |
| 让一栋建筑**不进生产列表**的是 **`MustPurchase = 1`**，不是 `InternalOnly`（`ProductionPanel.lua:2037` 的过滤条件是 `not row.MustPurchase`）。常用的 dummy 写法（**HD 的**湿婆神庙 / 马拉卡纳，`DL_Wonders.sql`；不是原版，此前误记为 Firaxis 模板）是 `Cost = 0` + `PrereqDistrict` + `MustPurchase = 1` + 一条永远拿不到的前置建筑（把购买路径也堵死） | 同上 |
| `Projects.PrereqCivic` / `PrereqTech` 一填，项目就会出现在**科技/市政树的解锁图标行**里（`TechAndCivicUnlockables.lua` 的 `GetUnlockableItems` 遍历 `GameInfo.Projects()`，唯一的过滤 `CanEverUnlock` 只看 `TraitType`，而 `Projects` 表没有这一列）。图标多了会溢出。门槛靠 `RequiredBuilding` + Lua 就够，别为了「双保险」填它 | 实机翻车 |
| **相邻加成的产出类型 ≠ 专家产出类型。** 港口的专家给食物，相邻加成给金币。原版连 `LOC_DISTRICT_DISTRICT_1_FOOD` 这档提示串都没有，正好印证食物不该出现在相邻加成里 | 实库 |
| 「本城专业化区域每个相邻区域 +N」用 `MODIFIER_SINGLE_CITY_DISTRICT_ADJACENCY`（除我们外只有城市学校〔JNR〕与比萨斜塔两个用户，**都不是原版**；原版常用的是玩家作用域版 `MODIFIER_PLAYER_CITIES_DISTRICT_ADJACENCY`，印度尼西亚 `TRAIT_ADJACENT_DISTRICTS_*` 等 17 处），**必须逐个区域各写一条**；「相邻加成 +N%」是另一个类型 `MODIFIER_CITY_DISTRICTS_ADJUST_YIELD_MODIFIER`（总督港务长同款）。名字最像的 `ADJUST_YIELD_BASED_ON_ADJACENCY_BONUS` 都不是——它是把相邻加成**镜像成另一种产出**（劳动伦理），43 处用例全都只有 `YieldTypeToGrant` / `YieldTypeToMirror` 两个参数，没有 Amount | 实库 |
| **没有「城市宜居度达到 N」这种需求类型**（只有 `REQUIREMENT_PLAYER_HAPPINESS_LEAD`，那是比玩家之间的）。而 `GetAmenities()` 在原版全部 gameplay 脚本里零出现、只在 `UI/CitySupport.lua` 里有——和 `city:IsCapital()` 一样的气味。要用宜居度当条件只能走 UI→gameplay 桥 | 实库 + `Base/Assets` |
| `Cache/Debug*.sqlite` 不只会「少装了 mod」，还会**整个退化成纯基础版**——上次启动没进到完整的 Expansion2 对局（在主菜单就退了）时，`Buildings` 只剩 80 行、连 `DISTRICT_DAM` 都没有。拿它跑 `criteria = Expansion2` 的 SQL 会喷一屏假外键错。`Tools/verify.py` 的 `_snapshot_is_usable` 会认出来并整体降级为告警 | 实机翻车 |
| player/city property **可以存字符串**（HD `Gameplay/Misc.lua:743` 存 ResourceType）。跨语言的状态建议存 LOC tag 而不是译好的文本，免得玩家换语言后固化 | HD 源码 |
| 所有 `.sql`/`.xml`/`.lua` **必须无 BOM UTF-8**，只有 `.modinfo` 带 BOM | 本仓库 `debug/` 的 P0 记录 |
| `MutuallyExclusiveBuildings` **不对称**：270 行里有 12 行没有反向登记。当组用必须先补对称再求连通分量 | 实库 |
| **同一个 ModifierId 挂到多栋建筑上是常规写法**（实库 70 个这么用，最多的挂了 19 栋）。所以「把 A 的特效复制给 B」只要往 `BuildingModifiers` 加一行，**不需要深拷贝 Modifiers/ModifierArguments/RequirementSet 那棵树** | 实库 |
| `Modifiers.RunOnce = 1` 就是「一次性奖励」的准确判据。任何**幂等重建**式的授予都必须排掉它，否则每次重建重新触发一次（送单位、送头衔会被无限刷） | 实库 + spec §5.2 |
| 引擎**没有** `Events.BuildingRemovedFromMap`。只有 `Events.BuildingAddedToMap(x, y, buildingId, playerId, misc2, misc3)` 与 `Events.BuildingChanged`（原版全是 UI 侧无参用法，签名不可靠）。建筑被移除只能靠回合边界兜底 | 实查 `Base/Assets` |
| `player:GetTechs():HasTech(idx)` 与 `player:GetCulture():HasCivic(idx)` 在 **gameplay 侧可用**（HD `Gameplay/HD_Common.lua:914` 同款）。别和 UI 专有的 `GetCulture():GetCurrentGovernment()` 搞混 | HD 源码 |
| Civ6 给 SQLite 注册了自己的 `Make_Hash`，库里的触发器要用。**离线拿 python 的 sqlite3 跑 mod 的 SQL 必须先补这个 UDF**，否则每条 `insert into Types` 都报 no such function，后面外键雪崩一屏假错 | `Tools/verify.py` |

---

## 5. 工作方式

1. **先查再写。** §2.1 的离线库能回答绝大多数「这个东西存在吗」。查一次三十秒，猜错一次一轮实机。
2. **不要自己发明数值。** spec 里有的照抄，没有的标 TODO 并在报告里列出来。
   数值是设计决策，实现方不改 —— 哪怕你认为引擎让它失真了，也先拿证据回报。
3. **报告要诚实。** 哪些没做完、哪些只做到近似、哪些没验证过，逐条写出来。
   本项目多次靠 subagent 主动标注的「这条我没实机验证」定位了后续问题。
4. **并行时严格划分文件所有权。** 多个 agent 同改一个文件必冲突。共享契约（函数签名、事件名）
   由汇总方先定死再分发。
5. **静态检查全过 ≠ 能用。** 本项目两轮「12 SQL / 8 Lua / 6 XML 全部通过」之后，
   实机一开全是死的。静态检查只能证伪，不能证明。
6. **同一份文本不要在两个地方各写一遍。**
   设计文档里抄一份中英对照、代码里再写一份，结果必然是「改代码的人不记得改文档」。
   0.2.9 实机时发现 spec §12、UA 描述、四级描述、项目名**四处各自停在不同版本**上。
   现在 `Texts/Texts.sql` 是唯一来源，spec §12 降级成「仅供理解意图」。
   代码内部同理：会被改的词（项目名、市政名）写 `{LOC_XXX}` 嵌套引用而不是字面量，
   改名自动跟随（§1.7）。

7. **改文件的脚本：先把所有替换算完，最后再开文件写。**
   `io.open(path, 'w')` 是**先截断、再校验参数**的 —— 写的那一步抛异常（哪怕只是
   `newline` 参数写错），文件已经是 0 字节了。本项目这么清空过 `AGENT_PLAYBOOK.md`
   一次，靠 `git status` 看出来才救回来。**所以改动前工作区要干净，改完先看 `git diff --stat`。**

8. **批量改文件的脚本，不许写「找不到就用正则回退匹配」的兜底，也不许用
   「往前找最近的分隔线、往后找下一个 function」这种模糊边界去删代码块。**
   删代码块要**两端都写死字符串**，并在切之前 assert「切出来的内容里有目标、
   没有不该动的东西」。本项目用模糊边界删一段废弃逻辑，一刀带走了同文件里
   8 个事件处理函数 —— 注册还留着，等于 `Events.X.Add(nil)`。
   删完一定要跑一遍「每个 `.Add(X)` 的 X 都有定义」的自检。
   本项目最贵的一次回归就是这么来的：精确串因为对齐空格数不同没匹配上，
   兜底的 `re.search` 在全文里找到了**另一处**同名 tag，把中文块开头的
   UA 名称与描述两行覆盖掉了。数据库照常加载，只有中文玩家看到文本退回原版。

   正确做法：`assert old in s`，匹配不上就**让脚本崩掉**，人去看为什么。
   删多行标签时同理 —— 按行号或按完整标签块删，不要「删掉含关键字的那一行」，
   否则会留下游离的续行（§1.5 那次就留了两行）。
