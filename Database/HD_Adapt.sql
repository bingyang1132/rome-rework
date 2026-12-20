-- 罗马重做：罗马共同体 —— HD 适配（主体）
-- 归属任务：T1 / T3 / T6 各自往里加段落。当前为空壳，只有注释。
-- criteria = HD_Adapt，LoadOrder 20010（覆盖本 mod 自己在 20000 刚写的通用值）。
--
-- 本文件是**唯一允许自由引用 HD 符号**的数据文件（HD_Adapt_Early.sql 只能碰 HD_DUMMY_BUILDINGS）。
-- 贯穿纪律：本 mod 在其他任何文件里都不引用 HD 定义的符号，
-- 否则在没装 HD 的环境里会静默丢行 —— Civ6 的数据库加载不会大声失败。
--
-- 各任务要往这里补的段落：
--   T1  「玩家是罗马」的 HD 版判定：HD 有「占领城市窃取能力」机制，
--        它的版本会先查 player:GetProperty('CIVILIZATION_ROME_CAPTURED')。
--        对应 requirement 可参照 HD 的 HD_REQUIRES_PLAYER_IS_CIVILIZATION_ROME_PLOT_PROPERTY。
--   T3   HD 对浴场动过手（删了 BATH_ADDAMENITIES 修饰符、加了 Aqueduct_Self_Food 相邻、
--        重写了描述）。我们的调整不要与之打架。
--   T6   Urbs 同级建筑特效的两段 HD 专属内容：
--          a) 辐射产出继承：HD_BuildingRegionalYields / HD_BuildingRegionalRange
--             （原版没有辐射产出这个概念，此段在原版下自然不存在）
--          b) （T6 已取消；RRW_BuildingTiers 也已随罗马竞技会项目在 0.3.0 删除。）

-- ===========================================================================
-- 都会专家 dummy 的「对应产出」按 HD 的定义重算
-- ===========================================================================
-- Database/UA_Ranks.sql 里写的是原版兜底值。HD 态下改从 HD 自己的
-- DistrictCorrespondingYieldType_HD 派生 —— 「对应产出」是 HD 的术语，
-- 以它的表为唯一口径，HD 以后调数值我们自动跟随。
--
-- 时序：HD 在 LoadOrder 16001 建表并填表（DL.modinfo / HD_CorrespondingYields.sql），
-- 其余地方只读不改；本文件 20010，晚于它，也晚于 UA_Ranks.sql 的 20000。
--
-- 按 dummy 自己的 PrereqDistrict 去表里找，不硬编码区域名。
-- 门禁建筑 BUILDING_RRW_EXPERT_GATE 的 PrereqDistrict 为 NULL，自然被排除。
-- 只删「表里有对应行」的那些 dummy 的旧值，避免 HD 哪天删了某个区域的定义时
-- 把我们的兜底值也一并抹掉。
delete from Building_CitizenYieldChanges
 where BuildingType in (
       select b.BuildingType
         from Buildings b
        where b.BuildingType like 'BUILDING_RRW_EXPERT_%'
          and b.PrereqDistrict in (select DistrictType from DistrictCorrespondingYieldType_HD));

insert or replace into Building_CitizenYieldChanges
  (BuildingType, YieldType, YieldChange)
select b.BuildingType, t.YieldType, t.Amount
  from Buildings b
  join DistrictCorrespondingYieldType_HD t on t.DistrictType = b.PrereqDistrict
 where b.BuildingType like 'BUILDING_RRW_EXPERT_%';
