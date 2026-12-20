-- 罗马重做：罗马共同体 —— 全局最后一步
-- 归属任务：T1 / T6。当前为空壳，只有注释。
-- criteria = Expansion2，LoadOrder 200000（全局最后，做枚举与兜底清理）。
--
-- 本文件适合放的内容：
--   - 必须在**所有** mod 写完某张原版表之后才能跑的枚举式 SQL；
--   - 兜底清理。
--
-- 本文件**不适合**放：
--   - Phase 2 的 Urbs_Dummies.sql。它 select ... from MutuallyExclusiveBuildings，
--     必须在 20020，不能拖到 200000 —— 那样会晚于 HD_Last(30000) 的生成器，
--     反而把 HD 生成的行也吃进来。
--
-- 明确不做（localization-plan §9.1 / §12 第 1 条）：
--   **不写运行时拆除 Horse 的代码**（不 delete Horse 的 HD_ROME_* 行）。
--   本 mod 取代 Horse 里的旧版罗马重做，二者不要同时启用，只在 README 声明。


-- ===========================================================================
-- 罗马法 · 百年祭敕令（0.3.0）：着力点的「永久版」复制品
-- ===========================================================================
-- 设计：DESIGN_PROJECTS.md §1 / DESIGN_LEGES.md §3 第二阶 + 设计方 12-18：
-- 「永久获得所选着力点的效果，任何时代都生效；允许和时代转换时选同一个叠加」。
--
-- 原版 / HD 的着力点黄金时代效果，门槛写在 CommemorationModifiers 引用的修饰符的
-- OwnerRequirementSetId = 'PLAYER_HAS_GOLDEN_AGE' 上。直接挂原修饰符，非黄金时代就不生效。
-- 所以这里给每条这样的修饰符复制一份 RRW_PERM_<原 id>：
--   - OwnerRequirementSetId 置 NULL（去掉黄金时代门槛）；
--   - SubjectRequirementSetId 原样保留（例如「城市有电力」这类主体条件仍然要满足）；
--   - ModifierArguments 全部照抄（包括 ModifierId 一类嵌套参数，指向的内层修饰符不动）。
-- 只抄**顶层就带黄金时代门槛**的那些。HD 另有一类 _ATTACH 包装行（挂到首都、主体是某位领袖），
-- 它们的门槛不在顶层 Owner 上，复制也不会改变什么，所以不抄，Lua 侧也只挂有 RRW_PERM_ 复制品的行。
-- 叠加：复制品是另一条 ModifierId，和时代转换时本体那条互不排斥，两者同时生效。
--
-- 放在 200000：别的 mod（HD 在 20000 / 30000 一带）往 CommemorationModifiers 里插的行，
-- 到这里都已经插完了。本段只读原版表、只写 Modifiers / ModifierArguments，不引用任何 HD 符号。
-- 运行时：Gameplay/RRW_Leges.lua 的 RRW.GrantLawCommemoration。
insert or ignore into Modifiers
  (ModifierId, ModifierType, RunOnce, NewOnly, Permanent, Repeatable,
   OwnerRequirementSetId, SubjectRequirementSetId, OwnerStackLimit, SubjectStackLimit)
  select distinct 'RRW_PERM_' || m.ModifierId, m.ModifierType, m.RunOnce, m.NewOnly, m.Permanent, m.Repeatable,
         NULL, m.SubjectRequirementSetId, m.OwnerStackLimit, m.SubjectStackLimit
    from Modifiers m
   where m.OwnerRequirementSetId = 'PLAYER_HAS_GOLDEN_AGE'
     and m.ModifierId in (select ModifierId from CommemorationModifiers);

insert or ignore into ModifierArguments
  (ModifierId, Name, Type, Value, Extra, SecondExtra)
  select 'RRW_PERM_' || a.ModifierId, a.Name, a.Type, a.Value, a.Extra, a.SecondExtra
    from ModifierArguments a
   where a.ModifierId in (select ModifierId from Modifiers
                           where OwnerRequirementSetId = 'PLAYER_HAS_GOLDEN_AGE'
                             and ModifierId in (select ModifierId from CommemorationModifiers));
