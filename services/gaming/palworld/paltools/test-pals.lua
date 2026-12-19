-- Lua-only contract tests. Run from services/gaming/palworld.
local root = os.getenv("PALLADIUM_MODS_DIR")
local dir = root and root .. "/PalTools/" or "config/paltools/"
local function load(name) return dofile(dir .. name .. ".lua") end
local function valid() return true end
local function guid(word) return {A=word, B=2, C=3, D=4} end
local function hex(id)
    if id.A == 0 then return "" end
    return ("%08X%08X%08X%08X"):format(id.A, id.B, id.C, id.D)
end
local target = hex(guid(1))
local id = hex(guid(2))
local wild = {A=0, B=0, C=0, D=0}
local slot = {IsValid=valid, IsEmpty=valid, IsLocked=function() return false end}
local storage = {IsValid=valid, OwnerPlayerUId=guid(1), TargetContainer={
    IsValid=valid, FindEmptySlot=function() return slot end}}
local pawn = {IsValid=valid, K2_GetActorLocation=function() return {X=0,Y=0,Z=0} end}
local state = {GetPlayerController=function() return {IsValid=valid,Pawn=pawn} end,
    GetPalStorage=function() return storage end}
local spawns, captures, writes = 0, 0, {}
local delayed, message
function ExecuteWithDelay(ms, fn) assert(ms == 1500 and not delayed) delayed = fn end
function ExecuteInGameThread(fn) fn() end
function FName(text) return {ToString=function() return text end} end
local array = {GetArrayNum=function(self) return #self end}
local save = {Level=5, Exp=20, Gender=2, IsRarePal=false, Talent_Shot=0, Rank=1, Rank_CraftSpeed=0,
    Rank_Attack=1, Rank_Defence=0, EquipWaza={GetArrayNum=function() return 1 end, 7},
    OwnerPlayerUId=wild, IsPlayer=false, PassiveSkillList=array, SanityValue=5,
    GotWorkSuitabilityAddRankList={GetArrayNum=function() return 0 end}}
local rank, health = 1, 43
local param = {SaveParameter=save, SaveParameterMirror={SanityValue=5}, IndividualId={InstanceId=guid(2)},
    FullRecoveryHP=function() health=100 end, IsHPFullRecovered=function() return health==100 end,
    IsDead=function() return false end, IsUncapturable=function() return false end, GetMaxSanityValue=function() return 100 end,
    GetSanityValue=function() return save.SanityValue end, OnRep_SaveParameter=valid,
    AddPassiveSkill=function(_, name) table.insert(array, name) end,
    RemovePassiveSkill=function() table.remove(array) end,
    GetWorkSuitabilityRankWithCharacterRank=function() return rank end, HasWorkSuitability=valid,
    SetWorkSuitabilityAddRank=function(_, skill, n) assert(skill == 5 and n == 1) rank = rank+n end}
local component = {IsValid=valid, GetIsCapturedProcessing=function() return false end}
local pal = {id=id, parameter=param, character={CharacterParameterComponent=component}, species="SheepBall", level=5}
local actors = {pal}
local manager = {IsValid=valid, NPCAIControllerBaseClass={IsValid=valid},
    SpawnNPCForServer=function(_, spec)
        assert(spec.Level == 5 and spec.CharacterID:ToString() == pal.species)
        spawns = spawns + 1
        return {IsValid=valid, ID={InstanceId=guid(2)}}
    end}
local utility = {IsValid=valid, GetNPCManager=function() return manager end,
    PalCaptureSuccess=function(_, who, what)
        assert(who == pawn and what == pal.character)
        captures = captures + 1
    end}
function StaticFindObject(path)
    if path == "/Script/Pal.EPalWazaID" then
        return {IsValid=valid,GetNameByValue=function() return FName("EPalWazaID::MockSkill") end}
    end
    if path == "/Script/Pal.EPalWorkSuitability" then
        return {IsValid=valid,GetNameByValue=function() return FName("EPalWorkSuitability::Handcraft") end}
    end
    assert(path == "/Script/Pal.Default__PalUtility")
    return utility
end
local function write_stats(_, changes)
    local key, n = next(changes)
    writes[key] = n
    local fields = {talentShot="Talent_Shot",level="Level",rank="Rank",rankCraftSpeed="Rank_CraftSpeed",
        rankAttack="Rank_Attack",rankDefence="Rank_Defence"}
    if fields[key] then save[fields[key]] = n end
    return true, nil, {{"applied", key}}
end
load("owned")(nil,nil,function() return actors end,function(obj,k) return obj and obj[k] end,
    hex, write_stats, function(_, key) return key=="GetHP" and health or 180 end, function(who) if who==target then return state end end)
local commands = {}
load("pals")(function(key, _, _, handler) commands[key] = handler end, load("catalog"))
local context = {target=target, limit={level=100},
    reject=function() message="rejected" end, reply=function(m) message=m end}
local function run(key, ...)
    message=nil
    commands["pal."..key](context, {...})
    return message
end
local function complete()
    local callback = delayed
    delayed=nil
    callback()
end
assert(run("give","BOSS_SheepBall","5")=="rejected")
assert(run("give","SheepBall","101")=="rejected")
assert(run("give","Boss_Anubis","5")=="rejected")
assert(run("give","Quest_Farmer03_PinkCat","5")=="rejected")
assert(run("give","Horus_Oilrig","5")=="rejected")
slot=nil
-- Matching selectors across UI and chat must not silently admit encounter records.
local eligible = 0
for species in pairs(load("catalog").pal) do
    local result = run("give",species,"100")
    if result:find("slot") then eligible = eligible + 1
    else assert(result=="rejected") end
end
assert(eligible == 322 and spawns == 0)
assert(run("give","JetDragon","100"):find("slot"))
assert(run("give","BlueDragon_Ice","95"):find("slot"))
assert(run("give","SheepBall","5"):find("slot") and spawns == 0)
slot={IsValid=valid,IsEmpty=valid,IsLocked=function() return false end}
run("give","SheepBall","5")
assert(run("give","SheepBall","5")=="rejected" and spawns==1)
slot.IsLocked=valid
complete()
slot.IsLocked=function() return false end
run("give","SheepBall","5")
save.OwnerPlayerUId=guid(3)
complete()
run("give","SheepBall","5")
save.OwnerPlayerUId=wild
actors[2]=pal
complete()
actors[2]=nil
run("give","SheepBall","5")
component.GetIsCapturedProcessing=valid
complete()
component.GetIsCapturedProcessing=function() return false end
assert(captures==0)
run("give","SheepBall","5")
complete()
assert(captures==1 and message:find("requested"))
run("give","SheepBall","5")
complete()
assert(captures==2)
local key=id:sub(1,12)
run("edit",key,"level","20")
save.OwnerPlayerUId=guid(3)
run("edit",key,"level","20")
assert(run("inspect",key):find("unique"))
save.OwnerPlayerUId=guid(1)
assert(run("list"):find(id))
assert(run("inspect",key):find("XP 20 female rare false"))
assert(run("inspect",id,"2"):find("IV"))
assert(run("inspect",key,"3"):find("43"))
assert(run("inspect",key,"4"):find("MockSkill"))
assert(run("inspect",key,"5")=="rejected")
assert(run("edit",key,"level","101")=="rejected")
assert(run("edit",key,"soulattack","11")=="rejected")
assert(run("edit",key,"shot","101")=="rejected")
assert(run("condense",key,"5")=="rejected" and next(writes)==nil)
assert(run("heal",key):find("43 -> 100",1,true))
assert(run("edit",key,"level","100"):find("5 -> 100",1,true))
assert(run("inspect",key):find("L100"))
assert(run("edit",key,"soulattack","10"):find("1 -> 10",1,true))
assert(run("edit",key,"souldefense","4"):find("0 -> 4",1,true))
run("edit",key,"shot","100")
run("condense",key,"4")
run("work",key,"speed","8")
run("work",key,"skill","craft")
run("feed",key)
run("sanity",key)
assert(writes.level==100 and writes.talentShot==100 and writes.rank==5 and writes.rankCraftSpeed==8)
assert(rank==2 and writes.hunger==180 and save.SanityValue==100)
run("passive",key,"add","CraftSpeed_up2")
run("passive",key,"add","CraftSpeed_up2")
assert(#array==1)
run("passive",key,"remove","CraftSpeed_up2")
assert(#array==0)
print("PalTools owned Pal mock checks passed")
