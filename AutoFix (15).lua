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

    Infinite range: rebuilding never moves your character. Every way of sending a Build / Paint /
    Resize / Delete click is tried (hit point on the block or on you, position sent along or not),
    the ways that worked far away are tried first next time, and in StreamingEnabled games the area
    around a far block is requested first. (Only asking an owner a question moves you to them.)

    Queue: blocks are fixed one owner at a time, the owner who was griefed first goes first. Owners
    are also asked in that order. The console shows who is waiting.

    Explosions: blocks that come loose and fly away (a real Explosion nearby, a block flying or
    thrown sideways / up, or neighbours that came loose together with one) are not unanchor grief.

    When a fix is finished the owner is told in chat ("..., I'm finished! Your build is fixed (n/n blocks)").
    Not for the 6 second guard re-fixes, at most once per 10 seconds per owner. The "Chat when done"
    button turns it off.

    Anti Grief Reworked by: SofiAkira

    Tap the round icon to open / close the window (drag the icon or the window's title bar to move them; the
    icon's ring is green when Auto Fix is ON and red when it is OFF). The window has tabs on the left:
    Home (Auto Fix, Notify grief, Unanchor, Chat when done), Rebuild (Anti Delcubes, TP to missing),
    Queue (the three Skip buttons), Whitelist and Console.
        Auto Fix      master ON / OFF
        Notify grief  ON / OFF  ->  "<griefer> is griefing <owner>'s blocks - N counted"
        Whitelist     opens a player list, tap a name to (un)whitelist that player
        Unanchor      "Don't ask" (default): a block someone paints unanchored is deleted and rebuilt
                      right away.  "Ask owner first": the owner is asked Y/N first.
        Chat when done  ON / OFF  ->  say "I'm finished" in chat after a fix
        Console       live log of what the script sees and decides.
                      Buttons: Test (same as /test), Raw (log every removed block), Owners (re-learn
                      where the game stores who owns a block), Copy, Clear

    Chat command:  /unanchor  switches the unanchor mode like the button does.
    Chat command:  /delcubes  switches "Anti Delcubes" like the button does.
    Chat command:  /tpmissing  switches "TP to missing" like the button does.

    TP to missing (menu button "TP to missing: ON/OFF", default ON): the game's server checks how far your REAL
    character is from the block you build, so the "infinite range" ways cannot work there. Every block is tried
    from where I stand first. Only a block that is refused (too far) makes me teleport next to it, once; after that
    I am free to move, nothing holds me there. Blocks close to each other share one teleport.
    OFF = I am never teleported (not for blocks, not for Anti Delcubes, not to an owner to ask).

    Your own build: when ANOTHER player deletes, paints or unanchors blocks of your own build it is
    detected like any other grief and fixed right away. Nobody is asked, because the owner is you
    (OWN_THRESHOLD = how many blocks it takes, 1 = the first one). Your own deleting / painting
    is never counted. To avoid blaming the wrong player on your build:
      - a block I rebuilt for someone else stays THEIRS when the server swaps it for a new one
        (their painting it is never grief on your build)
      - a player who changed one of THEIR OWN blocks at that very moment (ALIBI_TIME) did not also
        change yours
      - when you hold the same tool yourself at that moment, the change counts as yours
        (OWN_TOOL_WINS = false turns that off)

    Blocks that are still missing: when a fix is done but some blocks could not be rebuilt, I go to the
    owner and ask in chat: "there are N of blocks are still missing. Should I rebuild them back? Y/N".
    On YES I go to the missing blocks (near them the server accepts the build) and rebuild them, and only
    then say I'm finished. On NO they are forgotten. On your own build nobody is asked: I just go and
    rebuild them. (CONFIG: ASK_MISSING, MISSING_QUESTION, TELEPORT_TO_MISSING, TP_RADIUS)

    Anti Delcubes (menu button "Anti Delcubes: ON/OFF", default OFF): for mass deletions, when the blocks of
    one, a few or EVERY owner are wiped out. When blocks vanish in a burst (DELCUBES_BURST blocks within
    DELCUBES_WINDOW seconds), every one of them is remembered at once (size, position, colour, material,
    shape) and so is everything that goes during the next DELCUBES_HOLD seconds. No counting and no
    question: the builds are fixed one owner at a time, the owner who was hit first goes first. With
    "TP to missing" ON I teleport to blocks that are out of reach. Blocks still missing afterwards are fixed
    without asking. Deleting by the owner, an owner who is leaving and whitelisted players are
    never counted. Without a Build or Paint tool I say "no bkit. Need bkit first" in chat, pause, keep
    remembering, and go on by myself when the tools are back.

    Wide delcubes (the third position of the "Anti Delcubes" button): only reacts when NOT A SINGLE block is
    left in workspace.Bricks. Then everything that was wiped is remembered, I say the diagnostics message,
    the estimated time, and rebuild it all without asking. Smaller losses are handled the
    normal way (count, then ask the owner).

    Chat messages (Anti Delcubes ON or Wide): "Performing diagnostics to calculate server damage..." when not a
    single block is left, and the estimated time in Wide mode.

    Speed and checking: blocks are painted in one go and resized all sides at once, a refused placement is given up
    on sooner when the server answers fast, and after every rebuild each block is looked at once more and anything
    that is not exactly as remembered is redone.

    Skip buttons:  "Skip" leaves the current owner's build as it is and goes to the next one.
    "Skip and go back later" does the other builds first (smaller and simpler ones before the big ones) and then
    comes back. "Skip current block" gives up on the block I am working on and carries on with the rest.

    Block memory file: every block of every build is written to AutoFixMemory/<player>.txt in the executor's
    workspace folder (position, size, colour, material, shape, collision...), with the ones a griefer took marked
    "missing". Before a build is rebuilt, everything of theirs that is missing is read from it, also blocks
    deleted too slowly to be counted. Running the script again in the same server picks up what was left.
    Blocks the owner deletes, and blocks the owner said NO about or you skipped, are forgotten.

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
    OWN_THRESHOLD = 1,         -- blocks of YOUR OWN build another player has to delete / paint before it is fixed (no question, the owner is you)
    OWN_TOOL_WINS = true,      -- on your own build: a change while YOU hold the same tool counts as yours, not as grief
    ALIBI_TIME = 0.35,         -- a player who changed one of THEIR OWN blocks within this many seconds did not also change someone else's
    TEST_THRESHOLD = 10,       -- same, but while /test mode is on (lower it to test faster)
    ASK_TIMEOUT = 60,          -- seconds to wait for the owner's Y/N
    ATTRIBUTION_WINDOW = 2,    -- seconds a "Delete" tool counts as being used by a player
    TELEPORT_OFFSET = CFrame.new(0, 0, 5),
    EVENT_DELAY = 0.06,        -- delay between fired events
    BURST_DELAY = 0.03,        -- the same, for painting and resizing many in one go (anything dropped is redone)
    NOTIFY_INTERVAL = 5,       -- min seconds between grief notifications per player
    TELEPORT_TO_OWNER = true,  -- teleport next to the owner before asking Y/N
    DELCUBES_BURST = 5,        -- Anti Delcubes: this many blocks gone within DELCUBES_WINDOW seconds = a mass deletion
    DELCUBES_WINDOW = 1.5,     --   (or 3 blocks of 2 different owners)
    DELCUBES_HOLD = 10,        -- after it started, every block that goes within this many seconds of the last one counts too
    DELCUBES_SETTLE = 2.5,     -- start on an owner's build once none of its blocks went for this long (so it is ONE teleport)
    DELCUBES_PASSES = 3,       -- how many times blocks that are still missing are retried without asking
    DELCUBES_KIT_MESSAGE = "no bkit. Need bkit first", -- said in chat when the Build or Paint tool is missing
    SKIP_WAIT = 10,            -- "Skip and go back later" with nothing else to do: seconds before going back
    DIAG_TIME = 2,             -- seconds to catch the last deletions after the last block is gone
    DIAG_MESSAGE = "Performing diagnostics to calculate server damage. Please wait and be patient!",
    ESTIMATE_MESSAGE = "Estimated time to fix the delcubed builds: about %s (%d blocks, %d builds).",
    WIDE_GAP = 30,             -- Wide delcubes: removals further apart than this are not the same wipe
    SECONDS_PER_BLOCK = 0.4,   -- first guess for the estimate, measured from my own fixes after that
    ASK_MISSING = true,        -- after a fix, ask the owner about blocks that are still missing and rebuild them on YES
    MISSING_QUESTION = "there are %d of blocks are still missing. Should I rebuild them back? Y/N", -- %d = how many
    TELEPORT_TO_MISSING = true, -- start value of the "TP to missing" button: blocks out of reach are rebuilt from next to them
    TP_RADIUS = 35,            -- unreachable blocks within this many studs of each other share one teleport
    TP_MIN_RADIUS = 12,        -- ... but never less than this
    TP_SETTLE = 0.3,           -- seconds to wait after a teleport so the server sees me there (nothing holds me, so kept short)
    TP_TRIES = 3,              -- how many teleports one block gets at most
    COUNT_WINDOW = 8,          -- seconds a player has to delete the limit (6 to 9 works well)
    COOLDOWN = 2,              -- after a window runs out without a grief, wait this long before counting them again
    NOTIFY_FROM = 3,           -- "Notify grief" starts warning once this many blocks were deleted inside a window
    STABLE_TIME = 0.75,        -- a block's look counts as settled after this many seconds without changes
    WAVE_SIZE = 16,            -- blocks placed (and resized) together with one wait, once I know how (0 = one by one)
    OP_WAIT = 0.8,             -- max seconds to wait for a build / resize / paint to show up
    MIN_WAIT = 0.4,            -- a placement is never called refused sooner than this
    MAX_TRIES = 3,             -- failed goes at one block in one repair before it is left alone
    MAX_ROUNDS = 12,           -- goes over the blocks still left as long as each round gets somewhere (up to this)
    MEMORY_FILE = true,        -- keep every block in a file too (needs writefile / readfile / isfile)
    MEMORY_FOLDER = "AutoFixMemory",
    MEMORY_SAVE_EVERY = 20,    -- seconds between writes while people are only building (a write can stutter)
    MEMORY_SAVE_SOON = 3,      -- ... but blocks going missing / coming back are written this soon,
    MEMORY_SAVE_CALM = 2,      --   once nothing of that kind happened for this long
    MAX_PAINT_TRIES = 25,
    MAX_SHAPE_STEPS = 80,      -- resize steps allowed per block before it counts as failed
    DETAIL_SIZE = 1,           -- first guess for a "detailed" block's size (measured after the first one)
    SETTLE_TIME = 1.5,         -- start rebuilding once no new block has been queued for this long
    PAINT_THRESHOLD = 5,       -- painted blocks (per griefer + owner) before asking the owner
    PAINT_SETTLE = 0.3,        -- wait for all the paint changes of a block to arrive before judging
    OWN_OP_TIME = 3,           -- changes this soon after my own paint / resize are mine, not grief
    GUARD_TIME = 6,            -- after a fix, fix again without asking if damaged within this many seconds
    NEAR_RANGE = 30,           -- builds farther than this are ranked on their own (infinite range, nobody is teleported)
    RISKY_PROBES = 2,          -- how often a build way that could drop a stray block next to you may be tried before it proves itself
    STREAM_TIMEOUT = 1.5,      -- seconds to wait for a far-away area to load in (StreamingEnabled games)
    EXPLODE_SPEED = 8,         -- a block flying faster than this (studs/second) was flung by an explosion, not painted
    EXPLODE_MOVE = 3,          -- a block that slid or flew this far sideways (or up) was flung
    EXPLODE_TIME = 0.6,        -- blocks that came loose within this many seconds of a flung one belong to the same blast
    CHAT_WHEN_DONE = true,     -- say in chat when a fix is finished
    DONE_COOLDOWN = 10,        -- seconds between two "finished" messages to the same owner
    LIVE_CHECK = 0.1,          -- the live re-check of who owns each block never stops, but only does a few at a time:
    LIVE_CHECK_BLOCKS = 100,   --   this many every LIVE_CHECK seconds (all at once froze the game on big servers)
    FRAME_BUDGET = 0.003,      -- long jobs pause until the next frame after this many seconds
    INTRO = true,              -- play the intro when the script starts
    INTRO_TEXT = "Anti Grief Reworked by: SofiAkira",
    TITLE_USER = "warmachine12908", -- this account gets the glitched title over its head
    TITLE_TEXT = "Error SCP-303",
    TITLE_HEIGHT = 2.6,        -- studs above the head (small, name-tag sized; raise it if it overlaps a name tag)
    ICON_ID = 93429477087901,  -- Roblox decal shown on the round menu button (and in the intro)
    BACKGROUND_ID = 77110653396171,   -- Roblox decal behind the window
    BACKGROUND_TRANSPARENCY = 0.1,    -- how see-through that background is (0 = solid, 1 = invisible)
}

------------------------------------------------------------------------
-- STATE
------------------------------------------------------------------------
local alive = true
local connections = {}
local state = { enabled = true, notify = true, repairing = false, test = false, raw = true, unanchorAsk = false, delcubes = false,
                tpMissing = CONFIG.TELEPORT_TO_MISSING ~= false }

local whitelist = {}           -- [userId] = true
local deleteSeen = {}          -- [Player] = last time a Delete tool was seen on them
local pairsMap = {}            -- ["griefer:owner"] = pair
local askQueue = {}
local fixQueue = {}
local currentAsk = nil
local proxyOwners = setmetatable({}, { __mode = "k" }) -- rebuilt part -> original owner name
local proxyRecs = setmetatable({}, { __mode = "k" })   -- rebuilt part -> the memory record it was rebuilt from

-- rebuild engine: what it has learned about the tools, and the blocks whose collision it switched off
local Fix = { ledger = {}, learned = { style = {}, step = {}, flip = {}, sure = {}, hit = {} }, failed = {} }
Fix.clean, Fix.mine, Fix.judging, Fix.removing = {}, {}, {}, {}  -- per block: look before painting, my last op, ...
Fix.guard, Fix.entries, Fix.paintSeen = {}, {}, {}
Fix.vanished = {}  -- rebuilt blocks that just left the world: { owner, pos, size, t }
Fix.wipeLog, Fix.wipeUntil = {}, 0   -- Anti Delcubes: recent removals, and until when a mass deletion is going on
Fix.wideLog, Fix.lastRemovalAt = {}, 0  -- every outside removal of the latest chain (for the server-empty check)
Fix.deferred, Fix.carried, Fix.deferSeq, Fix.holdUntil = {}, {}, 0, 0  -- "Skip and go back later"
Fix.dropped = {}                     -- [owner] = skipped during a mass deletion that may still be going on
-- block memory: [owner][key] = entry, [part] = entry, parts not settled yet, owners whose file is out of date
Fix.mem, Fix.memOf, Fix.memPending, Fix.memDirty = {}, {}, {}, {}
Fix.hasFiles = type(writefile) == "function" and type(readfile) == "function" and type(isfile) == "function"
Fix.leaving = {}                     -- [name] = when that player started to leave (their blocks go with them)
Fix.kit = { paused = false }         -- Anti Delcubes: waiting for the Build / Paint tool
Fix.WIPER = { Name = "a mass deleter", DisplayName = "a mass deleter", UserId = -7 } -- nobody had a Delete tool out
Fix.ownAct = {}    -- [owner name] = { t, part }: the last look change on one of that player's OWN blocks
Fix.spoofUntil, Fix.busy = 0, false
Fix.range = { stat = {}, risky = {} }   -- how each build way did, near and far
Fix.reach = nil                          -- how far I can really build from where I stand (starts as TP_RADIUS, only gets smaller)
Fix.lastHit = {}                         -- which hit point the last paint / resize / delete used
Fix.blasts, Fix.anchorLog = {}, {}       -- explosions seen / blocks that just came loose
Fix.firstGrief, Fix.lastDone = {}, {}    -- queue order: when each owner was first griefed / last told "finished"

-- every block that has to be fixed goes through here. The owner who was griefed first is fixed first
function Fix.stamp(ownerName)
    if ownerName and ownerName ~= "" and not Fix.firstGrief[ownerName] then
        Fix.firstGrief[ownerName] = tick()
    end
end

function Fix.enqueue(rec)
    rec.queuedAt = tick()
    Fix.stamp(rec.owner)
    table.insert(fixQueue, rec)
end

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
    Fix.firstGrief = {}
    Fix.wideLog, Fix.deferred, Fix.carried, Fix.dropped, Fix.emptyAt = {}, {}, {}, {}, nil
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

-- The server can swap a block for a new one when somebody paints or resizes it. A block I rebuilt for
-- another player sits in MY folder and is listed under its real owner. The new one has to inherit that,
-- or it would look like a block of my own build (and its real owner painting it like grief).
Fix.INHERIT_TIME = 2.5

local function sameSpot(posA, sizeA, posB, sizeB)
    local aLo, aHi = Fix.bounds(posA, sizeA)
    local bLo, bHi = Fix.bounds(posB, sizeB)
    return Fix.overlaps(aLo, aHi, bLo, bHi, 0.1)
end

-- a listed block is going away: hand its owner to a new block that already replaced it, or remember it for a moment
function Fix.inheritOnRemoval(part)
    local owner = Fix.ownerOf(part)
    if not owner or Fix.busy then return end
    local entry = shadow[part]
    local pos = entry and entry.latest.pos or part.Position
    local size = entry and entry.latest.size or part.Size
    local now = tick()
    for i = #Fix.vanished, 1, -1 do
        if now - Fix.vanished[i].t > Fix.INHERIT_TIME then table.remove(Fix.vanished, i) end
    end
    for i = #recentBricks, 1, -1 do -- the new block may have appeared first
        local item = recentBricks[i]
        if now - item.t > Fix.INHERIT_TIME then break end
        local p = item.part
        if p ~= part and p.Parent and folderOwner(p) == LocalPlayer.Name and not Fix.ownerOf(p) and not claimedParts[p]
            and sameSpot(pos, size, p.Position, p.Size) then
            Fix.register(p, owner)
            log("the server swapped a block of " .. owner .. " for a new one: it is still theirs, not mine", LOGC.dim)
            return
        end
    end
    table.insert(Fix.vanished, { owner = owner, pos = pos, size = size, t = now })
end

-- a new block appeared in my folder where a listed one just vanished: same owner
function Fix.inheritOnAdd(part)
    if Fix.busy or not part:IsA("BasePart") or Fix.ownerOf(part) or folderOwner(part) ~= LocalPlayer.Name then return end
    local now = tick()
    for i = #Fix.vanished, 1, -1 do
        local v = Fix.vanished[i]
        if now - v.t > Fix.INHERIT_TIME then
            table.remove(Fix.vanished, i)
        elseif sameSpot(v.pos, v.size, part.Position, part.Size) then
            table.remove(Fix.vanished, i)
            Fix.register(part, v.owner)
            log("the server swapped a block of " .. v.owner .. " for a new one: it is still theirs, not mine", LOGC.dim)
            return
        end
    end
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
    Fix.memPending[part] = true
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
        Fix.memPending[part] = true
        if prop == "Anchored" and before.anchored and not entry.latest.anchored then
            Fix.logUnanchor(part) -- the explosion filter looks at what came loose together
        end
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
    rec.guardRefix = nil
    rec.askedMissing, rec.followUp, rec.followId, rec.followPrior = nil, nil, nil, nil
    rec.tpTries = nil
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

------------------------------------------------------------------------
-- BLOCK MEMORY: every block of every build, also written to a file
------------------------------------------------------------------------
-- in a long job: let the game draw a frame when this one has been worked on long enough.
-- call with the time the slice started, keep the returned time
function Fix.breathe(since)
    if os.clock() - since < CONFIG.FRAME_BUDGET then return since end
    waitFn()
    return os.clock()
