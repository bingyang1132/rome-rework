-- ===========================================================================
-- 罗马重做：罗马共同体 —— 等级体系的 HD 适配层
-- 归属任务：T1（等级体系）。
-- 加载位置：AddGameplayScripts，criteria = **HD_Adapt**，LoadOrder 20000。
--   HD 主 Gameplay 脚本在 16017，所以到这里 ExposedMembers.DLHD.Utils 已就绪
--   （仅在需要探测时使用；本 mod 原则上不调用它）。
--
-- 本文件是 Gameplay 侧**唯一允许引用 HD 符号**的文件。
--
-- ---------------------------------------------------------------------------
-- 这个文件为什么这么薄
-- ---------------------------------------------------------------------------
-- 空壳注释原本列了两件事，实际核查后两件都不需要在这里做：
--
-- 1) **「覆盖 RRW.IsRome 以兼容 HD 的占领窃取能力」——已经在 utils 里做掉了。**
--    RRW_GP_Utils.lua 的 RRW.CivilizationHasTrait 第一句就是
--        if player:GetProperty(traitType .. '_CAPTURED') == true then return true end
--    这条查询在**没有 HD 的环境里同样安全**：那个 property 恒为 nil，
--    分支不成立，行为退化成纯原版判定。property 名是我们自己拼的字符串，
--    不是 HD 定义的符号，所以写在 utils 里不违反「不引用 HD 符号」的纪律。
--    在这里再包一层只会制造两份可能漂移的判定逻辑。
--
-- 2) **不额外挂 GameEvents.CityConquered。**
--    主逻辑用的是原版 Events.CityAddedToMap，它对自建、占领、易主
--    （以新 owner 身份再触发一次）三种情况一视同仁，spec §4.3 要的语义已经全覆盖。
--    再挂一个语义重叠的事件只会增加「两条路径对同一座城做相反判断」的机会，
--    而换不到任何新覆盖面。localization-plan 落差表第 17 条给 CityConquered 的
--    定位本来也是「可选地额外挂」，不是必须。
--
-- 结论：**Phase 1 的等级体系在 HD 下不需要任何 Gameplay 侧补丁。**
-- HD 适配的实质内容全在数据侧的 Database/HD_Adapt_Early.sql
-- （把四栋虚拟建筑注册进 HD_DUMMY_BUILDINGS）。
--
-- 不为了填满而发明功能。将来真需要 HD 专属逻辑时（例如 Phase 2 的 Urbs
-- 要继承 HD 的辐射产出），再往这里加。
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 共享命名空间（每个文件都要有，一个字不能省）
-- ---------------------------------------------------------------------------
-- Civ6 的每个 gameplay 脚本跑在自己独立的 Lua state 里，全局变量不跨文件。
-- 跨文件共享只有 ExposedMembers 一条路，写法与 RRW_GP_Utils.lua 完全一致。
-- 详见 RRW_GP_Utils.lua 顶部的说明。
ExposedMembers.RRW = ExposedMembers.RRW or {};
RRW = ExposedMembers.RRW;

-- RRW_GP_Utils.lua 在 modinfo 的 AddGameplayScripts 里排在本文件之前，
-- 所以它的函数此时已经挂在共享表上。这里只校验一个代表性成员，
-- 缺失说明加载顺序被改坏了，直接放弃初始化而不是让后面每一行都炸。
if RRW.BinaryCompress == nil then
    print("RRW: 致命 —— RRW_GP_Utils.lua 尚未加载（ExposedMembers.RRW 不完整），本文件放弃初始化");
    return;
end

-- 一次性自检：HD 在场时确认四栋虚拟建筑确实进了 HD_DUMMY_BUILDINGS。
-- 漏了的话 HD 的百科排除 / HD_BuildingTiers / 辐射产出 / 世宗加成四套扫描
-- 会把它们当真建筑，而这类问题在 Database.log 里**不会大声失败**，
-- 只能靠这条日志在 Lua.log 里留痕。
do
    local expected = {
        'BUILDING_RRW_RANK_MUNICIPIUM',
        'BUILDING_RRW_RANK_COLONIA',
        'BUILDING_RRW_RANK_METROPOLIS',
        'BUILDING_RRW_RANK_URBS',
    };

    local ok, registered = pcall(function()
        local set = {};
        if GameInfo.HD_DUMMY_BUILDINGS == nil then return nil; end
        for row in GameInfo.HD_DUMMY_BUILDINGS() do
            set[row.BuildingType] = true;
        end
        return set;
    end);

    if not ok or registered == nil then
        print("RRW_HD: 警告 —— 读不到 HD_DUMMY_BUILDINGS（HD 版本变了？），无法自检");
    else
        for _, buildingType in ipairs(expected) do
            if not registered[buildingType] then
                print("RRW_HD: 警告 —— " .. buildingType
                    .. " 没有注册进 HD_DUMMY_BUILDINGS，检查 Database/HD_Adapt_Early.sql 的 LoadOrder 12500");
            end
        end
    end
end

print("RRW: RRW_Ranks_HD.lua loaded");
