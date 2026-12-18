--[[
    AUTO FIX

    Watches workspace.Bricks. When a player deletes blocks that belong to someone else,
    the script remembers each deleted block (position, size, colour, material, shape)
    and counts them per griefer + owner.

    A player counts as a griefer when they delete GRIEF_THRESHOLD blocks within COUNT_WINDOW seconds.
    Too slow = not a grief: that count is dropped and they are ignored for COOLDOWN seconds, then
    counting starts over with their next deletion.
    On a grief it teleports you to the owner and asks in chat:
        "I have detected <griefer> has been deleting your blocks. Should I fix it? Y/N"
    Owner says Y / Yes -> every remembered block is rebuilt at its exact coordinate
                          (any range) with the Build, Paint and Shape (resize) tools.
    Owner says N / No  -> the griefer is left alone for that owner.

    Detailed builds: blocks are rebuilt biggest first. Small / odd-sized ones are placed with the
    Build tool's "detailed" mode, then shaped to the old size and place. If something is in the way,
    collision is switched off with the Paint tool and switched back when the rebuild is over.

    Paint grief: painting someone else's block is counted (1, 2, ... 5). At 5 it teleports you to the
    owner and asks "one of your builds has been paint griefed by <griefer>. Should I fix it? Y/N?".
    A block painted "unanchored" is deleted and rebuilt straight away, no permission needed.
    After a fix the fixed blocks are guarded for 6 seconds (damaged again = fixed again). After that,
    a new grief needs the owner's YES again. Rebuilt blocks are listed under their real owner in
    workspace.AutoFixOwned (only your client sees it).

    Ownership: a block belongs to the player whose folder in workspace.Bricks holds it. Nearby
    blocks never matter. Deleting a block from someone else's folder counts as grief. A live check
    keeps re-reading the folders. (A block I rebuilt sits in my folder but still counts as the
    original owner's.)

    Memory: a "black box" keeps a live copy of every block's look (colour, material, size, shape...).
    When a block is deleted that copy is used, never the half-deleted block. Anything that could not
    be finished is kept and retried the next time grief is detected, then it goes idle again.

    Anti Grief Reworked by: SofiAkira

    Tap the cat to open / close the menu (drag the cat to move it; its ring and eyes are green when
    Auto Fix is ON and red when it is OFF):
        Auto Fix      master ON / OFF
        Notify grief  ON / OFF  ->  "<griefer> is griefing <owner>'s blocks - N counted"
        Whitelist     opens a player list, tap a name to (un)whitelist that player
        Unanchor      "Don't ask" (default): a block someone paints unanchored is deleted and rebuilt
                      right away.  "Ask owner first": the owner is asked Y/N first.
        Console       live log of what the script sees and decides.
                      Buttons: Test (same as /test), Raw (log every removed block), Owners (re-learn
                      where the game stores who owns a block), Copy, Clear

    Chat command:  /unanchor  switches the unanchor mode like the button does.

    Secret chat command:  /test
        Self-test mode. Your own deleted blocks are treated as grief by "another you":
        it counts them, asks YOU Y/N, then rebuilds. To test the infinite range, walk far
        away before answering Y. Type /test again to turn it off.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TextChatService = game:GetService("TextChatService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local spawnFn = (task and task.spawn) or spawn
local waitFn = (task and task.wait) or wait

local LocalPlayer = Players.LocalPlayer
while not LocalPlayer do
    waitFn()
    LocalPlayer = Players.LocalPlayer
end

-- re-running the script replaces the old copy
local env = (getgenv and getgenv()) or _G
if env.AutoFixCleanup then
    pcall(env.AutoFixCleanup)
end

------------------------------------------------------------------------
-- SETTINGS
------------------------------------------------------------------------
local CONFIG = {
    GRIEF_THRESHOLD = 10,      -- deleted blocks (per griefer + owner) before asking the owner
    TEST_THRESHOLD = 10,       -- same, but while /test mode is on (lower it to test faster)
    ASK_TIMEOUT = 60,          -- seconds to wait for the owner's Y/N
    ATTRIBUTION_WINDOW = 2,    -- seconds a "Delete" tool counts as being used by a player
    TELEPORT_OFFSET = CFrame.new(0, 0, 5),
    EVENT_DELAY = 0.06,        -- delay between fired events
    NOTIFY_INTERVAL = 5,       -- min seconds between grief notifications per player
    TELEPORT_TO_OWNER = true,  -- teleport next to the owner before asking Y/N (never used for rebuilding)
    COUNT_WINDOW = 8,          -- seconds a player has to delete the limit (6 to 9 works well)
    COOLDOWN = 2,              -- after a window runs out without a grief, wait this long before counting them again
    NOTIFY_FROM = 3,           -- "Notify grief" starts warning once this many blocks were deleted inside a window
    STABLE_TIME = 0.75,        -- a block's look counts as settled after this many seconds without changes
    OP_WAIT = 0.8,             -- max seconds to wait for a build / resize / paint to show up
    MAX_ROUNDS = 3,            -- how many times it goes over the blocks that are still left
    MAX_PAINT_TRIES = 25,
    MAX_SHAPE_STEPS = 80,      -- resize steps allowed per block before it counts as failed
    DETAIL_SIZE = 1,           -- first guess for a "detailed" block's size (measured after the first one)
    SETTLE_TIME = 1.5,         -- start rebuilding once no new block has been queued for this long
    PAINT_THRESHOLD = 5,       -- painted blocks (per griefer + owner) before asking the owner
    PAINT_SETTLE = 0.3,        -- wait for all the paint changes of a block to arrive before judging
    OWN_OP_TIME = 3,           -- changes this soon after my own paint / resize are mine, not grief
    GUARD_TIME = 6,            -- after a fix, fix again without asking if damaged within this many seconds
    LIVE_CHECK = 1,            -- seconds between live re-checks of who owns each block
    INTRO = true,              -- play the intro when the script starts
    INTRO_TEXT = "Anti Grief Reworked by: SofiAkira",
    TITLE_USER = "warmachine12908", -- this account gets the glitched title over its head
    TITLE_TEXT = "Error SCP-303",
    TITLE_HEIGHT = 3.2,        -- studs above the head (raise it if it overlaps a name tag)
}

------------------------------------------------------------------------
-- STATE
------------------------------------------------------------------------
local alive = true
local connections = {}
local state = { enabled = true, notify = true, repairing = false, test = false, raw = true, unanchorAsk = false }

local whitelist = {}           -- [userId] = true
local deleteSeen = {}          -- [Player] = last time a Delete tool was seen on them
local pairsMap = {}            -- ["griefer:owner"] = pair
local askQueue = {}
local fixQueue = {}
local currentAsk = nil
local proxyOwners = setmetatable({}, { __mode = "k" }) -- rebuilt part -> original owner name
local proxyRecs = setmetatable({}, { __mode = "k" })   -- rebuilt part -> the memory record it was rebuilt from

-- rebuild engine: what it has learned about the tools, and the blocks whose collision it switched off
local Fix = { ledger = {}, learned = { style = {}, step = {}, flip = {} }, failed = {} }
Fix.clean, Fix.mine, Fix.judging, Fix.removing = {}, {}, {}, {}  -- per block: look before painting, my last op, ...
Fix.guard, Fix.entries, Fix.paintSeen = {}, {}, {}
Fix.spoofUntil, Fix.busy = 0, false

local function track(conn)
    table.insert(connections, conn)
    return conn
end

local function currentThreshold()
    if state.test then
        return CONFIG.TEST_THRESHOLD
    end
    return CONFIG.GRIEF_THRESHOLD
end

local function resetTracking()
    for _, pair in pairs(pairsMap) do
        pair.status = "dead"
    end
    pairsMap = {}
    askQueue = {}
    fixQueue = {}
    currentAsk = nil
    Fix.clean, Fix.guard = {}, {}
end

------------------------------------------------------------------------
-- CONSOLE LOG (shown in the Console panel)
------------------------------------------------------------------------
local LOGC = {
    info = Color3.fromRGB(205, 205, 205),
    dim = Color3.fromRGB(125, 125, 125),
    count = Color3.fromRGB(255, 165, 0),
    ask = Color3.fromRGB(255, 255, 0),
    good = Color3.fromRGB(80, 255, 120),
    bad = Color3.fromRGB(255, 90, 90),
}

local MAX_LOG = 300
local logEntries = {}
local logCounter = 0
local logHook = nil -- set by the console panel

local function log(text, color)
    local last = logEntries[#logEntries]
    if last and last.text == text then
        last.count = last.count + 1
        last.time = os.date("%H:%M:%S")
        if logHook then logHook(last, true) end
        return
    end
    logCounter = logCounter + 1
    local entry = {
        id = logCounter,
        text = text,
        color = color or LOGC.info,
        count = 1,
        time = os.date("%H:%M:%S"),
    }
    table.insert(logEntries, entry)
    if #logEntries > MAX_LOG then
        local old = table.remove(logEntries, 1)
        if old.label then
            pcall(function() old.label:Destroy() end)
        end
    end
    if logHook then logHook(entry, false) end
end

local function clearLog()
    for _, e in ipairs(logEntries) do
        if e.label then
            pcall(function() e.label:Destroy() end)
        end
    end
    logEntries = {}
end

local function fmtPos(v)
    return math.floor(v.X + 0.5) .. ", " .. math.floor(v.Y + 0.5) .. ", " .. math.floor(v.Z + 0.5)
end

------------------------------------------------------------------------
-- GUI SHELL (toast first so alerts can use it)
------------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "AutoFixGui"
gui.ResetOnSpawn = false
gui.DisplayOrder = 999
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local function addCorner(obj, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = obj
end

local toastLabel = Instance.new("TextLabel")
toastLabel.Size = UDim2.new(0, 340, 0, 40)
toastLabel.Position = UDim2.new(0.5, -170, 0, 56)
toastLabel.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
toastLabel.BackgroundTransparency = 0.25
toastLabel.Font = Enum.Font.GothamBold
toastLabel.TextSize = 12
toastLabel.TextWrapped = true
toastLabel.TextColor3 = Color3.new(1, 1, 1)
toastLabel.Visible = false
toastLabel.Parent = gui
addCorner(toastLabel, 8)

local toastToken = 0
local function toast(text, color3)
    toastToken = toastToken + 1
    local mine = toastToken
    toastLabel.Text = text
    toastLabel.TextColor3 = color3 or Color3.new(1, 1, 1)
    toastLabel.Visible = true
    spawnFn(function()
        waitFn(4)
        if toastToken == mine then
            toastLabel.Visible = false
        end
    end)
end

------------------------------------------------------------------------
-- CHAT HELPERS
------------------------------------------------------------------------
-- local-only system message (only you see it)
local function sendAlert(message, hexColor, color3)
    spawnFn(function()
        local done = false
        pcall(function()
            if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
                local channels = TextChatService:FindFirstChild("TextChannels")
                local channel = channels and (channels:FindFirstChild("RBXSystem") or channels:FindFirstChild("RBXGeneral"))
                if channel then
                    channel:DisplaySystemMessage("<font color='" .. hexColor .. "'>" .. message .. "</font>")
                    done = true
                end
            end
        end)
        if not done then
            for _ = 1, 10 do
                local ok = pcall(function()
                    game:GetService("StarterGui"):SetCore("ChatMakeSystemMessage", {
                        Text = message,
                        Color = color3 or Color3.fromRGB(255, 255, 255),
                        Font = Enum.Font.SourceSansBold,
                        TextSize = 18,
                    })
                end)
                if ok then break end
                waitFn(0.5)
            end
        end
    end)
end

-- alert in chat + on-screen toast
local function notify(message, hexColor, color3)
    log(message, color3)
    sendAlert(message, hexColor or "#FFFFFF", color3 or Color3.new(1, 1, 1))
    toast(message, color3)
end

-- real chat message that everyone (including the owner) sees.
-- returns the method that worked ("TextChatService" / "legacy chat") or nil
local function sendChat(message)
    local method = nil
    pcall(function()
        if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
            local channels = TextChatService:FindFirstChild("TextChannels")
            local channel = channels and channels:FindFirstChild("RBXGeneral")
            if channel then
                channel:SendAsync(message)
                method = "TextChatService"
            end
        end
    end)
    if not method then
        pcall(function()
            local events = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
            local say = events and events:FindFirstChild("SayMessageRequest")
            if say then
                say:FireServer(message, "All")
                method = "legacy chat"
            end
        end)
    end
    return method
end

------------------------------------------------------------------------
-- BUILD / PAINT / SHAPE HELPERS (same call formats as the original build script)
------------------------------------------------------------------------
local materialMap = {
    SmoothPlastic = "smooth", Plastic = "plastic", Wood = "wood", WoodPlanks = "planks",
    Brick = "bricks", Glass = "glass", Slate = "stone", Cobblestone = "pebble",
    Marble = "marble", Ice = "ice", Grass = "grass", Sand = "sand", Snow = "snow",
    Granite = "granite", DiamondPlate = "steel", CorrodedMetal = "metal", Metal = "metal",
    Asphalt = "asphalt", Concrete = "concrete", Pavement = "pavement", Neon = "neon",
}

local paletteList = {}
do
    local seen = {}
    for _, word in pairs(materialMap) do
        if not seen[word] then
            seen[word] = true
            table.insert(paletteList, word)
        end
    end
    table.sort(paletteList)
end

local learnedMaterial = {} -- [Enum.Material name] = the paint-tool word that really produced it

local function materialName(mat)
    return (typeof(mat) == "EnumItem") and mat.Name or tostring(mat)
end

-- every word the paint tool might use for this material, best guess first
local function materialCandidates(mat)
    local name = materialName(mat)
    local list, seen = {}, {}
    local function add(word)
        if word and not seen[word] then
            seen[word] = true
            table.insert(list, word)
        end
    end
    add(learnedMaterial[name])
    add(materialMap[name])
    add(string.lower(name))
    for _, word in ipairs(paletteList) do
        add(word)
    end
    return list
end

local function findTool(...)
    local char = LocalPlayer.Character
    local backpack = LocalPlayer:FindFirstChildOfClass("Backpack")
    for _, name in ipairs({ ... }) do
        local tool = (backpack and backpack:FindFirstChild(name)) or (char and char:FindFirstChild(name))
        if tool and tool:IsA("Tool") then
            return tool
        end
    end
    return nil
end

local function toolEvent(tool)
    local scriptObj = tool and tool:FindFirstChild("Script")
    if scriptObj then
        return scriptObj:FindFirstChild("Event")
    end
    return nil
end

local function spoofEquip(tool)
    if not tool then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum then return end
    local current = char:FindFirstChildOfClass("Tool")
    if current == tool then return end
    hum:EquipTool(tool)
    waitFn(0.05)
    hum:UnequipTools()
    waitFn(0.05)
    if current then
        hum:EquipTool(current)
    end
end

local overlap = OverlapParams.new()
local function colorsDiffer(a, b)
    return math.abs(a.R - b.R) > 0.01 or math.abs(a.G - b.G) > 0.01 or math.abs(a.B - b.B) > 0.01
end

------------------------------------------------------------------------
-- BRICK INFO
------------------------------------------------------------------------
local function isValidBrick(p)
    if not p:IsA("BasePart") then return false end
    if string.find(string.lower(p.Name), "sign") then return false end
    if p:FindFirstChildOfClass("SurfaceGui") then return false end
    return true
end

local function valueToPlayerName(v)
    if typeof(v) == "Instance" then
        return v.Name
    elseif type(v) == "number" then
        local plr = Players:GetPlayerByUserId(v)
        return plr and plr.Name or nil
    elseif type(v) == "string" and v ~= "" then
        local n = tonumber(v)
        if n then
            local plr = Players:GetPlayerByUserId(n)
            if plr then return plr.Name end
        end
        return v
    end
    return nil
end

local function findPlayerByName(name)
    if name == nil then return nil end
    local wanted = string.lower(tostring(name))
    for _, plr in ipairs(Players:GetPlayers()) do
        if string.lower(plr.Name) == wanted then
            return plr
        end
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        if string.lower(plr.Name) == wanted or string.lower(plr.DisplayName) == wanted or tostring(plr.UserId) == wanted then
            return plr
        end
    end
    return nil
end

-- name of the folder directly under workspace.Bricks that holds this brick (nil if it has none)
local function folderOwner(part, parentHint)
    local bricks = workspace:FindFirstChild("Bricks")
    local node = part.Parent or parentHint
    while node and node.Parent ~= bricks do
        node = node.Parent
    end
    return bricks and node and node.Name or nil
end

-- true when the brick sits in the folder of a player other than me
local function otherPlayersBlock(part)
    local holder = folderOwner(part)
    return holder ~= nil and holder ~= LocalPlayer.Name and Players:FindFirstChild(holder) ~= nil
end

-- turns a name / user id / player object into a Player in this server (or nil)
local function playerFromValue(v)
    if v == nil then return nil end
    if typeof(v) == "Instance" then
        if v:IsA("Player") then return v end
        return findPlayerByName(v.Name)
    end
    if type(v) == "number" then
        return Players:GetPlayerByUserId(v)
    end
    if type(v) == "string" and v ~= "" then
        return findPlayerByName(v)
    end
    return nil
end

local VALUE_CLASSES = { StringValue = true, ObjectValue = true, IntValue = true, NumberValue = true }
local OWNER_CHILD_NAMES = {
    "Owner", "Creator", "Player", "Builder", "User", "UserId", "Plr", "OwnerId", "OwnerName", "PlayerName",
    "owner", "creator", "player", "builder",
}

-- everything on or above a brick that could say who built it:
-- { key = where it was found, value = what it says }. Keys describe the place, not the player:
--   "L1.Name"  name of the folder directly under Bricks     "L2.Name"  the next folder down ...
--   "L1@Owner" attribute of that folder                     "L1/ObjectValue:Owner" a value inside it
--   "self.Name" / "self@X" / "self/StringValue:X"  the same, on the brick itself
local function ownerCandidates(part, parentHint)
    local list = {}
    local function add(key, value)
        if value ~= nil and value ~= "" then
            table.insert(list, { key = key, value = value })
        end
    end
    local bricks = workspace:FindFirstChild("Bricks")
    local chain = {}
    local node = part.Parent or parentHint -- a removed block has no Parent any more, use where it was
    while node and node ~= bricks and node ~= workspace and node ~= game do
        table.insert(chain, 1, node)
        node = node.Parent
    end
    for level, container in ipairs(chain) do
        local prefix = "L" .. level
        add(prefix .. ".Name", container.Name)
        for attr, value in pairs(container:GetAttributes()) do
            add(prefix .. "@" .. attr, value)
        end
        for _, childName in ipairs(OWNER_CHILD_NAMES) do
            local child = container:FindFirstChild(childName)
            if child and VALUE_CLASSES[child.ClassName] then
                add(prefix .. "/" .. child.ClassName .. ":" .. child.Name, child.Value)
            end
        end
    end
    for attr, value in pairs(part:GetAttributes()) do
        add("self@" .. attr, value)
    end
    for _, child in ipairs(part:GetChildren()) do
        if VALUE_CLASSES[child.ClassName] then
            add("self/" .. child.ClassName .. ":" .. child.Name, child.Value)
        end
    end
    add("self.Name", part.Name)
    return list
end

-- where a block is / was, also for blocks that were just removed
local function partPath(part, parentHint)
    if part.Parent then
        return part:GetFullName()
    end
    if parentHint then
        return parentHint:GetFullName() .. "." .. part.Name .. " (already removed)"
    end
    return part.Name .. " (already removed, no parent known)"
end

local function describeCandidates(part, parentHint)
    local bits = {}
    for i, cand in ipairs(ownerCandidates(part, parentHint)) do
        if i > 8 then
            table.insert(bits, "...")
            break
        end
        table.insert(bits, cand.key .. "=" .. tostring(cand.value))
    end
    if #bits == 0 then
        return "nothing (" .. partPath(part, parentHint) .. ")"
    end
    return table.concat(bits, ", ") .. " (" .. partPath(part, parentHint) .. ")"
end

local ownerVotes = {}   -- [key] = { hits, seen, tHits, tSeen }  (t = ground truth from watching builders)
local ownerScheme = nil -- { key, source }: the place that holds the owner in this game
local builtBy = setmetatable({}, { __mode = "k" }) -- [BasePart] = the player I saw building it
local buildSeen = {}    -- [Player] = last time a Build tool was seen on them

local function voteForKeys(part, truth)
    for _, cand in ipairs(ownerCandidates(part)) do
        local v = ownerVotes[cand.key]
        if not v then
            v = { hits = 0, seen = 0, tHits = 0, tSeen = 0 }
            ownerVotes[cand.key] = v
        end
        local plr = playerFromValue(cand.value)
        if truth then
            v.tSeen = v.tSeen + 1
            if plr == truth then v.tHits = v.tHits + 1 end
        else
            v.seen = v.seen + 1
            if plr then v.hits = v.hits + 1 end
        end
    end
end

-- the winner is the place that matched the people I SAW building; if I saw nobody build yet,
-- it is the place that names a player in this server most often
local function pickOwnerScheme()
    local bestKey, bestScore, source
    for key, v in pairs(ownerVotes) do
        if v.tHits >= 2 and v.tHits / v.tSeen >= 0.6 then
            local score = v.tHits / v.tSeen + v.tHits * 0.001
            if not bestScore or score > bestScore then
                bestKey, bestScore, source = key, score, "watching players build"
            end
        end
    end
    if not bestKey then
        bestScore = nil
        for key, v in pairs(ownerVotes) do
            if v.hits >= 2 then
                local score = v.hits + v.hits / math.max(1, v.seen)
                if not bestScore or score > bestScore then
                    bestKey, bestScore, source = key, score, "names found on existing blocks"
                end
            end
        end
    end
    local oldKey = ownerScheme and ownerScheme.key
    if bestKey then
        ownerScheme = { key = bestKey, source = source }
    else
        ownerScheme = nil
    end
    return oldKey
end

local function describeKey(key)
    local level, rest = string.match(key, "^L(%d+)(.*)$")
    local where
    if level then
        where = "folder level " .. level .. " under Bricks"
    else
        rest = string.match(key, "^self(.*)$") or ""
        where = "the brick itself"
    end
    if string.sub(rest, 1, 5) == ".Name" then
        return "the name of " .. where
    elseif string.sub(rest, 1, 1) == "@" then
        return "attribute '" .. string.sub(rest, 2) .. "' of " .. where
    elseif string.sub(rest, 1, 1) == "/" then
        return "the value '" .. string.sub(rest, 2) .. "' inside " .. where
    end
    return key
end

local function reportOwnerScheme()
    if ownerScheme then
        local v = ownerVotes[ownerScheme.key]
        log("OWNER RULE: the owner is stored as " .. describeKey(ownerScheme.key) .. " [" .. ownerScheme.key .. "], learned from "
            .. ownerScheme.source .. " (" .. v.hits .. "/" .. v.seen .. " blocks, " .. v.tHits .. "/" .. v.tSeen .. " watched)", LOGC.good)
    else
        log("OWNER RULE: not found yet. I'll learn it by watching players build; /test assumes blocks are yours.", LOGC.bad)
    end
    local ranked = {}
    for key, v in pairs(ownerVotes) do
        if v.hits > 0 or v.tHits > 0 then
            table.insert(ranked, { key = key, v = v })
        end
    end
    table.sort(ranked, function(a, b)
        return (a.v.hits + a.v.tHits * 3) > (b.v.hits + b.v.tHits * 3)
    end)
    for i, item in ipairs(ranked) do
        if i > 4 then break end
        log("   candidate " .. item.key .. ": " .. item.v.hits .. "/" .. item.v.seen .. " blocks name a player, "
            .. item.v.tHits .. "/" .. item.v.tSeen .. " watched builds agree", LOGC.dim)
    end
end

-- no owner is online? then check whether a place holds real usernames at all
local function learnFromOfflineNames(sample)
    local distinct = {}
    for _, part in ipairs(sample) do
        for _, cand in ipairs(ownerCandidates(part)) do
            if type(cand.value) == "string" and cand.key ~= "self.Name" then
                local d = distinct[cand.key]
                if not d then
                    d = { list = {}, set = {} }
                    distinct[cand.key] = d
                end
                if not d.set[cand.value] and #d.list < 10 then
                    d.set[cand.value] = true
                    table.insert(d.list, cand.value)
                end
            end
        end
    end
    local checked = 0
    for key, d in pairs(distinct) do
        if #d.list >= 2 and checked < 40 then
            local valid = 0
            for _, name in ipairs(d.list) do
                checked = checked + 1
                local ok, id = pcall(function()
                    return Players:GetUserIdFromNameAsync(name)
                end)
                if ok and id then valid = valid + 1 end
            end
            if valid >= 2 and valid / #d.list >= 0.6 then
                local v = ownerVotes[key]
                if v then v.hits = v.hits + valid + 1 end
                log("'" .. key .. "' holds real usernames (" .. valid .. "/" .. #d.list .. " checked)", LOGC.info)
            end
        end
    end
end

local function learnOwners(sample)
    for _, v in pairs(ownerVotes) do
        v.hits, v.seen = 0, 0
    end
    for _, part in ipairs(sample) do
        voteForKeys(part, nil)
    end
    pickOwnerScheme()
    if not ownerScheme and #sample > 0 then
        learnFromOfflineNames(sample)
        pickOwnerScheme()
    end
    log("learned from " .. #sample .. " sample blocks", LOGC.info)
    reportOwnerScheme()
end

local function collectOwnerSample()
    local bricks = workspace:FindFirstChild("Bricks")
    local all = {}
    if bricks then
        for _, d in ipairs(bricks:GetDescendants()) do
            if d:IsA("BasePart") then
                table.insert(all, d)
            end
        end
    end
    local sample = {}
    local step = math.max(1, math.floor(#all / 600))
    for i = 1, #all, step do
        table.insert(sample, all[i])
    end
    return sample
end

-- who owns this brick? returns the player's name and the rule that said so.
-- 1) the player folder in workspace.Bricks. Only if the game has no such folders:
-- 2) the rule learned for this game  3) anything that names a player  4) who I saw building it
local function resolveOwner(part, parentHint, folder)
    local bricks = workspace:FindFirstChild("Bricks")
    folder = folder or folderOwner(part, parentHint)
    if folder and bricks then
        for _, plr in ipairs(Players:GetPlayers()) do
            if bricks:FindFirstChild(plr.Name) then
                return folder, "workspace.Bricks." .. folder
            end
        end
    end
    local cands = ownerCandidates(part, parentHint)
    if ownerScheme then
        for _, cand in ipairs(cands) do
            if cand.key == ownerScheme.key then
                local plr = playerFromValue(cand.value)
                if plr then
                    return plr.Name, "learned rule " .. cand.key
                end
                return tostring(valueToPlayerName(cand.value) or cand.value), "learned rule " .. cand.key .. " (not in the server)"
            end
        end
    end
    for _, cand in ipairs(cands) do
        local plr = playerFromValue(cand.value)
        if plr then
            return plr.Name, "found at " .. cand.key
        end
    end
    local seenBuilding = builtBy[part]
    if seenBuilding then
        return seenBuilding.Name, "I saw them build it"
    end
    return nil, nil
end

-- a new block appeared: if exactly one player had a Build tool out, they built it. That is
-- ground truth, so it teaches me where this game keeps the owner.
local function noteBuilder(part)
    if not part:IsA("BasePart") then return end
    spawnFn(function()
        waitFn(0.5) -- let the server finish tagging the new block
        if not alive or not part.Parent then return end
        local now = tick()
        local only, count = nil, 0
        for _, plr in ipairs(Players:GetPlayers()) do
            local seen = buildSeen[plr]
            if seen and now - seen <= 3 then
                only = plr
                count = count + 1
            end
        end
        if count ~= 1 then return end
        builtBy[part] = only
        voteForKeys(part, only)
        local oldKey = pickOwnerScheme()
        if ownerScheme and ownerScheme.key ~= oldKey then
            log("OWNER RULE updated while watching " .. only.Name .. " build: " .. describeKey(ownerScheme.key) .. " [" .. ownerScheme.key .. "]", LOGC.good)
        end
    end)
end

------------------------------------------------------------------------
-- BLACK BOX MEMORY
------------------------------------------------------------------------
-- A live copy of how every brick looks, kept up to date for as long as the brick exists.
-- When a block is deleted the script reads this copy, never the half-deleted block, so a
-- delete animation (fading, shrinking, flashing) can't corrupt what is remembered.
local TRACKED_PROPS = {
    Position = true, Size = true, CFrame = true, Orientation = true, Color = true, BrickColor = true,
    Material = true, Shape = true, Transparency = true, Reflectance = true, CanCollide = true,
    Anchored = true,
}

local shadow = {}        -- [BasePart] = { latest, stable, changedAt, conn }
local recentBricks = {}  -- bricks that just appeared, so I can find the block my build placed
local claimedParts = setmetatable({}, { __mode = "k" })

local function readProps(part)
    return {
        pos = part.Position,
        size = part.Size,
        cframe = part.CFrame,
        color = part.Color,
        mat = part.Material,
        shape = part:IsA("Part") and part.Shape or nil,
        class = part.ClassName,
        transparency = part.Transparency,
        reflectance = part.Reflectance,
        canCollide = part.CanCollide,
        anchored = part.Anchored,
    }
end

-- same colour, material, collision, anchoring and see-through-ness
function Fix.sameLook(a, b)
    return not colorsDiffer(a.color, b.color) and a.mat == b.mat and a.canCollide == b.canCollide
        and a.anchored == b.anchored and math.abs(a.transparency - b.transparency) <= 0.01
        and math.abs(a.reflectance - b.reflectance) <= 0.01
end

-- workspace.AutoFixOwned/<owner>: the blocks I rebuilt, listed under who they really belong to
function Fix.ownerOf(part)
    local value = Fix.entries[part]
    return value and value.Parent and value.Parent.Name or nil
end

function Fix.unregister(part)
    local value = Fix.entries[part]
    if value then
        value:Destroy()
        Fix.entries[part] = nil
    end
end

function Fix.register(part, owner)
    if owner == LocalPlayer.Name or folderOwner(part) ~= LocalPlayer.Name then return end
    local root = workspace:FindFirstChild("AutoFixOwned")
    if not root then
        root = Instance.new("Folder")
        root.Name = "AutoFixOwned"
        root.Parent = workspace
    end
    local mine = root:FindFirstChild(owner)
    if not mine then
        mine = Instance.new("Folder")
        mine.Name = owner
        mine.Parent = root
    end
    Fix.unregister(part)
    local value = Instance.new("ObjectValue")
    value.Name = "Block"
    value.Value = part
    value.Parent = mine
    Fix.entries[part] = value
end

-- after running the script again in the same server, the list is still there
function Fix.loadRegistry()
    local root = workspace:FindFirstChild("AutoFixOwned")
    if not root then return 0 end
    local count = 0
    for _, owned in ipairs(root:GetChildren()) do
        for _, value in ipairs(owned:GetChildren()) do
            local part = value.Value
            if part and part.Parent then
                Fix.entries[part] = value
                count = count + 1
            else
                value:Destroy()
            end
        end
    end
    return count
end

-- start remembering a brick. isNew = it appeared after the script started
local function trackBrick(part, isNew)
    if not part:IsA("BasePart") or shadow[part] then return end
    local entry = { latest = readProps(part), changedAt = isNew and tick() or 0, parent = part.Parent }
    entry.owner = folderOwner(part)
    entry.born = isNew and tick() or 0
    if not isNew then
        entry.stable = entry.latest
    end
    shadow[part] = entry
    entry.conn = part.Changed:Connect(function(prop)
        if prop == "Parent" then
            if part.Parent then
                entry.parent = part.Parent -- never overwritten with nil, so the owner folder survives the removal
                entry.owner = folderOwner(part) or entry.owner
            end
            return
        end
        if not TRACKED_PROPS[prop] then return end
        local now = tick()
        if now - entry.changedAt >= CONFIG.STABLE_TIME then
            entry.stable = entry.latest -- the look before this change had been steady, keep it
        end
        local before = entry.latest
        entry.latest = readProps(part)
        entry.changedAt = now
        if Fix.onLook and not Fix.sameLook(before, entry.latest) then
            Fix.onLook(part, before)
        end
    end)
    if isNew then
        table.insert(recentBricks, { part = part, t = tick() })
        if #recentBricks > 400 then
            table.remove(recentBricks, 1)
        end
    end
end

local function untrackBrick(part)
    local entry = shadow[part]
    if entry then
        if entry.conn then
            entry.conn:Disconnect()
        end
        shadow[part] = nil
    end
    proxyOwners[part] = nil
    proxyRecs[part] = nil
    claimedParts[part] = nil
    Fix.unregister(part)
    Fix.clean[part], Fix.mine[part], Fix.guard[part] = nil, nil, nil
end

local function propsFromRecord(rec)
    return {
        pos = rec.pos, size = rec.size, cframe = rec.cframe, color = rec.color, mat = rec.mat,
        shape = rec.shape, class = rec.class, transparency = rec.transparency,
        reflectance = rec.reflectance, canCollide = rec.canCollide, anchored = rec.anchored,
    }
end

-- clears everything about earlier repair attempts (used for fresh records and for retries)
local function resetRecord(rec)
    rec.done, rec.shaped = false, false
    if rec.part and not rec.part.Parent then rec.part = nil end -- a half finished block is reused
    rec.buildTries = 0
    rec.notes = {}
end

-- a memory record from a remembered look
function Fix.newRecord(props, source, ownerName)
    local rec = {
        pos = props.pos,
        size = props.size,
        cframe = props.cframe,
        color = props.color,
        mat = props.mat,
        shape = props.shape,
        class = props.class,
        transparency = props.transparency,
        reflectance = props.reflectance,
        canCollide = props.canCollide,
        anchored = props.anchored,
        source = source,
        owner = ownerName,
        kind = "delete",
    }
    -- small or odd-sized blocks are rebuilt from "detailed" blocks
    for _, axis in ipairs({ "X", "Y", "Z" }) do
        local n = rec.size[axis]
        if n < 3.99 or math.abs(n / 4 - math.floor(n / 4 + 0.5)) > 0.01 then rec.detailed = true end
    end
    resetRecord(rec)
    return rec
end

-- what the deleted block looked like, taken from memory
local function snapshotBrick(part, ownerName)
    local props, source
    local original = proxyRecs[part]
    local entry = shadow[part]
    if Fix.clean[part] then
        props, source = Fix.clean[part], "look from before it was painted"
    elseif original then
        props, source = propsFromRecord(original), "original memory of a block I rebuilt"
    elseif entry and tick() - entry.changedAt < CONFIG.STABLE_TIME then
        -- it was still changing when it disappeared (maybe a delete animation): trust the settled look
        if entry.stable then
            props, source = entry.stable, "settled memory (it was changing when deleted)"
        else
            props, source = entry.latest, "latest memory (brand new block)"
        end
    else
        props, source = readProps(part), "live read"
    end
    local rec = Fix.newRecord(props, source, ownerName)
    local touched = Fix.ledger[part]
    if touched and not original then -- I had switched its collision off: remember how it really was
        rec.color, rec.mat, rec.canCollide = touched.color, touched.mat, touched.canCollide
    end
    return rec
end

local function describeRecord(rec)
    local c = rec.color
    return rec.mat.Name .. ", color " .. math.floor(c.R * 255 + 0.5) .. "," .. math.floor(c.G * 255 + 0.5) .. "," .. math.floor(c.B * 255 + 0.5)
        .. ", size " .. string.format("%.1f x %.1f x %.1f", rec.size.X, rec.size.Y, rec.size.Z)
        .. (rec.shape and (", shape " .. rec.shape.Name) or "")
        .. " [" .. rec.source .. "]"
end

------------------------------------------------------------------------
-- AUTO FIX (rebuild with Build + Shape + Paint)
------------------------------------------------------------------------
local function myRoot()
    local char = LocalPlayer.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

Fix.FACES = {
    { axis = "X", lo = Enum.NormalId.Left, hi = Enum.NormalId.Right },
    { axis = "Y", lo = Enum.NormalId.Bottom, hi = Enum.NormalId.Top },
    { axis = "Z", lo = Enum.NormalId.Front, hi = Enum.NormalId.Back },
}
Fix.STYLES = { "face", "ground", "face+me", "ground+me" }
-- the paint words that might switch collision. Whichever really works is remembered.
Fix.OFF_WORDS = { "collide", "uncollide", "nocollide", "no collide", "non collide", "cancollide" }
Fix.ON_WORDS = { "uncollide", "collide", "solid" }

function Fix.bounds(pos, size)
    return pos - size / 2, pos + size / 2
end

-- true when the boxes share more than "slack" on every axis (negative slack = touching / near counts)
function Fix.overlaps(aLo, aHi, bLo, bHi, slack)
    for _, f in ipairs(Fix.FACES) do
        local a = f.axis
        if math.min(aHi[a], bHi[a]) - math.max(aLo[a], bLo[a]) <= slack then return false end
    end
    return true
end

function Fix.nearby(pos, size)
    local out = {}
    local bricks = workspace:FindFirstChild("Bricks")
    if not bricks then return out end
    overlap.FilterType = Enum.RaycastFilterType.Include
    overlap.FilterDescendantsInstances = { bricks }
    for _, p in ipairs(workspace:GetPartBoundsInRadius(pos, size.Magnitude / 2 + 0.5, overlap)) do
        if p:IsA("BasePart") then table.insert(out, p) end
    end
    return out
end

-- one block belongs to one memory record, so two records can never fight over it
function Fix.claim(rec, part)
    claimedParts[part] = true
    rec.part = part
    rec.seenPos, rec.seenSize = part.Position, part.Size
    proxyOwners[part] = rec.owner
    proxyRecs[part] = rec
    Fix.mine[part] = tick()
    Fix.register(part, rec.owner)
end

-- a block of mine that appeared since "since", close to where this record belongs
function Fix.newBlock(rec, since)
    local lo, hi = Fix.bounds(rec.pos, rec.size)
    for i = #recentBricks, 1, -1 do
        local item = recentBricks[i]
        if item.t < since then break end
        local p = item.part
        if p.Parent and not claimedParts[p] and not otherPlayersBlock(p) then
            local pLo, pHi = Fix.bounds(p.Position, p.Size)
            if Fix.overlaps(lo, hi, pLo, pHi, -4) then return p end
        end
    end
    return nil
end

function Fix.partOf(rec)
    local part = rec.part
    if part and part.Parent then return part end
    rec.part = nil
    if part and rec.lastOpAt then -- the server may have swapped the block for a new one
        local swapped = Fix.newBlock(rec, rec.lastOpAt - 0.2)
        if swapped then
            Fix.claim(rec, swapped)
            return swapped
        end
    end
    return nil
end

-- the exact same block (place AND size) is already there
function Fix.standing(rec)
    for _, p in ipairs(Fix.nearby(rec.pos, rec.size)) do
        if p ~= rec.removePart and (p.Position - rec.pos).Magnitude <= 0.1 and (p.Size - rec.size).Magnitude <= 0.1 then
            return p
        end
    end
    return nil
end

function Fix.waitFor(condition)
    local deadline = tick() + CONFIG.OP_WAIT
    repeat
        waitFn(0.05)
        if condition() then return true end
    until tick() >= deadline
    return false
end

------------------------------ paint and collision ------------------------------
function Fix.paint(part, color, word, tools, try)
    local root = myRoot()
    local hit = (try % 2 == 1 and root) and root.Position or part.Position
    if proxyRecs[part] then proxyRecs[part].lastOpAt = tick() end
    Fix.mine[part] = tick()
    pcall(function()
        tools.paint:FireServer(part, Enum.NormalId.Top, hit, "both 🤝", color, word, "")
    end)
end

function Fix.setCollide(part, on, tools)
    if not part.Parent then return false end
    if part.CanCollide == on then return true end
    local key = on and "on" or "off"
    local failKey = key .. ":" .. tostring(folderOwner(part))
    if not tools.paint or Fix.failed[failKey] then return false end
    local words, added = {}, {}
    local function add(word)
        if word and not added[word] then
            added[word] = true
            table.insert(words, word)
        end
    end
    add(Fix.learned[key])
    for _, word in ipairs(on and Fix.ON_WORDS or Fix.OFF_WORDS) do add(word) end
    if on then add(materialCandidates(part.Material)[1]) end -- painting a normal material may restore it
    for try = 1, 2 do
        for _, word in ipairs(words) do
            Fix.paint(part, part.Color, word, tools, try)
            if Fix.waitFor(function() return part.CanCollide == on end) then
                if Fix.learned[key] ~= word then
                    Fix.learned[key] = word
                    log("learned: paint '" .. word .. "' turns collision " .. key, LOGC.good)
                end
                return true
            end
        end
    end
    Fix.failed[failKey] = true
    log("none of my paint words turned collision " .. key .. ". Tried: " .. table.concat(words, ", "), LOGC.bad)
    return false
end

function Fix.collisionOff(part, tools)
    if not part.Parent or not part.CanCollide then return false end
    local rec = proxyRecs[part]
    if rec then
        Fix.ledger[part] = { canCollide = rec.canCollide, color = rec.color, mat = rec.mat }
    elseif not Fix.ledger[part] then
        -- written down BEFORE touching it, so it can always be put back
        Fix.ledger[part] = { canCollide = true, color = part.Color, mat = part.Material }
    end
    return Fix.setCollide(part, false, tools)
end

-- collision off on whatever is in the way, never on another player's blocks. returns how many
function Fix.clearWay(rec, tools, alsoTouching)
    local lo, hi = Fix.bounds(rec.pos, rec.size)
    local list = Fix.nearby(rec.pos, rec.size)
    if rec.part and rec.part.Parent then table.insert(list, 1, rec.part) end
    local count = 0
    for _, p in ipairs(list) do
        local holder = folderOwner(p)
        local someoneElse = holder and holder ~= rec.owner and holder ~= LocalPlayer.Name and Players:FindFirstChild(holder)
        local pLo, pHi = Fix.bounds(p.Position, p.Size)
        if not someoneElse and (p == rec.part or Fix.overlaps(lo, hi, pLo, pHi, alsoTouching and -0.05 or 0.02)) then
            if Fix.collisionOff(p, tools) then count = count + 1 end
        end
    end
    if count > 0 then
        log("turned collision off on " .. count .. " block(s) to make room at (" .. fmtPos(rec.pos) .. ")", LOGC.info)
    end
    return count
end

-- puts collision (and the look) back on everything I touched. returns the blocks I couldn't restore
function Fix.restore(tools)
    local list, stuck = {}, {}
    for part, was in pairs(Fix.ledger) do
        table.insert(list, { part = part, was = was })
    end
    Fix.failed = {}
    for _, item in ipairs(list) do
        local part, was = item.part, item.was
        if not part.Parent then
            Fix.ledger[part] = nil
        else
            local ok = Fix.setCollide(part, was.canCollide, tools)
            if ok and tools.paint and (colorsDiffer(part.Color, was.color) or part.Material ~= was.mat) then
                Fix.paint(part, was.color, materialCandidates(was.mat)[1], tools, 1)
                Fix.waitFor(function() return part.Material == was.mat and not colorsDiffer(part.Color, was.color) end)
                ok = Fix.setCollide(part, was.canCollide, tools)
            end
            if ok then
                Fix.ledger[part] = nil
            else
                table.insert(stuck, part)
            end
        end
    end
    return stuck
end

------------------------------ build ------------------------------
-- something touching the spot that a build can be aimed at
function Fix.support(rec)
    local lo, hi = Fix.bounds(rec.pos, rec.size)
    local best
    for _, p in ipairs(Fix.nearby(rec.pos, rec.size)) do
        if p ~= rec.part then
            local pLo, pHi = Fix.bounds(p.Position, p.Size)
            for _, f in ipairs(Fix.FACES) do
                local a = f.axis
                local shares = true
                for _, g in ipairs(Fix.FACES) do
                    local b = g.axis
                    if b ~= a and math.min(hi[b], pHi[b]) - math.max(lo[b], pLo[b]) <= 0.02 then shares = false end
                end
                local found
                if shares and math.abs(pHi[a] - lo[a]) < 0.05 then
                    found = { part = p, normal = f.hi, axis = a, plane = lo[a], order = (a == "Y") and 1 or 2 }
                elseif shares and math.abs(pLo[a] - hi[a]) < 0.05 then
                    found = { part = p, normal = f.lo, axis = a, plane = hi[a], order = (a == "Y") and 3 or 2 }
                end
                if found and (not best or found.order < best.order) then best = found end
            end
        end
    end
    return best
end

-- aim at the first grid cell inside the block's old space, so shaping only has to grow it
function Fix.buildArgs(style, rec, mode)
    local onFace = string.sub(style, 1, 4) == "face"
    local support = onFace and Fix.support(rec) or nil
    if onFace and not support then return nil end
    local lo = rec.pos - rec.size / 2
    local cell = (mode == "detailed") and (Fix.learned.cell or CONFIG.DETAIL_SIZE) or 4
    local point = {}
    for _, f in ipairs(Fix.FACES) do
        point[f.axis] = lo[f.axis] + math.min(cell, rec.size[f.axis]) / 2
    end
    if support then
        point[support.axis] = support.plane
        return support.part, support.normal, Vector3.new(point.X, point.Y, point.Z)
    end
    return workspace.Terrain, Enum.NormalId.Top, Vector3.new(point.X, lo.Y, point.Z)
end

function Fix.build(rec, tools)
    local modes = rec.detailed and { "detailed", "normal" } or { "normal", "detailed" }
    for _, mode in ipairs(modes) do
        local styles = { Fix.learned.style[mode] }
        for _, s in ipairs(Fix.STYLES) do
            if s ~= Fix.learned.style[mode] then table.insert(styles, s) end
        end
        for _, style in ipairs(styles) do
            local root = myRoot()
            if not state.enabled or not alive or not root then return nil end
            local target, normal, point = Fix.buildArgs(style, rec, mode)
            if target then
                local firedAt = tick()
                rec.buildTries = rec.buildTries + 1
                pcall(function()
                    if string.find(style, "+me", 1, true) then
                        tools.build:FireServer(target, normal, point, mode, root.Position)
                    else
                        tools.build:FireServer(target, normal, point, mode)
                    end
                end)
                local part
                Fix.waitFor(function()
                    part = Fix.newBlock(rec, firedAt)
                    return part ~= nil
                end)
                if part then
                    Fix.claim(rec, part)
                    rec.mode = mode
                    Fix.learned.style[mode] = style
                    if mode == "detailed" and not Fix.learned.cell then
                        Fix.learned.cell = part.Size.X
                        log("learned: a detailed block is " .. string.format("%.2f", part.Size.X) .. " studs", LOGC.good)
                    end
                    return part
                end
            end
        end
    end
    return nil
end

------------------------------ shape ------------------------------
-- the faces that still have to move. amount > 0 = grow that face outward
function Fix.ops(part, rec, step)
    local ops = {}
    local cLo, cHi = Fix.bounds(part.Position, part.Size)
    local tLo, tHi = Fix.bounds(rec.pos, rec.size)
    local small = step and (step * 0.5 + 0.01) or 0.05
    for _, f in ipairs(Fix.FACES) do
        local a = f.axis
        local dLo, dHi = cLo[a] - tLo[a], tHi[a] - cHi[a]
        if math.abs(dLo) > small then table.insert(ops, { f = f, side = "lo", amount = dLo }) end
        if math.abs(dHi) > small then table.insert(ops, { f = f, side = "hi", amount = dHi }) end
    end
    table.sort(ops, function(x, y) return x.amount > y.amount end) -- grow first, shrink after
    return ops
end

-- true when the block really has the old size and place
function Fix.exact(part, rec)
    return (part.Position - rec.pos).Magnitude <= 0.11 and (part.Size - rec.size).Magnitude <= 0.11
end

function Fix.shape(rec, tools)
    local visited, level, hitTry = {}, 0, 1
    for _ = 1, CONFIG.MAX_SHAPE_STEPS do
        local part = Fix.partOf(rec)
        if not part or not state.enabled or not alive then return false end
        local mode = rec.mode or "normal"
        local step = Fix.learned.step[mode]
        local ops = Fix.ops(part, rec, step)
        if #ops == 0 then return Fix.exact(part, rec) end
        if not tools.shape then return false end
        local spot = tostring(part.Position.X) .. tostring(part.Position.Y) .. tostring(part.Position.Z)
            .. "|" .. tostring(part.Size.X) .. tostring(part.Size.Y) .. tostring(part.Size.Z)
        visited[spot] = (visited[spot] or 0) + 1
        if visited[spot] > 6 then return false end -- going in circles
        local op = ops[1]
        local a, side = op.f.axis, op.side
        if Fix.learned.flip[a] then side = (side == "lo") and "hi" or "lo" end
        local clicks = 1
        if step then clicks = math.max(1, math.min(40, math.floor(math.abs(op.amount) / step + 0.5))) end
        local root = myRoot()
        local hit = (hitTry == 1 and root) and root.Position or part.Position
        local size0 = part.Size[a]
        local lo0 = part.Position[a] - size0 / 2
        local want = size0 + (op.amount > 0 and 1 or -1) * clicks * (step or 0)
        for _ = 1, clicks do
            rec.lastOpAt = tick()
            Fix.mine[part] = tick()
            pcall(function()
                tools.shape:FireServer(part, op.f[side], hit, op.amount > 0 and "increase" or "decrease")
            end)
            waitFn(CONFIG.EVENT_DELAY)
        end
        Fix.waitFor(function()
            if not part.Parent then return true end
            if step then return math.abs(part.Size[a] - want) < 0.01 end
            return math.abs(part.Size[a] - size0) > 0.001
        end)
        if part.Parent then
            local moved = math.abs(part.Size[a] - size0)
            if moved < 0.001 then
                if hitTry == 1 then
                    hitTry = 2 -- try the other hit point before deciding it is blocked
                else
                    local cleared = 0
                    while cleared == 0 and level < 2 do
                        level = level + 1
                        cleared = Fix.clearWay(rec, tools, level == 2)
                    end
                    if cleared == 0 then return false end
                    hitTry, visited = 1, {}
                end
            else
                if clicks == 1 and Fix.learned.step[mode] ~= moved then
                    Fix.learned.step[mode] = moved
                    log("learned: one resize click changes a " .. mode .. " block by " .. string.format("%.2f", moved) .. " studs", LOGC.good)
                end
                local loMoved = math.abs((part.Position[a] - part.Size[a] / 2) - lo0)
                if (op.side == "lo" and loMoved < moved * 0.25) or (op.side == "hi" and loMoved > moved * 0.75) then
                    Fix.learned.flip[a] = not Fix.learned.flip[a] -- the faces on this axis are the other way round
                end
            end
        end
    end
    return false
end

------------------------------ one block, then the whole batch ------------------------------
function Fix.rebuild(rec, tools)
    local part = Fix.partOf(rec)
    if not part then
        local there = Fix.standing(rec)
        if there then
            if claimedParts[there] or folderOwner(there) ~= LocalPlayer.Name then
                rec.done = true -- the owner (or someone) already put it back
                rec.notes.foreign = true
                return true
            end
            Fix.claim(rec, there)
            part = there
        end
    end
    if not part then
        part = Fix.build(rec, tools)
        for level = 1, 2 do
            if not part and Fix.clearWay(rec, tools, level == 2) > 0 then
                part = Fix.build(rec, tools)
            end
        end
        if not part then
            log("couldn't place the block at (" .. fmtPos(rec.pos) .. ") yet", LOGC.bad)
            return false
        end
    end
    if Fix.shape(rec, tools) then
        rec.shaped = true
        return true
    end
    log("couldn't shape the block at (" .. fmtPos(rec.pos) .. ") yet", LOGC.bad)
    return false
end

function Fix.colour(rec, tools)
    local part = Fix.partOf(rec)
    if not part or not tools.paint then return end
    local words, name = materialCandidates(rec.mat), materialName(rec.mat)
    local idx, ignored = 1, 0
    for try = 1, CONFIG.MAX_PAINT_TRIES do
        part = Fix.partOf(rec)
        if not part or not state.enabled or not alive then return end
        if part.Material == rec.mat and not colorsDiffer(part.Color, rec.color) then break end
        local word = words[((idx - 1) % #words) + 1]
        local color0, mat0 = part.Color, part.Material
        Fix.paint(part, rec.color, word, tools, try)
        Fix.waitFor(function() return part.Material ~= mat0 or colorsDiffer(part.Color, color0) end)
        if part.Material == rec.mat then
            if learnedMaterial[name] ~= word and word ~= materialMap[name] then
                log("learned: the paint tool calls " .. name .. " '" .. word .. "'", LOGC.good)
            end
            learnedMaterial[name] = word
        elseif part.Material ~= mat0 or colorsDiffer(part.Color, color0) then
            idx = idx + 1
        else
            ignored = ignored + 1
            if ignored >= 2 then idx, ignored = idx + 1, 0 end
        end
    end
    if not rec.canCollide then
        Fix.setCollide(part, false, tools) -- it had no collision before either
    elseif not part.CanCollide and not Fix.ledger[part] then
        Fix.setCollide(part, true, tools) -- someone painted its collision off
    end
end

-- the Delete tool's call format is not known for sure, so try likely ones until the block is gone
Fix.DELETE_FORMS = {
    function(part, hit) return part, Enum.NormalId.Top, hit end,
    function(part, hit) return part, hit end,
    function(part) return part end,
}

function Fix.remove(part)
    if not part.Parent then return true end
    local tool = findTool("Delete")
    local event = toolEvent(tool)
    if not event then
        log("can't delete: no Delete tool with a Script.Event", LOGC.bad)
        return false
    end
    Fix.removing[part] = true -- so my own delete is never counted as grief
    Fix.spoofUntil = tick() + 0.5
    spoofEquip(tool)
    local order = { Fix.learned.delete }
    for i = 1, #Fix.DELETE_FORMS do
        if i ~= Fix.learned.delete then table.insert(order, i) end
    end
    for try = 1, 2 do
        for _, i in ipairs(order) do
            if not part.Parent then return true end
            local root = myRoot()
            local hit = (try == 1 and root) and root.Position or part.Position
            Fix.mine[part] = tick()
            Fix.spoofUntil = tick() + 0.5
            pcall(function() event:FireServer(Fix.DELETE_FORMS[i](part, hit)) end)
            if Fix.waitFor(function() return not part.Parent end) then
                Fix.learned.delete = i
                return true
            end
        end
    end
    if part.Parent then Fix.removing[part] = nil end
    return not part.Parent
end

-- compares every rebuilt block with its memory. a block is "done" when its size and place are right
function Fix.audit(records)
    local perfect, shown = 0, 0
    for _, rec in ipairs(records) do
        local part = Fix.partOf(rec)
        local diffs = {}
        if rec.notes.foreign then
            rec.done = true
        elseif not part then
            diffs = { "still missing" }
            rec.done = false
        else
            rec.done = Fix.exact(part, rec)
            if not rec.done then table.insert(diffs, "size/position") end
            if colorsDiffer(part.Color, rec.color) then table.insert(diffs, "color") end
            if part.Material ~= rec.mat then table.insert(diffs, "material is " .. part.Material.Name .. " not " .. rec.mat.Name) end
            if part.CanCollide ~= rec.canCollide then table.insert(diffs, "collision") end
            if part.Anchored ~= rec.anchored then table.insert(diffs, "anchored") end
            if rec.kind == "paint" and (colorsDiffer(part.Color, rec.color) or part.Material ~= rec.mat) then
                rec.done = false
            end
            if rec.shape ~= nil and part:IsA("Part") and part.Shape ~= rec.shape then
                table.insert(diffs, "shape is " .. part.Shape.Name .. " not " .. rec.shape.Name .. " (no tool known for that)")
            end
            if rec.class and part.ClassName ~= rec.class then table.insert(diffs, "type (no tool known for that)") end
            if math.abs(part.Transparency - rec.transparency) > 0.01 then table.insert(diffs, "transparency") end
            if math.abs(part.Reflectance - rec.reflectance) > 0.01 then table.insert(diffs, "reflectance") end
        end
        if #diffs == 0 then
            perfect = perfect + 1
        elseif shown < 8 then
            shown = shown + 1
            log("AUDIT: block at (" .. fmtPos(rec.pos) .. "), size " .. string.format("%.1f x %.1f x %.1f", rec.size.X, rec.size.Y, rec.size.Z)
                .. ": " .. table.concat(diffs, ", "), LOGC.bad)
        end
    end
    log("AUDIT: " .. perfect .. "/" .. #records .. " blocks match my memory exactly", (perfect == #records) and LOGC.good or LOGC.bad)
    return perfect
end

local function repairRecords(records)
    local buildTool = findTool("Build")
    local paintTool = findTool("Paint")
    local shapeTool = findTool("Shape", "Resize")
    local tools = { build = toolEvent(buildTool), paint = toolEvent(paintTool), shape = toolEvent(shapeTool) }
    if not tools.build then
        notify("Auto Fix: couldn't find your Build tool, nothing was rebuilt.", "#FF0000", Color3.fromRGB(255, 0, 0))
        return 0, #records
    end

    -- bigger blocks first (they hold up the small ones), lower ones first when equal
    local order = {}
    for _, rec in ipairs(records) do table.insert(order, rec) end
    table.sort(order, function(a, b)
        local va, vb = a.size.X * a.size.Y * a.size.Z, b.size.X * b.size.Y * b.size.Z
        if math.abs(va - vb) > 0.001 then return va > vb end
        return a.pos.Y < b.pos.Y
    end)

    Fix.failed = {}
    Fix.busy = true
    log("repair: " .. #records .. " block(s), biggest first. tools: build=ok paint=" .. (tools.paint and "ok" or "MISSING")
        .. " resize=" .. (tools.shape and "ok" or "MISSING"), LOGC.info)

    local ok, err = pcall(function()
        spoofEquip(buildTool)
        spoofEquip(shapeTool)
        spoofEquip(paintTool)
        for _, rec in ipairs(order) do
            if rec.kind == "unanchor" and rec.removePart then
                if Fix.remove(rec.removePart) then
                    rec.removePart, rec.part = nil, nil
                else
                    rec.blocked = true -- never build a second copy next to the griefed one
                    notify("Couldn't delete the unanchored block at (" .. fmtPos(rec.removePart.Position)
                        .. "). Send a Cobalt capture of the Delete tool.", "#FF0000", Color3.fromRGB(255, 0, 0))
                end
            elseif rec.kind == "paint" and rec.part and rec.part.Parent then
                rec.shaped = true -- painted blocks only need their look back
            end
        end
        for round = 1, CONFIG.MAX_ROUNDS do
            local progress, left = 0, 0
            for _, rec in ipairs(order) do
                if not state.enabled or not alive then return end
                if not rec.done and not rec.shaped and not rec.blocked then
                    if Fix.rebuild(rec, tools) then progress = progress + 1 else left = left + 1 end
                end
            end
            log("round " .. round .. ": " .. progress .. " placed and shaped, " .. left .. " left", (left == 0) and LOGC.good or LOGC.info)
            if left == 0 or progress == 0 then break end
        end
        for _, rec in ipairs(order) do
            if not rec.done and not rec.blocked then
                Fix.colour(rec, tools)
                local part = rec.kind == "paint" and Fix.partOf(rec)
                if part then
                    local now = readProps(part)
                    now.canCollide, now.anchored = rec.canCollide, rec.anchored
                    -- painting could not bring the old look back: replace the block
                    if not Fix.sameLook(now, rec) and Fix.remove(part) then
                        rec.part, rec.shaped = nil, false
                        if Fix.rebuild(rec, tools) then Fix.colour(rec, tools) end
                    end
                end
            end
        end
    end)

    local stuck = Fix.restore(tools) -- always runs, even after an error or when switched off
    Fix.busy, Fix.spoofUntil = false, tick() + 0.3
    if #stuck > 0 then
        notify("Auto Fix: couldn't switch collision back on " .. #stuck .. " block(s), first one at (" .. fmtPos(stuck[1].Position)
            .. "). Please fix it with the paint tool.", "#FF0000", Color3.fromRGB(255, 0, 0))
    end
    if not ok then error(err, 0) end
    return Fix.audit(records), #records
end

------------------------------------------------------------------------
-- GRIEF TRACKING
------------------------------------------------------------------------
local function getPair(griefer, ownerName, kind)
    kind = kind or "delete"
    local key = tostring(griefer.UserId) .. ":" .. ownerName .. ":" .. kind
    local pair = pairsMap[key]
    if not pair then
        pair = {
            key = key,
            kind = kind,
            painted = {},        -- [block] = record, for paint grief
            griefer = griefer,
            ownerName = ownerName,
            count = 0,
            blocks = {},
            status = "counting", -- counting | queued | asking | approved | declined | dead
            windowCount = 0,     -- blocks counted in the current time window
            windowId = 0,        -- which window the remembered blocks belong to
            cooldownUntil = 0,   -- ignored until this time (after a window ran out)
            test = state.test,
            leftover = {},       -- remembered blocks that could not be rebuilt yet
            dirty = false,
            lastNotify = 0,
        }
        pairsMap[key] = pair
    end
    return pair
end

-- a window that ran out before reaching the limit was not a grief: forget the blocks counted in
-- it, drop the count, and ignore that player for COOLDOWN seconds
local function expireWindow(pair, now)
    if pair.status ~= "counting" or not pair.windowStart then return end
    local endsAt = pair.windowStart + CONFIG.COUNT_WINDOW
    if now <= endsAt then return end
    local keep = {}
    for _, rec in ipairs(pair.blocks) do
        if rec.windowId ~= pair.windowId then
            table.insert(keep, rec)
        end
    end
    pair.blocks = keep
    log(pair.griefer.Name .. " -> " .. pair.ownerName .. ": only " .. pair.windowCount .. "/" .. currentThreshold()
        .. " blocks in " .. CONFIG.COUNT_WINDOW .. "s, so that was not a grief. Counting again after a "
        .. CONFIG.COOLDOWN .. "s cooldown.", LOGC.dim)
    pair.windowStart = nil
    pair.windowCount = 0
    pair.cooldownUntil = endsAt + CONFIG.COOLDOWN
    pair.dirty = false
end

local function pairDetail(pair)
    local now = tick()
    if pair.status ~= "counting" then
        return pair.count .. " counted [" .. pair.status .. "]"
    end
    if pair.kind == "paint" then
        return #pair.blocks .. "/" .. CONFIG.PAINT_THRESHOLD .. " painted"
    end
    if pair.kind == "unanchor" then
        return #pair.blocks .. " unanchored, waiting for the owner"
    end
    if now < pair.cooldownUntil then
        return "cooldown " .. math.ceil(pair.cooldownUntil - now) .. "s"
    end
    if pair.windowStart then
        return pair.windowCount .. "/" .. currentThreshold() .. " in " .. math.floor(now - pair.windowStart) .. "/" .. CONFIG.COUNT_WINDOW .. "s"
    end
    return "idle"
end

-- is this block already in the ledger for this griefer/owner?
local function alreadyRemembered(pair, rec)
    for _, list in ipairs({ pair.blocks, pair.leftover, fixQueue }) do
        for _, r in ipairs(list) do
            -- same place AND same size: small blocks can sit very close to each other
            if (r.kind == nil or r.kind == "delete") and (r.pos - rec.pos).Magnitude < 0.05 and (r.size - rec.size).Magnitude < 0.05 then
                return true
            end
        end
    end
    return false
end

-- which player just used this tool? nearest one wins; if that is the owner it is not a grief.
-- returns the player (or nil), a short explanation, and true when it was the owner
local function findUser(pos, owner, seenList, toolName)
    local now = tick()
    local cands = {}
    for _, plr in ipairs(Players:GetPlayers()) do -- includes you
        local seen = seenList[plr]
        -- not when it is this script equipping your tool
        local scripted = plr == LocalPlayer and (Fix.busy or (seen or 0) <= Fix.spoofUntil)
        if seen and not scripted and now - seen <= CONFIG.ATTRIBUTION_WINDOW then
            local root = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
            table.insert(cands, {
                plr = plr,
                age = now - seen,
                dist = root and (root.Position - pos).Magnitude or math.huge,
            })
        end
    end
    if #cands == 0 then
        local held = {}
        for _, plr in ipairs(Players:GetPlayers()) do
            local tool = plr.Character and plr.Character:FindFirstChildOfClass("Tool")
            if tool then
                table.insert(held, plr.Name .. "=" .. tool.Name)
            end
        end
        return nil, "nobody had a " .. toolName .. " tool out in the last " .. CONFIG.ATTRIBUTION_WINDOW .. "s, so I can't tell who did it. Holding now: "
            .. (#held > 0 and table.concat(held, ", ") or "no tools seen")
    end
    -- someone holding the tool right now beats someone who only flashed it; then the nearest wins
    table.sort(cands, function(a, b)
        local aHold, bHold = a.age < 0.25, b.age < 0.25
        if aHold ~= bHold then return aHold end
        if a.dist ~= b.dist then return a.dist < b.dist end
        return a.age < b.age
    end)
    local bits = {}
    for i, c in ipairs(cands) do
        if i > 4 then break end
        local distText = (c.dist == math.huge) and "?" or tostring(math.floor(c.dist + 0.5))
        local how = (c.age < 0.25) and ("holding " .. toolName) or ("flashed " .. toolName .. " " .. string.format("%.1f", c.age) .. "s ago")
        table.insert(bits, c.plr.Name .. " " .. how .. ", " .. distText .. " studs")
    end
    local summary = table.concat(bits, "; ")
    local best = cands[1].plr
    if best == owner then
        return nil, owner.Name .. " (the owner) is the top " .. toolName .. " user, so I treat it as their own block [" .. summary .. "]", true
    end
    return best, toolName .. " users: " .. summary
end

local function findDeleter(pos, owner)
    return findUser(pos, owner, deleteSeen, "Delete")
end

-- forget a block that was waiting in a paint count
function Fix.forget(part)
    for _, pair in pairs(pairsMap) do
        local rec = pair.painted[part]
        if rec then
            pair.painted[part] = nil
            for i = #pair.blocks, 1, -1 do
                if pair.blocks[i] == rec then table.remove(pair.blocks, i) end
            end
        end
    end
end

-- the change is fine (owner, unknown, whitelisted...): the new look is the real one from now on
function Fix.accept(part, why)
    Fix.clean[part], Fix.guard[part] = nil, nil
    proxyRecs[part] = nil
    Fix.forget(part)
    if why then log("paint ignored: " .. why, LOGC.dim) end
end

-- a block's look changed: was it paint grief?
function Fix.judge(part)
    local clean = Fix.clean[part]
    if not clean or not part.Parent or not state.enabled or not alive then return end
    local now = readProps(part)
    if Fix.sameLook(clean, now) then -- painted back by hand
        Fix.clean[part] = nil
        Fix.forget(part)
        return
    end

    local entry = shadow[part]
    local folder = (entry and entry.owner) or folderOwner(part)
    local ownerName
    if Fix.ownerOf(part) and (folder == nil or folder == LocalPlayer.Name) then
        ownerName = Fix.ownerOf(part)
    else
        ownerName = resolveOwner(part, part.Parent, folder)
    end
    if not ownerName and state.test then ownerName = LocalPlayer.Name end
    local owner = ownerName and findPlayerByName(ownerName)
    if not owner then return Fix.accept(part, "can't tell who owns the block") end
    ownerName = owner.Name

    local selfTest = state.test and owner == LocalPlayer
    local griefer, why
    if selfTest then
        griefer, why = LocalPlayer, "/test mode"
    else
        griefer, why = findUser(part.Position, owner, Fix.paintSeen, "Paint")
    end
    if not griefer then return Fix.accept(part, why) end
    if whitelist[griefer.UserId] then return Fix.accept(part, griefer.Name .. " is whitelisted") end

    local unanchored = clean.anchored and not now.anchored
    local guard = Fix.guard[part]
    local guarded = guard and tick() <= guard.till
    if not unanchored and not guarded and owner == LocalPlayer and not selfTest then
        return Fix.accept(part, "one of your own blocks (type /test to count these)")
    end

    -- "Ask owner first" mode: an unanchored block waits for the owner's YES (unless it was just fixed)
    local askFirst = unanchored and state.unanchorAsk and not guarded
    local pair = getPair(griefer, ownerName, askFirst and "unanchor" or "paint")
    local rec = Fix.newRecord(clean, "look from before it was painted", ownerName)
    rec.pairKey = pair.key

    if askFirst then
        if pair.status == "declined" or pair.status == "dead" then
            return Fix.accept(part, "not tracking " .. griefer.Name .. " -> " .. ownerName .. " (owner said NO)")
        end
        if pair.painted[part] then return end -- this block is already waiting
        rec.kind, rec.removePart = "unanchor", part
        pair.painted[part] = rec
        pair.count = pair.count + 1
        if pair.status == "approved" then -- the owner already said YES a moment ago
            rec.urgent = true
            table.insert(fixQueue, rec)
            log("UNANCHORED: " .. griefer.Name .. " unanchored another of " .. ownerName .. "'s blocks, fixing it too", LOGC.count)
            return
        end
        table.insert(pair.blocks, rec)
        log("UNANCHORED: " .. griefer.Name .. " unanchored " .. ownerName .. "'s block at (" .. fmtPos(rec.pos) .. ") - asking the owner first. " .. why, LOGC.count)
        if state.notify then
            toast(griefer.Name .. " unanchored " .. ownerName .. "'s block. Asking the owner first.", Color3.fromRGB(255, 165, 0))
        end
        if pair.status == "counting" then
            pair.status = "queued"
            table.insert(askQueue, pair)
        end
        return
    end

    if unanchored then -- no permission needed: delete it and put a clean one back
        rec.kind, rec.removePart, rec.urgent = "unanchor", part, true
        Fix.forget(part)
        Fix.clean[part], Fix.guard[part] = nil, nil
        Fix.removing[part] = true -- if it falls out of the world first, that is not a second grief
        pair.count = pair.count + 1
        table.insert(fixQueue, rec)
        notify("⚠ " .. griefer.Name .. " UNANCHORED " .. ownerName .. "'s block. Deleting and rebuilding it now.", "#FF3333", Color3.fromRGB(255, 80, 80))
        if state.repairing then spawnFn(function() Fix.remove(part) end) end -- don't let it be dragged about
        return
    end

    if guarded then
        rec.kind, rec.part, rec.urgent = "paint", part, true
        Fix.guard[part] = nil
        table.insert(fixQueue, rec)
        log(griefer.Name .. " painted a fixed block again within " .. CONFIG.GUARD_TIME .. "s: repainting, no need to ask", LOGC.count)
        return
    end

    if pair.status == "declined" or pair.status == "dead" then
        return Fix.accept(part, "not tracking " .. griefer.Name .. " -> " .. ownerName .. " (owner said NO)")
    end
    if pair.painted[part] then return end -- this block is already counted
    rec.kind, rec.part = "paint", part
    pair.painted[part] = rec
    claimedParts[part] = true
    pair.count = pair.count + 1

    if pair.status == "approved" then
        table.insert(fixQueue, rec)
        log("PAINT GRIEF: " .. griefer.Name .. " painted another of " .. ownerName .. "'s blocks, fixing it too", LOGC.count)
        return
    end
    table.insert(pair.blocks, rec)
    local n, limit = #pair.blocks, CONFIG.PAINT_THRESHOLD
    log("PAINT GRIEF " .. n .. "/" .. limit .. ": " .. griefer.Name .. " painted " .. ownerName .. "'s block at (" .. fmtPos(rec.pos) .. ") - " .. why, LOGC.count)
    if state.notify then
        toast(griefer.Name .. " is paint griefing " .. ownerName .. ": " .. n .. "/" .. limit, Color3.fromRGB(255, 165, 0))
    end
    if pair.status == "counting" and n >= limit then
        pair.status = "queued"
        table.insert(askQueue, pair)
    end
end

Fix.onLook = function(part, before)
    if not state.enabled or not alive or not part.Parent or not isValidBrick(part) then return end
    if tick() - (Fix.mine[part] or 0) < CONFIG.OWN_OP_TIME then return end -- my own paint / resize
    local entry = shadow[part]
    if entry and tick() - entry.born < 1 then return end -- a brand new block still being set up
    Fix.clean[part] = Fix.clean[part] or before
    if Fix.judging[part] then return end
    Fix.judging[part] = true
    spawnFn(function()
        waitFn(CONFIG.PAINT_SETTLE)
        Fix.judging[part] = nil
        local ok, err = pcall(Fix.judge, part)
        if not ok then log("ERROR in the paint check: " .. tostring(err), LOGC.bad) end
    end)
end

local function handleRemoval(part)
    if not state.enabled or not alive then return end

    if Fix.removing[part] then -- I deleted it (or it is already being replaced)
        Fix.removing[part] = nil
        return
    end

    local guard = Fix.guard[part]
    if guard and tick() <= guard.till then -- deleted again right after a fix
        local owner = findPlayerByName(guard.rec.owner)
        local griefer, why, byOwner = findDeleter(part.Position, owner)
        if byOwner and not (state.test and owner == LocalPlayer) then
            log("not rebuilding: " .. why, LOGC.dim)
        elseif griefer and whitelist[griefer.UserId] then
            log("not rebuilding: " .. griefer.Name .. " is whitelisted", LOGC.dim)
        else
            local rec = guard.rec
            resetRecord(rec)
            rec.kind, rec.part, rec.removePart, rec.blocked, rec.urgent = "delete", nil, nil, nil, true
            table.insert(fixQueue, rec)
            log("deleted again within " .. CONFIG.GUARD_TIME .. "s of the fix: rebuilding, no need to ask", LOGC.count)
        end
        return
    end

    -- by the time a removal is reported the block's Parent is already nil, so use the remembered one
    local memory = shadow[part]
    local lastParent = memory and memory.parent

    if state.raw and (part:IsA("BasePart") or part:IsA("Model")) then
        log("removed: " .. part.ClassName .. " " .. partPath(part, lastParent), LOGC.dim)
    end
    if not part:IsA("BasePart") then return end

    -- a block I am painting / resizing right now can be replaced by the server: that is not grief
    local mine = proxyRecs[part]
    if mine and mine.lastOpAt and tick() - mine.lastOpAt < 1.5 then
        log("ignored: that block was replaced by my own paint / resize", LOGC.dim)
        return
    end
    if not isValidBrick(part) then
        log("ignored: '" .. part.Name .. "' is a sign / has a SurfaceGui", LOGC.dim)
        return
    end

    -- who owns it? (the rule is learned from how this game stores owners, see learnOwners)
    local folder = (memory and memory.owner) or folderOwner(part, lastParent)
    local ownerName, ownerRule
    local rebuilt = Fix.ownerOf(part)
    if rebuilt and (folder == nil or folder == LocalPlayer.Name) then
        ownerName, ownerRule = rebuilt, "my list of rebuilt blocks"
    else
        ownerName, ownerRule = resolveOwner(part, lastParent, folder)
    end
    local assumed = false
    if not ownerName then
        if state.test then
            ownerName = LocalPlayer.Name -- /test: nothing says who owns it, assume it is yours
            ownerRule = "assumed in /test mode"
            assumed = true
        else
            log("ignored: can't tell who owns it. I looked at: " .. describeCandidates(part, lastParent), LOGC.dim)
            return
        end
    end

    local owner = findPlayerByName(ownerName)
    if not owner then
        log("ignored: owner '" .. ownerName .. "' isn't a player in this server (left / not a player name) -> " .. partPath(part, lastParent), LOGC.dim)
        return
    end
    ownerName = owner.Name

    -- /test mode: your own deleted blocks count as grief done by "another you"
    local selfTest = state.test and owner == LocalPlayer
    if owner == LocalPlayer and not selfTest then
        log("ignored: one of your own blocks was removed (type /test to count these)", LOGC.dim)
        return
    end

    -- who deleted it?
    local griefer, why
    if selfTest then
        griefer = LocalPlayer
        why = assumed and "/test mode, no owner tag found so I assumed it's yours" or "/test mode, counting you as the griefer"
    else
        griefer, why = findDeleter(part.Position, owner)
        if griefer == LocalPlayer and folder == LocalPlayer.Name and not rebuilt then
            griefer, why = nil, "you deleted a block in your own folder"
        end
    end
    if not griefer then
        log("ignored: " .. why, LOGC.dim)
        return
    end
    if whitelist[griefer.UserId] then
        log("ignored: " .. griefer.Name .. " is whitelisted", LOGC.dim)
        return
    end

    local pair = getPair(griefer, ownerName)
    if pair.status == "declined" or pair.status == "dead" then
        log("ignored: not tracking " .. griefer.Name .. " -> " .. ownerName .. " (owner said NO, or tracking was reset)", LOGC.dim)
        return
    end

    -- the time window: first close one that ran out, then skip deletions during the cooldown
    local now = tick()
    if pair.status == "counting" then
        expireWindow(pair, now)
        if now < pair.cooldownUntil then
            log("ignored: " .. griefer.Name .. " -> " .. ownerName .. " is in the cooldown, counting again in "
                .. string.format("%.1f", pair.cooldownUntil - now) .. "s", LOGC.dim)
            return
        end
    end

    -- count it and remember it (what it looked like comes from the black box, see snapshotBrick)
    local rec = snapshotBrick(part, ownerName)
    rec.pairKey = pair.key
    if alreadyRemembered(pair, rec) then
        log("ignored: the block at (" .. fmtPos(rec.pos) .. ") is already in my memory", LOGC.dim)
        return
    end
    pair.count = pair.count + 1
    pair.dirty = true

    local note
    if pair.status == "approved" then
        table.insert(fixQueue, rec)
        note = ownerName .. " said YES earlier, rebuilding right away"
    else
        local limit = currentThreshold()
        if pair.status == "counting" then
            if not pair.windowStart then
                pair.windowId = pair.windowId + 1 -- a new window starts with this deletion
                pair.windowStart = now
                pair.windowCount = 0
            end
            pair.windowCount = pair.windowCount + 1
            rec.windowId = pair.windowId
        end
        table.insert(pair.blocks, rec)
        if pair.status == "counting" and pair.windowCount >= limit then
            local took = string.format("%.1f", now - pair.windowStart)
            pair.status = "queued"
            pair.windowStart = nil
            pair.windowCount = 0
            table.insert(askQueue, pair)
            note = limit .. " blocks in " .. took .. "s = GRIEF, going to ask " .. ownerName
            if state.notify then
                notify((pair.test and "[TEST] " or "") .. "⚠ " .. griefer.Name .. " is GRIEFING " .. ownerName .. "'s blocks: "
                    .. limit .. " deleted in " .. took .. "s.", "#FF3333", Color3.fromRGB(255, 80, 80))
            end
        elseif pair.status == "counting" then
            note = pair.windowCount .. "/" .. limit .. " in " .. string.format("%.1f", now - pair.windowStart)
                .. "s (window " .. CONFIG.COUNT_WINDOW .. "s)"
        else
            note = "waiting for " .. ownerName .. " to answer"
        end
    end
    log("COUNTED " .. pair.count .. ": " .. griefer.Name .. " deleted " .. ownerName .. "'s block at (" .. fmtPos(rec.pos)
        .. ") - " .. why .. "; owner from " .. ownerRule .. " [" .. note .. "]", LOGC.count)
    log("   remembered: " .. describeRecord(rec), LOGC.dim)
end

-- every removal passes through here: errors get logged, and the black box lets go of the block
local function onBrickRemoving(part)
    local ok, err = pcall(handleRemoval, part)
    if not ok then
        log("ERROR in the removal handler: " .. tostring(err), LOGC.bad)
    end
    Fix.forget(part)
    untrackBrick(part)
end

------------------------------------------------------------------------
-- ASKING THE OWNER
------------------------------------------------------------------------
local ANSWERS = { y = true, yes = true, n = false, no = false }

local function approvePair(pair)
    pair.status = "approved"
    for _, rec in ipairs(pair.blocks) do
        table.insert(fixQueue, rec)
    end
    pair.blocks = {}
    -- blocks from an earlier run that could not be finished get another try now
    for _, old in ipairs(pair.leftover) do
        resetRecord(old)
        table.insert(fixQueue, old)
    end
    pair.leftover = {}
    local what = (pair.kind == "paint") and "'s paint..." or (pair.kind == "unanchor") and "'s unanchored blocks..." or "'s deleted blocks..."
    notify(pair.ownerName .. " said YES. Fixing " .. pair.griefer.Name .. what, "#00FF00", Color3.fromRGB(0, 255, 0))
end

local function declinePair(pair)
    pair.status = "declined"
    for _, rec in ipairs(pair.blocks) do
        local held = rec.part or rec.removePart
        if (rec.kind == "paint" or rec.kind == "unanchor") and held then Fix.clean[held] = nil end -- keep the new look
    end
    pair.blocks, pair.painted = {}, {}
    notify(pair.ownerName .. " said NO. Letting " .. pair.griefer.Name .. " be.", "#FFA500", Color3.fromRGB(255, 165, 0))
end

local function onPlayerChat(plr, text)
    local pair = currentAsk
    if not pair or pair.status ~= "asking" then
        if plr == LocalPlayer then
            local k = string.gsub(string.lower(tostring(text)), "[^%a]", "")
            if ANSWERS[k] ~= nil then
                log('you typed "' .. tostring(text) .. '" but no question is waiting for an answer', LOGC.dim)
            end
        end
        return
    end
    if plr.Name ~= pair.ownerName then return end
    local key = string.gsub(string.lower(tostring(text)), "[^%a]", "")
    local answer = ANSWERS[key]
    if answer == nil then
        log(plr.Name .. ' said "' .. tostring(text) .. '" (not Y/N, still waiting)', LOGC.dim)
        return
    end
    log(plr.Name .. ' answered "' .. tostring(text) .. '" = ' .. (answer and "YES" or "NO"), LOGC.ask)
    if answer then
        approvePair(pair)
    else
        declinePair(pair)
    end
end

local function teleportToPlayer(plr)
    local deadline = tick() + 5
    while tick() < deadline do
        local mine = myRoot()
        local theirs = plr.Character and plr.Character:FindFirstChild("HumanoidRootPart")
        if mine and theirs then
            mine.CFrame = theirs.CFrame * CONFIG.TELEPORT_OFFSET
            mine.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
            return true
        end
        waitFn(0.25)
    end
    return false
end

local function resetAsk(pair)
    pair.status = "counting"
    pair.windowStart = nil
    pair.windowCount = 0
    pair.cooldownUntil = 0
end

-- "DisplayName (@username)" when they differ, so everybody knows who is meant
local function nameTag(plr)
    if plr.DisplayName ~= plr.Name then
        return plr.DisplayName .. " (@" .. plr.Name .. ")"
    end
    return plr.Name
end

local function askOwner(pair)
    local owner = Players:FindFirstChild(pair.ownerName)
    if not owner or not owner:IsA("Player") then
        pair.status = "dead"
        pair.blocks = {}
        return
    end

    local goToOwner = owner ~= LocalPlayer and CONFIG.TELEPORT_TO_OWNER
    if goToOwner and not teleportToPlayer(owner) then
        resetAsk(pair)
        notify("Couldn't reach " .. owner.Name .. ". Will ask again later.", "#FFA500", Color3.fromRGB(255, 165, 0))
        return
    end
    if goToOwner then
        log("teleported next to " .. owner.Name, LOGC.info)
    end
    waitFn(0.5)
    if not state.enabled or pair.status ~= "queued" then return end

    pair.status = "asking"
    pair.askedAt = tick()
    currentAsk = pair
    -- always a real message in Roblox chat, sent as you (also in /test mode), and it names the owner
    -- so everybody can see who is being asked
    local text = nameTag(owner) .. ", I have detected " .. nameTag(pair.griefer) .. " has been deleting your blocks. Should I fix it? Y/N"
    if #text > 195 then
        text = owner.Name .. ", I have detected " .. pair.griefer.Name .. " has been deleting your blocks. Should I fix it? Y/N"
    end
    if pair.kind == "paint" then
        text = nameTag(owner) .. " one of your builds has been paint griefed by " .. nameTag(pair.griefer) .. ". Should I fix it? Y/N?"
        if #text > 195 then
            text = owner.Name .. " one of your builds has been paint griefed by " .. pair.griefer.Name .. ". Should I fix it? Y/N?"
        end
    end
    if pair.kind == "unanchor" then
        text = nameTag(owner) .. " one of your builds has been unanchored by " .. nameTag(pair.griefer) .. ". Should I fix it? Y/N?"
        if #text > 195 then
            text = owner.Name .. " one of your builds has been unanchored by " .. pair.griefer.Name .. ". Should I fix it? Y/N?"
        end
    end
    local question = text
    local method = sendChat(text)
    if method then
        log("sent in Roblox chat (" .. method .. "): " .. text, LOGC.ask)
        toast("Asked in chat: " .. question, Color3.fromRGB(255, 255, 0))
    else
        notify("Couldn't send to Roblox chat (no chat channel), so only you see this: " .. question, "#FF0000", Color3.fromRGB(255, 0, 0))
    end

    while pair.status == "asking" and state.enabled and alive and tick() - pair.askedAt < CONFIG.ASK_TIMEOUT do
        waitFn(0.25)
    end

    if pair.status == "asking" then
        resetAsk(pair)
        notify(owner.Name .. " didn't answer. Blocks are still remembered; I'll ask again at the next grief.", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
    if currentAsk == pair then
        currentAsk = nil
    end
end

------------------------------------------------------------------------
-- WHITELIST
------------------------------------------------------------------------
local function setWhitelisted(plr, on)
    whitelist[plr.UserId] = on or nil
    if on then
        for key, pair in pairs(pairsMap) do
            if pair.griefer == plr then
                pair.status = "declined"
                pair.blocks = {}
                pairsMap[key] = nil
            end
        end
        notify(plr.Name .. " is whitelisted.", "#00FFFF", Color3.fromRGB(0, 255, 255))
    else
        notify(plr.Name .. " removed from the whitelist.", "#FFFFFF", Color3.new(1, 1, 1))
    end
end

------------------------------------------------------------------------
-- PLAYER HOOKS (Delete-tool tracking + chat replies)
------------------------------------------------------------------------
local refreshPlayerList -- set when the GUI is built

local onStateChanged = nil -- set when the GUI is built

-- secret command: /test (the Test button in the console does the same)
local lastTestToggle = 0
local function toggleTest(force)
    local now = tick()
    if not force and now - lastTestToggle < 2 then return end -- chat can report one message twice
    lastTestToggle = now
    state.test = not state.test
    resetTracking()
    if onStateChanged then onStateChanged() end
    if state.test then
        local extra = state.enabled and "" or " (Auto Fix is OFF, turn it on!)"
        notify("[TEST] ON. Delete " .. CONFIG.TEST_THRESHOLD .. " of your own blocks, then answer Y/N in chat." .. extra, "#FFFF00", Color3.fromRGB(255, 255, 0))
    else
        notify("[TEST] OFF.", "#FFFFFF", Color3.new(1, 1, 1))
    end
end

function Fix.setUnanchorMode(askFirst)
    state.unanchorAsk = askFirst
    if askFirst then
        notify("Unanchored blocks: ASK THE OWNER FIRST.", "#FFA500", Color3.fromRGB(255, 165, 0))
    else
        notify("Unanchored blocks: DON'T ASK (deleted and rebuilt right away).", "#00FF00", Color3.fromRGB(0, 255, 0))
    end
    if onStateChanged then onStateChanged() end
end

local function handleCommand(text)
    local trimmed = string.gsub(tostring(text), "^%s+", "")
    trimmed = string.gsub(trimmed, "%s+$", "")
    local lowered = string.lower(trimmed)
    if lowered == "/test" then
        log("command received: /test", LOGC.dim)
        toggleTest()
    elseif lowered == "/unanchor" then
        log("command received: /unanchor", LOGC.dim)
        Fix.setUnanchorMode(not state.unanchorAsk)
    end
end

local function hookPlayer(plr)
    if plr == LocalPlayer then return end
    track(plr.Chatted:Connect(function(msg)
        onPlayerChat(plr, msg)
    end))

    local function watchChar(char)
        local function check(child, announce)
            if child:IsA("Tool") and child.Name == "Delete" then
                deleteSeen[plr] = tick()
                if announce then
                    log(plr.Name .. " took out a Delete tool", LOGC.dim)
                end
            elseif child:IsA("Tool") and child.Name == "Build" then
                buildSeen[plr] = tick()
            elseif child:IsA("Tool") and child.Name == "Paint" then
                Fix.paintSeen[plr] = tick()
            end
        end
        for _, c in ipairs(char:GetChildren()) do check(c, false) end
        track(char.ChildAdded:Connect(function(c) check(c, true) end))
    end
    if plr.Character then watchChar(plr.Character) end
    track(plr.CharacterAdded:Connect(watchChar))
end

for _, plr in ipairs(Players:GetPlayers()) do
    hookPlayer(plr)
end
-- your own chat: /test command + your Y/N when you are testing on yourself
track(LocalPlayer.Chatted:Connect(function(msg)
    handleCommand(msg)
    onPlayerChat(LocalPlayer, msg)
end))
track(Players.PlayerAdded:Connect(function(plr)
    hookPlayer(plr)
    if refreshPlayerList then refreshPlayerList() end
end))
track(Players.PlayerRemoving:Connect(function(plr)
    deleteSeen[plr], Fix.paintSeen[plr] = nil, nil
    if refreshPlayerList then
        waitFn(0.1)
        refreshPlayerList()
    end
end))

-- keeps "who has a Delete tool out" fresh while it is equipped
track(RunService.Heartbeat:Connect(function()
    local now = tick()
    for _, plr in ipairs(Players:GetPlayers()) do
        local char = plr.Character
        local tool = char and char:FindFirstChild("Delete")
        if tool and tool:IsA("Tool") then
            deleteSeen[plr] = now
        end
        local painter = char and char:FindFirstChild("Paint")
        if painter and painter:IsA("Tool") then
            Fix.paintSeen[plr] = now
        end
        local builder = char and char:FindFirstChild("Build")
        if builder and builder:IsA("Tool") then
            buildSeen[plr] = now
        end
    end
end))

-- /test typed into the new chat bar (slash commands may not reach the other hooks)
pcall(function()
    track(TextChatService.SendingMessage:Connect(function(msg)
        handleCommand(msg.Text)
    end))
end)

-- owner replies when the new TextChatService is in use
pcall(function()
    if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
        track(TextChatService.MessageReceived:Connect(function(msg)
            local src = msg.TextSource
            if src then
                local plr = Players:GetPlayerByUserId(src.UserId)
                if plr then
                    onPlayerChat(plr, msg.Text)
                    if plr == LocalPlayer then
                        handleCommand(msg.Text)
                    end
                end
            end
        end))
    end
end)

------------------------------------------------------------------------
-- WORKERS
------------------------------------------------------------------------
-- asks owners one at a time
spawnFn(function()
    while alive do
        waitFn(0.25)
        if state.enabled and #askQueue > 0 then
            local pair = table.remove(askQueue, 1)
            if pair.status == "queued" then
                local ok, err = pcall(askOwner, pair)
                if not ok then
                    warn("[Auto Fix] ask failed: " .. tostring(err))
                    log("ERROR while asking: " .. tostring(err), LOGC.bad)
                    if pair.status == "queued" or pair.status == "asking" then
                        resetAsk(pair)
                    end
                end
            end
        end
    end
end)

-- rebuilds approved blocks, then goes idle until grief is detected again
spawnFn(function()
    while alive do
        waitFn(0.5)
        if state.enabled and not state.repairing and #fixQueue > 0 then
            state.repairing = true
            local queued
            local urgent = false
            repeat
                queued = #fixQueue
                for _, rec in ipairs(fixQueue) do
                    if rec.urgent then urgent = true end
                end
                if not urgent then waitFn(CONFIG.SETTLE_TIME) end
            until urgent or #fixQueue == queued or not alive
            local batch = fixQueue
            fixQueue = {}
            local ok, fixed, total = pcall(repairRecords, batch)
            if ok and total == 0 then
                log("nothing left to rebuild", LOGC.dim)
            elseif ok then
                local good = fixed == total
                notify("Auto Fix fixed " .. tostring(fixed) .. "/" .. tostring(total) .. " blocks exactly. Guarding them for " .. CONFIG.GUARD_TIME .. "s.",
                    good and "#00FF00" or "#FFA500",
                    good and Color3.fromRGB(0, 255, 0) or Color3.fromRGB(255, 165, 0))
            else
                warn("[Auto Fix] repair failed: " .. tostring(fixed))
                log("ERROR while rebuilding: " .. tostring(fixed), LOGC.bad)
            end

            -- nothing is forgotten: blocks that could not be finished wait for the next detection
            local kept = 0
            for _, rec in ipairs(batch) do
                if not rec.done then
                    local pair = pairsMap[rec.pairKey]
                    if pair then
                        table.insert(pair.leftover, rec)
                        kept = kept + 1
                    end
                end
            end
            if kept > 0 then
                log(kept .. " block(s) are still in my memory. I'll retry them the next time grief is detected.", LOGC.info)
            end

            -- guard what was fixed, then the owner's YES is used up
            local waiting = {}
            for _, rec in ipairs(fixQueue) do waiting[rec.pairKey or ""] = true end
            for _, rec in ipairs(batch) do
                rec.urgent = nil
                if rec.part then Fix.clean[rec.part] = nil end
                if rec.done and rec.part and rec.part.Parent and not rec.notes.foreign then
                    Fix.guard[rec.part] = { rec = rec, till = tick() + CONFIG.GUARD_TIME }
                end
                local pair = pairsMap[rec.pairKey]
                if pair then
                    pair.painted = {}
                    for _, waitingRec in ipairs(pair.blocks) do
                        local key = waitingRec.part or waitingRec.removePart
                        if (waitingRec.kind == "paint" or waitingRec.kind == "unanchor") and key then pair.painted[key] = waitingRec end
                    end
                    if pair.status == "approved" and not waiting[pair.key] then
                        pair.status = "counting"
                        pair.windowStart, pair.windowCount, pair.cooldownUntil = nil, 0, 0
                    end
                end
            end
            state.repairing = false
        end
    end
end)

-- closes time windows that ran out (not a grief), even when the player stops deleting
spawnFn(function()
    while alive do
        waitFn(0.5)
        if state.enabled then
            local now = tick()
            for _, pair in pairs(pairsMap) do
                expireWindow(pair, now)
            end
        end
    end
end)

-- the 6 second guard: repaint what gets damaged again, then let go
spawnFn(function()
    while alive do
        waitFn(0.5)
        if state.enabled and not state.repairing then
            local list = {}
            for part, guard in pairs(Fix.guard) do table.insert(list, { part = part, guard = guard }) end
            local ended = 0
            for _, item in ipairs(list) do
                local part, guard = item.part, item.guard
                if tick() > guard.till then
                    Fix.guard[part] = nil
                    ended = ended + 1
                elseif part.Parent and not Fix.clean[part] and tick() - (Fix.mine[part] or 0) >= CONFIG.OWN_OP_TIME
                    and not Fix.sameLook(readProps(part), guard.rec) then
                    Fix.clean[part] = propsFromRecord(guard.rec)
                    Fix.judge(part)
                end
            end
            if ended > 0 then
                log("guard over on " .. ended .. " block(s): a new grief needs the owner's YES again", LOGC.info)
            end
        end
    end
end)

-- "Notify grief" alerts: a player who is deleting fast (limit and window are in CONFIG)
spawnFn(function()
    while alive do
        waitFn(1)
        if state.enabled and state.notify then
            local now = tick()
            for _, pair in pairs(pairsMap) do
                if pair.dirty and pair.status == "counting" and pair.windowStart
                    and pair.windowCount >= CONFIG.NOTIFY_FROM
                    and now - pair.lastNotify >= CONFIG.NOTIFY_INTERVAL
                    and not whitelist[pair.griefer.UserId] then
                    pair.dirty = false
                    pair.lastNotify = now
                    notify((pair.test and "[TEST] " or "") .. "⚠ " .. pair.griefer.Name .. " is deleting " .. pair.ownerName
                        .. "'s blocks fast: " .. pair.windowCount .. "/" .. currentThreshold() .. " so far.",
                        "#FFA500", Color3.fromRGB(255, 165, 0))
                end
            end
        end
    end
end)

------------------------------------------------------------------------
-- LOOKS: cat icon, glitch text, intro and the "Error SCP-303" title
-- (everything is drawn with plain GUI shapes: no emoji, no image ids)
------------------------------------------------------------------------
Fix.titles = setmetatable({}, { __mode = "k" }) -- BillboardGui -> function(burst) that animates it
Fix.cats = setmetatable({}, { __mode = "k" })

-- the cat: x, y, w, h are on a 100 x 100 canvas, rot in degrees, r = corner roundness (0.5 = pill / circle),
-- c = colour, a = transparency, s = outline {r, g, b, thickness}, g = darker at the bottom (1 = flat), t = tag
Fix.CAT = {
    { x = 24.5, y = 30, w = 23, h = 23, rot = -44, r = 0.05, c = {238, 138, 48}, s = {140, 60, 16, 1.1}, g = 0.84, t = "ear" },
    { x = 25, y = 32.2, w = 12.5, h = 12.5, rot = -44, r = 0.05, c = {246, 152, 172}, g = 0.78 },
    { x = 25, y = 33.8, w = 6, h = 6, rot = -44, r = 0.1, c = {206, 100, 128}, a = 0.45 },
    { x = 75.5, y = 30, w = 23, h = 23, rot = 44, r = 0.05, c = {238, 138, 48}, s = {140, 60, 16, 1.1}, g = 0.84, t = "ear" },
    { x = 75, y = 32.2, w = 12.5, h = 12.5, rot = 44, r = 0.05, c = {246, 152, 172}, g = 0.78 },
    { x = 75, y = 33.8, w = 6, h = 6, rot = 44, r = 0.1, c = {206, 100, 128}, a = 0.45 },
    { x = 50, y = 56, w = 72, h = 62, c = {238, 138, 48}, s = {140, 60, 16, 1.2}, g = 0.86, t = "head" },
    { x = 21, y = 66, w = 26, h = 24, c = {238, 138, 48}, s = {140, 60, 16, 1}, g = 0.9 },
    { x = 79, y = 66, w = 26, h = 24, c = {238, 138, 48}, s = {140, 60, 16, 1}, g = 0.9 },
    { x = 50, y = 56, w = 69, h = 59, c = {238, 138, 48}, g = 0.86 },
    { x = 37, y = 36, w = 16, h = 6, rot = -12, c = {252, 178, 96}, a = 0.5 },
    { x = 63, y = 36, w = 10, h = 4, rot = 12, c = {252, 178, 96}, a = 0.55 },
    { x = 50, y = 35, w = 4.6, h = 13, c = {140, 60, 16} },
    { x = 42, y = 37, w = 4, h = 11, rot = -24, c = {140, 60, 16} },
    { x = 58, y = 37, w = 4, h = 11, rot = 24, c = {140, 60, 16} },
    { x = 35.5, y = 41, w = 3.4, h = 8, rot = -48, c = {140, 60, 16} },
    { x = 64.5, y = 41, w = 3.4, h = 8, rot = 48, c = {140, 60, 16} },
    { x = 13, y = 58.5, w = 11, h = 3, rot = 14, c = {140, 60, 16} },
    { x = 14, y = 63.5, w = 9, h = 2.6, rot = 4, c = {140, 60, 16} },
    { x = 87, y = 58.5, w = 11, h = 3, rot = -14, c = {140, 60, 16} },
    { x = 86, y = 63.5, w = 9, h = 2.6, rot = -4, c = {140, 60, 16} },
    { x = 43.5, y = 70, w = 22, h = 19, c = {255, 238, 212}, g = 0.93 },
    { x = 56.5, y = 70, w = 22, h = 19, c = {255, 238, 212}, g = 0.93 },
    { x = 50, y = 77.5, w = 16, h = 12, c = {255, 238, 212}, g = 0.95 },
    { x = 50, y = 62, w = 13, h = 17, c = {255, 238, 212}, g = 0.97 },
    { x = 25, y = 64, w = 11, h = 7, c = {246, 152, 172}, a = 0.6 },
    { x = 75, y = 64, w = 11, h = 7, c = {246, 152, 172}, a = 0.6 },
    { x = 25.4, y = 50.4, w = 8, h = 2, rot = 24, c = {40, 22, 12} },
    { x = 35, y = 52, w = 21.5, h = 16.5, rot = 7, c = {40, 22, 12} },
    { x = 35, y = 52, w = 19.5, h = 14.5, rot = 7, c = {255, 255, 246}, g = 0.92 },
    { x = 35, y = 52.4, w = 13.6, h = 13.6, c = {96, 222, 122}, g = 0.7, t = "iris" },
    { x = 35, y = 52.4, w = 9.6, h = 9.6, c = {96, 222, 122}, a = 0.55, g = 1, t = "iris2" },
    { x = 35, y = 52.4, w = 4.6, h = 11.4, c = {10, 10, 14}, t = "pupil" },
    { x = 32.4, y = 49.2, w = 4.4, h = 4.4, c = {255, 255, 255} },
    { x = 37.6, y = 55, w = 2, h = 2, c = {255, 255, 255}, a = 0.15 },
    { x = 35, y = 44.4, w = 16, h = 1.5, rot = 7, c = {140, 60, 16}, a = 0.35 },
    { x = 35, y = 52, w = 22.5, h = 17.5, rot = 7, c = {186, 90, 28}, a = 1, t = "lid" },
    { x = 74.6, y = 50.4, w = 8, h = 2, rot = -24, c = {40, 22, 12} },
    { x = 65, y = 52, w = 21.5, h = 16.5, rot = -7, c = {40, 22, 12} },
    { x = 65, y = 52, w = 19.5, h = 14.5, rot = -7, c = {255, 255, 246}, g = 0.92 },
    { x = 65, y = 52.4, w = 13.6, h = 13.6, c = {96, 222, 122}, g = 0.7, t = "iris" },
    { x = 65, y = 52.4, w = 9.6, h = 9.6, c = {96, 222, 122}, a = 0.55, g = 1, t = "iris2" },
    { x = 65, y = 52.4, w = 4.6, h = 11.4, c = {10, 10, 14}, t = "pupil" },
    { x = 62.4, y = 49.2, w = 4.4, h = 4.4, c = {255, 255, 255} },
    { x = 67.6, y = 55, w = 2, h = 2, c = {255, 255, 255}, a = 0.15 },
    { x = 65, y = 44.4, w = 16, h = 1.5, rot = -7, c = {140, 60, 16}, a = 0.35 },
    { x = 65, y = 52, w = 22.5, h = 17.5, rot = -7, c = {186, 90, 28}, a = 1, t = "lid" },
    { x = 50, y = 63.5, w = 8.2, h = 8.2, rot = 45, r = 0.3, c = {206, 100, 128}, t = "nose" },
    { x = 50, y = 63.2, w = 6.6, h = 6.6, rot = 45, r = 0.3, c = {244, 120, 148}, g = 0.85 },
    { x = 49, y = 62, w = 2.4, h = 2.4, c = {255, 255, 255}, a = 0.35 },
    { x = 50, y = 69.4, w = 1.7, h = 5.4, c = {40, 22, 12} },
    { x = 45.7, y = 72.6, w = 8.2, h = 1.9, rot = 22, c = {40, 22, 12} },
    { x = 54.3, y = 72.6, w = 8.2, h = 1.9, rot = -22, c = {40, 22, 12} },
    { x = 74, y = 60.5, w = 31, h = 1.5, rot = -9, c = {255, 255, 255}, a = 0.18 },
    { x = 76, y = 66, w = 31, h = 1.5, rot = 2, c = {255, 255, 255}, a = 0.18 },
    { x = 74, y = 71.5, w = 31, h = 1.5, rot = 13, c = {255, 255, 255}, a = 0.18 },
    { x = 26, y = 60.5, w = 31, h = 1.5, rot = 9, c = {255, 255, 255}, a = 0.18 },
    { x = 24, y = 66, w = 31, h = 1.5, rot = -2, c = {255, 255, 255}, a = 0.18 },
    { x = 26, y = 71.5, w = 31, h = 1.5, rot = -13, c = {255, 255, 255}, a = 0.18 },
    { x = 50, y = 87.8, w = 52, h = 7.5, c = {204, 40, 62}, s = {40, 22, 12, 0.8}, g = 0.8 },
    { x = 29, y = 87.8, w = 1.8, h = 1.8, c = {255, 200, 200}, a = 0.1 },
    { x = 36, y = 87.8, w = 1.8, h = 1.8, c = {255, 200, 200}, a = 0.1 },
    { x = 43, y = 87.8, w = 1.8, h = 1.8, c = {255, 200, 200}, a = 0.1 },
    { x = 50, y = 87.8, w = 1.8, h = 1.8, c = {255, 200, 200}, a = 0.1 },
    { x = 57, y = 87.8, w = 1.8, h = 1.8, c = {255, 200, 200}, a = 0.1 },
    { x = 64, y = 87.8, w = 1.8, h = 1.8, c = {255, 200, 200}, a = 0.1 },
    { x = 71, y = 87.8, w = 1.8, h = 1.8, c = {255, 200, 200}, a = 0.1 },
    { x = 50, y = 93.6, w = 10, h = 10, c = {255, 206, 72}, s = {40, 22, 12, 0.9}, g = 0.75, t = "bell" },
    { x = 48.2, y = 91.8, w = 3, h = 3, c = {255, 255, 255}, a = 0.4 },
    { x = 50, y = 95.8, w = 6.5, h = 1.1, c = {40, 22, 12} },
}

Fix.CAT_ON = { ring = Color3.fromRGB(70, 205, 105), iris = Color3.fromRGB(96, 222, 122) }
Fix.CAT_OFF = { ring = Color3.fromRGB(205, 70, 70), iris = Color3.fromRGB(232, 72, 72) }

function Fix.catState(cat, on)
    local c = on and Fix.CAT_ON or Fix.CAT_OFF
    cat.on = on
    for _, name in ipairs({ "iris", "iris2" }) do
        for _, f in ipairs(cat.tag[name] or {}) do
            f.BackgroundColor3 = c.iris
        end
    end
    if cat.ring then cat.ring.Color = c.ring end
end

-- draws the cat inside any round badge (the menu bubble, the intro)
function Fix.drawCat(host, size)
    local cat = { tag = {}, nextBlink = tick() + 1.5 + math.random() * 2 }
    host.BackgroundColor3 = Color3.fromRGB(44, 38, 72)
    addCorner(host, size) -- radius bigger than half the size = perfect circle
    local back = Instance.new("UIGradient")
    back.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0.42, 0.42, 0.5))
    back.Rotation = 90
    back.Parent = host
    local ring = Instance.new("UIStroke")
    ring.Thickness = math.max(2, size * 0.042)
    ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    ring.Parent = host
    cat.ring = ring

    local root = Instance.new("Frame")
    root.Name = "Cat"
    root.Size = UDim2.new(1, 0, 1, 0)
    root.BackgroundTransparency = 1
    root.Parent = host
    cat.root = root

    for i, sh in ipairs(Fix.CAT) do
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.Position = UDim2.new(sh.x / 100, 0, sh.y / 100, 0)
        f.Size = UDim2.new(sh.w / 100, 0, sh.h / 100, 0)
        f.Rotation = sh.rot or 0
        f.BackgroundColor3 = Color3.fromRGB(sh.c[1], sh.c[2], sh.c[3])
        f.BackgroundTransparency = sh.a or 0
        f.BorderSizePixel = 0
        f.ZIndex = i
        f.Parent = root
        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(sh.r or 0.5, 0)
        corner.Parent = f
        if sh.s then
            local st = Instance.new("UIStroke")
            st.Color = Color3.fromRGB(sh.s[1], sh.s[2], sh.s[3])
            st.Thickness = math.max(0.8, sh.s[4] * 0.6 * size / 100)
            st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            st.Parent = f
        end
        if sh.g then
            local gr = Instance.new("UIGradient")
            gr.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(sh.g, sh.g, sh.g))
            gr.Rotation = 90
            gr.Parent = f
        end
        if sh.t then
            cat.tag[sh.t] = cat.tag[sh.t] or {}
            table.insert(cat.tag[sh.t], f)
        end
    end
    Fix.catState(cat, true)
    Fix.cats[cat] = true
    return cat
end

-- blinking eyes + a soft glow on the ring (one loop for every cat)
function Fix.catLoop()
    spawnFn(function()
        while alive do
            waitFn(0.05)
            local now = tick()
            for cat in pairs(Fix.cats) do
                if not cat.root.Parent then
                    Fix.cats[cat] = nil
                else
                    if not cat.lidUp and now >= cat.nextBlink then
                        cat.lidUp = true
                        cat.openAt = now + 0.13
                        cat.nextBlink = now + 2.5 + math.random() * 3.5
                        if math.random() < 0.2 then cat.nextBlink = now + 0.4 end -- double blink
                        for _, f in ipairs(cat.tag.lid or {}) do f.BackgroundTransparency = 0 end
                    elseif cat.lidUp and now >= cat.openAt then
                        cat.lidUp = false
                        for _, f in ipairs(cat.tag.lid or {}) do f.BackgroundTransparency = 1 end
                    end
                    cat.ring.Transparency = cat.on and (0.1 + 0.12 * math.sin(now * 2.4)) or 0
                end
            end
        end
    end)
end

------------------------------------------------------------------------
-- glitch text: red + cyan ghosts, shaking, scrambled letters, a torn strip
------------------------------------------------------------------------
Fix.GLITCH_CHARS = { "#", "@", "%", "&", "$", "?", "!", "/", "\\", "|", "<", ">", "*", "0", "3", "X" }

function Fix.corrupt(text, count)
    local chars = {}
    for i = 1, #text do chars[i] = string.sub(text, i, i) end
    for _ = 1, count do
        local i = math.random(1, #chars)
        if chars[i] ~= " " then
            chars[i] = Fix.GLITCH_CHARS[math.random(1, #Fix.GLITCH_CHARS)]
        end
    end
    return table.concat(chars)
end

function Fix.glitchLabel(parent, text, font, mainColor, maxSize)
    local g = { text = text, shown = nil, mainColor = mainColor }
    local function make(container, color, z, pos, size)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Size = size or UDim2.new(1, 0, 1, 0)
        l.Position = pos or UDim2.new(0, 0, 0, 0)
        l.Font = font
        l.TextScaled = true
        l.TextColor3 = color
        l.Text = text
        l.ZIndex = z
        l.Parent = container
        local limit = Instance.new("UITextSizeConstraint")
        limit.MaxTextSize = maxSize
        limit.MinTextSize = 6
        limit.Parent = l
        return l
    end
    g.red = make(parent, Color3.fromRGB(255, 20, 60), 1)
    g.cyan = make(parent, Color3.fromRGB(0, 240, 255), 2)
    g.main = make(parent, mainColor, 3)
    local outline = Instance.new("UIStroke") -- dark edge so it reads on any background
    outline.Color = Color3.new(0, 0, 0)
    outline.Thickness = 1.5
    outline.Parent = g.red

    -- the torn strip: a clipped copy of the text that slides sideways
    g.band = Instance.new("Frame")
    g.band.BackgroundTransparency = 1
    g.band.ClipsDescendants = true
    g.band.ZIndex = 4
    g.band.Visible = false
    g.band.Parent = parent
    g.bandText = make(g.band, Color3.new(1, 1, 1), 1)

    function g.setText(t)
        if t == g.shown then return end
        g.shown = t
        g.red.Text, g.cyan.Text, g.main.Text, g.bandText.Text = t, t, t, t
    end
    function g.offset(dx, dy)
        g.red.Position = UDim2.new(0, -dx, 0, dy or 0)
        g.cyan.Position = UDim2.new(0, dx, 0, -(dy or 0))
    end
    function g.fade(t)
        for _, l in ipairs({ g.red, g.cyan, g.main, g.bandText }) do l.TextTransparency = t end
    end
    function g.tear(on)
        if not on then
            g.band.Visible = false
            return
        end
        local h = 0.16 + math.random() * 0.2
        local y = math.random() * (1 - h)
        g.band.Size = UDim2.new(1, 0, h, 0)
        g.band.Position = UDim2.new(0, 0, y, 0)
        g.bandText.Size = UDim2.new(1, 0, 1 / h, 0)
        g.bandText.Position = UDim2.new(0, math.random(-9, 9), -y / h, 0)
        g.band.Visible = true
    end
    -- burst = true: heavy glitch frame, false: calm with a tiny jitter
    function g.update(burst)
        if burst then
            local amount = math.random(2, 5) * (math.random() < 0.5 and -1 or 1)
            g.offset(amount, math.random(-1, 1))
            g.setText(Fix.corrupt(g.text, math.random(1, 3)))
            g.main.TextColor3 = (math.random() < 0.5) and Color3.new(1, 1, 1) or g.mainColor
            g.fade(math.random() * 0.45)
            g.tear(math.random() < 0.7)
        else
            g.offset((math.random() < 0.25) and math.random(-1, 1) or 0, 0)
            g.setText(g.text)
            g.main.TextColor3 = g.mainColor
            g.fade(0)
            g.tear(false)
        end
    end
    return g
end

-- the "Error SCP-303" title over the head of one account (client side: only people running the script see it)
function Fix.makeTitle(head)
    local old = head:FindFirstChild("AutoFixTitle")
    if old then old:Destroy() end
    local bb = Instance.new("BillboardGui")
    bb.Name = "AutoFixTitle"
    bb.Adornee = head
    bb.Size = UDim2.new(0, 210, 0, 40)
    bb.StudsOffset = Vector3.new(0, CONFIG.TITLE_HEIGHT, 0)
    bb.AlwaysOnTop = false
    bb.MaxDistance = 220
    bb.LightInfluence = 0
    local holder = Instance.new("Frame")
    holder.Size = UDim2.new(1, 0, 1, 0)
    holder.BackgroundTransparency = 1
    holder.Parent = bb
    local g = Fix.glitchLabel(holder, CONFIG.TITLE_TEXT, Enum.Font.Code, Color3.fromRGB(255, 62, 78), 26)

    local line = Instance.new("Frame") -- flickering red underline
    line.Size = UDim2.new(0.9, 0, 0, 2)
    line.Position = UDim2.new(0.05, 0, 0.93, 0)
    line.BackgroundColor3 = Color3.fromRGB(255, 40, 60)
    line.BorderSizePixel = 0
    line.ZIndex = 5
    line.Parent = holder
    local scan = Instance.new("Frame") -- a thin scan bar that jumps around during a burst
    scan.Size = UDim2.new(1, 0, 0, 2)
    scan.BackgroundColor3 = Color3.fromRGB(0, 240, 255)
    scan.BackgroundTransparency = 0.45
    scan.BorderSizePixel = 0
    scan.ZIndex = 6
    scan.Visible = false
    scan.Parent = holder

    bb.Parent = head
    Fix.titles[bb] = function(burst)
        g.update(burst)
        if burst then
            scan.Visible = true
            scan.Position = UDim2.new(0, 0, math.random(), 0)
            line.Size = UDim2.new(0.3 + math.random() * 0.7, 0, 0, 2)
        else
            scan.Visible = false
            line.Size = UDim2.new(0.9, 0, 0, 2)
        end
    end
end

function Fix.watchTitle(plr)
    if string.lower(plr.Name) ~= string.lower(CONFIG.TITLE_USER) then return end
    local function onChar(char)
        spawnFn(function()
            local head = char:WaitForChild("Head", 10)
            if head and alive then
                local ok, err = pcall(Fix.makeTitle, head)
                if not ok then log("title error: " .. tostring(err), LOGC.bad) end
            end
        end)
    end
    if plr.Character then onChar(plr.Character) end
    track(plr.CharacterAdded:Connect(onChar))
end

function Fix.titleLoop()
    spawnFn(function()
        local nextBurst, burstEnd = tick() + 1, 0
        while alive do
            waitFn(0.06)
            local now = tick()
            if now >= nextBurst then
                burstEnd = now + 0.12 + math.random() * 0.25
                nextBurst = burstEnd + 0.8 + math.random() * 2.2
            end
            local burst = now < burstEnd
            for bb, animate in pairs(Fix.titles) do
                if bb.Parent then
                    pcall(animate, burst)
                else
                    Fix.titles[bb] = nil
                end
            end
        end
    end)
end

------------------------------------------------------------------------
-- INTRO: "Anti Grief Reworked by: SofiAkira"
------------------------------------------------------------------------
function Fix.intro()
    local TEXT = CONFIG.INTRO_TEXT
    local overlay = Instance.new("Frame")
    overlay.Name = "AutoFixIntro"
    overlay.AnchorPoint = Vector2.new(0.5, 0.5)
    overlay.Position = UDim2.new(0.5, 0, 0.5, 0)
    overlay.Size = UDim2.new(1, 0, 1, 120) -- also covers the top bar
    overlay.BackgroundColor3 = Color3.fromRGB(5, 5, 12)
    overlay.BackgroundTransparency = 1
    overlay.BorderSizePixel = 0
    overlay.ZIndex = 50
    overlay.Parent = gui

    local badge = Instance.new("Frame")
    badge.AnchorPoint = Vector2.new(0.5, 0.5)
    badge.Position = UDim2.new(0.5, 0, 0.4, 0)
    badge.Size = UDim2.new(0, 0, 0, 0)
    badge.BorderSizePixel = 0
    badge.ZIndex = 52
    badge.Parent = overlay
    Fix.drawCat(badge, 130)

    local box = Instance.new("Frame")
    box.AnchorPoint = Vector2.new(0.5, 0.5)
    box.Position = UDim2.new(0.5, 0, 0.62, 0)
    box.Size = UDim2.new(0.92, 0, 0, 44)
    box.BackgroundTransparency = 1
    box.ZIndex = 52
    box.Parent = overlay
    local cap = Instance.new("UISizeConstraint")
    cap.MaxSize = Vector2.new(560, 44)
    cap.Parent = box
    local g = Fix.glitchLabel(box, "", Enum.Font.GothamBlack, Color3.new(1, 1, 1), 28)

    local trackBar = Instance.new("Frame")
    trackBar.AnchorPoint = Vector2.new(0.5, 0.5)
    trackBar.Position = UDim2.new(0.5, 0, 0.7, 0)
    trackBar.Size = UDim2.new(0, 220, 0, 3)
    trackBar.BackgroundColor3 = Color3.fromRGB(45, 45, 60)
    trackBar.BorderSizePixel = 0
    trackBar.ZIndex = 52
    trackBar.Parent = overlay
    local fill = Instance.new("Frame")
    fill.Size = UDim2.new(0, 0, 1, 0)
    fill.BackgroundColor3 = Color3.fromRGB(70, 205, 105)
    fill.BorderSizePixel = 0
    fill.ZIndex = 53
    fill.Parent = trackBar

    local function clamp01(v) return math.max(0, math.min(1, v)) end
    local function popOut(p) -- ease out with a little overshoot
        local c1 = 1.70158
        local c3 = c1 + 1
        return 1 + c3 * (p - 1) ^ 3 + c1 * (p - 1) ^ 2
    end

    local t0 = tick()
    local TYPE_FROM, PER_CHAR, FADE_FROM, FADE_LEN = 0.9, 0.045, 3.3, 0.6
    local typedEnd = TYPE_FROM + PER_CHAR * #TEXT
    local nextBurst = TYPE_FROM + 0.4
    local burstUntil = 0
    while alive do
        local t = tick() - t0
        local out = clamp01((t - FADE_FROM) / FADE_LEN) -- 0 while showing, 1 when gone
        overlay.BackgroundTransparency = 1 - 0.82 * clamp01(t / 0.3) * (1 - out)
        local s = 130 * popOut(clamp01((t - 0.35) / 0.5)) * (1 - 0.15 * out)
        badge.Size = UDim2.new(0, s, 0, s)

        local n = math.floor(math.max(0, t - TYPE_FROM) / PER_CHAR)
        n = math.min(n, #TEXT)
        g.text = string.sub(TEXT, 1, n)
        local typing = n < #TEXT
        if t >= nextBurst then
            burstUntil = t + 0.1 + math.random() * 0.12
            nextBurst = burstUntil + 0.25 + math.random() * 0.5
        end
        local burst = t < burstUntil and t > TYPE_FROM
        if typing and n > 0 and math.floor(t * 8) % 2 == 0 then
            g.text = g.text .. "_" -- blinking cursor while typing
        end
        g.update(burst)
        if t >= typedEnd and not burst then g.setText(TEXT) end -- the finished line is always exact
        g.fade(math.max(out, burst and (math.random() * 0.4) or 0))
        fill.Size = UDim2.new(clamp01(t / FADE_FROM), 0, 1, 0)
        fill.BackgroundTransparency = out
        trackBar.BackgroundTransparency = out

        if t >= FADE_FROM + FADE_LEN then break end
        waitFn(0.03)
    end
    overlay:Destroy()
end

------------------------------------------------------------------------
-- ONE SMALL MENU: tap the cat to open / close it
------------------------------------------------------------------------
local GREEN = Color3.fromRGB(50, 160, 85)
local RED = Color3.fromRGB(185, 65, 65)
local GREY = Color3.fromRGB(70, 70, 70)
local BLUE = Color3.fromRGB(45, 125, 220)

local box = Instance.new("Frame")
box.Name = "AutoFixBox"
box.Size = UDim2.new(0, 60, 0, 60)
box.Position = UDim2.new(0, 12, 0.35, 0)
box.BackgroundTransparency = 1
box.Parent = gui

local bubble = Instance.new("TextButton")
bubble.Name = "CatButton"
bubble.Size = UDim2.new(0, 60, 0, 60)
bubble.Text = ""
bubble.AutoButtonColor = false
bubble.Parent = box
local catIcon = Fix.drawCat(bubble, 60) -- the toggle button is a cat

local menu = Instance.new("Frame")
menu.Size = UDim2.new(0, 126, 0, 172)
menu.Position = UDim2.new(0, 0, 0, 66)
menu.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
menu.BackgroundTransparency = 0.15
menu.Visible = false
menu.Parent = box
addCorner(menu, 10)

local function makeButton(text, index)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(1, -8, 0, 28)
    b.Position = UDim2.new(0, 4, 0, 4 + (index - 1) * 32)
    b.BackgroundColor3 = GREY
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.Parent = menu
    addCorner(b, 8)
    return b
end

local mainBtn = makeButton("", 1)
local notifyBtn = makeButton("", 2)
local wlBtn = makeButton("Whitelist", 3)
local consoleBtn = makeButton("Console", 4)
local unanchorBtn = makeButton("", 5)
unanchorBtn.Size = UDim2.new(1, -8, 0, 36)
unanchorBtn.TextWrapped = true

-- side panels (whitelist / console) open to the right of the menu, one at a time
local PANEL_X = 132

local function makePanel(width, height)
    local p = Instance.new("Frame")
    p.Size = UDim2.new(0, width, 0, height)
    p.Position = UDim2.new(0, PANEL_X, 0, 0)
    p.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
    p.BackgroundTransparency = 0.1
    p.Visible = false
    p.Parent = box
    addCorner(p, 10)
    return p
end

-- whitelist panel
local wlPanel = makePanel(210, 200)

local wlTitle = Instance.new("TextLabel")
wlTitle.Size = UDim2.new(1, -10, 0, 26)
wlTitle.Position = UDim2.new(0, 5, 0, 2)
wlTitle.BackgroundTransparency = 1
wlTitle.Text = "Whitelist (tap a player)"
wlTitle.Font = Enum.Font.GothamBold
wlTitle.TextSize = 13
wlTitle.TextColor3 = Color3.new(1, 1, 1)
wlTitle.Parent = wlPanel

local wlList = Instance.new("ScrollingFrame")
wlList.Size = UDim2.new(1, -10, 1, -34)
wlList.Position = UDim2.new(0, 5, 0, 30)
wlList.BackgroundTransparency = 1
wlList.BorderSizePixel = 0
wlList.ScrollBarThickness = 4
wlList.CanvasSize = UDim2.new(0, 0, 0, 0)
wlList.AutomaticCanvasSize = Enum.AutomaticSize.Y
wlList.Parent = wlPanel

local wlLayout = Instance.new("UIListLayout")
wlLayout.Padding = UDim.new(0, 4)
wlLayout.SortOrder = Enum.SortOrder.LayoutOrder
wlLayout.Parent = wlList

-- console panel
local consolePanel = makePanel(290, 210)

local consoleTitle = Instance.new("TextLabel")
consoleTitle.Size = UDim2.new(0, 60, 0, 20)
consoleTitle.Position = UDim2.new(0, 8, 0, 4)
consoleTitle.BackgroundTransparency = 1
consoleTitle.Text = "Console"
consoleTitle.Font = Enum.Font.GothamBold
consoleTitle.TextSize = 13
consoleTitle.TextColor3 = Color3.new(1, 1, 1)
consoleTitle.TextXAlignment = Enum.TextXAlignment.Left
consoleTitle.Parent = consolePanel

local function makeSmallButton(text, xFromRight)
    local b = Instance.new("TextButton")
    b.Size = UDim2.new(0, 38, 0, 20)
    b.Position = UDim2.new(1, xFromRight, 0, 4)
    b.BackgroundColor3 = GREY
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 11
    b.TextScaled = true
    local limit = Instance.new("UITextSizeConstraint")
    limit.MaxTextSize = 11
    limit.MinTextSize = 7
    limit.Parent = b
    b.Parent = consolePanel
    addCorner(b, 6)
    return b
end

local clearBtn = makeSmallButton("Clear", -42)
local copyBtn = makeSmallButton("Copy", -84)
local rawBtn = makeSmallButton("Raw", -126)
local testBtn = makeSmallButton("Test", -168)
local ownersBtn = makeSmallButton("Owners", -210)

-- live status: what the script is tracking right now
local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(1, -16, 0, 50)
statusLabel.Position = UDim2.new(0, 8, 0, 26)
statusLabel.BackgroundColor3 = Color3.fromRGB(15, 15, 15)
statusLabel.BackgroundTransparency = 0.2
statusLabel.Font = Enum.Font.Code
statusLabel.TextSize = 10
statusLabel.TextWrapped = true
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.TextColor3 = Color3.fromRGB(150, 220, 255)
statusLabel.ClipsDescendants = true
statusLabel.Text = ""
statusLabel.Parent = consolePanel
addCorner(statusLabel, 6)

-- scrolling log
local logList = Instance.new("ScrollingFrame")
logList.Size = UDim2.new(1, -12, 1, -86)
logList.Position = UDim2.new(0, 6, 0, 80)
logList.BackgroundColor3 = Color3.fromRGB(10, 10, 10)
logList.BackgroundTransparency = 0.2
logList.BorderSizePixel = 0
logList.ScrollBarThickness = 4
logList.CanvasSize = UDim2.new(0, 0, 0, 0)
logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
logList.Parent = consolePanel
addCorner(logList, 6)

local logLayout = Instance.new("UIListLayout")
logLayout.Padding = UDim.new(0, 2)
logLayout.SortOrder = Enum.SortOrder.LayoutOrder
logLayout.Parent = logList

local menuOpen = false
local panelMode = "none" -- "none" | "whitelist" | "console"
local consoleShown = false

local function entryText(entry)
    local t = "[" .. entry.time .. "] " .. entry.text
    if entry.count > 1 then
        t = t .. "  (x" .. entry.count .. ")"
    end
    return t
end

local function makeLogLabel(entry)
    local l = Instance.new("TextLabel")
    l.Size = UDim2.new(1, -6, 0, 0)
    l.AutomaticSize = Enum.AutomaticSize.Y
    l.BackgroundTransparency = 1
    l.Font = Enum.Font.Code
    l.TextSize = 10
    l.TextWrapped = true
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.TextYAlignment = Enum.TextYAlignment.Top
    l.TextColor3 = entry.color
    l.Text = entryText(entry)
    l.LayoutOrder = entry.id
    l.Parent = logList
    entry.label = l
end

local scrollQueued = false
local function scrollToBottom()
    if scrollQueued then return end
    scrollQueued = true
    spawnFn(function()
        waitFn(0.05)
        scrollQueued = false
        local maxY = math.max(0, logList.AbsoluteCanvasSize.Y - logList.AbsoluteWindowSize.Y)
        logList.CanvasPosition = Vector2.new(0, maxY)
    end)
end

local function renderConsole()
    for _, c in ipairs(logList:GetChildren()) do
        if c:IsA("TextLabel") then c:Destroy() end
    end
    for _, entry in ipairs(logEntries) do
        entry.label = nil
        makeLogLabel(entry)
    end
    scrollToBottom()
end

logHook = function(entry, isUpdate)
    if not consoleShown then return end
    if isUpdate then
        if entry.label then
            entry.label.Text = entryText(entry)
        end
        return
    end
    local maxY = math.max(0, logList.AbsoluteCanvasSize.Y - logList.AbsoluteWindowSize.Y)
    local atBottom = logList.CanvasPosition.Y >= maxY - 24
    makeLogLabel(entry)
    if atBottom then
        scrollToBottom()
    end
end

local function statusText()
    local lines = {}
    table.insert(lines, (state.enabled and "ON" or "OFF")
        .. "  test:" .. (state.test and "on" or "off")
        .. "  notify:" .. (state.notify and "on" or "off")
        .. "  ask-queue:" .. #askQueue
        .. "  fix-queue:" .. #fixQueue
        .. (state.repairing and "  REBUILDING" or ""))
    local shown, total = 0, 0
    for _, pair in pairs(pairsMap) do
        total = total + 1
        if shown < 3 then
            shown = shown + 1
            table.insert(lines, pair.griefer.Name .. " -> " .. pair.ownerName .. ": " .. pairDetail(pair))
        end
    end
    if total == 0 then
        table.insert(lines, "nobody is being tracked")
    elseif total > shown then
        table.insert(lines, "+" .. (total - shown) .. " more")
    end
    return table.concat(lines, "\n")
end

local function refreshButtons()
    Fix.catState(catIcon, state.enabled)
    unanchorBtn.Text = state.unanchorAsk and "Unanchor: Ask owner first" or "Unanchor: Don't ask"
    unanchorBtn.BackgroundColor3 = state.unanchorAsk and BLUE or GREY
    mainBtn.Text = state.enabled and "Auto Fix: ON" or "Auto Fix: OFF"
    mainBtn.BackgroundColor3 = state.enabled and GREEN or RED
    notifyBtn.Text = state.notify and "Notify grief: ON" or "Notify grief: OFF"
    notifyBtn.BackgroundColor3 = state.notify and GREEN or GREY
    wlBtn.BackgroundColor3 = (panelMode == "whitelist") and BLUE or GREY
    consoleBtn.BackgroundColor3 = (panelMode == "console") and BLUE or GREY
    testBtn.BackgroundColor3 = state.test and BLUE or GREY
    rawBtn.BackgroundColor3 = state.raw and BLUE or GREY
end

refreshPlayerList = function()
    for _, child in ipairs(wlList:GetChildren()) do
        if child:IsA("TextButton") then child:Destroy() end
    end
    local list = Players:GetPlayers()
    table.sort(list, function(a, b)
        return string.lower(a.Name) < string.lower(b.Name)
    end)
    for _, plr in ipairs(list) do
        if plr ~= LocalPlayer then
            local row = Instance.new("TextButton")
            row.Size = UDim2.new(1, -6, 0, 28)
            row.Font = Enum.Font.GothamSemibold
            row.TextSize = 11
            row.TextColor3 = Color3.new(1, 1, 1)
            row.TextXAlignment = Enum.TextXAlignment.Left
            row.TextTruncate = Enum.TextTruncate.AtEnd
            addCorner(row, 6)

            local function paintRow()
                local on = whitelist[plr.UserId]
                row.Text = " " .. (on and "✓ " or "") .. plr.DisplayName .. " (@" .. plr.Name .. ")"
                row.BackgroundColor3 = on and GREEN or GREY
            end
            paintRow()

            row.Activated:Connect(function()
                setWhitelisted(plr, not whitelist[plr.UserId])
                paintRow()
            end)
            row.Parent = wlList
        end
    end
end

-- shows / hides the menu and whichever side panel is selected
local function applyLayout()
    menu.Visible = menuOpen
    wlPanel.Visible = menuOpen and panelMode == "whitelist"
    local showConsole = menuOpen and panelMode == "console"
    consolePanel.Visible = showConsole
    if showConsole and not consoleShown then
        consoleShown = true
        renderConsole()
        statusLabel.Text = statusText()
    elseif not showConsole then
        consoleShown = false
    end
    if wlPanel.Visible then
        refreshPlayerList()
    end
end

local function setEnabled(on)
    state.enabled = on
    if not on then
        resetTracking()
    end
    refreshButtons()
    if on then
        notify("Auto Fix ON.", "#00FF00", Color3.fromRGB(0, 255, 0))
    else
        notify("Auto Fix OFF. Counted blocks cleared.", "#FF0000", Color3.fromRGB(255, 0, 0))
    end
end

-- bubble: tap = open / close the menu, drag = move everything
local dragging, moved = false, false
local dragStart, startPos

track(bubble.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
        dragging = true
        moved = false
        dragStart = input.Position
        startPos = box.Position
        input.Changed:Connect(function()
            if input.UserInputState == Enum.UserInputState.End then
                dragging = false
            end
        end)
    end
end))

track(UserInputService.InputChanged:Connect(function(input)
    if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
        local delta = input.Position - dragStart
        if delta.Magnitude > 8 then
            moved = true
        end
        if moved then
            box.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
        end
    end
end))

track(bubble.Activated:Connect(function()
    if moved then return end
    menuOpen = not menuOpen
    applyLayout()
end))

track(mainBtn.Activated:Connect(function()
    setEnabled(not state.enabled)
end))

track(notifyBtn.Activated:Connect(function()
    state.notify = not state.notify
    log("Notify grief " .. (state.notify and "ON" or "OFF"), LOGC.info)
    refreshButtons()
end))

track(unanchorBtn.Activated:Connect(function()
    Fix.setUnanchorMode(not state.unanchorAsk)
end))

track(wlBtn.Activated:Connect(function()
    panelMode = (panelMode == "whitelist") and "none" or "whitelist"
    refreshButtons()
    applyLayout()
end))

track(consoleBtn.Activated:Connect(function()
    panelMode = (panelMode == "console") and "none" or "console"
    refreshButtons()
    applyLayout()
end))

track(testBtn.Activated:Connect(function()
    toggleTest(true)
    refreshButtons()
end))

track(rawBtn.Activated:Connect(function()
    state.raw = not state.raw
    log("raw removal log " .. (state.raw and "ON" or "OFF"), LOGC.info)
    refreshButtons()
end))

track(ownersBtn.Activated:Connect(function()
    spawnFn(function()
        log("re-learning who owns what...", LOGC.info)
        learnOwners(collectOwnerSample())
    end)
end))

track(clearBtn.Activated:Connect(function()
    clearLog()
    for _, c in ipairs(logList:GetChildren()) do
        if c:IsA("TextLabel") then c:Destroy() end
    end
end))

track(copyBtn.Activated:Connect(function()
    local lines = {}
    for _, entry in ipairs(logEntries) do
        table.insert(lines, entryText(entry))
    end
    local clip = setclipboard or toclipboard
    if clip then
        pcall(clip, table.concat(lines, "\n"))
        toast("Console copied to clipboard.")
    else
        toast("Your executor has no clipboard function.")
    end
end))

-- keeps the status box fresh while the console is open
spawnFn(function()
    while alive do
        waitFn(0.5)
        if consoleShown then
            statusLabel.Text = statusText()
        end
    end
end)

onStateChanged = refreshButtons
refreshButtons()
refreshPlayerList()
applyLayout()

local function mountGui()
    local ok = pcall(function()
        gui.Parent = game:GetService("CoreGui")
    end)
    if not ok or not gui.Parent then
        gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end
end
mountGui()

Fix.catLoop()
Fix.titleLoop()
for _, plr in ipairs(Players:GetPlayers()) do Fix.watchTitle(plr) end
track(Players.PlayerAdded:Connect(Fix.watchTitle))
if CONFIG.INTRO then
    log(CONFIG.INTRO_TEXT, LOGC.good)
    spawnFn(function()
        local ok, err = pcall(Fix.intro)
        if not ok then
            log("intro error: " .. tostring(err), LOGC.bad)
            local o = gui:FindFirstChild("AutoFixIntro")
            if o then o:Destroy() end
        end
    end)
end

------------------------------------------------------------------------
-- START
------------------------------------------------------------------------
env.AutoFixCleanup = function()
    alive = false
    for _, c in ipairs(connections) do
        pcall(function() c:Disconnect() end)
    end
    pcall(function() gui:Destroy() end)
    for bb in pairs(Fix.titles) do
        pcall(function() bb:Destroy() end)
    end
end

local function toolStatus(...)
    local tool = findTool(...)
    if not tool then return "not in your backpack" end
    if not toolEvent(tool) then return "no Script.Event inside" end
    return "ok"
end

spawnFn(function()
    local chatKind = "?"
    pcall(function() chatKind = tostring(TextChatService.ChatVersion) end)
    log("starting. you are " .. LocalPlayer.Name .. " (" .. LocalPlayer.DisplayName .. "), chat: " .. chatKind
        .. ", StreamingEnabled: " .. tostring(workspace.StreamingEnabled), LOGC.info)

    local bricks = workspace:WaitForChild("Bricks", 15)
    if not bricks then
        local names = {}
        for i, c in ipairs(workspace:GetChildren()) do
            if i > 12 then break end
            table.insert(names, c.Name)
        end
        log("workspace children: " .. table.concat(names, ", "), LOGC.bad)
        notify("Auto Fix: workspace.Bricks not found yet, still waiting. Open the console.", "#FF0000", Color3.fromRGB(255, 0, 0))
        while alive and not bricks do
            waitFn(1)
            bricks = workspace:FindFirstChild("Bricks")
        end
        if not alive then return end
    end

    local function watch(root)
        track(root.DescendantRemoving:Connect(onBrickRemoving))
        track(root.DescendantAdded:Connect(function(d)
            trackBrick(d, true)
            noteBuilder(d)
        end))
        log("watching workspace.Bricks, filling the memory...", LOGC.info)
        local seen = 0
        for _, d in ipairs(root:GetDescendants()) do
            trackBrick(d, false)
            seen = seen + 1
            if seen % 300 == 0 then
                waitFn()
            end
        end
    end
    local listed = Fix.loadRegistry()
    if listed > 0 then log("remembered the owners of " .. listed .. " rebuilt blocks", LOGC.info) end
    watch(bricks)
    local remembered = 0
    for _ in pairs(shadow) do
        remembered = remembered + 1
    end
    log("memory ready: " .. remembered .. " blocks are remembered (colour, material, size, shape)", LOGC.good)
    learnOwners(collectOwnerSample())
    log("tools: Build=" .. toolStatus("Build") .. ", Paint=" .. toolStatus("Paint")
        .. ", Resize=" .. toolStatus("Shape", "Resize") .. ", Delete=" .. toolStatus("Delete"), LOGC.info)
    if workspace.StreamingEnabled then
        notify("Auto Fix: StreamingEnabled is on, far-away blocks may be counted wrongly.", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
    notify("Auto Fix loaded. Watching for grief.", "#00FF00", Color3.fromRGB(0, 255, 0))

    -- LIVE CHECK: re-reads which folder holds every block, and follows a replaced Bricks folder
    while alive do
        waitFn(CONFIG.LIVE_CHECK)
        local current = workspace:FindFirstChild("Bricks")
        if current and current ~= bricks then
            bricks = current
            watch(current)
            learnOwners(collectOwnerSample())
        elseif current then
            for part, entry in pairs(shadow) do
                if part.Parent then
                    entry.owner = folderOwner(part) or entry.owner
                end
            end
        end
    end
end)