end

-- a remembered block goes missing or comes back: written to the file soon
function Fix.memMark(entry, missing, by)
    entry.missing, entry.by, entry.line = missing, by, nil
    Fix.memDirty[entry.owner] = true
    Fix.memUrgent = tick()
end

function Fix.memKey(pos, size)
    local function n(v) return tostring(math.floor(v * 100 + 0.5)) end
    return n(pos.X) .. "," .. n(pos.Y) .. "," .. n(pos.Z) .. "/" .. n(size.X) .. "," .. n(size.Y) .. "," .. n(size.Z)
end

function Fix.memDrop(entry)
    if entry.missing then Fix.memUrgent = tick() end
    local list = Fix.mem[entry.owner]
    if list and list[entry.key] == entry then list[entry.key] = nil end
    if entry.part and Fix.memOf[entry.part] == entry then Fix.memOf[entry.part] = nil end
    Fix.memDirty[entry.owner] = true
end

function Fix.memPut(owner, props, part)
    local key = Fix.memKey(props.pos, props.size)
    local list = Fix.mem[owner]
    if not list then
        list = {}
        Fix.mem[owner] = list
    end
    local old = part and Fix.memOf[part]
    if old and (old.owner ~= owner or old.key ~= key) then Fix.memDrop(old) end -- the owner resized / moved it
    local entry = list[key]
    if entry and not entry.missing and entry.mat == props.mat and not colorsDiffer(entry.color, props.color)
        and entry.shape == props.shape and entry.class == props.class and entry.transparency == props.transparency
        and entry.reflectance == props.reflectance and entry.canCollide == props.canCollide
        and entry.anchored == props.anchored then
        entry.part = part -- nothing to write: it is as it was
        if part then Fix.memOf[part] = entry end
        return entry
    end
    if not entry then
        entry = { key = key, owner = owner }
        list[key] = entry
    end
    if entry.missing then Fix.memUrgent = tick() end
    entry.line = nil
    entry.pos, entry.size, entry.color, entry.mat = props.pos, props.size, props.color, props.mat
    entry.shape, entry.class = props.shape, props.class
    entry.transparency, entry.reflectance = props.transparency, props.reflectance
    entry.canCollide, entry.anchored = props.canCollide, props.anchored
    entry.missing, entry.by, entry.part = nil, nil, part
    if part then Fix.memOf[part] = entry end
    Fix.memDirty[owner] = true
    return entry
end

-- a standing block that has settled: this is how it should look
function Fix.memRecord(part)
    local entry = shadow[part]
    if not entry or not part.Parent or not isValidBrick(part) or not part.Anchored then return end
    if Fix.clean[part] then return end -- a look somebody else gave it is not the real one
    local rec = proxyRecs[part]
    if rec and not Fix.exact(part, rec) then return end -- half built
    local folder = entry.owner or folderOwner(part)
    local name = Fix.ownerOf(part)
    if not name or (folder ~= nil and folder ~= LocalPlayer.Name) then name = resolveOwner(part, part.Parent, folder) end
    local owner = name and findPlayerByName(name)
    if not owner then return end
    Fix.memPut(owner.Name, rec and propsFromRecord(rec) or readProps(part), part)
end

function Fix.memSettle(all)
    local ready, now = {}, tick()
    for part in pairs(Fix.memPending) do
        local entry = shadow[part]
        if not entry or not part.Parent then
            Fix.memPending[part] = nil
        elseif all or (now - entry.changedAt >= CONFIG.STABLE_TIME and now - entry.born >= 1) then
            table.insert(ready, part)
        end
    end
    local since = os.clock()
    for _, part in ipairs(ready) do
        Fix.memPending[part] = nil
        Fix.memRecord(part)
        since = Fix.breathe(since)
    end
end

-- a remembered block left the world. Taken by a griefer, or by me to replace it: it stays, as MISSING.
-- Anything else (the owner, somebody allowed, nobody knows who) is forgotten
function Fix.memGone(part, verdict, by)
    Fix.memPending[part] = nil
    local entry = Fix.memOf[part]
    if not entry then return end
    Fix.memOf[part] = nil
    if entry.part ~= part then return end -- a new block already took its place
    entry.part = nil
    if verdict == "grief" or verdict == "script" then
        Fix.memMark(entry, true, by or "me")
    else
        Fix.memDrop(entry)
    end
end

-- "no", "skip": leave that block out for good
function Fix.memForget(rec)
    local list = Fix.mem[rec.owner or ""]
    local entry = list and list[Fix.memKey(rec.pos, rec.size)]
    if entry and entry.missing then Fix.memDrop(entry) end
end

function Fix.memForgetMissing(owner)
    for _, entry in pairs(Fix.mem[owner] or {}) do
        if entry.missing then Fix.memDrop(entry) end
    end
end

function Fix.memPath(owner)
    return CONFIG.MEMORY_FOLDER .. "/" .. owner .. ".txt"
end

function Fix.memLine(e)
    if e.line then return e.line end
    local function three(v) return string.format("%.3f,%.3f,%.3f", v.X, v.Y, v.Z) end
    e.line = table.concat({
            e.missing and "missing" or "here",
            three(e.pos), three(e.size),
            string.format("%.4f,%.4f,%.4f", e.color.R, e.color.G, e.color.B),
            e.mat.Name, e.shape and e.shape.Name or "-", e.class or "Part",
            tostring(e.transparency), tostring(e.reflectance),
            e.canCollide and "1" or "0", e.anchored and "1" or "0",
            e.by or "-",
        }, "|")
    return e.line
end

function Fix.memText(owner, slowly)
    local all = {}
    for _, e in pairs(Fix.mem[owner] or {}) do all[#all + 1] = e end
    local missing, here, since = {}, {}, os.clock()
    for _, e in ipairs(all) do
        table.insert(e.missing and missing or here, Fix.memLine(e))
        if slowly then since = Fix.breathe(since) end
    end
    local out = {
        "# AutoFix block memory: " .. #here .. " standing, " .. #missing .. " missing",
        "# server " .. tostring(game.JobId) .. " | owner " .. owner,
        "# state|position|size|color|material|shape|class|transparency|reflectance|collide|anchored|removed by",
    }
    for _, line in ipairs(missing) do table.insert(out, line) end
    for _, line in ipairs(here) do table.insert(out, line) end
    return table.concat(out, "\n")
end

function Fix.memParse(text)
    local server, out = nil, {}
    for line in string.gmatch(text, "[^\r\n]+") do
        local job = string.match(line, "^# server (.-) | owner ")
        if job then
            server = job
        elseif string.sub(line, 1, 1) ~= "#" then
            local f = {}
            for field in string.gmatch(line .. "|", "([^|]*)|") do table.insert(f, field) end
            local function three(s)
                local x, y, z = string.match(s or "", "^([^,]+),([^,]+),([^,]+)$")
                return tonumber(x), tonumber(y), tonumber(z)
            end
            local px, py, pz = three(f[2])
            local sx, sy, sz = three(f[3])
            local r, g, b = three(f[4])
            if px and py and pz and sx and sy and sz and r and g and b and #f >= 12 then
                table.insert(out, {
                    missing = f[1] == "missing", pos = Vector3.new(px, py, pz), size = Vector3.new(sx, sy, sz),
                    color = Color3.new(r, g, b), mat = Enum.Material[f[5]], shape = f[6] ~= "-" and Enum.PartType[f[6]] or nil,
                    class = f[7], transparency = tonumber(f[8]) or 0, reflectance = tonumber(f[9]) or 0,
                    canCollide = f[10] == "1", anchored = f[11] == "1", by = f[12],
                })
            end
        end
    end
    return server, out
end

function Fix.memSave(slowly)
    local dirty = Fix.memDirty
    Fix.memDirty, Fix.memUrgent = {}, nil
    for owner in pairs(Fix.memSaving or {}) do dirty[owner] = true end -- a slow save was cut off: finish it
    if not Fix.hasFiles or not CONFIG.MEMORY_FILE then return end
    if type(makefolder) == "function" then
        pcall(function()
            if type(isfolder) ~= "function" or not isfolder(CONFIG.MEMORY_FOLDER) then makefolder(CONFIG.MEMORY_FOLDER) end
        end)
    end
    if slowly then Fix.memSaving = dirty end
    for owner in pairs(dirty) do
        local text = Fix.memText(owner, slowly)
        if slowly and not alive then return end
        local ok, err = pcall(writefile, Fix.memPath(owner), text)
        if not ok and not Fix.memWarned then
            Fix.memWarned = true
            log("couldn't write the block memory file: " .. tostring(err), LOGC.bad)
        end
        if slowly then waitFn() end -- one file per frame
    end
    Fix.memSaving = nil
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
-- Every way of asking the server to place a block that never moves your character. The server may
-- judge the distance by a different thing in each (the touched block, the hit point, the position
-- sent along), so they are all tried and the ones that worked far away rank first (infinite range).
--   face   = aimed at a block touching the spot      ground = aimed at the ground below the spot
--   +me    = your real position sent along            +cell  = the spot itself sent along
--   +hit   = hit point next to you (risky: may drop a stray block next to you, so probed only a few times)
Fix.STYLES = { "face", "ground", "face+me", "ground+me", "face+cell", "ground+cell", "face+hit" }
Fix.RISKY = { ["face+hit"] = true }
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
    local best, bestGap -- the nearest of the new ones, so a neighbour's block is not taken for this one
    for i = #recentBricks, 1, -1 do
        local item = recentBricks[i]
        if item.t < since then break end
        local p = item.part
        if p.Parent and not claimedParts[p] and not otherPlayersBlock(p) then
            local pLo, pHi = Fix.bounds(p.Position, p.Size)
            if Fix.overlaps(lo, hi, pLo, pHi, -4) then
                local gap = (p.Position - rec.pos).Magnitude
                if not best or gap < bestGap - 0.001 then best, bestGap = p, gap end
            end
        end
    end
    return best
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

-- how long a placement waits for the server: a few times what its slowest recent answer took
function Fix.noteLag(seconds)
    Fix.lag = math.max(seconds, (Fix.lag or seconds) * 0.9)
end

function Fix.patience()
    if not Fix.lag then return CONFIG.OP_WAIT end
    return math.min(CONFIG.OP_WAIT, math.max(CONFIG.MIN_WAIT, Fix.lag * 2.5 + 0.15))
end

function Fix.waitFor(condition, limit)
    local deadline = tick() + (limit or CONFIG.OP_WAIT)
    repeat
        waitFn(0.03)
        if condition() then return true end
    until tick() >= deadline
    return false
end

------------------------------ paint and collision ------------------------------
-- the hit point sent with a paint / resize / delete: my position or the block's own. Odd tries use
-- the one that worked last time (for this tool, near or far), even tries the other one.
function Fix.hitFor(kind, part, try)
    local root = myRoot()
    local far = root ~= nil and (root.Position - part.Position).Magnitude > CONFIG.NEAR_RANGE
    local key = kind .. (far and ":far" or ":near")
    local first = Fix.learned.hit[key] or "me"
    local which = first
    if try % 2 == 0 then which = (first == "me") and "part" or "me" end
    if which == "me" and not root then which = "part" end
    Fix.lastHit[kind] = { key = key, which = which }
    return (which == "me") and root.Position or part.Position
end

function Fix.hitWorked(kind)
    local h = Fix.lastHit[kind]
    if h and Fix.learned.hit[h.key] ~= h.which then
        Fix.learned.hit[h.key] = h.which
        if h.which ~= "me" then
            log("learned: " .. kind .. " (" .. h.key .. ") works with the hit point on the block itself", LOGC.good)
        end
    end
end

function Fix.paint(part, color, word, tools, try)
    local hit = Fix.hitFor("paint", part, try)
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
            if not on and Fix.currentRec and Fix.aborted(Fix.currentRec) then return false end
            Fix.paint(part, part.Color, word, tools, try)
            if Fix.waitFor(function() return part.CanCollide == on end) then
                Fix.hitWorked("paint")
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

-- switch collision on many blocks with one round of clicks and ONE wait (once the paint word is known).
-- whatever did not arrive is then done one by one. returns how many ended up the wanted way
function Fix.setCollideMany(list, on, tools)
    local key = on and "on" or "off"
    local todo = {}
    for _, p in ipairs(list) do
        if p.Parent and p.CanCollide ~= on then table.insert(todo, p) end
    end
    if #todo == 0 or not tools.paint then return 0 end
    local first = 1
    if not Fix.learned[key] then -- find the paint word on one block first
        Fix.setCollide(todo[1], on, tools)
        first = 2
    end
    local word, sent = Fix.learned[key], {}
    if word then
        for i = first, #todo do
            local p = todo[i]
            if not on and Fix.currentRec and Fix.aborted(Fix.currentRec) then break end
            if p.Parent and p.CanCollide ~= on and not Fix.failed[key .. ":" .. tostring(folderOwner(p))] then
                Fix.paint(p, p.Color, word, tools, 1)
                table.insert(sent, p)
                waitFn(CONFIG.BURST_DELAY)
            end
        end
    end
    if #sent > 0 and Fix.waitFor(function()
        for _, p in ipairs(sent) do
            if p.Parent and p.CanCollide ~= on then return false end
        end
        return true
    end) then
        Fix.hitWorked("paint")
    end
    local count = 0
    for _, p in ipairs(todo) do
        if p.Parent and (p.CanCollide == on or Fix.setCollide(p, on, tools)) then count = count + 1 end
    end
    return count
end

-- another player's block is never touched
function Fix.foreign(part, rec)
    local holder = folderOwner(part)
    return holder ~= nil and holder ~= rec.owner and holder ~= LocalPlayer.Name and Players:FindFirstChild(holder) ~= nil
end

-- collision off on whatever is in the way, never on another player's blocks. returns how many
function Fix.clearWay(rec, tools, alsoTouching)
    local lo, hi = Fix.bounds(rec.pos, rec.size)
    local list = Fix.nearby(rec.pos, rec.size)
    if rec.part and rec.part.Parent then table.insert(list, 1, rec.part) end
    local found, seen = {}, {}
    for _, p in ipairs(list) do
        local pLo, pHi = Fix.bounds(p.Position, p.Size)
        if not seen[p] and p.Parent and p.CanCollide and not Fix.foreign(p, rec)
            and (p == rec.part or Fix.overlaps(lo, hi, pLo, pHi, alsoTouching and -0.05 or 0.02)) then
            seen[p] = true
            table.insert(found, p)
            local owned = proxyRecs[p] -- written down BEFORE touching it, so it can always be put back
            if owned then
                Fix.ledger[p] = { canCollide = owned.canCollide, color = owned.color, mat = owned.mat }
            elseif not Fix.ledger[p] then
                Fix.ledger[p] = { canCollide = true, color = p.Color, mat = p.Material }
            end
        end
    end
    if #found == 0 or Fix.aborted(rec) then return 0 end
    local count = Fix.setCollideMany(found, false, tools)
    if count > 0 then
        log("turned collision off on " .. count .. " block(s) to make room at (" .. fmtPos(rec.pos) .. ")", LOGC.info)
    end
    return count
end

-- a block that reaches into other blocks gets their collision (and its own) switched off BEFORE the first
-- click, so no time is lost on clicks the game would refuse
function Fix.makeRoom(rec, tools)
    if not tools.paint then return 0 end
    local lo, hi = Fix.bounds(rec.pos, rec.size)
    local mine = rec.part ~= nil and rec.part.Parent ~= nil and rec.part.CanCollide
    for _, p in ipairs(Fix.nearby(rec.pos, rec.size)) do
        if p ~= rec.part and p ~= rec.removePart and (p.CanCollide or mine) and not Fix.foreign(p, rec) then
            local pLo, pHi = Fix.bounds(p.Position, p.Size)
            if Fix.overlaps(lo, hi, pLo, pHi, 0.02) then return Fix.clearWay(rec, tools, false) end
        end
    end
    return 0
end

-- puts collision (and the look) back on everything I touched, all in one go.
-- returns the blocks I couldn't restore
function Fix.restore(tools)
    Fix.failed = {}
    local items, on, off = {}, {}, {}
    for part, was in pairs(Fix.ledger) do
        if not part.Parent then
            Fix.ledger[part] = nil
        else
            table.insert(items, { part = part, was = was })
            table.insert(was.canCollide and on or off, part)
        end
    end
    Fix.setCollideMany(on, true, tools)
    Fix.setCollideMany(off, false, tools)

    -- a collision word can change how a block looks: paint that back
    local function wrong(item)
        return item.part.Parent ~= nil and (colorsDiffer(item.part.Color, item.was.color) or item.part.Material ~= item.was.mat)
    end
    local repaint = {}
    if tools.paint then
        for _, item in ipairs(items) do
            if item.part.Parent and item.part.CanCollide == item.was.canCollide and wrong(item) then
                Fix.paint(item.part, item.was.color,
                    learnedMaterial[materialName(item.was.mat)] or materialCandidates(item.was.mat)[1], tools, 1)
                table.insert(repaint, item)
                waitFn(CONFIG.BURST_DELAY)
            end
        end
    end
    if #repaint > 0 then
        Fix.waitFor(function()
            for _, item in ipairs(repaint) do
                if wrong(item) then return false end
            end
            return true
        end)
        local onAgain, offAgain = {}, {}
        for _, item in ipairs(repaint) do
            table.insert(item.was.canCollide and onAgain or offAgain, item.part)
        end
        Fix.setCollideMany(onAgain, true, tools) -- painting may have switched it again
        Fix.setCollideMany(offAgain, false, tools)
    end

    local stuck = {}
    for _, item in ipairs(items) do
        if not item.part.Parent or item.part.CanCollide == item.was.canCollide then
            Fix.ledger[item.part] = nil
        else
            table.insert(stuck, item.part)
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

-- aim at the first grid cell inside the block's old space, so shaping only has to grow it.
-- returns the touched block, its face, the hit point and the middle of the first cell
function Fix.buildArgs(style, rec, mode)
    local onFace = string.sub(style, 1, 4) == "face"
    local support = onFace and Fix.support(rec) or nil
    if onFace and not support then return nil end
    local lo = rec.pos - rec.size / 2
    local cell = (mode == "detailed") and (Fix.learned.cell or CONFIG.DETAIL_SIZE) or 4
    local at = {}
    for _, f in ipairs(Fix.FACES) do
        at[f.axis] = lo[f.axis] + math.min(cell, rec.size[f.axis]) / 2
    end
    local cellPoint = Vector3.new(at.X, at.Y, at.Z)
    local hit
    if string.find(style, "+me", 1, true) or string.find(style, "+cell", 1, true) then
        hit = cellPoint -- the spot itself
    elseif support then
        local p = { X = at.X, Y = at.Y, Z = at.Z }
        p[support.axis] = support.plane
        hit = Vector3.new(p.X, p.Y, p.Z) -- on the face both blocks share
    else
        hit = Vector3.new(at.X, lo.Y, at.Z) -- on the ground below the spot
    end
    if support then return support.part, support.normal, hit, cellPoint end
    return workspace.Terrain, Enum.NormalId.Top, hit, cellPoint
end

function Fix.rangeStat(name)
    local st = Fix.range.stat[name]
    if not st then
        st = { ok = 0, fail = 0, farOk = 0, farFail = 0, maxOk = 0, minFail = math.huge }
        Fix.range.stat[name] = st
    end
    return st
end

function Fix.noteBuild(name, dist, ok)
    local st = Fix.rangeStat(name)
    local far = dist > CONFIG.NEAR_RANGE
    if ok then
        st.ok = st.ok + 1
        st.maxOk = math.max(st.maxOk, dist)
        if far then st.farOk = st.farOk + 1 end
    else
        st.fail = st.fail + 1
        st.minFail = math.min(st.minFail, dist)
        if far then st.farFail = st.farFail + 1 end
    end
    return st
