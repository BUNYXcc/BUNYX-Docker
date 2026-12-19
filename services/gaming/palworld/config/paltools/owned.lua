-- SPDX-License-Identifier: AGPL-3.0-only
-- Trial adapter for argseby/Palladium 2cdd24f. Keep these helpers private
-- to Lua. Register no command, file action, event hook or remote capability.
return function(_, _, world_pals, member, guid_hex, write_stats, stat_value, find_player_state)
    local function uid(guid)
        for _, key in ipairs({"A","B","C","D"}) do
            if type(member(guid, key)) ~= "number" then return nil end
        end
        local result = guid_hex(guid)
        if result == "" and (guid.A ~= 0 or guid.B ~= 0 or guid.C ~= 0 or guid.D ~= 0) then return nil end
        return result
    end

    local function owner(p)
        local save = p.parameter.SaveParameter
        if save.IsPlayer == false and uid(p.parameter.IndividualId.InstanceId) == p.id then
            return uid(save.OwnerPlayerUId)
        end
    end

    local function available(p)
        local component = p.character.CharacterParameterComponent
        return component and component:IsValid() and component:GetIsCapturedProcessing() == false
            and p.parameter:IsDead() == false
    end

    local function lookup(prefix)
        local found
        for _, p in ipairs(world_pals()) do
            if p.id:sub(1, #prefix) == prefix then
                if found then return nil end
                found = p
            end
        end
        return found
    end

    local function list(target, page)
        local entries = {}
        for _, p in ipairs(world_pals()) do
            if #p.id == 32 and owner(p) == target then
                entries[#entries+1] = p.id:sub(1,12) .. " " .. p.species .. " L" .. p.level .. " [" .. p.id .. "]"
            end
        end
        table.sort(entries)
        if not entries[page] then return "No loaded owned Pal on this page." end
        return page .. "/" .. #entries .. " " .. entries[page]
    end

    local function skills(parameter)
        local array = parameter.SaveParameter.PassiveSkillList
        local count = array:GetArrayNum()
        assert(count >= 0 and count <= 4)
        local names = {}
        for i = 1, count do
            local name = array[i]:ToString()
            assert(name ~= "None" and name ~= "" and not names[name])
            names[name] = true
        end
        return names, count
    end

    local function passive(parameter, action, name)
        local before, count = skills(parameter)
        local add = action == "add"
        if add and (count == 4 or before[name]) then return "No free passive slot or already present." end
        if not add and not before[name] then return "Skill absent." end
        if add then
            parameter:AddPassiveSkill(FName(name), FName("None"))
        else
            parameter:RemovePassiveSkill(FName(name))
        end
        parameter:OnRep_SaveParameter()
        local after, n = skills(parameter)
        assert(n == count + (add and 1 or -1) and (after[name] == true) == add)
        for skill in pairs(before) do assert(skill == name or after[skill]) end
        return name .. (add and " absent -> present" or " present -> absent") .. " (" .. count .. " -> " .. n .. " passives)"
    end

    local skills_by_rank = {
        "EmitFlame", "Watering", "Seeding", "GenerateElectricity", "Handcraft", "Collection",
        "Deforest", "Mining", "OilExtraction", "ProductMedicine", "Cool", "Transport", "MonsterFarm",
    }
    local fields = {level="Level", rank="Rank", talentHp="Talent_HP", talentMelee="Talent_Melee",
        talentShot="Talent_Shot", talentDefense="Talent_Defense", rankAttack="Rank_Attack",
        rankDefence="Rank_Defence", rankCraftSpeed="Rank_CraftSpeed"}
    local function number(n)
        return type(n) == "number" and tostring(n) or "?"
    end

    local function equipped(array)
        local count = array:GetArrayNum()
        assert(count >= 0 and count <= 3)
        if count == 0 then return "-" end
        local enum = StaticFindObject("/Script/Pal.EPalWazaID")
        assert(enum and enum:IsValid())
        local names = {}
        for i = 1, count do
            local id = array[i]
            assert(math.type(id) == "integer" and id >= 0 and id <= 65535)
            local name = enum:GetNameByValue(id):ToString()
            names[i] = name:match("^EPalWazaID::([%w_]+)$") or number(id)
        end
        return table.concat(names, ",")
    end

    local function inspect(p, page)
        local save = p.parameter.SaveParameter
        local function field(name) return number(member(save, name)) end
        local title = p.species .. " " .. page .. "/4 "
        if page == 1 then
            local rare = member(save, "IsRarePal")
            local gender = ({[0]="none", "male", "female"})[member(save, "Gender")] or "?"
            return title .. "L" .. field("Level") .. " XP " .. field("Exp") .. " " .. gender
                .. " rare " .. (type(rare) == "boolean" and tostring(rare) or "?") .. " rank " .. field("Rank")
        elseif page == 2 then
            return title .. "IV hp/melee/shot/def " .. field("Talent_HP") .. "/" .. field("Talent_Melee")
                .. "/" .. field("Talent_Shot") .. "/" .. field("Talent_Defense")
                .. " souls hp/atk/def/work " .. field("Rank_HP") .. "/" .. field("Rank_Attack")
                .. "/" .. field("Rank_Defence") .. "/" .. field("Rank_CraftSpeed")
        elseif page == 3 then
            local function stat(name) return number(stat_value(p.character, name)) end
            return title .. "HP(raw) " .. stat("GetHP") .. " food " .. stat("GetFullStomach")
                .. "/" .. stat("GetMaxFullStomach") .. " sanity " .. stat("GetSanityValue")
                .. " craft " .. field("CraftSpeed")
        end
        local ok, names = pcall(skills, p.parameter)
        local passives = {}
        if ok then
            for name in pairs(names) do passives[#passives+1] = name end
            table.sort(passives)
        end
        local known, active = pcall(equipped, member(save, "EquipWaza"))
        return title .. "passive " .. (ok and (#passives > 0 and table.concat(passives, ",") or "-") or "?")
            .. " active " .. (known and active or "?")
    end

    local function change(key, before, after)
        assert(type(before) == "number" and type(after) == "number")
        return key .. " " .. number(before) .. " -> " .. number(after) .. ". Verify after reconnect."
    end

    local function edit(p, key, value, extra)
        if key == "passive" then return passive(p.parameter, value, extra) end
        if key == "heal" then
            local before = stat_value(p.character, "GetHP")
            assert(type(before) == "number" and member(p.parameter, "IsHPFullRecovered"))
            p.parameter:FullRecoveryHP()
            assert(p.parameter:IsHPFullRecovered() == true)
            return change("HP(raw)", before, stat_value(p.character, "GetHP"))
        elseif key == "sanity" then
            local parameter = p.parameter
            local before = parameter:GetSanityValue()
            assert(type(before) == "number")
            local max = parameter:GetMaxSanityValue()
            assert(max > 0 and max <= 100 and type(parameter.SaveParameter.SanityValue) == "number"
                and type(parameter.SaveParameterMirror.SanityValue) == "number")
            parameter.SaveParameter.SanityValue = max
            parameter.SaveParameterMirror.SanityValue = max
            parameter:OnRep_SaveParameter()
            assert(parameter:GetSanityValue() == max)
            return change(key, before, max)
        elseif key == "suitability" then
            local parameter = p.parameter
            local enum = StaticFindObject("/Script/Pal.EPalWorkSuitability")
            assert(enum and enum:IsValid())
            local name = enum:GetNameByValue(value):ToString()
            assert(name == "EPalWorkSuitability::" .. skills_by_rank[value] or name == skills_by_rank[value])
            local rank = parameter:GetWorkSuitabilityRankWithCharacterRank(value)
            if parameter.SaveParameter.GotWorkSuitabilityAddRankList:GetArrayNum() ~= 0 then
                return "Existing work bonuses. No changes."
            end
            if parameter:HasWorkSuitability(value) ~= true or rank < 1 or rank >= 5 then
                return "Skill absent or capped."
            end
            -- Absolute bonus, never stack or guess the base rank.
            parameter:SetWorkSuitabilityAddRank(value, 1)
            assert(parameter:GetWorkSuitabilityRankWithCharacterRank(value) == rank + 1)
            return change(skills_by_rank[value], rank, rank + 1)
        else
            if key == "hunger" then
                value = stat_value(p.character, "GetMaxFullStomach")
                assert(value > 0 and value <= 1000)
            end
            local function read()
                if key == "hunger" then return stat_value(p.character, "GetFullStomach") end
                return member(p.parameter.SaveParameter, fields[key])
            end
            local before = read()
            assert(type(before) == "number")
            local ok, _, data = write_stats(p.character, {[key] = value})
            assert(ok and data[1][1] == "applied" and data[1][2] == key)
            assert(read() == value)
            if key == "rank" then return change("stars", before - 1, value - 1) end
            return change(key, before, value)
        end
    end

    local function ready(state, target)
        local storage = state:GetPalStorage()
        if storage and storage:IsValid() and uid(storage.OwnerPlayerUId) == target then
            local container = storage.TargetContainer
            local slot = container and container:IsValid() and container:FindEmptySlot()
            if slot and slot:IsValid() and slot:IsEmpty() == true and slot:IsLocked() == false then
                local controller = state:GetPlayerController()
                local pawn = controller and controller:IsValid() and controller.Pawn
                local utility = StaticFindObject("/Script/Pal.Default__PalUtility")
                if pawn and pawn:IsValid() and utility and utility:IsValid() then
                    return pawn, utility, controller
                end
            end
        end
    end

    local function grant(target, state, species, level, id)
        local pawn, utility, controller = ready(state, target)
        if not pawn then return "Active pawn and free unlocked personal Palbox slot required." end
        assert(member(utility, "PalCaptureSuccess"))
        if id then
            local p = lookup(id)
            if not p or p.species:lower() ~= species:lower() or p.level ~= level
                or owner(p) ~= "" or not available(p) or p.parameter:IsUncapturable() ~= false then
                return "New wild Pal could not be verified. Inspect trial before retry."
            end
            -- Void engine call. No retries, direct ownership writes or despawn.
            utility:PalCaptureSuccess(pawn, p.character)
            return "Capture requested. Verify party, Palbox and ownership before any retry."
        end
        local at = pawn:K2_GetActorLocation()
        local manager = utility:GetNPCManager(controller)
        assert(manager and manager:IsValid() and manager.NPCAIControllerBaseClass:IsValid())
        local handle = manager:SpawnNPCForServer({
            ControllerClass = manager.NPCAIControllerBaseClass,
            CharacterID = FName(species), Level = level,
            Location = { X = at.X + 300, Y = at.Y, Z = at.Z + 100 }, Yaw = 0,
        }, nil)
        -- Palladium can resolve by proximity. Never do that for ownership.
        assert(handle and handle:IsValid())
        local fresh = uid(handle.ID.InstanceId)
        assert(fresh and #fresh == 32)
        return nil, fresh
    end

    package.preload["paltools.technology"] = function()
        return function(target)
            local state = find_player_state(target)
            local data = state and state:GetTechnologyData()
            if data and data:IsValid() and uid(data.OwnerPlayerUId) == target then return data end
        end
    end

    package.preload["paltools.owned"] = function()
        return function(target, key, prefix, value, extra)
            local state = find_player_state(target)
            if not state then return "Player offline." end
            if key == "list" then return list(target, value) end
            if key == "give" then return grant(target, state, value, extra, prefix) end
            local p = lookup(prefix)
            if not p or owner(p) ~= target then return "Need a unique loaded Pal owned by the target." end
            if key == "inspect" then return inspect(p, value) end
            if not available(p) then return "Pal unavailable or capture in progress." end
            return edit(p, key, value, extra)
        end
    end
end
