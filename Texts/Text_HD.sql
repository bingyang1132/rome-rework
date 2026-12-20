-- 罗马重做：罗马共同体 —— HD 态文本覆盖
-- 归属任务：T3（水渠）。本文件当前只处理水渠描述的追加句，其余 HD 态文本差异由后续任务补。
-- criteria = HD_Adapt，LoadOrder 20010（晚于 Texts/Texts.sql 的 20000，后写覆盖先写）。
--
-- ---------------------------------------------------------------------------
-- 浴场描述的三态（已用离线库 + 上游源码逐条核实，见 T3 交付报告）
-- ---------------------------------------------------------------------------
--   原版 GS                        -> LOC_DISTRICT_BATH_DESCRIPTION
--        Districts.Description 的出厂值；由 Texts/Texts.sql 处理，不在本文件。
--   装了 HD（未装 JNR）            -> LOC_DISTRICT_BATH_HD_DESCRIPTION
--        Civ6HarmonyInDiversity/Texts/HD_Tags_Texts_Early.sql:6  改 Districts.Description
--        Civ6HarmonyInDiversity/Texts/HD_Tags_Players_Texts_Early.sql:6 改 PlayerItems.Description
--        （后者 where Domain = 'Players:Expansion2_Players'；本机 DebugConfiguration.sqlite
--          里 PlayerItems 只有 Players:StandardPlayers 一个域、DISTRICT_BATH 的
--          Description 仍是原版 tag。这个 dump 疑似 mod 合并前的快照，不能据此断言
--          HD 那条一定空转 —— 但无论如何前端那一态由 Texts/Texts.sql 的原版 tag 兜住。）
--   装了 HD + District Expansion (JNR) -> LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC
--        HD_DistrictsDiversity/Database/aqueduct.sql:10 在 HD 之后再次改 Districts.Description。
--        本机 DebugGameplay.sqlite 实测：Districts.Description = 'LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC'，
--        即**现役全家桶下游戏内生效的就是这一个**，只改 HD tag 看不到效果。
--
-- JNR（HD_DistrictsDiversity）的 .modinfo 把 HD（521b8777-0977-4859-a5ee-3e411a732e5c）
-- 列为硬依赖，所以「只装 JNR 不装 HD」这个组合不存在。把 JNR 那两条挂在 HD_Adapt 下是完备的，
-- 不需要按 localization-plan §4.2 另开 JNR_Adapt criteria。（此项已结，非 TODO。）
--
-- ---------------------------------------------------------------------------
-- 为什么英文走 LocalizedText 而不是 EnglishText
-- ---------------------------------------------------------------------------
-- 本地化库里 EnglishText **不是表，是视图**：
--     CREATE VIEW EnglishText AS SELECT Tag, Text, Gender, Plurality
--       FROM LocalizedText WHERE Language = 'en_US';
-- 它只挂了一个 INSTEAD OF INSERT 触发器 AddEnglishText，没有 INSTEAD OF UPDATE。
-- 因此 `update EnglishText set ...` 会直接抛
--     cannot modify EnglishText because it is a view
-- 追加英文必须写成 `

-- §12.4 水渠：在现有描述里插入「可立即建造完成」。
--
-- **位置是第二句，不是末尾。** 原版水渠的描述本来就长（六七句），
-- 追加到末尾等于把罗马 UD 唯一的特性埋在一大段通用说明后面，玩家扫不到。
-- 所以插在**第一个 [NEWLINE] 之前**：第一句保持「这是什么」（罗马特色区域，
-- 取代蓄水池），紧接着就是「可立即建造完成」，然后才是原有的一堆产出说明。
--
-- 实现：用 instr() 找第一个 [NEWLINE]，把句子夹进去。
--   substr(Text, 1, instr - 1) || '[NEWLINE]<句子>' || substr(Text, instr)
-- 找不到 [NEWLINE] 的退化情况（上游把描述改成单句）才退回末尾追加。
--
-- 幂等护栏 `Text not like '%...%'` 必须留着：前端与游戏内各加载一次，
-- 不加会插两遍。
--
-- **铁律：EnglishText 是视图不是表，不能 update。** 它只有 INSTEAD OF INSERT 触发器
-- （CREATE VIEW EnglishText AS SELECT ... FROM LocalizedText WHERE Language = 'en_US'），
-- 写 `update EnglishText ...` 会直接抛 "cannot modify EnglishText because it is a view"。
-- 所以英文也必须走 LocalizedText + Language = 'en_US'。
-- （`insert or replace into EnglishText` 可以，但那是整行替换，不能用于插入。）

-- HD 态
update LocalizedText
   set Text = substr(Text, 1, instr(Text, '[NEWLINE]') - 1)
              || '[NEWLINE]Can be completed instantly.'
              || substr(Text, instr(Text, '[NEWLINE]'))
 where Language = 'en_US' and Tag = 'LOC_DISTRICT_BATH_HD_DESCRIPTION'
   and instr(Text, '[NEWLINE]') > 0
   and Text not like '%Can be completed instantly.%';

update LocalizedText set Text = Text || '[NEWLINE]Can be completed instantly.'
 where Language = 'en_US' and Tag = 'LOC_DISTRICT_BATH_HD_DESCRIPTION'
   and instr(Text, '[NEWLINE]') = 0
   and Text not like '%Can be completed instantly.%';

update LocalizedText
   set Text = substr(Text, 1, instr(Text, '[NEWLINE]') - 1)
              || '[NEWLINE]可立即建造完成。'
              || substr(Text, instr(Text, '[NEWLINE]'))
 where Language = 'zh_Hans_CN' and Tag = 'LOC_DISTRICT_BATH_HD_DESCRIPTION'
   and instr(Text, '[NEWLINE]') > 0
   and Text not like '%可立即建造完成%';

update LocalizedText set Text = Text || '[NEWLINE]可立即建造完成。'
 where Language = 'zh_Hans_CN' and Tag = 'LOC_DISTRICT_BATH_HD_DESCRIPTION'
   and instr(Text, '[NEWLINE]') = 0
   and Text not like '%可立即建造完成%';

-- 区域扩展（District Expansion）态 —— 现役全家桶实际生效的就是这个
update LocalizedText
   set Text = substr(Text, 1, instr(Text, '[NEWLINE]') - 1)
              || '[NEWLINE]Can be completed instantly.'
              || substr(Text, instr(Text, '[NEWLINE]'))
 where Language = 'en_US' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC'
   and instr(Text, '[NEWLINE]') > 0
   and Text not like '%Can be completed instantly.%';

update LocalizedText set Text = Text || '[NEWLINE]Can be completed instantly.'
 where Language = 'en_US' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC'
   and instr(Text, '[NEWLINE]') = 0
   and Text not like '%Can be completed instantly.%';

update LocalizedText
   set Text = substr(Text, 1, instr(Text, '[NEWLINE]') - 1)
              || '[NEWLINE]可立即建造完成。'
              || substr(Text, instr(Text, '[NEWLINE]'))
 where Language = 'zh_Hans_CN' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC'
   and instr(Text, '[NEWLINE]') > 0
   and Text not like '%可立即建造完成%';

update LocalizedText set Text = Text || '[NEWLINE]可立即建造完成。'
 where Language = 'zh_Hans_CN' and Tag = 'LOC_DISTRICT_BATH_DESCRIPTION_JNR_UC'
   and instr(Text, '[NEWLINE]') = 0
   and Text not like '%可立即建造完成%';


-- ###########################################################################
-- 市政名：HD 把「防御战术」改叫「后勤补给」/「Supply」
-- ###########################################################################
-- 自治市的第 3 条效果（领土内 +1 移动力）以这个市政为门槛，文案里要写它的名字。
--
-- **HD 不是覆盖原版 tag，而是换了 Civics.Name 指向的 tag**：
--     Civ6HarmonyInDiversity/Texts/HD_Tags_Texts.sql:56
--         update Civics set Name = 'LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME'
--          where CivicType = 'CIVIC_DEFENSIVE_TACTICS';
--     Civ6HarmonyInDiversity/Texts/HD_Text_Civ_Tech_Descriptions.sql:95 / :488
--         LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME = "Supply" / "后勤补给"
--
-- 也就是说 **LOC_CIVIC_DEFENSIVE_TACTICS_NAME 在 HD 下原封不动**，仍然是
-- 「防御战术 / Defensive Tactics」，只是没有任何 UI 再去读它了。我们在
-- Texts/Texts.sql 里写的 {LOC_CIVIC_DEFENSIVE_TACTICS_NAME} 于是照样展开成旧名字。
-- 实机确认：HD 环境下 UA 描述显示「解锁防御战术后……」。
--
-- **CivicType 没变，所以 Gameplay/RRW_Ranks.lua 的 HasCivic 判定是对的，只有显示错。**
--
-- 修法：在 HD 态把我们自己文案里的那个占位符整体换成 HD 的 tag。
-- 为什么这样而不是别的：
--   - 不能直接覆盖 LOC_CIVIC_DEFENSIVE_TACTICS_NAME —— 那是原版 tag，
--     谁还在读它我们管不着，改它是越界。
--   - 不在本文件里重抄一遍中英全文 —— 那就又变成「同一份文本两处写」
--     （playbook §5 规则 6）。这里只替换一个占位符，正文仍以 Texts/Texts.sql 为唯一来源。
--   - where Tag 限定在**本 mod 自有的 tag 前缀**内，绝不扫全表。
--     不含 LOC_PEDIA_%：那是原版命名空间，我们只是覆盖了其中几页，别去碰。
--   - 不分 Language：中英以外的语言回退到英文，同样需要换。
--   - 幂等：替换后源串已消失，跑第二遍是空操作（前端与游戏内各加载一次）。
--
-- 以后在文案里再写这个市政名，照样写 {LOC_CIVIC_DEFENSIVE_TACTICS_NAME}，
-- 本段会自动覆盖到，不需要回来改。
--
-- ###########################################################################
-- 前端兜底：这一段替换在**选择领袖界面**也会跑，而 HD 在前端不加载那个 tag
-- ###########################################################################
-- HD 只在游戏内加载 HD_Text_Civ_Tech_Descriptions.sql（DL_Text 动作，LoadOrder 16020），
-- 它**不在 HD 的 FrontEndActions 里**。本文件却同时挂在前端与游戏内（criteria = HD_Adapt），
-- 于是前端的 UA 文案被换成 {LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME} 之后指向一个不存在的 tag ——
-- **嵌套引用解析不到时，整串显示为空**。0.2.12 实机：选择领袖界面的 UA 一片空白。
--
-- 所以替换之前先 insert or ignore 一份与 HD 逐字相同的兜底：
--   - 前端：HD 那条不存在，由这里补上，显示「后勤补给 / Supply」；
--   - 游戏内：HD 在 16020 已用 insert or replace 写入，这里是空操作，**始终以 HD 的现值为准**。
-- HD 若将来改名，前端会暂时停在旧名字上（不会空白），游戏内照常跟随 HD。
-- Tools/verify.py 的 check_frontend_text 会模拟前端加载并逐个展开嵌套引用，挡住这一类。
insert or ignore into LocalizedText (Language, Tag, Text) values
  ('en_US',      'LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME', 'Supply'),
  ('zh_Hans_CN', 'LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME', '后勤补给');

update LocalizedText
   set Text = replace(Text,
                      '{LOC_CIVIC_DEFENSIVE_TACTICS_NAME}',
                      '{LOC_CIVIC_DEFENSIVE_TACTICS_HD_NAME}')
 where Text like '%{LOC_CIVIC_DEFENSIVE_TACTICS_NAME}%'
   and (   Tag like 'LOC_ROME_%'
        or Tag like 'LOC_RRW_%'
        or Tag like 'LOC_NOTIFICATION_ROME_%'
        or Tag like 'LOC_TRAIT_CIVILIZATION_ALL_ROADS_TO_ROME%');