end

-- the build ways in the order to try them: far away the ones that worked far away come first,
-- close by the one that worked last time. Unproven risky ones go last and only a few times.
function Fix.styleOrder(mode, far)
    local list = {}
    for i, name in ipairs(Fix.STYLES) do
        local st = Fix.rangeStat(name)
        local score = far and (st.farOk * 2 - st.farFail) or 0
        local allowed = true
        if Fix.RISKY[name] and st.ok == 0 then
            score = score - 100
            if (Fix.range.risky[name] or 0) >= CONFIG.RISKY_PROBES then allowed = false end
        end
        if allowed then
            table.insert(list, { name = name, score = score, last = (name == Fix.learned.style[mode]) and 1 or 0, idx = i })
        end
    end
    table.sort(list, function(a, b)
        if a.score ~= b.score then return a.score > b.score end
        if a.last ~= b.last then return a.last > b.last end
        return a.idx < b.idx
    end)
    local names = {}
    for _, item in ipairs(list) do table.insert(names, item.name) end
    return names
end

-- StreamingEnabled games only send the blocks near you. Ask the server for the area around a far
-- block (this does not move you) so the block I place there shows up on my side.
function Fix.stream(pos)
    local ok, on = pcall(function() return workspace.StreamingEnabled end)
    if not ok or not on then return end
    local last = Fix.streamLast
    if last and tick() - last.t < 4 and (last.pos - pos).Magnitude < 40 then return end
    Fix.streamLast = { pos = pos, t = tick() }
    pcall(function() LocalPlayer:RequestStreamAroundAsync(pos, CONFIG.STREAM_TIMEOUT) end)
end

-- a build way that put a block next to me instead of at the spot: take that stray block away again
function Fix.stray(since, near)
    for i = #recentBricks, 1, -1 do
        local item = recentBricks[i]
        if item.t < since then break end
        local p = item.part
        if p.Parent and not claimedParts[p] and folderOwner(p) == LocalPlayer.Name and (p.Position - near).Magnitude < 6 then
            log("that build way dropped a stray block next to me, removing it", LOGC.bad)
            Fix.memPending[p] = nil
            if Fix.memOf[p] then Fix.memDrop(Fix.memOf[p]) end
            Fix.remove(p)
        end
    end
end

function Fix.fireBuild(tools, style, mode, target, normal, point, cellPoint)
    local extra
    local root = myRoot()
    if style == "face+hit" and root then
        point = root.Position
    elseif string.find(style, "+me", 1, true) and root then
        extra = root.Position
    elseif string.find(style, "+cell", 1, true) then
        extra = cellPoint
    end
    pcall(function()
        if extra then
            tools.build:FireServer(target, normal, point, mode, extra)
        else
            tools.build:FireServer(target, normal, point, mode)
        end
    end)
    return point -- what was really sent (the stray check needs it)
end

function Fix.build(rec, tools)
    local modes = rec.detailed and { "detailed", "normal" } or { "normal", "detailed" }
    local root0 = myRoot()
    local dist = root0 and (rec.pos - root0.Position).Magnitude or 0
    local far = dist > CONFIG.NEAR_RANGE
    Fix.stream(rec.pos)
    local fired = 0
    local firstFired, lastStyle, lastMode

    local function accept(part, style, mode)
        local st = Fix.noteBuild(style, dist, true)
        Fix.claim(rec, part)
        rec.mode = mode
        Fix.learned.style[mode] = style
        if far and st.farOk == 1 then
            log("far range works: build way '" .. style .. "' placed a block " .. math.floor(dist + 0.5)
                .. " studs away, without moving me", LOGC.good)
        end
        if mode == "detailed" and not Fix.learned.cell then
            Fix.learned.cell = part.Size.X
            log("learned: a detailed block is " .. string.format("%.2f", part.Size.X) .. " studs", LOGC.good)
        end
        return part
    end

    -- an answer that came late (server lag) still counts: the same block is never built twice
    local function late()
        local part = firstFired and Fix.newBlock(rec, firstFired)
        if part then
            Fix.noteLag(tick() - firstFired)
            return accept(part, lastStyle, lastMode)
        end
        return nil
    end

    -- a request from a wave that was not answered in time may still have arrived: taken, never built twice
    local wave = rec.wave
    rec.wave = nil
    if wave then
        local part = Fix.newAt(wave.at, wave.cell * 0.9, wave.firedAt)
        if part then return accept(part, wave.style, wave.mode) end
    end

    for _, mode in ipairs(modes) do
        local styles = Fix.styleOrder(mode, far)
        if (rec.fails or 0) > 0 then -- refused already in this repair: only the ways that are known to work
            local proven = {}
            for _, name in ipairs(styles) do
                if Fix.rangeStat(name).ok > 0 then table.insert(proven, name) end
            end
            if #proven > 0 then styles = proven end
        end
        for _, style in ipairs(styles) do
            local root = myRoot()
            if not state.enabled or not alive or not root or Fix.aborted(rec) then return nil end
            local slow = late()
            if slow then return slow end
            local target, normal, point, cellPoint = Fix.buildArgs(style, rec, mode)
            if target then
                local unproven = Fix.RISKY[style] and Fix.rangeStat(style).ok == 0
                if unproven then Fix.range.risky[style] = (Fix.range.risky[style] or 0) + 1 end
                local firedAt = tick()
                rec.buildTries = rec.buildTries + 1
                fired = fired + 1
                point = Fix.fireBuild(tools, style, mode, target, normal, point, cellPoint)
                firstFired = firstFired or firedAt
                lastStyle, lastMode = style, mode
                local part
                Fix.waitFor(function()
                    part = Fix.newBlock(rec, firedAt)
                    return part ~= nil
                end, (not unproven) and Fix.patience() or nil) -- a risky way keeps the full wait (stray check)
                if part then
                    Fix.noteLag(tick() - firedAt)
                    return accept(part, style, mode)
                end
                Fix.noteBuild(style, dist, false)
                if unproven then Fix.stray(firedAt, point) end
            end
        end
    end
    if firstFired and not Fix.aborted(rec) then -- the rest of the full wait for a slow last answer
        Fix.waitFor(function() return Fix.newBlock(rec, firstFired) ~= nil end,
            math.max(0.1, CONFIG.OP_WAIT - Fix.patience()))
        local slow = late()
        if slow then return slow end
    end
    if far and fired > 0 and not rec.farNote and not Fix.touring then
        rec.farNote = true
        log("couldn't place the block at (" .. fmtPos(rec.pos) .. "), " .. math.floor(dist + 0.5) .. " studs away, with any of the "
            .. fired .. " build ways I tried. Something may be in the way, or the server checks the distance to your real character. "
            .. "A Cobalt capture of the Build tool used from far away would show what it wants.", LOGC.bad)
    end
    return nil
end

-- what the build ways did so far (shows in the console after every fix)
function Fix.rangeSummary()
    for _, name in ipairs(Fix.STYLES) do
        local st = Fix.range.stat[name]
        if st and st.ok + st.fail > 0 then
            local text = "build way '" .. name .. "': " .. st.ok .. " worked (up to " .. math.floor(st.maxOk + 0.5) .. " studs)"
            if st.fail > 0 then
                text = text .. ", " .. st.fail .. " missed (from " .. math.floor(st.minFail + 0.5) .. " studs)"
            end
            log(text, LOGC.dim)
        end
    end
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

-- every click that is already known to be right (step and face direction learned) is sent in one go.
-- the loop in Fix.shape then checks the result and does whatever did not arrive, one by one
function Fix.plan(part, rec)
    local step = Fix.learned.step[rec.mode or "normal"]
    if not step then return nil end
    local want = { X = part.Size.X, Y = part.Size.Y, Z = part.Size.Z }
    local plan, total = {}, 0
    for _, op in ipairs(Fix.ops(part, rec, step)) do
        local a = op.f.axis
        if Fix.learned.sure[a] then
            local clicks = math.max(1, math.min(40, math.floor(math.abs(op.amount) / step + 0.5)))
            local side = op.side
            if Fix.learned.flip[a] then side = (side == "lo") and "hi" or "lo" end
            local grow = op.amount > 0
            table.insert(plan, { face = op.f[side], clicks = clicks, how = grow and "increase" or "decrease" })
            want[a] = want[a] + (grow and 1 or -1) * clicks * step
            total = total + clicks
        end
    end
    return plan, want, total
end

function Fix.sendPlan(rec, part, plan, tools)
    local hit = Fix.hitFor("shape", part, 1)
    for _, item in ipairs(plan) do
        for _ = 1, item.clicks do
            if not part.Parent or not state.enabled or not alive or Fix.aborted(rec) then return false end
            rec.lastOpAt = tick()
            Fix.mine[part] = tick()
            pcall(function() tools.shape:FireServer(part, item.face, hit, item.how) end)
            waitFn(CONFIG.BURST_DELAY)
        end
    end
    return true
end

function Fix.reached(part, want)
    return not part.Parent or (math.abs(part.Size.X - want.X) < 0.01 and math.abs(part.Size.Y - want.Y) < 0.01
        and math.abs(part.Size.Z - want.Z) < 0.01)
end

function Fix.burst(rec, tools)
    local part = Fix.partOf(rec)
    if not part or not tools.shape then return end
    local plan, want, total = Fix.plan(part, rec)
    if not plan or total < 2 then return end
    if not Fix.sendPlan(rec, part, plan, tools) then return end
    Fix.waitFor(function() return Fix.reached(part, want) end, Fix.patience())
end

-- the same as Fix.makeRoom, for a whole wave at once (their blocks may also reach into each other)
function Fix.makeRoomMany(recs, tools)
    if not tools.paint then return end
    local found, seen = {}, {}
    local function take(p)
        if p and p.Parent and p.CanCollide and not seen[p] then
            seen[p] = true
            local owned = proxyRecs[p]
            if owned then
                Fix.ledger[p] = { canCollide = owned.canCollide, color = owned.color, mat = owned.mat }
            elseif not Fix.ledger[p] then
                Fix.ledger[p] = { canCollide = true, color = p.Color, mat = p.Material }
            end
            table.insert(found, p)
        end
    end
    local boxes = {}
    for i, rec in ipairs(recs) do
        local lo, hi = Fix.bounds(rec.pos, rec.size)
        boxes[i] = { lo, hi }
    end
    for i, rec in ipairs(recs) do
        local lo, hi = boxes[i][1], boxes[i][2]
        local reaches = false
        for _, p in ipairs(Fix.nearby(rec.pos, rec.size)) do
            if p ~= rec.part and p ~= rec.removePart and not Fix.foreign(p, rec) then
                local pLo, pHi = Fix.bounds(p.Position, p.Size)
                if Fix.overlaps(lo, hi, pLo, pHi, 0.02) then
                    take(p)
                    reaches = true
                end
            end
        end
        for j, other in ipairs(recs) do
            if j ~= i and Fix.overlaps(lo, hi, boxes[j][1], boxes[j][2], 0.02) then
                take(other.part)
                reaches = true
            end
        end
        if reaches then take(rec.part) end
    end
    if #found > 0 and Fix.setCollideMany(found, false, tools) > 0 then
        log("turned collision off on " .. #found .. " block(s) to make room", LOGC.info)
    end
end

-- a new block of mine (since "since") right at the spot a request was meant for
function Fix.newAt(spot, reach, since)
    local best, bestGap
    for i = #recentBricks, 1, -1 do
        local item = recentBricks[i]
        if item.t < since then break end
        local p = item.part
        if p.Parent and not claimedParts[p] and not otherPlayersBlock(p) then
            local gap = (p.Position - spot).Magnitude
            if gap <= reach and (not best or gap < bestGap) then best, bestGap = p, gap end
        end
    end
    return best
end

-- where the game will put the first cell: built on a face, it sits against that face
function Fix.spotOf(style, normal, point, cellPoint, cell)
    if string.find(style, "+me", 1, true) or string.find(style, "+cell", 1, true) or style == "face+hit" then
        return cellPoint
    end
    for _, f in ipairs(Fix.FACES) do
        local way = (normal == f.hi and 1) or (normal == f.lo and -1)
        if way then
            local at = { X = point.X, Y = point.Y, Z = point.Z }
            at[f.axis] = at[f.axis] + way * cell / 2
            return Vector3.new(at.X, at.Y, at.Z)
        end
    end
    return cellPoint
end

-- places every block that can go up right now (ground level or standing on something) with ONE wait, then
-- resizes them all with one more. Only for a build way that is already known to work. Whatever is not
-- answered is left to the careful one-by-one path. returns how many blocks were placed
function Fix.wave(pending, floor, tools)
    local size = CONFIG.WAVE_SIZE
    if size < 2 or (Fix.waveBad or 0) >= 2 then return 0 end
    local shots, since, looked = {}, os.clock(), 0
    for _, rec in ipairs(pending) do
        if #shots >= size or looked >= 80 then break end
        since = Fix.breathe(since)
        if not rec.part then looked = looked + 1 end
        local mode = rec.detailed and "detailed" or "normal"
        local style = Fix.learned.style[mode]
        if style and not rec.part and not rec.blocked and not rec.skipped and not rec.done and not rec.removePart
            and rec.fails == 0 and Fix.rangeStat(style).ok > 0
            and (Fix.myDist(rec) <= CONFIG.NEAR_RANGE or Fix.rangeStat(style).farOk > 0)
            and (rec.pos.Y - rec.size.Y / 2 <= floor + 0.05 or Fix.support(rec))
            and not Fix.tooFar(rec) and not Fix.standing(rec) then
            local target, normal, point, cellPoint = Fix.buildArgs(style, rec, mode)
            local cell = (mode == "detailed") and (Fix.learned.cell or CONFIG.DETAIL_SIZE) or 4
            local free = target ~= nil
            local spot = free and Fix.spotOf(style, normal, point, cellPoint, cell)
            for _, other in ipairs(shots) do -- two first cells in the same spot: one of them waits
                local reach = (cell + other.cell) / 2 - 0.01
                if free and math.abs(spot.X - other.at.X) < reach and math.abs(spot.Y - other.at.Y) < reach
                    and math.abs(spot.Z - other.at.Z) < reach then
                    free = false
                end
            end
            if free then
                table.insert(shots, { rec = rec, mode = mode, style = style, cell = cell, at = spot,
                    cellPoint = cellPoint, target = target, normal = normal, point = point })
            end
        end
    end
    if #shots < 2 then return 0 end

    local recs = {}
    for _, shot in ipairs(shots) do
        Fix.stream(shot.rec.pos)
        table.insert(recs, shot.rec)
    end
    Fix.makeRoomMany(recs, tools)

    local startedAt, sent = tick(), 0
    for _, shot in ipairs(shots) do
        if not state.enabled or not alive or Fix.halted() then break end
        shot.firedAt = tick()
        shot.rec.buildTries = shot.rec.buildTries + 1
        Fix.fireBuild(tools, shot.style, shot.mode, shot.target, shot.normal, shot.point, shot.cellPoint)
        sent = sent + 1
        waitFn(CONFIG.BURST_DELAY)
    end
    if sent == 0 then return 0 end

    -- each new block goes to the request whose first cell is closest to it
    local placed, waiting = {}, sent
    local function take(shot, p)
        shot.part = p
        Fix.noteLag(tick() - shot.firedAt)
        Fix.noteBuild(shot.style, Fix.myDist(shot.rec), true)
        Fix.claim(shot.rec, p)
        shot.rec.mode = shot.mode
        if shot.mode == "detailed" and not Fix.learned.cell then Fix.learned.cell = p.Size.X end
        table.insert(placed, shot.rec)
        waiting = waiting - 1
    end
    local function match()
        local options = {}
        for i = 1, sent do
            local shot = shots[i]
            if not shot.part then
                for n = #recentBricks, 1, -1 do
                    local item = recentBricks[n]
                    if item.t < startedAt then break end
                    local p = item.part
                    if p.Parent and not claimedParts[p] and not otherPlayersBlock(p) then
                        local gap = (p.Position - shot.at).Magnitude
                        if gap <= shot.cell * 0.9 then
                            table.insert(options, { gap = gap, shot = shot, part = p })
                        end
                    end
                end
            end
        end
        table.sort(options, function(a, b) return a.gap < b.gap end)
        for _, option in ipairs(options) do
            local shot, p = option.shot, option.part
            if not shot.part and not claimedParts[p] then take(shot, p) end
        end
        return waiting == 0
    end
    if not Fix.waitFor(match, Fix.patience()) then
        Fix.waitFor(match, math.max(0.1, CONFIG.OP_WAIT - Fix.patience()))
    end
    for i = 1, sent do
        local shot = shots[i]
        if not shot.part then
            -- the game may have rounded the spot differently: a new block that reaches into this one's place
            local p = Fix.newBlock(shot.rec, shot.firedAt)
            if p and (p.Position - shot.at).Magnitude <= shot.cell * 1.2 then
                take(shot, p)
            else
                shot.rec.wave = shot
            end
        end
    end
    -- the game does not take many at once: go back to one by one
    if #placed * 2 < sent then Fix.waveBad = (Fix.waveBad or 0) + 1 end

    if #placed > 0 and tools.shape and not Fix.halted() then
        Fix.makeRoomMany(placed, tools)
        local sizing = {}
        for _, rec in ipairs(placed) do
            local part = rec.part
            if part and part.Parent then
                local plan, want, total = Fix.plan(part, rec)
                if plan and total > 0 and Fix.sendPlan(rec, part, plan, tools) then
                    table.insert(sizing, { part = part, want = want })
                end
            end
        end
        if #sizing > 0 then
            Fix.waitFor(function()
                for _, s in ipairs(sizing) do
                    if not Fix.reached(s.part, s.want) then return false end
                end
                return true
            end, Fix.patience())
        end
    end
    return #placed
end

function Fix.shape(rec, tools)
    if Fix.partOf(rec) then Fix.makeRoom(rec, tools) end
    local visited, level, hitTry = {}, 0, 1
    local fresh = true -- something moved: send everything that is now known to be right in one go
    for _ = 1, CONFIG.MAX_SHAPE_STEPS do
        if fresh then
            fresh = false
            Fix.burst(rec, tools)
        end
        local part = Fix.partOf(rec)
        if not part or not state.enabled or not alive or Fix.aborted(rec) then return false end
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
        local hit = Fix.hitFor("shape", part, hitTry)
        local size0 = part.Size[a]
        local lo0 = part.Position[a] - size0 / 2
        local want = size0 + (op.amount > 0 and 1 or -1) * clicks * (step or 0)
        for _ = 1, clicks do
            rec.lastOpAt = tick()
            Fix.mine[part] = tick()
            pcall(function()
                tools.shape:FireServer(part, op.f[side], hit, op.amount > 0 and "increase" or "decrease")
            end)
            waitFn(CONFIG.BURST_DELAY)
        end
        local askedAt = tick()
        if Fix.waitFor(function()
            if not part.Parent then return true end
            if step then return math.abs(part.Size[a] - want) < 0.01 end
            return math.abs(part.Size[a] - size0) > 0.001
        end, Fix.patience()) then
            Fix.noteLag(tick() - askedAt)
        end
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
                Fix.hitWorked("shape")
                fresh = true
                -- (two late answers arriving together must not be taken for a bigger step)
                if clicks == 1 and Fix.learned.step[mode] ~= moved
                    and (not Fix.learned.step[mode] or moved < Fix.learned.step[mode] * 1.5) then
                    Fix.learned.step[mode] = moved
                    log("learned: one resize click changes a " .. mode .. " block by " .. string.format("%.2f", moved) .. " studs", LOGC.good)
                end
                local loMoved = math.abs((part.Position[a] - part.Size[a] / 2) - lo0)
                if (op.side == "lo" and loMoved < moved * 0.25) or (op.side == "hi" and loMoved > moved * 0.75) then
                    Fix.learned.flip[a] = not Fix.learned.flip[a] -- the faces on this axis are the other way round
                end
                Fix.learned.sure[a] = true
            end
        end
    end
    return false
end

------------------------------ one block, then the whole batch ------------------------------
function Fix.rebuild(rec, tools)
    Fix.stream(rec.pos)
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
        if Fix.tooFar(rec) then return false end -- refused twice from this far: it gets its own teleport
        Fix.makeRoom(rec, tools)
        part = Fix.build(rec, tools)
        if not Fix.aborted(rec) then Fix.built(rec, part ~= nil) end -- a skip is not a refusal
        for level = 1, 2 do
            if not part and not Fix.aborted(rec) and Fix.clearWay(rec, tools, level == 2) > 0 then
                part = Fix.build(rec, tools)
            end
        end
        if not part then
            if Fix.aborted(rec) then return false end
            if not (Fix.touring and Fix.myDist(rec) > CONFIG.TP_MIN_RADIUS) then
                log("couldn't place the block at (" .. fmtPos(rec.pos) .. ") yet", LOGC.bad)
            end
            return false
        end
    end
    if Fix.shape(rec, tools) then
        rec.shaped = true
        return true
    end
    if not Fix.aborted(rec) then log("couldn't shape the block at (" .. fmtPos(rec.pos) .. ") yet", LOGC.bad) end
    return false
end

function Fix.colour(rec, tools)
    local part = Fix.partOf(rec)
    if not part or not tools.paint then return end
    local words, name = materialCandidates(rec.mat), materialName(rec.mat)
    local idx, ignored = 1, 0
    for try = 1, CONFIG.MAX_PAINT_TRIES do
        part = Fix.partOf(rec)
        if not part or not state.enabled or not alive or Fix.aborted(rec) then return end
        if part.Material == rec.mat and not colorsDiffer(part.Color, rec.color) then break end
        local word = words[((idx - 1) % #words) + 1]
        local color0, mat0 = part.Color, part.Material
        Fix.paint(part, rec.color, word, tools, try)
        Fix.waitFor(function() return part.Material ~= mat0 or colorsDiffer(part.Color, color0) end)
        if part.Material ~= mat0 or colorsDiffer(part.Color, color0) then Fix.hitWorked("paint") end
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
            local hit = Fix.hitFor("delete", part, try)
            Fix.mine[part] = tick()
            Fix.spoofUntil = tick() + 0.5
            pcall(function() event:FireServer(Fix.DELETE_FORMS[i](part, hit)) end)
            if Fix.waitFor(function() return not part.Parent end) then
                Fix.hitWorked("delete")
                Fix.learned.delete = i
                return true
            end
        end
    end
    if part.Parent then Fix.removing[part] = nil end
    return not part.Parent
end

-- compares every rebuilt block with its memory. a block is "done" when its size and place are right
function Fix.audit(records, quiet)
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
        elseif shown < 8 and not quiet then
            shown = shown + 1
            log("AUDIT: block at (" .. fmtPos(rec.pos) .. "), size " .. string.format("%.1f x %.1f x %.1f", rec.size.X, rec.size.Y, rec.size.Z)
                .. ": " .. table.concat(diffs, ", "), LOGC.bad)
        end
    end
    if not quiet then
        log("AUDIT: " .. perfect .. "/" .. #records .. " blocks match my memory exactly", (perfect == #records) and LOGC.good or LOGC.bad)
    end
    return perfect
end

-- paint everything that needs it in one go (first one block per material, to learn the word the Paint tool
-- wants). Whatever did not take is repainted one by one afterwards
function Fix.paintAll(order, tools)
    if not tools.paint then return end
    local todo, tried = {}, {}
    local function wrong(rec, part) return part.Material ~= rec.mat or colorsDiffer(part.Color, rec.color) end
    for _, rec in ipairs(order) do
        if Fix.halted() or not state.enabled or not alive then return end
        local part = not rec.done and not rec.blocked and Fix.partOf(rec)
        if part and wrong(rec, part) then
            if tried[materialName(rec.mat)] then
                table.insert(todo, rec)
            else
                tried[materialName(rec.mat)] = true
                Fix.currentRec = rec
                Fix.colour(rec, tools)
                Fix.currentRec = nil
            end
        end
    end
    local sent = {}
    for _, rec in ipairs(todo) do
        if Fix.halted() or not state.enabled or not alive then return end
        local part = not rec.blocked and Fix.partOf(rec)
        if part then
            Fix.paint(part, rec.color, learnedMaterial[materialName(rec.mat)] or materialCandidates(rec.mat)[1], tools, 1)
            table.insert(sent, { rec = rec, part = part })
            waitFn(CONFIG.BURST_DELAY)
        end
    end
    if #sent > 0 then
        Fix.waitFor(function()
            for _, s in ipairs(sent) do
                if s.part.Parent and wrong(s.rec, s.part) then return false end
            end
            return true
        end)
    end
end

-- one more look at every block that was rebuilt: what is not exactly as remembered is redone
function Fix.verify(order, tools)
    local redone = 0
    for _, rec in ipairs(order) do
        if not state.enabled or not alive or Fix.halted() then break end
        local part = not rec.blocked and not rec.notes.foreign and Fix.partOf(rec)
        if part and (not Fix.exact(part, rec) or part.Material ~= rec.mat or colorsDiffer(part.Color, rec.color)
            or part.CanCollide ~= rec.canCollide) then
            Fix.currentRec = rec
            redone = redone + 1
            if not Fix.exact(part, rec) and Fix.shape(rec, tools) then rec.shaped = true end
            Fix.colour(rec, tools)
            Fix.currentRec = nil
        end
    end
    if redone > 0 then log("final check: " .. redone .. " block(s) were not exactly right, did them again", LOGC.info) end
    return redone
end

-- biggest first, but only what has something to be built against: the ground level of the build, or a block
-- that is standing. So a stack or an arm of small blocks grows outward from what is there
function Fix.nextToBuild(pending, floor)
    local since = os.clock()
    for i, rec in ipairs(pending) do
        if rec.part or rec.pos.Y - rec.size.Y / 2 <= floor + 0.05 or Fix.support(rec) then return i end
        since = Fix.breathe(since)
    end
    return 1
end

local function repairRecords(records, quiet, rounds)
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
    Fix.waveBad = 0
    for _, rec in ipairs(records) do rec.wave = nil end
    Fix.busy = true
    log("repair: " .. #records .. " block(s), biggest first. tools: build=ok paint=" .. (tools.paint and "ok" or "MISSING")
        .. " resize=" .. (tools.shape and "ok" or "MISSING"), LOGC.info)

    local ok, err = pcall(function()
        spoofEquip(buildTool)
        spoofEquip(shapeTool)
        spoofEquip(paintTool)
        for _, rec in ipairs(order) do
            if Fix.halted() then break end
            if rec.kind == "unanchor" and rec.removePart and not rec.blocked then
                Fix.currentRec = rec
                local removed = Fix.remove(rec.removePart)
                Fix.currentRec = nil
                if removed then
                    rec.removePart, rec.part = nil, nil
                elseif not rec.skipped then
                    rec.blocked = true -- never build a second copy next to the griefed one
                    notify("Couldn't delete the unanchored block at (" .. fmtPos(rec.removePart.Position)
                        .. "). Send a Cobalt capture of the Delete tool.", "#FF0000", Color3.fromRGB(255, 0, 0))
                end
            elseif rec.kind == "paint" and rec.part and rec.part.Parent then
                rec.shaped = true -- painted blocks only need their look back
            end
        end
        for _, rec in ipairs(order) do rec.fails = 0 end
        for round = 1, rounds or CONFIG.MAX_ROUNDS do
            local progress, left = 0, 0
            local pending, floor = {}, math.huge
            for _, rec in ipairs(order) do
                floor = math.min(floor, rec.pos.Y - rec.size.Y / 2)
                if not rec.done and not rec.shaped and not rec.blocked then
                    -- a block that keeps being refused is not allowed to slow everything else down
                    if rec.fails < CONFIG.MAX_TRIES then table.insert(pending, rec) else left = left + 1 end
                end
            end
            while #pending > 0 do
                if not state.enabled or not alive then return end
                if Fix.halted() then break end
                local at = Fix.nextToBuild(pending, floor)
                if not pending[at].part and Fix.wave(pending, floor, tools) > 0 then
                    at = Fix.nextToBuild(pending, floor)
                end
                local rec = table.remove(pending, at)
                if not rec.blocked then
                    Fix.currentRec = rec
                    if Fix.rebuild(rec, tools) then
                        progress = progress + 1
                    elseif not rec.skipped then
                        left = left + 1
                        -- only counts when it had something to be built against
                        if rec.part or rec.pos.Y - rec.size.Y / 2 <= floor + 0.05 or Fix.support(rec) then
                            rec.fails = rec.fails + 1
                        end
                    end
                    Fix.currentRec = nil
                end
            end
            log("round " .. round .. ": " .. progress .. " placed and shaped, " .. left .. " left", (left == 0) and LOGC.good or LOGC.info)
            if left == 0 or progress == 0 or Fix.halted() then break end
        end
        Fix.paintAll(order, tools)
        for _, rec in ipairs(order) do
            if Fix.halted() then break end
            if not rec.done and not rec.blocked then
                Fix.currentRec = rec
                Fix.colour(rec, tools)
                local part = rec.kind == "paint" and not Fix.aborted(rec) and Fix.partOf(rec)
                if part then
                    local now = readProps(part)
                    now.canCollide, now.anchored = rec.canCollide, rec.anchored
                    -- painting could not bring the old look back: replace the block
                    if not Fix.sameLook(now, rec) and Fix.remove(part) then
                        rec.part, rec.shaped = nil, false
                        if Fix.rebuild(rec, tools) then Fix.colour(rec, tools) end
                    end
                end
                Fix.currentRec = nil
            end
        end
    end)
    Fix.currentRec = nil

    local stuck = Fix.restore(tools) -- always runs, even after an error or when switched off
    if ok then
        local checked, checkError = pcall(Fix.verify, order, tools)
        Fix.currentRec = nil
        if not checked then log("ERROR in the final check: " .. tostring(checkError), LOGC.bad) end
        if next(Fix.ledger) then stuck = Fix.restore(tools) end -- the check may have needed room again
    end
    Fix.busy, Fix.spoofUntil = false, tick() + 0.3
    if #stuck > 0 then
        notify("Auto Fix: couldn't switch collision back on " .. #stuck .. " block(s), first one at (" .. fmtPos(stuck[1].Position)
            .. "). Please fix it with the paint tool.", "#FF0000", Color3.fromRGB(255, 0, 0))
    end
    if not ok then error(err, 0) end
    if not quiet then Fix.rangeSummary() end
    return Fix.audit(records, quiet), #records
end

-- blocks that are still not in the world after a fix (never the 6 second guard re-fixes, never asked twice)
function Fix.missingOf(batch)
    local out = {}
    for _, rec in ipairs(batch) do
        local again = not rec.followUp or (rec.delcube and (rec.followCount or 0) < CONFIG.DELCUBES_PASSES)
        if not rec.done and not rec.guardRefix and again and not rec.askedMissing and not rec.blocked
            and not Fix.partOf(rec) and pairsMap[rec.pairKey or ""] then
            table.insert(out, rec)
        end
    end
    return out
end

------------------------------ TP to missing: rebuild from next to the blocks ------------------------------
-- The server judges the distance to my REAL character, so a block out of reach can only be rebuilt from
-- next to it. Blocks are grouped so that each group fits in reach of one spot, and the spots are visited
-- nearest first. Only with "TP to missing" ON.
function Fix.tpWanted()
    return state.tpMissing
end

function Fix.reachNow()
    return math.max(CONFIG.TP_MIN_RADIUS, math.min(Fix.reach or CONFIG.TP_RADIUS, CONFIG.TP_RADIUS))
end

-- where I stand to rebuild around this block: right above it
function Fix.standSpot(rec)
    return Vector3.new(rec.pos.X, rec.pos.Y + rec.size.Y / 2 + 4, rec.pos.Z)
end

-- groups of blocks that fit in reach of one spot. Greedy: the block that has the most others around it
-- becomes the next spot, so a build that fits in reach needs ONE spot
function Fix.groupByReach(recs, radius)
    local pool, groups = {}, {}
    for _, rec in ipairs(recs) do table.insert(pool, rec) end
    while #pool > 0 do
        local best, bestN, bestD
        for _, c in ipairs(pool) do
            local n, d = 0, 0
            for _, r in ipairs(pool) do
                local dist = (r.pos - c.pos).Magnitude
                if dist <= radius then n, d = n + 1, d + dist end
            end
            if not best or n > bestN or (n == bestN and d < bestD) then best, bestN, bestD = c, n, d end
        end
        local list, rest = {}, {}
        for _, r in ipairs(pool) do
            if (r.pos - best.pos).Magnitude <= radius then table.insert(list, r) else table.insert(rest, r) end
        end
        pool = rest
        table.insert(groups, { list = list, spot = Fix.standSpot(best), anchor = best })
    end
    return groups
end

-- the groups in the order to visit them: always the one closest to where I am (then to where I was last)
function Fix.byDistance(groups, from)
    local out, here = {}, from
    while #groups > 0 do
        local bi, bd
        for i, g in ipairs(groups) do
            local d = (g.spot - here).Magnitude
            if not bd or d < bd then bi, bd = i, d end
        end
        local g = table.remove(groups, bi)
        table.insert(out, g)
        here = g.spot
    end
    return out
end

-- teleport once (my real character, so the server sees me there). Nothing holds me there afterwards
function Fix.hop(spot)
    local root = myRoot()
    if not root then return false end
    pcall(function()
        root.CFrame = CFrame.new(spot)
        root.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
    end)
    waitFn(CONFIG.TP_SETTLE)
    return true
end

function Fix.release()
    Fix.touring = false
end

-- The guessed reach (TP_RADIUS) can be bigger than the real one. So while touring, every block that is refused
-- remembers from how far (rec.missAt): it then gets a stop of its own, however short that distance is.
function Fix.myDist(rec)
    local root = myRoot()
    return root and (rec.pos - root.Position).Magnitude or 0
end

-- what each build attempt teaches: two refusals farther out than anything that worked = don't even try that far
function Fix.built(rec, worked)
    if not Fix.touring then return end
    local d = Fix.myDist(rec)
    if worked then
        Fix.okFar = math.max(Fix.okFar or 0, d)
        if Fix.reach and d > Fix.reach then Fix.reach = math.floor(d) end
        for i = #Fix.misses, 1, -1 do
            if Fix.misses[i] <= d then table.remove(Fix.misses, i) end
        end
    elseif d > CONFIG.TP_MIN_RADIUS and d > (Fix.okFar or 0) then
        rec.missAt = d
        table.insert(Fix.misses, d)
    end
    table.sort(Fix.misses)
    Fix.gaveUp = Fix.misses[2] and Fix.misses[1] or nil
end

function Fix.tooFar(rec)
    if not Fix.touring or not Fix.gaveUp then return false end
    local d = Fix.myDist(rec)
    if d < Fix.gaveUp - 0.5 then return false end
    rec.missAt = d
    return true
end

-- rebuild a list from where I stand. What is still wrong remembers the distance; when nearer blocks worked and
-- farther ones did not, my real reach is smaller than I thought
function Fix.attempt(list, rounds)
    repairRecords(list, true, rounds)
    local near, worst = 0, nil
    for _, rec in ipairs(list) do
        local d = Fix.myDist(rec)
        if rec.done then
            rec.missAt = nil
            near = math.max(near, d)
        elseif not rec.blocked and d > CONFIG.TP_MIN_RADIUS then
            rec.missAt = d
            if not worst or d < worst then worst = d end
        end
    end
    if worst and near > 0 and worst > near then
        local smaller = math.max(CONFIG.TP_MIN_RADIUS, math.floor(near), math.floor(worst * 0.85))
        if smaller < Fix.reachNow() then
            Fix.reach = smaller
            log("my reach from one spot is smaller than I thought: now " .. smaller .. " studs", LOGC.info)
        end
    end
end

-- still wrong, and far enough from me that distance can be the reason
function Fix.unreachable(rec)
    return not rec.done and not rec.blocked and (rec.tpTries or 0) < CONFIG.TP_TRIES
        and Fix.myDist(rec) > CONFIG.TP_MIN_RADIUS
end

-- rebuild these blocks. All of them are tried from where I stand; only what is refused gets a teleport.
-- returns how many are exactly right, and how many there were
function Fix.tour(recs)
    local root = myRoot()
    if not root then return repairRecords(recs) end
    Fix.touring, Fix.gaveUp, Fix.misses, Fix.okFar = true, nil, {}, 0
    for _, rec in ipairs(recs) do rec.missAt, rec.triedFrom = nil, nil end
    local function attempt(list)
        local from = myRoot()
        from = from and from.Position
        for _, rec in ipairs(list) do rec.triedFrom = from end
        Fix.attempt(list)
    end
    attempt(recs)
    while state.enabled and alive and not Fix.halted() do
        root = myRoot()
        if not root then break end
        local far = {}
        for _, rec in ipairs(recs) do
            if Fix.unreachable(rec) then table.insert(far, rec) end
        end
        if #far == 0 then break end
        local g = Fix.byDistance(Fix.groupByReach(far, Fix.reachNow()), root.Position)[1]
        -- I may have moved since these were last tried: try again from here before teleporting anywhere
        local moved = {}
        for _, rec in ipairs(g.list) do
            if not rec.triedFrom or (root.Position - rec.triedFrom).Magnitude > 4 then table.insert(moved, rec) end
        end
        if #moved > 0 then attempt(moved) end
        local left = {}
        for _, rec in ipairs(g.list) do
            if Fix.unreachable(rec) then table.insert(left, rec) end
        end
        if #left > 0 and state.enabled and alive and not Fix.halted() then
            log("out of reach: " .. #left .. " block(s), teleporting once to (" .. fmtPos(g.spot) .. ")", LOGC.info)
            for _, rec in ipairs(left) do rec.tpTries = (rec.tpTries or 0) + 1 end
            Fix.hop(g.spot)
            attempt(left)
        end
    end
    Fix.rangeSummary()
    return Fix.audit(recs), #recs
end

-- one batch of one owner: with "TP to missing" the blocks out of reach are rebuilt from next to them,
-- without it everything is rebuilt from where I stand (the infinite-range build ways)
function Fix.repairBatch(batch)
    local plain, mover = {}, {}
    for _, rec in ipairs(batch) do
        if Fix.tpWanted() then table.insert(mover, rec) else table.insert(plain, rec) end
    end
    local fixed, total = 0, 0
    local ok, err = pcall(function()
        if #plain > 0 then
            local f, t = repairRecords(plain)
            fixed, total = fixed + f, total + t
        end
        if #mover > 0 then
            local f, t = Fix.tour(mover)
            fixed, total = fixed + f, total + t
        end
    end)
    Fix.release()
    if not ok then error(err, 0) end
    return fixed, total
end

-- blocks that were already fine before a follow-up pass (counted once per question) so the final
-- "I'm finished" message talks about the whole build
function Fix.priorOf(batch)
    local seen, sum = {}, 0
    for _, rec in ipairs(batch) do
        if rec.followUp and rec.followId and not seen[rec.followId] then
            seen[rec.followId] = true
            sum = sum + (rec.followPrior or 0)
        end
    end
    return sum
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
            firstAt = tick(),
        }
        pairsMap[key] = pair
    end
    Fix.stamp(ownerName) -- the owner who is griefed first is served first
    return pair
end

-- an owner is "busy" while something about them is still waiting (blocks counted, a question, blocks to fix)
function Fix.ownerBusy(name)
    for _, rec in ipairs(fixQueue) do
        if rec.owner == name then return true end
    end
    for _, pair in ipairs(askQueue) do
        if pair.ownerName == name then return true end
    end
    if currentAsk and currentAsk.ownerName == name then return true end
    for _, pair in pairs(pairsMap) do
        if pair.ownerName == name and (pair.status == "counting" or pair.status == "queued" or pair.status == "asking")
            and #pair.blocks > 0 then
            return true
        end
    end
    return false
end

-- owners with nothing waiting lose their place in the line
function Fix.prune()
    for name in pairs(Fix.firstGrief) do
        if not Fix.ownerBusy(name) then Fix.firstGrief[name] = nil end
    end
end

-- the pair of the owner who was griefed first
function Fix.nextAsk()
    Fix.prune()
    local bestIndex, bestAt
    for i, pair in ipairs(askQueue) do
        local at = Fix.firstGrief[pair.ownerName] or pair.firstAt or math.huge
        if (pair.holdUntil or 0) <= tick() and (not bestIndex or at < bestAt) then bestIndex, bestAt = i, at end
    end
    if bestIndex then return table.remove(askQueue, bestIndex) end
    return nil
end

-- the owner whose blocks are fixed next
-- normally: the owner who was griefed first. While somebody was skipped "for later": the others go first,
-- smaller and simpler builds before the big ones, and the skipped ones after them.
-- nil = only skipped owners are left and it is not time to go back yet (anyway = true ignores that)
function Fix.pickOwner(anyway)
    Fix.prune()
    local info, later, others = {}, false, false
    for _, rec in ipairs(fixQueue) do
        local o = rec.owner or ""
        local i = info[o]
        if not i then
            i = { at = Fix.firstGrief[o] or rec.queuedAt or 0, size = 0 }
            info[o] = i
            if Fix.deferred[o] then later = true else others = true end
        end
        i.size = i.size + (rec.detailed and 2 or 1)
    end
    if later and not others and not anyway and tick() < Fix.holdUntil then return nil end
    local best, bestGroup, bestKey, bestAt
    for o, i in pairs(info) do
        local group = Fix.deferred[o] and 1 or 0
        local key = later and i.size or i.at
        if not best or group < bestGroup or (group == bestGroup and (key < bestKey
            or (key == bestKey and (i.at < bestAt or (i.at == bestAt and o < best))))) then
            best, bestGroup, bestKey, bestAt = o, group, key, i.at
        end
    end
    return best
end

function Fix.queueText()
    local counts, order = {}, {}
    for _, rec in ipairs(fixQueue) do
        local o = rec.owner or "?"
        if not counts[o] then
            counts[o] = 0
            table.insert(order, o)
        end
        counts[o] = counts[o] + 1
    end
    table.sort(order, function(a, b)
        if (Fix.deferred[a] == nil) ~= (Fix.deferred[b] == nil) then return Fix.deferred[a] == nil end
        local fa, fb = Fix.firstGrief[a] or 0, Fix.firstGrief[b] or 0
        if fa ~= fb then return fa < fb end
        return a < b
    end)
    local bits = {}
    for i, o in ipairs(order) do bits[i] = o .. " (" .. counts[o] .. (Fix.deferred[o] and ", later" or "") .. ")" end
    return table.concat(bits, " > ")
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
    -- your own build: if YOU are holding the same tool right now, the change is most likely yours,
    -- whoever else is standing closer with that tool out
    if owner == LocalPlayer and CONFIG.OWN_TOOL_WINS and not state.test then
        for _, c in ipairs(cands) do
            if c.plr == LocalPlayer and c.age < 0.25 then
                return nil, "you were holding your " .. toolName .. " tool at that moment, so I treat it as yours", true
            end
        end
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
    Fix.memPending[part] = true
    Fix.forget(part)
    if why then log("paint ignored: " .. why, LOGC.dim) end
end

-- explosions throw blocks about: a block that was blown loose and flies away was not painted unanchored
function Fix.logUnanchor(part)
    local now = tick()
    local list = Fix.anchorLog
    table.insert(list, { part = part, t = now, pos = part.Position })
    while #list > 0 and (now - list[1].t > 3 or #list > 200) do table.remove(list, 1) end
end

function Fix.noteBlast(explosion)
    local ok, pos, radius = pcall(function() return explosion.Position, explosion.BlastRadius end)
    if not ok or not pos then return end
    table.insert(Fix.blasts, { pos = pos, radius = radius or 4, t = tick() })
    while #Fix.blasts > 20 do table.remove(Fix.blasts, 1) end
end

-- the reason when the block is flying, spinning or was thrown away from "from". Falling straight down is not it.
function Fix.flung(part, from)
    local ok, v, w = pcall(function() return part.AssemblyLinearVelocity, part.AssemblyAngularVelocity end)
    if ok and v then
        if math.sqrt(v.X * v.X + v.Z * v.Z) > CONFIG.EXPLODE_SPEED then return "it is flying sideways" end
        if v.Y > CONFIG.EXPLODE_SPEED then return "it is flying upward" end
    end
    if ok and w and w.Magnitude > 6 then return "it is spinning" end
    if from then
        local d = part.Position - from
        if math.sqrt(d.X * d.X + d.Z * d.Z) > CONFIG.EXPLODE_MOVE or d.Y > CONFIG.EXPLODE_MOVE then
            return "it was thrown away from its place"
        end
    end
    return nil
end

function Fix.explosive(part, clean)
    local now = tick()
    local pos = part.Position
    for _, b in ipairs(Fix.blasts) do
        if now - b.t <= 3 then
            local reach = b.radius * 1.5 + 8
            if (pos - b.pos).Magnitude <= reach or (clean.pos - b.pos).Magnitude <= reach then
                return "an explosion went off next to it"
            end
        end
    end
    local why = Fix.flung(part, clean.pos)
    if why then return why end
    -- blocks near it that came loose at the same moment: if one of them was flung it was a blast
    local mine
    for _, e in ipairs(Fix.anchorLog) do
        if e.part == part then mine = e.t end
    end
    mine = mine or now
    for _, e in ipairs(Fix.anchorLog) do
        if e.part ~= part and e.part.Parent and math.abs(e.t - mine) <= CONFIG.EXPLODE_TIME
            and (e.pos - clean.pos).Magnitude <= 40 and Fix.flung(e.part, e.pos) then
            return "the blocks next to it were flung at the same moment"
        end
    end
    return nil
end

-- a block's look changed: was it paint grief?
function Fix.judge(part)
    local clean = Fix.clean[part]
    if not clean or not part.Parent or not state.enabled or not alive then return end
    local now = readProps(part)
    if Fix.sameLook(clean, now) then -- painted back by hand
        Fix.clean[part] = nil
        Fix.memPending[part] = true
        Fix.forget(part)
        return
    end

    if clean.anchored and not now.anchored then
        local boom = Fix.explosive(part, clean)
        if boom then return Fix.accept(part, "not an unanchor grief, " .. boom) end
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

    -- one paint changes one block: a player who just changed one of THEIR OWN blocks did not also change this one
    local alibi = Fix.ownAct[griefer.Name]
    local changedAt = entry and entry.changedAt or tick()
    if not selfTest and alibi and alibi.part ~= part and math.abs(changedAt - alibi.t) <= CONFIG.ALIBI_TIME then
        return Fix.accept(part, griefer.Name .. " was changing one of their OWN blocks at that very moment, so it was not them [" .. why .. "]")
    end

    local unanchored = clean.anchored and not now.anchored
    local guard = Fix.guard[part]
    local guarded = guard and tick() <= guard.till
    -- your own build: another player painting it is grief too (you painting it is not, see findUser)
    local ownBuild = owner == LocalPlayer and not selfTest

    -- "Ask owner first" mode: an unanchored block waits for the owner's YES (unless it was just fixed,
    -- or it is your own build: nobody to ask)
    local askFirst = unanchored and state.unanchorAsk and not guarded and not ownBuild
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
            Fix.enqueue(rec)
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
        rec.guardRefix = guarded and true or nil
        Fix.forget(part)
        Fix.clean[part], Fix.guard[part] = nil, nil
        Fix.removing[part] = true -- if it falls out of the world first, that is not a second grief
        pair.count = pair.count + 1
        Fix.enqueue(rec)
        notify("⚠ " .. griefer.Name .. " UNANCHORED " .. ownerName .. "'s block. Deleting and rebuilding it now.", "#FF3333", Color3.fromRGB(255, 80, 80))
        if state.repairing then spawnFn(function() Fix.remove(part) end) end -- don't let it be dragged about
        return
    end

    if guarded then
        rec.kind, rec.part, rec.urgent = "paint", part, true
        rec.guardRefix = true
        Fix.guard[part] = nil
        Fix.enqueue(rec)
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
        Fix.enqueue(rec)
        log("PAINT GRIEF: " .. griefer.Name .. " painted another of " .. ownerName .. "'s blocks, fixing it too", LOGC.count)
        return
    end
    table.insert(pair.blocks, rec)
    local n, limit = #pair.blocks, ownBuild and CONFIG.OWN_THRESHOLD or CONFIG.PAINT_THRESHOLD
    log("PAINT GRIEF " .. n .. "/" .. limit .. ": " .. griefer.Name .. " painted " .. (ownBuild and "YOUR" or (ownerName .. "'s"))
        .. " block at (" .. fmtPos(rec.pos) .. ") - " .. why
        .. (ownBuild and " [that block is in your folder and not on my list of rebuilt blocks]" or ""), LOGC.count)
    if state.notify then
        toast(griefer.Name .. " is paint griefing " .. (ownBuild and "your build" or ownerName) .. ": " .. n .. "/" .. limit, Color3.fromRGB(255, 165, 0))
    end
    if pair.status == "counting" and n >= limit then
        pair.status = "queued"
        if ownBuild then
            Fix.approvePair(pair, true) -- nobody to ask, the owner is you
        else
            table.insert(askQueue, pair)
        end
    end
end

Fix.onLook = function(part, before)
    if not state.enabled or not alive or not part.Parent or not isValidBrick(part) then return end
    if tick() - (Fix.mine[part] or 0) < CONFIG.OWN_OP_TIME then return end -- my own paint / resize
    local entry = shadow[part]
    if entry and tick() - entry.born < 1 then return end -- a brand new block still being set up
    -- who just changed the look of one of their OWN blocks (the alibi in Fix.judge)
    local realOwner = Fix.ownerOf(part) or (entry and entry.owner)
    if realOwner then Fix.ownAct[realOwner] = { t = tick(), part = part } end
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

-- Anti Delcubes: a block went. Everything that goes in a burst (or during one) is remembered at once
function Fix.captureWipe(entry)
    if entry.done or Fix.dropped[entry.owner] then return end
    entry.done = true
    local rec = entry.rec
    local pair = getPair(entry.griefer or Fix.WIPER, entry.owner, "delcube")
    pair.status = "approved" -- no counting, no asking
    pair.count = pair.count + 1
    pair.dirty = true
    rec.pairKey, rec.delcube = pair.key, true
    Fix.enqueue(rec)
end

function Fix.wipeSeen(part, ownerName, griefer)
    local now = tick()
    local list = Fix.wipeLog
    while #list > 0 and now - list[1].t > CONFIG.DELCUBES_WINDOW do table.remove(list, 1) end
    local entry = { t = now, owner = ownerName, rec = snapshotBrick(part, ownerName), griefer = griefer }
    table.insert(list, entry)
    if now < Fix.wipeUntil then
        Fix.wipeUntil = now + CONFIG.DELCUBES_HOLD
        Fix.captureWipe(entry)
        return true
    end
    local owners, nOwners = {}, 0
    for _, e in ipairs(list) do
        if not owners[e.owner] then owners[e.owner] = true nOwners = nOwners + 1 end
    end
    if #list >= CONFIG.DELCUBES_BURST or (#list >= 3 and nOwners >= 2) then
        Fix.wipeUntil = now + CONFIG.DELCUBES_HOLD
        Fix.dropped = {} -- a new mass deletion
        notify("⚠ MASS DELETION: " .. #list .. "+ blocks of " .. nOwners .. "+ player(s) just vanished. Remembering every block and fixing the builds one by one.",
            "#FF3333", Color3.fromRGB(255, 80, 80))
        log("DELCUBES: mass deletion started (" .. #list .. " blocks, " .. nOwners .. " owner(s), "
            .. (griefer and griefer.Name or "nobody had a Delete tool out") .. ")", LOGC.count)
        for _, e in ipairs(list) do Fix.captureWipe(e) end
        return true
    end
    return false
end

local function handleRemoval(part)
    if not state.enabled or not alive then return end

    if Fix.removing[part] then -- I deleted it (or it is already being replaced)
        Fix.removing[part] = nil
        Fix.verdict = "script"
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
            if state.delcubes or state.wide then pcall(Fix.wideSeen, part, guard.rec.owner, griefer) end
            Fix.verdict, Fix.verdictBy = "grief", griefer and griefer.Name or "?"
            local rec = guard.rec
            resetRecord(rec)
            rec.kind, rec.part, rec.removePart, rec.blocked, rec.urgent = "delete", nil, nil, nil, true
            rec.guardRefix = true
            Fix.enqueue(rec)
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

    -- a block this script removed itself (a stray, a block in the way, an unanchored one) is never grief
    if tick() - (Fix.mine[part] or 0) < CONFIG.OWN_OP_TIME then
        log("ignored: I removed that block myself", LOGC.dim)
        Fix.verdict = "script"
        return
    end

    -- a block I am painting / resizing right now can be replaced by the server: that is not grief
    local mine = proxyRecs[part]
    if mine and mine.lastOpAt and tick() - mine.lastOpAt < 1.5 then
        log("ignored: that block was replaced by my own paint / resize", LOGC.dim)
        Fix.verdict = "script"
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
    if Fix.leaving[ownerName] and tick() - Fix.leaving[ownerName] < 60 then
        log("ignored: " .. ownerName .. " is leaving the server, their blocks go with them", LOGC.dim)
        return
    end

    -- /test mode: your own deleted blocks count as grief done by "another you"
    local selfTest = state.test and owner == LocalPlayer
    -- your own build: another player deleting it is grief too (you deleting it is not, see findUser)
    local ownBuild = owner == LocalPlayer and not selfTest

    -- who deleted it?
    local griefer, why, byOwner
    if selfTest then
        griefer = LocalPlayer
        why = assumed and "/test mode, no owner tag found so I assumed it's yours" or "/test mode, counting you as the griefer"
    else
        griefer, why, byOwner = findDeleter(part.Position, owner)
        if griefer == LocalPlayer and folder == LocalPlayer.Name and not rebuilt then
            griefer, why, byOwner = nil, "you deleted a block in your own folder", true
        end
    end
    -- for the block memory: taken by somebody else (or wiped while a delcubes mode is on) = missing
    if not byOwner and not (griefer and whitelist[griefer.UserId]) and (griefer or state.delcubes or state.wide) then
        Fix.verdict, Fix.verdictBy = "grief", griefer and griefer.Name or "?"
    end
    -- for the "not a single block left" check (Wide delcubes and the damage calculation)
    if (state.delcubes or state.wide) and not selfTest and not byOwner and not (griefer and whitelist[griefer.UserId]) then
        local okSeen, errSeen = pcall(Fix.wideSeen, part, ownerName, griefer)
        if not okSeen then log("ERROR in the server-empty check: " .. tostring(errSeen), LOGC.bad) end
    end
    -- Anti Delcubes: a mass deletion is remembered at once, whoever did it (or nobody had a Delete tool out)
    if state.delcubes and not selfTest and not byOwner and not (griefer and whitelist[griefer.UserId]) then
        local okWipe, handled = pcall(Fix.wipeSeen, part, ownerName, griefer)
        if not okWipe then
            log("ERROR in the mass-deletion check: " .. tostring(handled), LOGC.bad)
        elseif handled then
            return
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
        Fix.verdict = nil -- allowed: not something to put back later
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
    pair.dirty, pair.lastAt = true, now

    local note
    if pair.status == "approved" then
        Fix.enqueue(rec)
        note = ownerName .. " said YES earlier, rebuilding right away"
    else
        local limit = ownBuild and CONFIG.OWN_THRESHOLD or currentThreshold()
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
            if ownBuild then
                note = limit .. " block(s) of YOUR build = GRIEF, fixing it right away (nobody to ask, the owner is you)"
                Fix.approvePair(pair, true)
            else
                table.insert(askQueue, pair)
                note = limit .. " blocks in " .. took .. "s = GRIEF, going to ask " .. ownerName
            end
            if state.notify then
                notify((pair.test and "[TEST] " or "") .. "⚠ " .. griefer.Name .. " is GRIEFING "
                    .. (ownBuild and "YOUR build: " or (ownerName .. "'s blocks: ")) .. limit .. " deleted in " .. took .. "s.",
                    "#FF3333", Color3.fromRGB(255, 80, 80))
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
    Fix.verdict, Fix.verdictBy = nil, nil
    local ok, err = pcall(handleRemoval, part)
    if not ok then
        log("ERROR in the removal handler: " .. tostring(err), LOGC.bad)
    end
    local verdict = Fix.verdict
    if not ok then verdict = "grief" end -- better to remember too much than to lose it
    pcall(Fix.memGone, part, verdict, Fix.verdictBy)
    pcall(Fix.inheritOnRemoval, part)
    Fix.forget(part)
    untrackBrick(part)
end

------------------------------------------------------------------------
-- ASKING THE OWNER
------------------------------------------------------------------------
local ANSWERS = { y = true, yes = true, n = false, no = false }

-- the "blocks are still missing, rebuild them?" question
function Fix.approveMissing(pair, auto)
    pair.status = "approved"
    local n = 0
    for _, rec in ipairs(pair.recs) do
        local real = pairsMap[rec.pairKey or ""]
        if real then
            for i = #real.leftover, 1, -1 do
                if real.leftover[i] == rec then table.remove(real.leftover, i) end
            end
        end
        resetRecord(rec)
        rec.followUp, rec.followId, rec.followPrior, rec.urgent = true, pair.key, pair.prior or 0, true
        rec.followCount = (rec.followCount or 0) + 1
        Fix.enqueue(rec)
        if rec.delcube then Fix.firstGrief[rec.owner or ""] = 0 end -- finish this build before the next owner
        n = n + 1
    end
    pair.recs = {}
    if auto then
        local whose = pair.ownerName == LocalPlayer.Name and "your build" or (pair.ownerName .. "'s build")
        notify(n .. " block(s) of " .. whose .. " are still missing. " .. (state.tpMissing and "Going there to rebuild them" or "Rebuilding them")
            .. ", no need to ask.", "#00FF00", Color3.fromRGB(0, 255, 0))
    else
        notify(pair.ownerName .. " said YES. " .. (state.tpMissing and "Going to the " or "Rebuilding the ") .. n .. " missing block(s).",
            "#00FF00", Color3.fromRGB(0, 255, 0))
    end
end

function Fix.declineMissing(pair)
    pair.status = "declined"
    for _, rec in ipairs(pair.recs) do
        Fix.memForget(rec)
        local real = pairsMap[rec.pairKey or ""]
        if real then
            for i = #real.leftover, 1, -1 do
                if real.leftover[i] == rec then table.remove(real.leftover, i) end
            end
        end
    end
    notify(pair.ownerName .. " said NO. Leaving the " .. #pair.recs .. " missing block(s) alone.", "#FFA500", Color3.fromRGB(255, 165, 0))
    pair.recs = {}
end

-- called after a fix with blocks that are still missing (they already wait in their pair's leftover list)
function Fix.followUp(ownerName, missing, fixed)
    local griefer
    for _, rec in ipairs(missing) do
        rec.askedMissing = true
        local real = pairsMap[rec.pairKey or ""]
        if real and not griefer then griefer = real.griefer end
    end
    local pair = {
        key = "missing:" .. ownerName .. ":" .. tostring(tick()),
        kind = "missing",
        ownerName = ownerName,
        griefer = griefer,
        recs = missing,
        prior = fixed or 0,
        blocks = {},
        leftover = {},
        count = #missing,
        status = "queued",
        firstAt = tick(),
    }
    local owner = findPlayerByName(ownerName)
    local auto = owner == LocalPlayer and not state.test -- your own build: nobody to ask
    for _, rec in ipairs(missing) do
        if rec.delcube then auto = true end -- Anti Delcubes: never asks
    end
    if auto then
        Fix.approveMissing(pair, true)
        return
    end
    log(#missing .. " block(s) are still missing, going to ask " .. ownerName .. " if I should rebuild them", LOGC.info)
    table.insert(askQueue, pair)
end

local function approvePair(pair, auto)
    if pair.kind == "missing" then return Fix.approveMissing(pair, auto) end
    pair.status = "approved"
    local quiet = pair.lastAt and tick() - pair.lastAt > CONFIG.SETTLE_TIME -- nothing more is coming in
    for _, rec in ipairs(pair.blocks) do
        if quiet then rec.urgent = true end
        Fix.enqueue(rec)
    end
    pair.blocks = {}
    -- blocks from an earlier run that could not be finished get another try now
    for _, old in ipairs(pair.leftover) do
        resetRecord(old) -- also forgets an earlier "rebuild the missing ones?" question
        Fix.enqueue(old)
    end
    pair.leftover = {}
    local what = (pair.kind == "paint") and "'s paint..." or (pair.kind == "unanchor") and "'s unanchored blocks..." or "'s deleted blocks..."
    if auto then
        local did = (pair.kind == "paint") and " painted" or (pair.kind == "unanchor") and " unanchored" or " deleted"
        notify(pair.griefer.Name .. did .. " blocks of your build. Fixing it right away.", "#00FF00", Color3.fromRGB(0, 255, 0))
    else
        notify(pair.ownerName .. " said YES. Fixing " .. pair.griefer.Name .. what, "#00FF00", Color3.fromRGB(0, 255, 0))
    end
end
Fix.approvePair = approvePair

local function declinePair(pair)
    if pair.kind == "missing" then return Fix.declineMissing(pair) end
    pair.status = "declined"
    for _, rec in ipairs(pair.blocks) do
        local held = rec.part or rec.removePart
        if (rec.kind == "paint" or rec.kind == "unanchor") and held then -- keep the new look
            Fix.clean[held] = nil
            Fix.memPending[held] = true
        end
        Fix.memForget(rec)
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
            if (mine.Position - theirs.Position).Magnitude <= 20 then return true end -- already next to them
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

-- "I'm finished" in chat, to the owner whose blocks were just fixed (not for the 6 second guard re-fixes)
function Fix.announce(ownerName, batch, fixed, total)
    if not CONFIG.CHAT_WHEN_DONE or not ownerName or ownerName == "" or (total or 0) == 0 or (fixed or 0) == 0 then return end
    local real = 0
    for _, rec in ipairs(batch) do
        if not rec.guardRefix then real = real + 1 end
    end
    if real == 0 then return end
    local owner = findPlayerByName(ownerName)
    if not owner then return end
    if owner == LocalPlayer and not state.test then return end -- your own build: the notification is enough
    local now = tick()
    if Fix.lastDone[ownerName] and now - Fix.lastDone[ownerName] < CONFIG.DONE_COOLDOWN then
        log("finished message for " .. ownerName .. " skipped (one was sent a moment ago)", LOGC.dim)
        return
    end
    Fix.lastDone[ownerName] = now
    local text, skipped = nil, 0
    for _, rec in ipairs(batch) do
        if rec.skipped and not rec.done then skipped = skipped + 1 end
    end
    if fixed >= total then
        text = nameTag(owner) .. ", I'm finished! Your build is fixed (" .. fixed .. "/" .. total .. " blocks)."
    elseif skipped > 0 and fixed + skipped >= total then
        text = nameTag(owner) .. ", I'm finished! " .. fixed .. "/" .. total .. " blocks fixed, " .. skipped .. " skipped."
    else
        text = nameTag(owner) .. ", I fixed " .. fixed .. " of " .. total .. " blocks of your build. I'll try the rest again."
    end
    if #text > 195 then
        text = owner.Name .. ", I'm finished! " .. fixed .. "/" .. total .. " blocks fixed."
    end
    local method = sendChat(text)
    if method then
        log("sent in Roblox chat (" .. method .. "): " .. text, LOGC.ask)
    else
        log("couldn't send the finished message (no chat channel)", LOGC.bad)
    end
end

------------------------------ skip buttons ------------------------------
-- "Skip" or "Skip and go back later" was pressed for the owner being rebuilt right now
function Fix.halted()
    return Fix.job ~= nil and Fix.job.skip ~= nil
end

-- stop working on this block
function Fix.aborted(rec)
    return Fix.halted() or (rec ~= nil and rec.skipped == true)
end

-- not finished yet: missing, wrong size / place, or not painted yet
function Fix.unfinished(rec)
    if rec.blocked then return false end
    if not rec.done then return true end
    local part = not rec.notes.foreign and Fix.partOf(rec)
    return part and (colorsDiffer(part.Color, rec.color) or part.Material ~= rec.mat) or false
end

-- "Skip": forget everything that waits for this owner
function Fix.dropOwner(owner)
    local rest = {}
    for _, rec in ipairs(fixQueue) do
        if (rec.owner or "") == owner then rec.skipped, rec.blocked = true, true else table.insert(rest, rec) end
    end
    fixQueue = rest
    for i = #askQueue, 1, -1 do
        if askQueue[i].ownerName == owner then table.remove(askQueue, i) end
    end
    if Fix.asking and Fix.asking.ownerName == owner then Fix.asking.skipNow = true end
    for _, pair in pairs(pairsMap) do
        if pair.ownerName == owner then
            pair.blocks, pair.leftover, pair.painted = {}, {}, {}
            if pair.status == "queued" or pair.status == "asking" or pair.status == "approved" then resetAsk(pair) end
        end
    end
    Fix.deferred[owner], Fix.carried[owner] = nil, nil
    Fix.memForgetMissing(owner)
    if tick() < Fix.wipeUntil then Fix.dropped[owner] = true end
end

-- what happens to the rest of this owner's build after a skip
function Fix.finishSkip(mode, owner, batch)
    local left, done = {}, 0
    for _, rec in ipairs(batch) do
        if Fix.unfinished(rec) then
            table.insert(left, rec)
        elseif rec.done then
            done = done + 1
        end
    end
    local whose = owner == LocalPlayer.Name and "your build" or (owner .. "'s build")
    if mode == "later" then
        if #left == 0 then return end
        for _, rec in ipairs(left) do
            rec.done, rec.shaped, rec.tpTries, rec.missAt = false, false, nil, nil
            rec.requeued = true
            Fix.enqueue(rec)
        end
        Fix.deferSeq = Fix.deferSeq + 1
        Fix.deferred[owner] = Fix.deferSeq
        Fix.carried[owner] = (Fix.carried[owner] or 0) + done
        Fix.holdUntil = tick() + CONFIG.SKIP_WAIT
        notify("Skipped " .. whose .. " for now (" .. #left .. " block(s) left). I'll come back to it.",
            "#00BFFF", Color3.fromRGB(0, 190, 255))
    else
        for _, rec in ipairs(left) do rec.skipped, rec.blocked = true, true end
        Fix.dropOwner(owner)
        notify("Skipped " .. whose .. " (" .. #left .. " block(s) left as they are).", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
end

function Fix.skipOwner(later)
    if not state.enabled then return notify("Auto Fix is OFF.", "#FFA500", Color3.fromRGB(255, 165, 0)) end
    local mode = later and "later" or "drop"
    if Fix.job then -- rebuilding: the repair loop stops and handles the rest
        if not Fix.job.skip then
            Fix.job.skip = mode
            notify("Skipping " .. Fix.job.owner .. "...", "#00BFFF", Color3.fromRGB(0, 190, 255))
        end
        return
    end
    -- a question that is waiting for Y/N, otherwise the next build in line, otherwise the next question
    local pair = Fix.asking
    if pair and (pair.skipNow or (pair.status ~= "asking" and pair.status ~= "queued")) then pair = nil end
    local owner = not pair and Fix.pickOwner(true)
    if owner then
        local batch, rest = {}, {}
        for _, rec in ipairs(fixQueue) do
            if (rec.owner or "") == owner then table.insert(batch, rec) else table.insert(rest, rec) end
        end
        fixQueue = rest
        Fix.firstGrief[owner] = nil
        return Fix.finishSkip(mode, owner, batch)
    end
    pair = pair or Fix.nextAsk()
    if not pair then return notify("Nothing to skip right now.", "#FFFFFF", Color3.new(1, 1, 1)) end
    if pair == Fix.asking then pair.skipNow = true end
    if later then
        pair.status = "queued"
        pair.holdUntil = tick() + CONFIG.SKIP_WAIT
        Fix.firstGrief[pair.ownerName] = tick() -- to the back of the line
        table.insert(askQueue, pair)
        notify("Skipped " .. pair.ownerName .. " for now. I'll ask again later.", "#00BFFF", Color3.fromRGB(0, 190, 255))
    else
        if pair.kind == "missing" then
            for _, rec in ipairs(pair.recs) do rec.skipped, rec.blocked = true, true end
            pair.status = "dead"
        end
        Fix.dropOwner(pair.ownerName)
        notify("Skipped " .. pair.ownerName .. ".", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
end

function Fix.skipBlock()
    local rec = Fix.currentRec
    if not rec or rec.skipped then
        return notify("No block is being worked on right now.", "#FFFFFF", Color3.new(1, 1, 1))
    end
    rec.skipped, rec.blocked = true, true
    Fix.memForget(rec)
    notify("Skipped the block at (" .. fmtPos(rec.pos) .. ").", "#FFA500", Color3.fromRGB(255, 165, 0))
end

------------------------------ read back from the block memory ------------------------------
-- is another block taking up that spot by now? (rebuilt differently by hand, for example)
function Fix.occupied(rec)
    local lo, hi = Fix.bounds(rec.pos, rec.size)
    local volume = rec.size.X * rec.size.Y * rec.size.Z
    for _, p in ipairs(Fix.nearby(rec.pos, rec.size)) do
        local pLo, pHi = Fix.bounds(p.Position, p.Size)
        local shared = 1
        for _, axis in ipairs({ "X", "Y", "Z" }) do
            shared = shared * math.max(0, math.min(hi[axis], pHi[axis]) - math.max(lo[axis], pLo[axis]))
        end
        if shared > volume * 0.25 then return true end
    end
    return false
end

-- before an owner's build is rebuilt: every other block of theirs that is still missing
function Fix.recall(owner, batch)
    local list = Fix.mem[owner]
    if not list then return 0 end
    local first
    for _, rec in ipairs(batch) do
        if rec.kind == "delete" then
            first = rec
            break
        end
    end
    if not first then return 0 end
    local have = {}
    local function held(recs)
        for _, rec in ipairs(recs or {}) do
            if (rec.owner or "") == owner then have[Fix.memKey(rec.pos, rec.size)] = true end
        end
    end
    held(batch)
    held(fixQueue)
    -- what still waits for the owner's answer keeps waiting
    for _, pair in pairs(pairsMap) do
        if pair.ownerName == owner and (pair.status == "queued" or pair.status == "asking") then held(pair.blocks) end
    end
    for _, pair in ipairs(askQueue) do held(pair.recs) end
    held(Fix.asking and Fix.asking.recs)
    local found = {}
    for key, entry in pairs(list) do
        if entry.missing and not have[key] then table.insert(found, entry) end
    end
    local took, added = {}, 0
    for _, entry in ipairs(found) do
        local rec = Fix.newRecord(entry, "my block memory file", owner)
        if Fix.standing(rec) then
            Fix.memMark(entry, nil, nil) -- somebody put it back
        elseif not Fix.occupied(rec) then
            rec.pairKey, rec.delcube = first.pairKey, first.delcube
            took[entry.key], added = true, added + 1
            table.insert(batch, rec)
        end
    end
    if added > 0 then -- so nothing is rebuilt twice
        for _, pair in pairs(pairsMap) do
            if pair.ownerName == owner and pair.status ~= "queued" and pair.status ~= "asking" then
                for _, recs in ipairs({ pair.blocks, pair.leftover }) do
                    for i = #recs, 1, -1 do
                        if took[Fix.memKey(recs[i].pos, recs[i].size)] then table.remove(recs, i) end
                    end
                end
            end
        end
        log("block memory: " .. added .. " more missing block(s) of " .. owner .. " read from the file, rebuilding them too", LOGC.good)
    end
    return added
end

-- the script was run again in the same server: what was still missing is asked about
function Fix.memLoad()
    if not Fix.hasFiles or not CONFIG.MEMORY_FILE then
        log("no file functions in this executor: the block memory is only kept while the script runs", LOGC.bad)
        return
    end
    for _, plr in ipairs(Players:GetPlayers()) do
        local path = Fix.memPath(plr.Name)
        local ok, text = pcall(function() return isfile(path) and readfile(path) end)
        if ok and text then
            local server, entries = Fix.memParse(text)
            if server == tostring(game.JobId) then
                local recs = {}
                for _, e in ipairs(entries) do
                    local list = Fix.mem[plr.Name]
                    if e.missing and not (list and list[Fix.memKey(e.pos, e.size)]) then
                        local rec = Fix.newRecord(e, "my block memory file", plr.Name)
                        if not Fix.standing(rec) and not Fix.occupied(rec) then
                            local entry = Fix.memPut(plr.Name, e, nil)
                            Fix.memMark(entry, true, e.by)
                            table.insert(recs, rec)
                        end
                    end
                end
                if #recs > 0 then
                    local pair = getPair(Fix.WIPER, plr.Name, "memory")
                    for _, rec in ipairs(recs) do rec.pairKey = pair.key end
                    log("block memory: " .. #recs .. " block(s) of " .. plr.Name .. " were still missing when I stopped", LOGC.good)
                    Fix.followUp(plr.Name, recs, 0)
                end
            end
        end
    end
end

------------------------------ chat progress ------------------------------
function Fix.say(text)
    spawnFn(function() -- sending can wait on the server: never hold up the rebuild for it
        local method = sendChat(text)
        if method then
            log("sent in Roblox chat (" .. method .. "): " .. text, LOGC.ask)
        else
            log("couldn't send to Roblox chat: " .. text, LOGC.bad)
        end
    end)
end


------------------------------ Wide delcubes: not a single block left ------------------------------
function Fix.wideSeen(part, ownerName, griefer)
    local now = tick()
    local list = Fix.wideLog
    if #list > 0 and now - list[#list].t > CONFIG.WIDE_GAP then
        list = {}
        Fix.wideLog = list
    end
    table.insert(list, { t = now, owner = ownerName, rec = snapshotBrick(part, ownerName), griefer = griefer })
    if #list > 5000 then table.remove(list, 1) end
    Fix.lastRemovalAt = now
    Fix.emptyAt = now + 0.4 -- look once the block has really left
end

function Fix.serverEmpty()
    local bricks = workspace:FindFirstChild("Bricks")
    if not bricks then return false end
    for _, d in ipairs(bricks:GetDescendants()) do
        if isValidBrick(d) then return false end
    end
    return true
end

-- everything that was wiped, plus everything still in memory for those owners, to be rebuilt without asking
function Fix.captureWide(entries)
    if #entries == 0 then return end
    local owners = {}
    for _, e in ipairs(entries) do owners[e.owner] = true end
    local found, order = {}, {}
    local function keep(rec, griefer)
        local p, s = rec.pos, rec.size
        local key = string.format("%s|%.1f|%.1f|%.1f|%.1f|%.1f|%.1f", rec.owner or "", p.X, p.Y, p.Z, s.X, s.Y, s.Z)
        if not found[key] then table.insert(order, key) end
        found[key] = { rec = rec, griefer = griefer or (found[key] and found[key].griefer) }
    end
    -- normal grief handling of these owners is taken over: counted blocks, leftovers, questions, queue
    for _, pair in pairs(pairsMap) do
        if owners[pair.ownerName] then
            for _, rec in ipairs(pair.leftover) do keep(rec, pair.griefer) end
            for _, rec in ipairs(pair.blocks) do keep(rec, pair.griefer) end
            pair.leftover, pair.blocks, pair.painted = {}, {}, {}
            if pair.status == "queued" or pair.status == "asking" then resetAsk(pair) end
        end
    end
    for i = #askQueue, 1, -1 do
        local pair = askQueue[i]
        if owners[pair.ownerName] then
            for _, rec in ipairs(pair.recs or {}) do keep(rec, pair.griefer) end
            table.remove(askQueue, i)
        end
    end
    local asking = Fix.asking
    if asking and owners[asking.ownerName] then
        for _, rec in ipairs(asking.recs or {}) do keep(rec, asking.griefer) end
        asking.recs = asking.recs and {}
        asking.skipNow = true
    end
    local rest = {}
    for _, rec in ipairs(fixQueue) do
        if owners[rec.owner or ""] then keep(rec) else table.insert(rest, rec) end
    end
    fixQueue = rest
    for _, e in ipairs(entries) do keep(e.rec, e.griefer) end
    Fix.dropped = {}
    for _, key in ipairs(order) do
        local rec, griefer = found[key].rec, found[key].griefer
        resetRecord(rec)
        rec.kind, rec.part, rec.removePart, rec.blocked, rec.skipped, rec.followCount = "delete", nil, nil, nil, nil, nil
        Fix.captureWipe({ rec = rec, owner = rec.owner, griefer = griefer })
    end
end

function Fix.timeText(seconds)
    seconds = math.max(1, math.floor(seconds + 0.5))
    if seconds < 60 then return seconds .. " sec" end
    return math.floor(seconds / 60) .. " min " .. (seconds % 60) .. " sec"
end

-- blocks, builds (owners) and seconds for what waits from the wipe
function Fix.estimate()
    local blocks, weight, owners, builds = 0, 0, {}, 0
    for _, rec in ipairs(fixQueue) do
        if rec.delcube then
            blocks = blocks + 1
            weight = weight + (rec.detailed and 2 or 1)
            if not owners[rec.owner or ""] then
                owners[rec.owner or ""] = true
                builds = builds + 1
            end
        end
    end
    return blocks, builds, weight * (Fix.speed or CONFIG.SECONDS_PER_BLOCK) + builds * CONFIG.DELCUBES_SETTLE
end

-- not a single block left: say so, work out the damage, and in Wide mode say how long the rebuild will take.
-- Rebuilding and asking wait until this is done
function Fix.diagnose()
    Fix.diag = true
    local entries = Fix.wideLog
    Fix.wideLog = {}
    Fix.say(CONFIG.DIAG_MESSAGE)
    notify("Not a single block is left in the server. Checking the damage...", "#FF3333", Color3.fromRGB(255, 80, 80))
    if state.wide then Fix.captureWide(entries) end
    waitFn(CONFIG.DIAG_TIME)
    if not state.enabled or not alive then return end
    if state.wide then
        local more = Fix.wideLog -- anything that went while I was calculating
        Fix.wideLog = {}
        Fix.captureWide(more)
        local blocks, builds, seconds = Fix.estimate()
        if blocks > 0 then
            local text = string.format(CONFIG.ESTIMATE_MESSAGE, Fix.timeText(seconds), blocks, builds)
            Fix.say(text)
            notify(text, "#00FF00", Color3.fromRGB(0, 255, 0))
        end
    end
end

local function askOwner(pair)
    local owner = Players:FindFirstChild(pair.ownerName)
    if not owner or not owner:IsA("Player") then
        pair.status = "dead"
        pair.blocks = {}
        return
    end

    local goToOwner = owner ~= LocalPlayer and CONFIG.TELEPORT_TO_OWNER and state.tpMissing
    if goToOwner and not teleportToPlayer(owner) then
        resetAsk(pair)
        notify("Couldn't reach " .. owner.Name .. ". Will ask again later.", "#FFA500", Color3.fromRGB(255, 165, 0))
        return
    end
    if goToOwner then
        log("teleported next to " .. owner.Name, LOGC.info)
    end
    waitFn(0.5)
    if not state.enabled or pair.status ~= "queued" or pair.skipNow then return end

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
    if pair.kind == "missing" then
        text = nameTag(owner) .. ", " .. string.format(CONFIG.MISSING_QUESTION, #pair.recs)
        if #text > 195 then text = owner.Name .. ", " .. string.format(CONFIG.MISSING_QUESTION, #pair.recs) end
    end
    local question = text
    local method = sendChat(text)
    if method then
        log("sent in Roblox chat (" .. method .. "): " .. text, LOGC.ask)
        toast("Asked in chat: " .. question, Color3.fromRGB(255, 255, 0))
    else
        notify("Couldn't send to Roblox chat (no chat channel), so only you see this: " .. question, "#FF0000", Color3.fromRGB(255, 0, 0))
    end

    while pair.status == "asking" and not pair.skipNow and state.enabled and alive and tick() - pair.askedAt < CONFIG.ASK_TIMEOUT do
        waitFn(0.25)
    end

    if pair.status == "asking" and not pair.skipNow then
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

-- the button (and /delcubes) goes round: OFF -> ON -> Wide -> OFF
function Fix.nextDelcubes()
    if state.wide then return Fix.setDelcubes("off") end
    return Fix.setDelcubes(state.delcubes and "wide" or "on")
end

function Fix.setDelcubes(mode)
    state.delcubes, state.wide = mode == "on", mode == "wide"
    Fix.wipeLog, Fix.wipeUntil = {}, 0
    Fix.wideLog, Fix.emptyAt = {}, nil
    if state.delcubes then
        notify("Anti Delcubes: ON. Mass deletions are remembered at once and fixed owner by owner.", "#00FF00", Color3.fromRGB(0, 255, 0))
    elseif state.wide then
        notify("Wide delcubes: ON. Reacts only when not a single block is left in the server.", "#00BFFF", Color3.fromRGB(0, 190, 255))
    else
        Fix.kit.paused = false
        notify("Anti Delcubes: OFF.", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
    if onStateChanged then onStateChanged() end
end

function Fix.setTpMissing(on)
    state.tpMissing = on and true or false
    if state.tpMissing then
        notify("TP to missing: ON. Blocks out of reach are rebuilt from next to them.", "#00FF00", Color3.fromRGB(0, 255, 0))
    else
        notify("TP to missing: OFF. I won't teleport you at all.", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
    if onStateChanged then onStateChanged() end
end

-- Anti Delcubes: no Build or Paint tool = say so once, wait, keep remembering. true while paused
function Fix.kitCheck()
    if not (state.delcubes or state.wide) or #fixQueue == 0 then
        Fix.kit.paused = false
        return false
    end
    local missing = {}
    if not findTool("Build") then table.insert(missing, "Build") end
    if not findTool("Paint") then table.insert(missing, "Paint") end
    if #missing > 0 then
        if not Fix.kit.paused then
            Fix.kit.paused = true
            pcall(sendChat, CONFIG.DELCUBES_KIT_MESSAGE)
            notify(CONFIG.DELCUBES_KIT_MESSAGE .. " (missing: " .. table.concat(missing, " + ") .. "). Paused, " .. #fixQueue
                .. " block(s) remembered.", "#FF3333", Color3.fromRGB(255, 80, 80))
            log("PAUSED: no " .. table.concat(missing, " / ") .. " tool. " .. #fixQueue .. " block(s) are remembered and wait for it", LOGC.bad)
        end
        return true
    end
    if Fix.kit.paused then
        Fix.kit.paused = false
        notify("The bkit is back. Fixing the remembered blocks now.", "#00FF00", Color3.fromRGB(0, 255, 0))
    end
    return false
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
    elseif lowered == "/delcubes" then
        log("command received: /delcubes", LOGC.dim)
        Fix.nextDelcubes()
    elseif lowered == "/tpmissing" then
        log("command received: /tpmissing", LOGC.dim)
        Fix.setTpMissing(not state.tpMissing)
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
    Fix.leaving[plr.Name] = nil
    hookPlayer(plr)
    if refreshPlayerList then refreshPlayerList() end
end))
track(Players.PlayerRemoving:Connect(function(plr)
    Fix.leaving[plr.Name] = tick()
    deleteSeen[plr], Fix.paintSeen[plr] = nil, nil
    if plr ~= LocalPlayer then Fix.mem[plr.Name], Fix.memDirty[plr.Name] = nil, true end -- their build goes with them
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
        -- not in the middle of a rebuild: asking teleports me next to the owner
        -- (and not while the damage is being calculated, or blocks are still going in Wide mode)
        local wiping = Fix.diag or (state.wide and tick() - Fix.lastRemovalAt < 3)
        if state.enabled and #askQueue > 0 and not state.repairing and not wiping then
            local pair = Fix.nextAsk()
            if pair and pair.status == "queued" then
                Fix.asking = pair
                local ok, err = pcall(askOwner, pair)
                Fix.asking, pair.skipNow = nil, nil
                if currentAsk == pair and pair.status ~= "asking" then currentAsk = nil end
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
        if state.enabled and not state.repairing and not Fix.diag and not (state.wide and tick() - Fix.lastRemovalAt < 2)
            and #fixQueue > 0 and not Fix.kitCheck() and Fix.pickOwner() then
            state.repairing = true
            -- the owner who was griefed first is fixed first; the others wait in line
            local owner = Fix.pickOwner()
            Fix.job = { owner = owner }
            repeat
                if Fix.job.skip or Fix.diag then break end
                owner = Fix.pickOwner() or owner
                Fix.job.owner = owner
                local urgent, newest, settle = false, 0, CONFIG.SETTLE_TIME
                for _, rec in ipairs(fixQueue) do
                    if (rec.owner or "") == owner then
                        if rec.urgent then urgent = true end
                        if rec.delcube then settle = math.max(settle, CONFIG.DELCUBES_SETTLE) end
                        newest = math.max(newest, rec.queuedAt or 0)
                    end
                end
                local left = settle - (tick() - newest)
                if urgent or left <= 0 or not alive or owner == nil then break end
                waitFn(math.min(left, 0.25) + 0.01)
            until false
            local batch, rest = {}, {}
            if not Fix.diag then
                for _, rec in ipairs(fixQueue) do
                    rec.requeued = nil
                    if (rec.owner or "") == owner then table.insert(batch, rec) else table.insert(rest, rec) end
                end
                fixQueue = rest
                Fix.firstGrief[owner or ""] = nil -- new grief against this owner gets a fresh place in line
            end
            -- anything else of theirs that is missing is read from the block memory
            if #batch > 0 and not Fix.halted() then
                local okRecall, errRecall = pcall(Fix.recall, owner, batch)
                if not okRecall then log("ERROR reading the block memory: " .. tostring(errRecall), LOGC.bad) end
            end
            -- blocks of this owner that were already done before "Skip and go back later"
            local carried = 0
            if #batch > 0 then
                carried = Fix.carried[owner] or 0
                Fix.deferred[owner], Fix.carried[owner] = nil, nil
            end
            if #batch > 0 then
                log("queue: fixing " .. tostring(owner) .. "'s " .. #batch .. " block(s) now"
                    .. (#rest > 0 and ("; waiting: " .. Fix.queueText()) or ""), LOGC.info)
            end
            local startedAt, ok, fixed, total = tick(), true, 0, 0
            if not Fix.halted() and #batch > 0 then
                ok, fixed, total = pcall(Fix.repairBatch, batch)
            end
            local skip = Fix.job.skip
            Fix.job = nil
            if skip and #batch > 0 and fixed > 0 then -- pressed when everything was done already: finish normally
                local unfinished = false
                for _, rec in ipairs(batch) do
                    if Fix.unfinished(rec) then unfinished = true break end
                end
                if not unfinished then skip = nil end
            end
            if ok and not skip and fixed > 0 then -- how fast I am, for the time estimate
                local weight = 0
                for _, rec in ipairs(batch) do weight = weight + (rec.detailed and 2 or 1) end
                local per = (tick() - startedAt) / weight
                Fix.speed = Fix.speed and (Fix.speed + per) / 2 or per
            end
            local missing, missingOwner = {}, owner
            if skip then
                if #batch > 0 then
                    if carried > 0 then Fix.carried[owner] = carried end
                    Fix.finishSkip(skip, owner, batch)
                end
            elseif ok and total == 0 then
                log("nothing left to rebuild", LOGC.dim)
            elseif ok then
                local good = fixed == total
                notify("Auto Fix fixed " .. tostring(fixed) .. "/" .. tostring(total) .. " blocks exactly. Guarding them for " .. CONFIG.GUARD_TIME .. "s.",
                    good and "#00FF00" or "#FFA500",
                    good and Color3.fromRGB(0, 255, 0) or Color3.fromRGB(255, 165, 0))
                local wipeBatch = false
                for _, rec in ipairs(batch) do
                    if rec.delcube then wipeBatch = true break end
                end
                if (CONFIG.ASK_MISSING or wipeBatch) and not good and owner and owner ~= "" then
                    missing = Fix.missingOf(batch)
                end
                if #missing > 0 then
                    -- "I'm finished" comes after the missing blocks were asked about and rebuilt
                    log(#missing .. " block(s) are still missing, so no finished message yet", LOGC.dim)
                else
                    local prior = Fix.priorOf(batch) + carried
                    local sent, err = pcall(Fix.announce, owner, batch, fixed + prior, total + prior)
                    if not sent then log("ERROR while sending the finished message: " .. tostring(err), LOGC.bad) end
                end
            else
                warn("[Auto Fix] repair failed: " .. tostring(fixed))
                log("ERROR while rebuilding: " .. tostring(fixed), LOGC.bad)
            end

            -- nothing is forgotten: blocks that could not be finished wait for the next detection
            local kept = 0
            for _, rec in ipairs(batch) do
                if not rec.done and not rec.skipped and not rec.requeued then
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
            if #missing > 0 then
                local okAsk, errAsk = pcall(Fix.followUp, missingOwner, missing, fixed + Fix.priorOf(batch) + carried)
                if not okAsk then log("ERROR while preparing the missing-blocks question: " .. tostring(errAsk), LOGC.bad) end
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
            Fix.prune()
            state.repairing = false
        end
    end
end)

-- keeps the block memory and its file up to date
spawnFn(function()
    local savedAt = 0
    while alive do
        waitFn(0.5)
        if Fix.memReady and state.enabled then
            local ok, err = pcall(Fix.memSettle)
            if not ok then log("ERROR in the block memory: " .. tostring(err), LOGC.bad) end
        end
        if Fix.memReady and next(Fix.memDirty) then
            local since = tick() - savedAt
            if since >= CONFIG.MEMORY_SAVE_EVERY or (Fix.memUrgent and since >= CONFIG.MEMORY_SAVE_SOON
                and tick() - Fix.memUrgent >= CONFIG.MEMORY_SAVE_CALM) then
                savedAt = tick()
                local ok, err = pcall(Fix.memSave, true)
                if not ok then
                    Fix.memSaving = nil
                    log("ERROR while saving the block memory: " .. tostring(err), LOGC.bad)
                end
            end
        end
    end
end)

-- not a single block left after a removal?
spawnFn(function()
    while alive do
        waitFn(0.2)
        if state.enabled and Fix.emptyAt and tick() >= Fix.emptyAt then
            Fix.emptyAt = nil
            if (state.delcubes or state.wide) and not Fix.diag and #Fix.wideLog > 0 and Fix.serverEmpty() then
                local ok, err = pcall(Fix.diagnose)
                Fix.diag = false
                if not ok then log("ERROR while calculating the damage: " .. tostring(err), LOGC.bad) end
            end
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
-- LOOKS: round icon (a Roblox decal), glitch text, intro and the small "Error SCP-303" title
------------------------------------------------------------------------
Fix.titles = setmetatable({}, { __mode = "k" }) -- BillboardGui -> function(burst) that animates it

-- the round icon on the menu button and in the intro: a Roblox decal inside a ring that is green while
-- Auto Fix is ON and red while it is OFF. A decal id is not always an image id, so the real picture is
-- looked up (GetObjects) and used when it is found. "AF" shows until the picture has loaded.
Fix.ICON_ON = Color3.fromRGB(50, 160, 85)
Fix.ICON_OFF = Color3.fromRGB(185, 65, 65)
Fix.iconImages = {}
Fix.iconTexture = nil -- nil = not looked up yet, false = no better picture found, string = the real picture

function Fix.iconResolve()
    if Fix.iconTexture ~= nil then return end
    Fix.iconTexture = false
    spawnFn(function()
        local ok, found = pcall(function() return game:GetObjects("rbxassetid://" .. CONFIG.ICON_ID)[1] end)
        if ok and found then
            local texture
            pcall(function() texture = found.Texture end)
            if type(texture) == "string" and texture ~= "" then Fix.iconTexture = texture end
            pcall(function() found:Destroy() end)
        end
        if Fix.iconTexture then
            for _, img in ipairs(Fix.iconImages) do
                if img.Parent then img.Image = Fix.iconTexture end
            end
        end
    end)
end

function Fix.iconState(icon, on)
    icon.on = on
    icon.host.BackgroundColor3 = on and Fix.ICON_ON or Fix.ICON_OFF
end

function Fix.drawIcon(host, size)
    host.BackgroundColor3 = Fix.ICON_ON
    addCorner(host, size) -- radius bigger than half the size = a circle
    local inset = math.max(2, math.floor(size * 0.07))

    local label = Instance.new("TextLabel") -- only visible while the picture is not there
    label.Name = "IconFallback"
    label.BackgroundTransparency = 1
    label.Size = UDim2.new(1, 0, 1, 0)
    label.Text = "AF"
    label.Font = Enum.Font.GothamBold
    label.TextSize = math.max(10, math.floor(size * 0.36))
    label.TextColor3 = Color3.new(1, 1, 1)
    local z = host.ZIndex or 1
    label.ZIndex = z + 1
    label.Parent = host

    local img = Instance.new("ImageLabel")
    img.Name = "Icon"
    img.AnchorPoint = Vector2.new(0.5, 0.5)
    img.Position = UDim2.new(0.5, 0, 0.5, 0)
    img.Size = UDim2.new(1, -inset * 2, 1, -inset * 2)
    img.BackgroundTransparency = 1
    img.ScaleType = Enum.ScaleType.Crop
    img.Image = Fix.iconTexture or ("rbxassetid://" .. CONFIG.ICON_ID)
    img.ZIndex = z + 2
    img.Parent = host
    addCorner(img, size)
    table.insert(Fix.iconImages, img)
    Fix.iconResolve()

    local icon = { host = host, image = img, fallback = label }
    Fix.iconState(icon, true)
    spawnFn(function()
        for _ = 1, 40 do -- up to 10 seconds
            if img.IsLoaded then
                label.Visible = false
                return
            end
            waitFn(0.25)
        end
    end)
    return icon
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

function Fix.glitchLabel(parent, text, font, mainColor, maxSize, small)
    local g = { text = text, shown = nil, mainColor = mainColor }
    local function make(container, color, z, pos, size)
        local l = Instance.new("TextLabel")
        l.BackgroundTransparency = 1
        l.Size = size or UDim2.new(1, 0, 1, 0)
        l.Position = pos or UDim2.new(0, 0, 0, 0)
        l.Font = font
        l.TextScaled = not small -- the title over my head changes many times a second: a fixed size is cheaper
        if small then l.TextSize = maxSize end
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
    outline.Thickness = small and 1 or 1.5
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
        local shift = small and 3 or 9
        g.bandText.Position = UDim2.new(0, math.random(-shift, shift), -y / h, 0)
        g.band.Visible = true
    end
    -- burst = true: heavy glitch frame, false: calm with a tiny jitter
    function g.update(burst)
        g.small = small
        if burst then
            local amount = math.random(small and 1 or 2, small and 2 or 5) * (math.random() < 0.5 and -1 or 1)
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

-- the "Error SCP-303" title over the head of one account (client side: only people running the script see it).
-- It behaves like the name above a player: small, the same size on screen at any distance, hidden far away.
function Fix.makeTitle(head)
    local old = head:FindFirstChild("AutoFixTitle")
    if old then old:Destroy() end
    local bb = Instance.new("BillboardGui")
    bb.Name = "AutoFixTitle"
    bb.Adornee = head
    bb.Size = UDim2.new(0, 110, 0, 18) -- pixels, so it does not grow or shrink with the distance
    bb.StudsOffset = Vector3.new(0, CONFIG.TITLE_HEIGHT, 0)
    bb.AlwaysOnTop = false
    bb.MaxDistance = 100 -- like the name tags
    bb.LightInfluence = 0
    bb.Active = false
    bb.ResetOnSpawn = false
    local holder = Instance.new("Frame")
    holder.Size = UDim2.new(1, 0, 1, 0)
    holder.BackgroundTransparency = 1
    holder.Parent = bb
    local g = Fix.glitchLabel(holder, CONFIG.TITLE_TEXT, Enum.Font.Code, Color3.fromRGB(255, 62, 78), 14, true)

    local line = Instance.new("Frame") -- flickering red underline
    line.Size = UDim2.new(0.9, 0, 0, 1)
    line.Position = UDim2.new(0.05, 0, 1, -1)
    line.BackgroundColor3 = Color3.fromRGB(255, 40, 60)
    line.BorderSizePixel = 0
    line.ZIndex = 5
    line.Parent = holder
    local scan = Instance.new("Frame") -- a thin scan bar that jumps around during a burst
    scan.Size = UDim2.new(1, 0, 0, 1)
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
            line.Size = UDim2.new(0.3 + math.random() * 0.7, 0, 0, 1)
        else
            scan.Visible = false
            line.Size = UDim2.new(0.9, 0, 0, 1)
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
    Fix.drawIcon(badge, 130)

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
-- THE WINDOW: tap the round icon to open / close it
------------------------------------------------------------------------
local GREEN = Color3.fromRGB(50, 160, 85)
local RED = Color3.fromRGB(185, 65, 65)
local GREY = Color3.fromRGB(72, 66, 88)
local BLUE = Color3.fromRGB(45, 125, 220)

local box = Instance.new("Frame")
box.Name = "AutoFixBox"
box.Size = UDim2.new(0, 40, 0, 40)
box.Position = UDim2.new(0, 12, 0.22, 0)
box.BackgroundTransparency = 1
box.Parent = gui

local bubble = Instance.new("TextButton")
bubble.Name = "AutoFixButton"
bubble.Size = UDim2.new(0, 40, 0, 40)
bubble.Text = ""
bubble.AutoButtonColor = false
bubble.Parent = box
local buttonIcon = Fix.drawIcon(bubble, 40) -- the Roblox decal in a green / red ring

-- the window: tabs on the left, see-through obsidian over a picture. UI holds its parts and helpers
local UI = {
    W = 460, H = 272, SIDE = 112, CW = 336, CH = 220,
    base = Color3.fromRGB(11, 9, 17), -- obsidian
    glass = Color3.fromRGB(23, 19, 33),
    edge = Color3.fromRGB(140, 112, 200),
    accent = Color3.fromRGB(116, 80, 204),
    dim = Color3.fromRGB(200, 193, 216),
    switches = {}, tabs = {}, pages = {},
}

function UI.stroke(obj, transparency)
    local s = Instance.new("UIStroke")
    s.Color = UI.edge
    s.Transparency = transparency
    s.Thickness = 1
    pcall(function() s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border end) -- the edge of the box, not of the text
    s.Parent = obj
end

function UI.frame(parent, x, y, w, h, transparency, color, radius)
    local f = Instance.new("Frame")
    f.Position = UDim2.new(0, x, 0, y)
    f.Size = UDim2.new(0, w, 0, h)
    f.BackgroundColor3 = color or UI.base
    f.BackgroundTransparency = transparency
    f.BorderSizePixel = 0
    f.ZIndex = 2
    f.Parent = parent
    if radius then addCorner(f, radius) end
    return f
end

function UI.label(parent, text, x, y, w, h, size, color, font)
    local l = Instance.new("TextLabel")
    l.Position = UDim2.new(0, x, 0, y)
    l.Size = UDim2.new(0, w, 0, h)
    l.BackgroundTransparency = 1
    l.Text = text
    l.Font = font or Enum.Font.GothamBold
    l.TextSize = size
    l.TextColor3 = color or Color3.new(1, 1, 1)
    l.TextStrokeTransparency = 0.6 -- readable over any picture
    l.TextXAlignment = Enum.TextXAlignment.Left
    l.ZIndex = 3
    l.Parent = parent
    return l
end

function UI.button(parent, text, x, y, w, h, transparency, size)
    local b = Instance.new("TextButton")
    b.Position = UDim2.new(0, x, 0, y)
    b.Size = UDim2.new(0, w, 0, h)
    b.BackgroundColor3 = UI.glass
    b.BackgroundTransparency = transparency
    b.BorderSizePixel = 0
    b.Text = text
    b.TextColor3 = Color3.new(1, 1, 1)
    b.TextStrokeTransparency = 0.6
    b.Font = Enum.Font.GothamBold
    b.TextSize = size
    b.ZIndex = 3
    b.Parent = parent
    addCorner(b, 8)
    return b
end

-- a card you can tap: its name, one line about it, and a switch (or an arrow when it is an action)
function UI.row(page, index, note, isAction)
    local height = 50
    local b = UI.button(page, "", 0, (index - 1) * (height + 6), UI.CW, height, 0.3, 13)
    b.TextXAlignment = Enum.TextXAlignment.Left
    b.TextYAlignment = Enum.TextYAlignment.Top
    UI.stroke(b, 0.6)
    local pad = Instance.new("UIPadding")
    pad.PaddingLeft = UDim.new(0, 12)
    pad.PaddingRight = UDim.new(0, 10)
    pad.PaddingTop = UDim.new(0, 10)
    pad.Parent = b
    UI.label(b, note, 0, 18, UI.CW - 74, 14, 10, UI.dim, Enum.Font.Gotham)
    if isAction then
        UI.label(b, ">", UI.CW - 36, height / 2 - 20, 14, 20, 16, UI.edge)
    else
        local rail = UI.frame(b, UI.CW - 60, height / 2 - 19, 38, 18, 0, GREY, 9)
        local knob = UI.frame(rail, 2, 2, 14, 14, 0, Color3.new(1, 1, 1), 7)
        UI.switches[b] = { rail = rail, knob = knob }
    end
    return b
end

function UI.switch(button, on, color)
    local s = UI.switches[button]
    if not s then return end
    s.rail.BackgroundColor3 = on and (color or GREEN) or GREY
    s.knob.Position = UDim2.new(0, on and 22 or 2, 0, 2)
end

function UI.viewport()
    local ok, size = pcall(function() return workspace.CurrentCamera.ViewportSize end)
    if ok and size and size.X > 0 and size.Y > 0 then return size end
    return nil
end

-- shrinks on a small screen, and is never left (partly) off it
function UI.fit()
    local view = UI.viewport()
    if not view then return end
    local scale = math.max(0.5, math.min(1, (view.X - 20) / UI.W, (view.Y - 70) / UI.H))
    UI.scale.Scale = scale
    local at = UI.window.Position
    local maxX = math.max(0, (view.X - UI.W * scale) / 2)
    local maxY = math.max(0, (view.Y - 70 - UI.H * scale) / 2)
    UI.window.Position = UDim2.new(0.5, math.max(-maxX, math.min(maxX, at.X.Offset)),
        0.5, math.max(-maxY, math.min(maxY, at.Y.Offset)))
end

-- the picture behind everything. Until it has loaded the window is plain obsidian
function UI.loadBackdrop(picture)
    local thumb = "rbxthumb://type=Asset&id=" .. CONFIG.BACKGROUND_ID .. "&w=420&h=420"
    picture.Image = thumb
    spawnFn(function()
        -- a decal id is not always a picture id: look up the real, full size one
        local ok, found = pcall(function() return game:GetObjects("rbxassetid://" .. CONFIG.BACKGROUND_ID)[1] end)
        if ok and found then
            local texture
            pcall(function() texture = found.Texture end)
            pcall(function() found:Destroy() end)
            if type(texture) == "string" and texture ~= "" then picture.Image = texture end
        end
        local waited = 0
        while alive and not picture.IsLoaded do
            waitFn(0.5)
            if UI.window.Visible then -- pictures only load once they are shown
                waited = waited + 1
                if waited == 10 then picture.Image = thumb end
                if waited == 30 then
                    log("the window's background picture (" .. CONFIG.BACKGROUND_ID .. ") did not load", LOGC.bad)
                    return
                end
            end
        end
        -- only the picture now, so the background is exactly as see-through as asked
        if picture.IsLoaded then UI.window.BackgroundTransparency = 1 end
    end)
end

do
    local window = Instance.new("Frame")
    window.Name = "AutoFixWindow"
    window.AnchorPoint = Vector2.new(0.5, 0.5)
    window.Position = UDim2.new(0.5, 0, 0.5, 0)
    window.Size = UDim2.new(0, UI.W, 0, UI.H)
    window.BackgroundColor3 = UI.base
    window.BackgroundTransparency = CONFIG.BACKGROUND_TRANSPARENCY
    window.BorderSizePixel = 0
    window.Active = true -- taps on it do not go through to the game
    window.Visible = false
    window.Parent = gui
    addCorner(window, 12)
    UI.stroke(window, 0.3)
    UI.window = window
    UI.scale = Instance.new("UIScale")
    UI.scale.Parent = window

    local picture = Instance.new("ImageLabel")
    picture.Name = "AutoFixBackground"
    picture.Size = UDim2.new(1, 0, 1, 0)
    picture.BackgroundTransparency = 1
    picture.ImageTransparency = CONFIG.BACKGROUND_TRANSPARENCY
    picture.ScaleType = Enum.ScaleType.Crop
    picture.ZIndex = 1
    picture.Parent = window
    addCorner(picture, 12)
    UI.loadBackdrop(picture)

    -- title bar: drag it to move the window
    local bar = UI.frame(window, 6, 6, UI.W - 12, 34, 0.25, UI.base, 8)
    bar.Name = "AutoFixTitleBar"
    bar.Active = true
    UI.stroke(bar, 0.6)
    UI.bar = bar
    UI.label(bar, "Auto Fix", 12, 2, 200, 17, 14)
    UI.label(bar, CONFIG.INTRO_TEXT, 12, 19, 260, 12, 10, UI.dim, Enum.Font.Gotham)
    UI.pill = UI.label(bar, "", UI.W - 100, 8, 44, 18, 11)
    UI.pill.TextXAlignment = Enum.TextXAlignment.Center
    UI.pill.BackgroundTransparency = 0.15
    addCorner(UI.pill, 9)
    UI.close = UI.button(bar, "X", UI.W - 46, 3, 30, 28, 0.35, 13)

    -- tabs
    local side = UI.frame(window, 6, 46, UI.SIDE - 6, UI.CH, 0.35, UI.base, 8)
    side.Name = "AutoFixTabs"
    UI.stroke(side, 0.6)
    local tabs = { { "home", "Home" }, { "rebuild", "Rebuild" }, { "queue", "Queue" },
        { "whitelist", "Whitelist" }, { "console", "Console" } }
    for i, tab in ipairs(tabs) do
        UI.tabs[tab[1]] = UI.button(side, tab[2], 6, 8 + (i - 1) * 42, UI.SIDE - 18, 36, 0.5, 12)
        local page = UI.frame(window, UI.SIDE + 6, 46, UI.CW, UI.CH, 1)
        page.Name = "AutoFixPage_" .. tab[1]
        page.Visible = false
        UI.pages[tab[1]] = page
    end
end

local mainBtn = UI.row(UI.pages.home, 1, "Watches every block and rebuilds griefed ones")
local notifyBtn = UI.row(UI.pages.home, 2, "Tells you when someone is griefing")
local unanchorBtn = UI.row(UI.pages.home, 3, "What happens when a griefer unanchors a block")
local doneBtn = UI.row(UI.pages.home, 4, "Says in chat when a build is fixed")

local delcubesBtn = UI.row(UI.pages.rebuild, 1, "Mass deletions. Tap to change: OFF, ON, Wide")
local tpBtn = UI.row(UI.pages.rebuild, 2, "Teleports only to a block that is out of reach")

local skipBtn = UI.row(UI.pages.queue, 1, "Leave this owner's build and go to the next", true)
skipBtn.Text = "Skip"
local laterBtn = UI.row(UI.pages.queue, 2, "Do the other builds first, then come back", true)
laterBtn.Text = "Skip and go back later"
local blockBtn = UI.row(UI.pages.queue, 3, "Give up on this one block and carry on", true)
blockBtn.Text = "Skip current block"

-- whitelist tab
local wlList = Instance.new("ScrollingFrame")
do
    local card = UI.frame(UI.pages.whitelist, 0, 0, UI.CW, UI.CH, 0.3, UI.glass, 8)
    UI.stroke(card, 0.6)
    UI.label(card, "Whitelist (tap a player)", 10, 4, UI.CW - 20, 22, 13)
    wlList.Size = UDim2.new(1, -12, 1, -36)
    wlList.Position = UDim2.new(0, 6, 0, 30)
    wlList.BackgroundTransparency = 1
    wlList.BorderSizePixel = 0
    wlList.ScrollBarThickness = 4
    wlList.CanvasSize = UDim2.new(0, 0, 0, 0)
    wlList.AutomaticCanvasSize = Enum.AutomaticSize.Y
    wlList.ZIndex = 3
    wlList.Parent = card
    local wlLayout = Instance.new("UIListLayout")
    wlLayout.Padding = UDim.new(0, 4)
    wlLayout.SortOrder = Enum.SortOrder.LayoutOrder
    wlLayout.Parent = wlList
end

-- console tab
local function makeSmallButton(text, index)
    local b = UI.button(UI.pages.console, text, (index - 1) * 68, 0, 64, 26, 0.25, 11)
    UI.stroke(b, 0.6)
    return b
end

local ownersBtn = makeSmallButton("Owners", 1)
local testBtn = makeSmallButton("Test", 2)
local rawBtn = makeSmallButton("Raw", 3)
local copyBtn = makeSmallButton("Copy", 4)
local clearBtn = makeSmallButton("Clear", 5)

-- live status: what the script is tracking right now
local statusLabel = Instance.new("TextLabel")
statusLabel.Size = UDim2.new(0, UI.CW, 0, 54)
statusLabel.Position = UDim2.new(0, 0, 0, 31)
statusLabel.BackgroundColor3 = UI.base
statusLabel.BackgroundTransparency = 0.2
statusLabel.BorderSizePixel = 0
statusLabel.Font = Enum.Font.Code
statusLabel.TextSize = 10
statusLabel.TextWrapped = true
statusLabel.TextXAlignment = Enum.TextXAlignment.Left
statusLabel.TextYAlignment = Enum.TextYAlignment.Top
statusLabel.TextColor3 = Color3.fromRGB(165, 205, 255)
statusLabel.ClipsDescendants = true
statusLabel.Text = ""
statusLabel.ZIndex = 3
statusLabel.Parent = UI.pages.console
addCorner(statusLabel, 6)

-- scrolling log
local logList = Instance.new("ScrollingFrame")
logList.Size = UDim2.new(0, UI.CW, 0, UI.CH - 90)
logList.Position = UDim2.new(0, 0, 0, 90)
logList.BackgroundColor3 = UI.base
logList.BackgroundTransparency = 0.2
logList.BorderSizePixel = 0
logList.ScrollBarThickness = 4
logList.CanvasSize = UDim2.new(0, 0, 0, 0)
logList.AutomaticCanvasSize = Enum.AutomaticSize.Y
logList.ZIndex = 3
logList.Parent = UI.pages.console
addCorner(logList, 6)

local logLayout = Instance.new("UIListLayout")
logLayout.Padding = UDim.new(0, 2)
logLayout.SortOrder = Enum.SortOrder.LayoutOrder
logLayout.Parent = logList

local menuOpen = false
local panelMode = "home" -- the open tab: "home" | "rebuild" | "queue" | "whitelist" | "console"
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
        .. "  fix-queue:" .. #fixQueue .. ((#fixQueue > 0) and (" [" .. Fix.queueText() .. "]") or "")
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
    Fix.iconState(buttonIcon, state.enabled)
    unanchorBtn.Text = state.unanchorAsk and "Unanchor: Ask owner first" or "Unanchor: Don't ask"
    UI.switch(unanchorBtn, state.unanchorAsk, BLUE)
    doneBtn.Text = CONFIG.CHAT_WHEN_DONE and "Chat when done: ON" or "Chat when done: OFF"
    UI.switch(doneBtn, CONFIG.CHAT_WHEN_DONE)
    delcubesBtn.Text = state.wide and "Wide delcubes: ON" or state.delcubes and "Anti Delcubes: ON" or "Anti Delcubes: OFF"
    UI.switch(delcubesBtn, state.wide or state.delcubes, state.wide and BLUE or GREEN)
    tpBtn.Text = state.tpMissing and "TP to missing: ON" or "TP to missing: OFF"
    UI.switch(tpBtn, state.tpMissing)
    mainBtn.Text = state.enabled and "Auto Fix: ON" or "Auto Fix: OFF"
    UI.switch(mainBtn, state.enabled)
    notifyBtn.Text = state.notify and "Notify grief: ON" or "Notify grief: OFF"
    UI.switch(notifyBtn, state.notify)
    UI.pill.Text = state.enabled and "ON" or "OFF"
    UI.pill.BackgroundColor3 = state.enabled and GREEN or RED
    for name, tab in pairs(UI.tabs) do
        tab.BackgroundColor3 = (name == panelMode) and UI.accent or UI.glass
        tab.BackgroundTransparency = (name == panelMode) and 0.1 or 0.5
    end
    testBtn.BackgroundColor3 = state.test and BLUE or UI.glass
    rawBtn.BackgroundColor3 = state.raw and BLUE or UI.glass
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
            row.BackgroundTransparency = 0.2
            row.BorderSizePixel = 0
            row.ZIndex = 4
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

-- shows / hides the window and the selected tab
local function applyLayout()
    for name, page in pairs(UI.pages) do
        page.Visible = name == panelMode
    end
    UI.window.Visible = menuOpen
    if menuOpen then UI.fit() end
    local showConsole = menuOpen and panelMode == "console"
    if showConsole and not consoleShown then
        consoleShown = true
        renderConsole()
        statusLabel.Text = statusText()
    elseif not showConsole then
        consoleShown = false
    end
    if menuOpen and panelMode == "whitelist" then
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

track(delcubesBtn.Activated:Connect(function()
    Fix.nextDelcubes()
end))

track(skipBtn.Activated:Connect(function()
    Fix.skipOwner(false)
end))

track(laterBtn.Activated:Connect(function()
    Fix.skipOwner(true)
end))

track(blockBtn.Activated:Connect(function()
    Fix.skipBlock()
end))

track(tpBtn.Activated:Connect(function()
    Fix.setTpMissing(not state.tpMissing)
end))

track(doneBtn.Activated:Connect(function()
    CONFIG.CHAT_WHEN_DONE = not CONFIG.CHAT_WHEN_DONE
    log("Chat when done " .. (CONFIG.CHAT_WHEN_DONE and "ON" or "OFF"), LOGC.info)
    refreshButtons()
end))

for name, tab in pairs(UI.tabs) do
    track(tab.Activated:Connect(function()
        panelMode = name
        refreshButtons()
        applyLayout()
    end))
end

track(UI.close.Activated:Connect(function()
    menuOpen = false
    applyLayout()
end))

do -- the window moves by its title bar
    local finger, from, at
    track(UI.bar.InputBegan:Connect(function(input)
        if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
            finger, from, at = input, input.Position, UI.window.Position
            input.Changed:Connect(function()
                if input.UserInputState == Enum.UserInputState.End then finger = nil end
            end)
        end
    end))
    track(UserInputService.InputChanged:Connect(function(input)
        -- only the finger that holds the bar, not the one on the walking stick
        if finger and (input == finger or input.UserInputType == Enum.UserInputType.MouseMovement) then
            local delta = input.Position - from
            UI.window.Position = UDim2.new(0.5, at.X.Offset + delta.X, 0.5, at.Y.Offset + delta.Y)
            UI.fit()
        end
    end))
end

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
    if Fix.memReady then pcall(Fix.memSave) end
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
            pcall(Fix.inheritOnAdd, d)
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
    pcall(function()
        track(workspace.DescendantAdded:Connect(function(d)
            if d:IsA("Explosion") then Fix.noteBlast(d) end
        end))
    end)
    local listed = Fix.loadRegistry()
    if listed > 0 then log("remembered the owners of " .. listed .. " rebuilt blocks", LOGC.info) end
    watch(bricks)
    local remembered = 0
    for _ in pairs(shadow) do
        remembered = remembered + 1
    end
    log("memory ready: " .. remembered .. " blocks are remembered (colour, material, size, shape)", LOGC.good)
    learnOwners(collectOwnerSample())
    local okMem, errMem = pcall(function()
        Fix.memSettle(true)
        Fix.memLoad()
    end)
    if not okMem then log("ERROR reading the block memory: " .. tostring(errMem), LOGC.bad) end
    Fix.memReady = true
    log("tools: Build=" .. toolStatus("Build") .. ", Paint=" .. toolStatus("Paint")
        .. ", Resize=" .. toolStatus("Shape", "Resize") .. ", Delete=" .. toolStatus("Delete"), LOGC.info)
    if workspace.StreamingEnabled then
        notify("Auto Fix: StreamingEnabled is on, far-away blocks may be counted wrongly.", "#FFA500", Color3.fromRGB(255, 165, 0))
    end
    notify("Auto Fix loaded. Watching for grief.", "#00FF00", Color3.fromRGB(0, 255, 0))

    -- LIVE CHECK: re-reads which folder holds every block, and follows a replaced Bricks folder.
    -- It goes round and round, a few blocks at a time, so the game never stutters
    local round, at = {}, 1
    while alive do
        waitFn(CONFIG.LIVE_CHECK)
        local current = workspace:FindFirstChild("Bricks")
        if current and current ~= bricks then
            bricks = current
            round, at = {}, 1
            watch(current)
            learnOwners(collectOwnerSample())
        elseif current then
            if at > #round then
                round, at = {}, 1
                for part in pairs(shadow) do round[#round + 1] = part end
            end
            local last = math.min(#round, at + CONFIG.LIVE_CHECK_BLOCKS - 1)
            for i = at, last do
                local part = round[i]
                local entry = shadow[part]
                if entry and part.Parent then
                    entry.owner = folderOwner(part) or entry.owner
                end
            end
            at = last + 1
        end
    end
end)
