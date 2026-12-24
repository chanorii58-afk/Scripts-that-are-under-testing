--[[
	BUILD SAVER  -  "Remote Cellar"
	Created by SofiAkira

	WHAT IT DOES
	  Saves any player's build (or the whole server's bricks) to files, and loads saved
	  builds back into the world with the game's own Build / Shape (resize) / Paint tools.

	HOW TO USE
	  1. Run the script. Nothing opens by itself, you only see a short intro line.
	  2. Type   /autobuild   in chat. The "Remote Cellar" tool (a phone with a radio on top)
	     appears in your inventory.
	  3. Equip the tool and the small Build Saver menu opens. Unequip it to close the menu.
	       Save Builds tab : pick a player (or the entire server) -> Save build
	       Load tab        : pick a saved build -> Preset (ghost, rotate, move) -> Load
	  4. While loading you can keep walking. Your character is only teleported (briefly)
	     when a brick is out of reach, and "Teleport to unreachable blocks" turns that off.

	HOW A LOAD WORKS
	  Bricks of the same size that sit side by side are built in one run. The first one is placed
	  (a "normal" or "detailed" block) and resized with the Shape tool; every next one is made by
	  clicking its finished neighbour with the Build tool, which copies the size (no Shape calls).
	  If a copy comes out wrong it is resized like any other brick. Paint is checked a moment later
	  and redone if it didn't take.
	  If placing, resizing or painting stops working, that tool is equipped again and the step retried.
	  Bricks that have nothing to attach to (the build floats in the air) are reported, not skipped silently.
	  Big builds show a time estimate. Options are in CONFIG (MODE_NORMAL / MODE_DETAILED, SMART_MODE, ...).

	Saves go to the executor's workspace folder  BuildSaver/  (needs writefile/readfile).
	If your executor has no file functions, saves are kept in memory until you leave the game.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

-- only one copy at a time
local env = (getgenv and getgenv()) or _G
if env.SofiBuildSaver and env.SofiBuildSaver.Destroy then
	pcall(env.SofiBuildSaver.Destroy)
end

---------------------------------------------------------------------
-- CONFIG
---------------------------------------------------------------------
local CONFIG = {
	FOLDER = "BuildSaver",          -- folder (in your executor's workspace) where saves are kept
	GRID = 4,                       -- one brick = 4x4x4 studs, snapped to the world grid
	SCAN_YIELD = 400,               -- bricks handled per frame while scanning / saving

	MODE_NORMAL = "normal",         -- last argument of the Build event for a full 4x4x4 block
	MODE_DETAILED = "detailed",     -- ... and for the small / thin "detail" blocks
	SMART_MODE = true,              -- pick normal or detailed for every brick from its shape
	BUILD_WAIT = 1.0,               -- seconds to wait for a placed brick to show up before trying again
	BUILD_TRIES = 4,                -- tries per brick (re-equips the Build tool, switches mode, gets closer)
	BUILD_DELAY = 0,                -- pause after every brick (raise it if the server starts ignoring calls)
	CLONE_NEIGHBORS = true,         -- click a same-size brick next to the spot: Build copies it, no resizing
	CLONE_GIVE_UP = 2,              -- wrong copies per Build mode before giving up (when none ever came out right)
	FAST_PAINT = true,              -- don't wait for each paint; check them shortly after and redo misses
	FAIL_ABORT = 10,                -- stop when this many bricks in a row fail and none has ever worked
	PAINT_MODE = "both \u{1F91D}",  -- 4th argument of the Paint event (copied from the game's own call)
	PAINT_WAIT = 0.6,               -- seconds to wait for the paint to show on the brick
	PAINT_TRIES = 3,                -- paint tries per brick (the 2nd one re-equips the Paint tool)

	RESIZE_DELAY = 0,               -- extra pause between rounds of Shape (resize) calls
	RESIZE_TOL = 0.06,              -- studs. A face closer than this to its saved position counts as done
	RESIZE_MAX = 400,               -- most Shape calls spent on one brick
	RESIZE_BURST = 24,              -- once the step size is known, send up to this many calls at once
	RESIZE_GAP = 0.01,              -- seconds between the calls of one burst
	RESIZE_PASSES = 2,              -- bricks that didn't reach their size get another go at the end

	UNSUPPORTED_PASSES = 4,         -- bricks with nothing to attach to yet are retried this many times

	RANGE_SAFE = 20,                -- studs. A brick farther than this from you counts as "unreachable"
	RETRY_SAFE = 8,                 -- studs. Bricks that failed once are re-placed from this close
	HOVER = 6,                      -- studs above the work to float when teleporting
	TP_SETTLE = 0.15,               -- seconds to wait after teleporting so the server sees the new spot
	LOOKAHEAD = 6,                  -- when teleporting, stand over the middle of the next N bricks
	RETURN_AFTER = true,            -- put you back where you were when a load finishes

	AIM_DISTANCE = 3000,            -- how far away the preset ghost can be aimed
	GHOST_MAX_PARTS = 1500,         -- bigger builds show a simple box as the ghost
	HIGHLIGHT_MAX_PARTS = 2500,     -- bigger selections are highlighted with a single box
	AUTO_DETECT = true,             -- read the game's Paint tool (needs decompile) to learn the paint mode
}
local G = CONFIG.GRID

local C = {
	bg = Color3.fromRGB(13, 16, 23),
	panel = Color3.fromRGB(21, 25, 36),
	card = Color3.fromRGB(30, 35, 50),
	cardHi = Color3.fromRGB(40, 47, 68),
	stroke = Color3.fromRGB(48, 56, 80),
	text = Color3.fromRGB(232, 236, 246),
	dim = Color3.fromRGB(140, 150, 175),
	accent = Color3.fromRGB(108, 140, 255),
	accent2 = Color3.fromRGB(150, 98, 255),
	good = Color3.fromRGB(52, 199, 140),
	bad = Color3.fromRGB(240, 100, 100),
	warn = Color3.fromRGB(245, 180, 60),
	off = Color3.fromRGB(62, 70, 95),
	ghost = Color3.fromRGB(70, 225, 255),
	select = Color3.fromRGB(255, 215, 40),
}

---------------------------------------------------------------------
-- small helpers
---------------------------------------------------------------------
local connections, extras = {}, {}

local function track(conn)
	connections[#connections + 1] = conn
	return conn
end

local function make(class, props, parent)
	local inst = Instance.new(class)
	if props then
		for k, v in pairs(props) do
			inst[k] = v
		end
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(obj, r)
	return make("UICorner", { CornerRadius = UDim.new(0, r or 8) }, obj)
end

local function stroke(obj, color, thickness, transparency)
	return make("UIStroke", {
		Color = color or C.stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, obj)
end

local function pad(obj, l, t, r, b)
	return make("UIPadding", {
		PaddingLeft = UDim.new(0, l or 0),
		PaddingTop = UDim.new(0, t or l or 0),
		PaddingRight = UDim.new(0, r or l or 0),
		PaddingBottom = UDim.new(0, b or t or l or 0),
	}, obj)
end

local function gradient(obj, c0, c1, rot)
	return make("UIGradient", { Color = ColorSequence.new(c0, c1), Rotation = rot or 0 }, obj)
end

local TI = TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local function tween(obj, goal, info)
	local t = TweenService:Create(obj, info or TI, goal)
	t:Play()
	return t
end

local function lighten(c, a)
	return c:Lerp(Color3.new(1, 1, 1), a or 0.12)
end

local function fmtInt(n)
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	return (out:gsub("^,", ""))
end

---------------------------------------------------------------------
-- ICONS: drawn from plain frames, so they never depend on image ids or emoji fonts
---------------------------------------------------------------------
local Icons = {}

function Icons.make(name, parent, s, color)
	color = color or C.text
	local t = math.max(1, math.floor(s / 10 + 0.5))
	local box = make("Frame", { Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(s, s) }, parent)

	-- x, y, w, h are fractions of the icon box
	local function shape(x, y, w, h, o)
		o = o or {}
		local f = make("Frame", {
			BackgroundColor3 = color,
			BackgroundTransparency = o.fill and 0 or 1,
			BorderSizePixel = 0,
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromScale(w, h),
			Rotation = o.rot or 0,
		}, box)
		if o.circle then
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
		elseif o.r then
			make("UICorner", { CornerRadius = UDim.new(o.r, 0) }, f)
		end
		if not o.fill then
			stroke(f, color, o.th or t)
		end
		return f
	end

	-- a filled triangle (width = half its height) made from a clipped diamond
	local function tri(x, y, hf, right)
		local H = math.max(2, hf * s)
		local clip = make("Frame", {
			BackgroundTransparency = 1, ClipsDescendants = true, BorderSizePixel = 0,
			Position = UDim2.fromScale(x, y), Size = UDim2.fromOffset(math.max(1, H / 2), H),
		}, box)
		local side = H / math.sqrt(2)
		make("Frame", {
			BackgroundColor3 = color, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(right and 0 or 1, 0, 0.5, 0), Size = UDim2.fromOffset(side, side), Rotation = 45,
		}, clip)
	end

	if name == "disk" then
		shape(0.14, 0.14, 0.72, 0.72, { r = 0.14 })
		shape(0.32, 0.14, 0.34, 0.24, { fill = true })
		shape(0.27, 0.56, 0.46, 0.3, { r = 0.1 })
	elseif name == "folder" then
		shape(0.12, 0.2, 0.36, 0.2, { fill = true, r = 0.25 })
		shape(0.12, 0.34, 0.76, 0.5, { r = 0.12 })
	elseif name == "refresh" or name == "rotr" or name == "rotl" then
		local left = (name == "rotl")
		local ring = shape(0.16, 0.16, 0.68, 0.68, { circle = true })
		local st = ring:FindFirstChildOfClass("UIStroke")
		make("UIGradient", {
			Rotation = left and 180 or 0,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0),
				NumberSequenceKeypoint.new(0.701, 1), NumberSequenceKeypoint.new(1, 1),
			}),
		}, st)
		if left then
			tri(0.28, 0.02, 0.34, false)
		else
			tri(0.56, 0.02, 0.34, true)
		end
	elseif name == "eye" then
		shape(0.06, 0.28, 0.88, 0.44, { circle = true })
		shape(0.38, 0.38, 0.24, 0.24, { fill = true, circle = true })
	elseif name == "trash" then
		shape(0.14, 0.2, 0.72, 0.08, { fill = true })
		shape(0.38, 0.1, 0.24, 0.1, { fill = true })
		shape(0.22, 0.32, 0.56, 0.54, { r = 0.1 })
		shape(0.4, 0.44, 0.05, 0.3, { fill = true })
		shape(0.55, 0.44, 0.05, 0.3, { fill = true })
	elseif name == "play" then
		tri(0.34, 0.1, 0.8, true)
	elseif name == "stop" then
		shape(0.22, 0.22, 0.56, 0.56, { fill = true, r = 0.16 })
	elseif name == "globe" then
		shape(0.12, 0.12, 0.76, 0.76, { circle = true })
		shape(0.34, 0.12, 0.32, 0.76, { circle = true })
		shape(0.12, 0.47, 0.76, 0.06, { fill = true })
	elseif name == "person" then
		shape(0.35, 0.14, 0.3, 0.3, { fill = true, circle = true })
		shape(0.2, 0.52, 0.6, 0.34, { fill = true, r = 0.5 })
	elseif name == "file" then
		shape(0.24, 0.12, 0.52, 0.76, { r = 0.1 })
		shape(0.36, 0.34, 0.28, 0.06, { fill = true })
		shape(0.36, 0.48, 0.28, 0.06, { fill = true })
		shape(0.36, 0.62, 0.18, 0.06, { fill = true })
	elseif name == "phone" then
		shape(0.3, 0.34, 0.4, 0.58, { r = 0.14 })
		shape(0.38, 0.42, 0.24, 0.16, { fill = true })
		shape(0.38, 0.68, 0.24, 0.16, { fill = true })
		shape(0.22, 0.16, 0.56, 0.18, { fill = true, r = 0.2 })
		shape(0.64, 0.0, 0.07, 0.26, { fill = true, rot = 18 })
	elseif name == "target" then
		shape(0.2, 0.2, 0.6, 0.6, { circle = true })
		shape(0.42, 0.42, 0.16, 0.16, { fill = true, circle = true })
	end
	return box
end

function Icons.setColor(box, col)
	for _, d in ipairs(box:GetDescendants()) do
		if d:IsA("Frame") then
			if d.BackgroundTransparency < 1 then
				d.BackgroundColor3 = col
			end
		elseif d:IsA("UIStroke") then
			d.Color = col
		end
	end
end

-- puts an icon (and optional text) in the middle of a button.
-- returns { setText, setIcon, setColor }
local function addContent(btn, iconName, text, o)
	o = o or {}
	local isz = o.iconSize or 14
	local content = { color = o.color or C.text }
	local holder = make("Frame", {
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(0, isz + 4),
		AutomaticSize = Enum.AutomaticSize.X,
	}, btn)
	make("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, o.gap or 5),
		SortOrder = Enum.SortOrder.LayoutOrder,
		VerticalAlignment = Enum.VerticalAlignment.Center,
	}, holder)
	local label = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, isz + 4),
		AutomaticSize = Enum.AutomaticSize.X,
		Font = o.font or Enum.Font.GothamBold,
		TextSize = o.textSize or 12,
		TextColor3 = content.color,
		Text = text or "",
		Visible = (text or "") ~= "",
		LayoutOrder = 2,
	}, holder)
	function content.setIcon(n)
		if content.icon then
			content.icon:Destroy()
			content.icon = nil
		end
		if n then
			content.icon = Icons.make(n, holder, isz, content.color)
			content.icon.LayoutOrder = 1
		end
	end
	function content.setText(t)
		label.Text = t or ""
		label.Visible = (t or "") ~= ""
	end
	function content.setColor(c)
		content.color = c
		label.TextColor3 = c
		if content.icon then
			Icons.setColor(content.icon, c)
		end
	end
	content.setIcon(iconName)
	return content
end

-- a flat button with hover; returns the button, a setter for its base color and (if it has an icon) its content
local function makeButton(parent, props)
	local base = props.Color or C.card
	local hasIcon = props.Icon ~= nil
	local b = make("TextButton", {
		Text = hasIcon and "" or (props.Text or ""),
		Font = props.Font or Enum.Font.GothamBold,
		TextSize = props.TextSize or 12,
		TextColor3 = props.TextColor or C.text,
		BackgroundColor3 = base,
		AutoButtonColor = false,
		BorderSizePixel = 0,
		Size = props.Size or UDim2.new(1, 0, 0, 26),
		Position = props.Position or UDim2.new(),
		LayoutOrder = props.LayoutOrder or 0,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, parent)
	corner(b, props.Radius or 7)
	if props.Stroke then
		stroke(b, props.Stroke, 1, 0.2)
	end
	local content = nil
	if hasIcon then
		content = addContent(b, props.Icon, props.Text, {
			color = props.TextColor or C.text, textSize = props.TextSize or 12, iconSize = props.IconSize or 13,
		})
	end
	local current = base
	track(b.MouseEnter:Connect(function()
		tween(b, { BackgroundColor3 = lighten(current, 0.1) })
	end))
	track(b.MouseLeave:Connect(function()
		tween(b, { BackgroundColor3 = current })
	end))
	local function setColor(col)
		current = col
		tween(b, { BackgroundColor3 = col })
	end
	return b, setColor, content
end

-- iOS style switch row. returns the row and a setter
local function makeToggle(parent, text, initial, onChange, order)
	local row = make("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = C.card,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, 22),
		LayoutOrder = order or 0,
	}, parent)
	corner(row, 7)
	make("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -46, 1, 0),
		Text = text,
		Font = Enum.Font.GothamMedium,
		TextSize = 11,
		TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, row)
	local pill = make("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(30, 16),
		BackgroundColor3 = C.off,
		BorderSizePixel = 0,
	}, row)
	corner(pill, 8)
	local knob = make("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 2, 0.5, 0),
		Size = UDim2.fromOffset(12, 12),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
	}, pill)
	corner(knob, 6)
	local value = initial and true or false
	local function paint()
		tween(pill, { BackgroundColor3 = value and C.good or C.off })
		tween(knob, { Position = value and UDim2.new(1, -14, 0.5, 0) or UDim2.new(0, 2, 0.5, 0) })
	end
	paint()
	track(row.Activated:Connect(function()
		value = not value
		paint()
		if onChange then
			onChange(value)
		end
	end))
	local function set(v)
		value = v and true or false
		paint()
	end
	return row, set
end

---------------------------------------------------------------------
-- state + forward declarations
---------------------------------------------------------------------
local state = {
	tab = "save",
	selected = nil,       -- selected group on the Save tab
	highlight = true,
	selectedSave = nil,   -- selected meta on the Load tab
	prepared = nil,       -- the loaded + prepared build used for preset / load
	preview = false,
	yaw = 0,
	nudge = { 0, 0, 0 },
	rayCell = nil,        -- cell the mouse / tap points at
	tp = true,            -- teleport to unreachable blocks
	busy = false,
	windowOpen = false,
}

local notify = function() end
local setStatus = function() end
local setProgress = function() end
local refreshLoadButtons = function() end
local refreshSaves = function() end
local overGui = false

---------------------------------------------------------------------
-- FILES
---------------------------------------------------------------------
local hasFS = type(writefile) == "function"
	and type(readfile) == "function"
	and type(isfile) == "function"
	and type(listfiles) == "function"
	and type(makefolder) == "function"
	and type(isfolder) == "function"

local memStore = env.SofiBuildSaverMem or {}
env.SofiBuildSaverMem = memStore

local FS = {}

function FS.ensure()
	if hasFS and not isfolder(CONFIG.FOLDER) then
		pcall(makefolder, CONFIG.FOLDER)
	end
end

function FS.path(name, ext)
	return CONFIG.FOLDER .. "/" .. name .. ext
end

function FS.write(name, ext, text)
	if hasFS then
		FS.ensure()
		writefile(FS.path(name, ext), text)
	else
		memStore[name .. ext] = text
	end
end

function FS.read(name, ext)
	if hasFS then
		local p = FS.path(name, ext)
		if isfile(p) then
			local ok, text = pcall(readfile, p)
			if ok and type(text) == "string" and #text > 0 then
				return text
			end
		end
		return nil
	end
	local t = memStore[name .. ext]
	if t and #t > 0 then
		return t
	end
	return nil
end

function FS.delete(name, ext)
	if hasFS then
		local p = FS.path(name, ext)
		if isfile(p) then
			if type(delfile) == "function" then
				pcall(delfile, p)
			else
				pcall(writefile, p, "") -- no delfile: blank it, blank files are ignored
			end
		end
	else
		memStore[name .. ext] = nil
	end
end

-- names of all saves (from the small .meta files)
function FS.names()
	local out = {}
	if hasFS then
		FS.ensure()
		local ok, files = pcall(listfiles, CONFIG.FOLDER)
		if ok and type(files) == "table" then
			for _, f in ipairs(files) do
				local n = tostring(f):match("([^/\\]+)%.meta$")
				if n then
					out[#out + 1] = n
				end
			end
		end
	else
		for k in pairs(memStore) do
			local n = tostring(k):match("^(.*)%.meta$")
			if n then
				out[#out + 1] = n
			end
		end
	end
	return out
end

local function cleanName(s)
	s = tostring(s or ""):gsub("[^%w%s%._%-]", "_"):gsub("^%s+", ""):gsub("%s+$", "")
	if s == "" then
		s = "Build"
	end
	return string.sub(s, 1, 40)
end

function FS.uniqueName(base)
	local name, n = base, 1
	while FS.read(name, ".meta") do
		n = n + 1
		name = base .. "_" .. n
	end
	return name
end

---------------------------------------------------------------------
-- COLOR + MATERIAL HELPERS
---------------------------------------------------------------------
local function r3(v)
	return math.floor(v * 1000 + 0.5) / 1000
end

local function r4(v)
	return math.floor(v * 10000 + 0.5) / 10000
end

local function packColor(c)
	return math.floor(c.R * 255 + 0.5) * 65536 + math.floor(c.G * 255 + 0.5) * 256 + math.floor(c.B * 255 + 0.5)
end

local function unpackColor(n)
	return Color3.fromRGB(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

local function snapColor(c)
	local ok, bc = pcall(function()
		return BrickColor.new(c)
	end)
	if ok and bc then
		return bc.Color
	end
	return c
end

local function colorClose(a, b)
	return math.abs(a.R - b.R) < 0.02 and math.abs(a.G - b.G) < 0.02 and math.abs(a.B - b.B) < 0.02
end

-- the game's Paint tool uses its own material words. These are the likeliest word(s) for each
-- real material; the loader tries the next word if the brick didn't take the material.
local MATERIAL_WORDS = {
	SmoothPlastic = { "smooth" }, Plastic = { "plastic" }, Slate = { "tiles", "slate" },
	Brick = { "bricks", "brick" }, WoodPlanks = { "planks" }, Ice = { "ice" }, Grass = { "grass" },
	Sand = { "sand" }, Snow = { "snow" }, Glass = { "glass" }, Wood = { "wood" },
	Cobblestone = { "stone", "cobblestone" }, Rock = { "stone", "rock" }, Pebble = { "pebble" },
	Marble = { "marble" }, Granite = { "granite" }, Metal = { "metal" }, DiamondPlate = { "steel", "diamondplate" },
	CorrodedMetal = { "rust", "corrodedmetal" }, Asphalt = { "asphalt" }, Concrete = { "concrete" },
	Pavement = { "pavement" }, Fabric = { "fabric" }, Foil = { "foil" }, Neon = { "neon" },
}
local matLearned = {} -- enum name -> word that worked

local function matEnum(name)
	local ok, e = pcall(function()
		return Enum.Material[name]
	end)
	if ok then
		return e
	end
	return nil
end

local function matWord(enumName, attempt)
	if matLearned[enumName] and attempt <= 1 then
		return matLearned[enumName]
	end
	local list = MATERIAL_WORDS[enumName] or { string.lower(enumName) }
	return list[((attempt - 1) % #list) + 1]
end

---------------------------------------------------------------------
-- READING THE WORLD: whose bricks are whose
---------------------------------------------------------------------
local function bricksRoot()
	return workspace:FindFirstChild("Bricks")
end

local function partsIn(inst, out)
	if inst:IsA("BasePart") then
		out[#out + 1] = inst
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			out[#out + 1] = d
		end
	end
end

local OWNER_KEYS = {
	"Owner", "owner", "OwnerName", "OwnerId", "Creator", "creator", "CreatorName", "CreatorId",
	"Player", "PlayerName", "Builder", "UserId", "Placer", "PlacedBy",
}

local function readOwnerKey(inst, k)
	local a = inst:GetAttribute(k)
	if a ~= nil then
		return a
	end
	local c = inst:FindFirstChild(k)
	if c and c:IsA("ValueBase") then
		return c.Value
	end
	return nil
end

-- which key (attribute or child value) tells us who owns a brick?
local function findOwnerKey(sample)
	local keys = {}
	for _, k in ipairs(OWNER_KEYS) do
		keys[#keys + 1] = k
	end
	local first = sample[1]
	if first then
		for name in pairs(first:GetAttributes()) do
			local l = string.lower(name)
			if l:find("owner") or l:find("creator") or l:find("player") or l:find("builder") or l:find("user") then
				keys[#keys + 1] = name
			end
		end
		for _, ch in ipairs(first:GetChildren()) do
			if ch:IsA("ValueBase") then
				local l = string.lower(ch.Name)
				if l:find("owner") or l:find("creator") or l:find("player") or l:find("builder") then
					keys[#keys + 1] = ch.Name
				end
			end
		end
	end
	local best, bestN = nil, 0
	for _, k in ipairs(keys) do
		local n = 0
		for _, inst in ipairs(sample) do
			if readOwnerKey(inst, k) ~= nil then
				n = n + 1
			end
		end
		if n > bestN then
			best, bestN = k, n
		end
	end
	return best
end

local function resolvePlayer(v)
	local t = typeof(v)
	if t == "Instance" then
		if v:IsA("Player") then
			return v
		end
		if v:IsA("Model") then
			return Players:GetPlayerFromCharacter(v)
		end
		return nil
	end
	if t == "number" then
		return Players:GetPlayerByUserId(v)
	end
	if t == "string" and v ~= "" then
		local direct = Players:FindFirstChild(v)
		if direct and direct:IsA("Player") then
			return direct
		end
		local lv = string.lower(v)
		for _, pl in ipairs(Players:GetPlayers()) do
			if string.lower(pl.Name) == lv or string.lower(pl.DisplayName) == lv or tostring(pl.UserId) == v then
				return pl
			end
		end
	end
	return nil
end

local GENERIC_NAMES = { Brick = true, Part = true, Model = true, Folder = true, Bricks = true }

-- Returns { groups = {...}, all = {parts}, method = "..." }.
-- Each group: { key, label, player, userId, parts }.
local function scanBuilds()
	local root = bricksRoot()
	if not root then
		return nil, "workspace.Bricks wasn't found in this game."
	end
	local groups, byKey = {}, {}
	local function group(k, label, plr)
		local g = byKey[k]
		if not g then
			g = { key = k, label = label, player = plr, userId = plr and plr.UserId or nil, parts = {} }
			byKey[k] = g
			groups[#groups + 1] = g
		end
		return g
	end

	local all, flat = {}, {}
	local method = "containers"
	local n = 0
	for _, child in ipairs(root:GetChildren()) do
		local plr = resolvePlayer(child.Name)
		local isContainer = (not child:IsA("BasePart"))
			and (plr ~= nil or (#child:GetChildren() > 3 and not GENERIC_NAMES[child.Name]))
		if isContainer then
			local g = group(plr and ("u" .. plr.UserId) or ("n:" .. child.Name), plr and plr.Name or child.Name, plr)
			partsIn(child, g.parts)
		else
			local item = { inst = child, parts = {} }
			partsIn(child, item.parts)
			if #item.parts > 0 then
				flat[#flat + 1] = item
			end
		end
		n = n + 1
		if n % CONFIG.SCAN_YIELD == 0 then
			task.wait()
		end
	end

	if #flat > 0 then
		local sample = {}
		for i = 1, math.min(#flat, 30) do
			sample[#sample + 1] = flat[i].inst
		end
		local okey = findOwnerKey(sample)
		method = okey and ("owner tag '" .. okey .. "'") or "no owner info"
		for i, item in ipairs(flat) do
			local v = okey and readOwnerKey(item.inst, okey) or nil
			local plr = v ~= nil and resolvePlayer(v) or nil
			local g
			if plr then
				g = group("u" .. plr.UserId, plr.Name, plr)
			elseif v ~= nil then
				g = group("n:" .. tostring(v), tostring(v), nil)
			else
				g = group("unknown", "Unknown owner", nil)
			end
			for _, p in ipairs(item.parts) do
				g.parts[#g.parts + 1] = p
			end
			if i % CONFIG.SCAN_YIELD == 0 then
				task.wait()
			end
		end
	end

	for _, g in ipairs(groups) do
		for _, p in ipairs(g.parts) do
			all[#all + 1] = p
		end
	end

	table.sort(groups, function(a, b)
		local la = a.player == player
		local lb = b.player == player
		if la ~= lb then
			return la
		end
		return string.lower(a.label) < string.lower(b.label)
	end)
	return { groups = groups, all = all, method = method }
end

-- size of a set of parts (axis-aligned, good enough for a label)
local function boundsOf(parts)
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ipairs(parts) do
		if p.Parent then
			local h = p.Size / 2
			local pos = p.Position
			minV = Vector3.new(math.min(minV.X, pos.X - h.X), math.min(minV.Y, pos.Y - h.Y), math.min(minV.Z, pos.Z - h.Z))
			maxV = Vector3.new(math.max(maxV.X, pos.X + h.X), math.max(maxV.Y, pos.Y + h.Y), math.max(maxV.Z, pos.Z + h.Z))
		end
	end
	if minV.X == math.huge then
		return Vector3.zero, Vector3.zero
	end
	return minV, maxV
end

---------------------------------------------------------------------
-- SERIALIZING A BRICK  (position, rotation, size, shape, color, material, extras)
---------------------------------------------------------------------
local function serializePart(p)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.CFrame:GetComponents()
	local d = {
		c = p.ClassName,
		s = { r3(p.Size.X), r3(p.Size.Y), r3(p.Size.Z) },
		p = { r3(x), r3(y), r3(z) },
		col = packColor(p.Color),
		m = p.Material.Name,
	}
	local function off(v)
		return math.abs(v) > 0.001
	end
	if off(r00 - 1) or off(r11 - 1) or off(r22 - 1) or off(r01) or off(r02) or off(r10) or off(r12) or off(r20) or off(r21) then
		d.r = { r4(r00), r4(r01), r4(r02), r4(r10), r4(r11), r4(r12), r4(r20), r4(r21), r4(r22) }
	end
	if p.Transparency ~= 0 then
		d.t = r3(p.Transparency)
	end
	if p.Reflectance ~= 0 then
		d.rf = r3(p.Reflectance)
	end
	if p:IsA("Part") and p.Shape ~= Enum.PartType.Block then
		d.sh = p.Shape.Name
	end
	if p.Name ~= "Brick" then
		d.n = p.Name
	end
	local ex
	for _, ch in ipairs(p:GetChildren()) do
		local e
		if ch:IsA("SpecialMesh") then
			e = {
				k = "Mesh", mt = ch.MeshType.Name, id = ch.MeshId, tx = ch.TextureId,
				sc = { r3(ch.Scale.X), r3(ch.Scale.Y), r3(ch.Scale.Z) },
				off = { r3(ch.Offset.X), r3(ch.Offset.Y), r3(ch.Offset.Z) },
			}
		elseif ch:IsA("Decal") then -- Texture is a Decal too
			e = { k = ch.ClassName, id = ch.Texture, f = ch.Face.Name, t = r3(ch.Transparency), col = packColor(ch.Color3) }
			if ch:IsA("Texture") then
				e.su, e.sv = r3(ch.StudsPerTileU), r3(ch.StudsPerTileV)
			end
		end
		if e then
			ex = ex or {}
			ex[#ex + 1] = e
		end
	end
	if ex then
		d.ex = ex
	end
	return d
end

local function serializeParts(parts, progress)
	local list = {}
	for i, p in ipairs(parts) do
		if p.Parent then
			list[#list + 1] = serializePart(p)
		end
		if i % CONFIG.SCAN_YIELD == 0 then
			if progress then
				progress(i / #parts)
			end
			task.wait()
		end
	end
	return list
end

---------------------------------------------------------------------
-- LIBRARY (save / list / load / delete)
---------------------------------------------------------------------
local Library = {}

function Library.save(name, parts, src, progress)
	local bricks = serializeParts(parts, progress)
	if #bricks == 0 then
		return nil, "There are no bricks to save."
	end
	local minV = Vector3.new(math.huge, math.huge, math.huge)
	local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, b in ipairs(bricks) do
		local hx, hy, hz = b.s[1] / 2, b.s[2] / 2, b.s[3] / 2
		minV = Vector3.new(math.min(minV.X, b.p[1] - hx), math.min(minV.Y, b.p[2] - hy), math.min(minV.Z, b.p[3] - hz))
		maxV = Vector3.new(math.max(maxV.X, b.p[1] + hx), math.max(maxV.Y, b.p[2] + hy), math.max(maxV.Z, b.p[3] + hz))
	end
	local size = { r3(maxV.X - minV.X), r3(maxV.Y - minV.Y), r3(maxV.Z - minV.Z) }
	local data = {
		v = 1, name = name, src = src, date = os.time(), place = game.PlaceId,
		grid = G, count = #bricks, size = size, bricks = bricks,
	}
	local ok, json = pcall(function()
		return HttpService:JSONEncode(data)
	end)
	if not ok then
		return nil, "Couldn't encode the build: " .. tostring(json)
	end
	local wok, werr = pcall(FS.write, name, ".json", json)
	if not wok then
		return nil, "Couldn't write the file: " .. tostring(werr)
	end
	local meta = { name = name, src = src, date = data.date, count = #bricks, size = size }
	FS.write(name, ".meta", HttpService:JSONEncode(meta))
	return name, #bricks, #json
end

function Library.list()
	local out = {}
	for _, name in ipairs(FS.names()) do
		local text = FS.read(name, ".meta")
		if text then
			local ok, meta = pcall(function()
				return HttpService:JSONDecode(text)
			end)
			if ok and type(meta) == "table" and meta.count then
				meta.name = name
				out[#out + 1] = meta
			end
		end
	end
	table.sort(out, function(a, b)
		return (a.date or 0) > (b.date or 0)
	end)
	return out
end

function Library.load(name)
	local text = FS.read(name, ".json")
	if not text then
		return nil, "The file for '" .. name .. "' is missing."
	end
	local ok, data = pcall(function()
		return HttpService:JSONDecode(text)
	end)
	if not ok or type(data) ~= "table" or type(data.bricks) ~= "table" then
		return nil, "That save is damaged."
	end
	return data
end

function Library.delete(name)
	FS.delete(name, ".json")
	FS.delete(name, ".meta")
end

---------------------------------------------------------------------
-- PREPARING A SAVED BUILD FOR PLACEMENT
---------------------------------------------------------------------
-- rotate a cell offset by `yaw` quarter turns (matches CFrame.Angles(0, -yaw * pi/2, 0))
local function rotXZ(x, z, yaw)
	for _ = 1, yaw do
		x, z = -z, x
	end
	return x, z
end

local function prepareBuild(data)
	local items = {}
	local N = #data.bricks
	local minCx, minCy = math.huge, math.huge
	local maxCx, minCz, maxCz = -math.huge, math.huge, -math.huge
	local perLayer = {}
	for i, b in ipairs(data.bricks) do
		-- size of the brick's axis-aligned box (also right for turned bricks)
		local sx, sy, sz = b.s[1], b.s[2], b.s[3]
		local ex, ey, ez = sx, sy, sz
		if b.r then
			local r = b.r
			ex = math.abs(r[1]) * sx + math.abs(r[2]) * sy + math.abs(r[3]) * sz
			ey = math.abs(r[4]) * sx + math.abs(r[5]) * sy + math.abs(r[6]) * sz
			ez = math.abs(r[7]) * sx + math.abs(r[8]) * sy + math.abs(r[9]) * sz
		end
		local cx = math.floor(b.p[1] / G)
		local cz = math.floor(b.p[3] / G)
		local cy = math.floor((b.p[2] - ey / 2 + 0.05) / G)
		items[i] = { b = b, cx = cx, cy = cy, cz = cz, ext = { ex, ey, ez } }
		minCx, minCz = math.min(minCx, cx), math.min(minCz, cz)
		maxCx, maxCz = math.max(maxCx, cx), math.max(maxCz, cz)
		minCy = math.min(minCy, cy)
		perLayer[cy] = (perLayer[cy] or 0) + 1
		if i % 3000 == 0 then
			task.wait()
		end
	end
	-- the "ground level" of the build: the lowest layer that really holds bricks. One stray brick far
	-- below (typical for whole-server saves) must not lift the entire build off the ground.
	local ys = {}
	for cy in pairs(perLayer) do
		ys[#ys + 1] = cy
	end
	table.sort(ys)
	local need = math.min(N, math.max(3, math.floor(N * 0.002)))
	local baseCy = minCy
	for _, cy in ipairs(ys) do
		if perLayer[cy] >= need then
			baseCy = cy
			break
		end
	end
	local bx, bz = math.floor((minCx + maxCx) / 2), math.floor((minCz + maxCz) / 2)
	local prep = { data = data, items = items, bx = bx, by = baseCy, bz = bz, name = data.name }
	prep.minCx, prep.maxCx, prep.minCz, prep.maxCz = minCx, maxCx, minCz, maxCz
	prep.cellsX, prep.cellsZ = maxCx - minCx + 1, maxCz - minCz + 1
	return prep
end

-- Every saved brick becomes one target box (middle + size) in the world for a given origin cell and
-- yaw. No brick is ever dropped: detailed builds have many small bricks inside one 4x4x4 cell.
local function buildCells(prep, ox, oy, oz, yaw)
	local cells = {}
	local origin = CFrame.new((ox + 0.5) * G, oy * G, (oz + 0.5) * G) * CFrame.Angles(0, -yaw * math.pi / 2, 0)
	for i, it in ipairs(prep.items) do
		local b = it.b
		local sx, sy, sz = it.ext[1], it.ext[2], it.ext[3]
		if yaw % 2 == 1 then
			sx, sz = sz, sx
		end
		local rel = Vector3.new(b.p[1] - (prep.bx + 0.5) * G, b.p[2] - prep.by * G, b.p[3] - (prep.bz + 0.5) * G)
		local color = unpackColor(b.col or 0)
		local matName = b.m
		cells[i] = {
			tpos = origin:PointToWorldSpace(rel),   -- where this brick's middle must end up
			tsize = Vector3.new(sx, sy, sz),         -- and how big it must be
			color = color,
			snapped = snapColor(color),
			matName = matName,
			matEnum = matName and matEnum(matName) or nil,
			matTry = 1,
			ex = b.ex,
		}
		if i % 2000 == 0 then
			task.wait()
		end
	end
	return cells
end

---------------------------------------------------------------------
-- WORLD HELPERS
---------------------------------------------------------------------
local ghostFolder = make("Folder", { Name = "SofiBuildSaverGhost" }, workspace)
local hlFolder = make("Folder", { Name = "SofiBuildSaverSelect" }, workspace)

local function key(x, y, z)
	return (x + 0) .. "," .. (y + 0) .. "," .. (z + 0) -- "+ 0" turns -0 into 0
end

local function cellOf(pos)
	return math.floor(pos.X / G), math.floor(pos.Y / G), math.floor(pos.Z / G)
end

local function cellCenter(ix, iy, iz)
	return Vector3.new((ix + 0.5) * G, (iy + 0.5) * G, (iz + 0.5) * G)
end

local function getRoot()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart"), ch
end

local function getHumanoid()
	local ch = player.Character
	return ch and ch:FindFirstChildOfClass("Humanoid"), ch
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function setFilter()
	rayParams.FilterDescendantsInstances = { ghostFolder, hlFolder, player.Character }
end

local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Include

local function brickAtCell(ix, iy, iz)
	local root = bricksRoot()
	if not root then
		return nil
	end
	overlapParams.FilterDescendantsInstances = { root }
	local parts = workspace:GetPartBoundsInBox(
		CFrame.new(cellCenter(ix, iy, iz)),
		Vector3.new(G * 0.4, G * 0.4, G * 0.4),
		overlapParams
	)
	return parts[1]
end

local function brickPosition(inst)
	if inst:IsA("BasePart") then
		return inst.Position
	end
	if inst:IsA("Model") then
		local ok, cf = pcall(function()
			return inst:GetPivot()
		end)
		if ok then
			return cf.Position
		end
	end
	return nil
end

local function brickTopHit(brick)
	local pos = brickPosition(brick)
	if not pos then
		return nil
	end
	local half = G / 2
	if brick:IsA("BasePart") then
		half = brick.Size.Y / 2
	end
	return pos + Vector3.new(0, half, 0)
end

-- the game's tools: Backpack.<name>.Script.Event (or Character.<name>.Script.Event when equipped)
local function findIn(container, toolName)
	if not container then
		return nil
	end
	local t = container:FindFirstChild(toolName)
	local s = t and t:FindFirstChild("Script")
	local e = s and s:FindFirstChild("Event")
	if e and e:IsA("RemoteEvent") then
		return e
	end
	return nil
end

local function getToolRemote(toolName)
	return findIn(player:FindFirstChildOfClass("Backpack"), toolName) or findIn(player.Character, toolName)
end

local function equipTool(name)
	local hum, ch = getHumanoid()
	if not hum then
		return false
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	local t = (bp and bp:FindFirstChild(name)) or (ch and ch:FindFirstChild(name))
	if not (t and t:IsA("Tool")) then
		return false
	end
	if t.Parent ~= ch then
		pcall(function()
			hum:EquipTool(t)
		end)
		task.wait(0.25)
	end
	return true
end

local function unequipAll()
	local hum = getHumanoid()
	if hum then
		pcall(function()
			hum:UnequipTools()
		end)
	end
end

-- Reads the game's own Paint tool (needs an executor with decompile) to learn the exact paint mode text.
local function detectPaintMode()
	if not CONFIG.AUTO_DETECT or type(decompile) ~= "function" then
		return
	end
	for _, container in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
		local t = container and container:FindFirstChild("Paint")
		if t then
			for _, d in ipairs(t:GetDescendants()) do
				if d:IsA("LuaSourceContainer") then
					local ok, src = pcall(decompile, d)
					if ok and type(src) == "string" then
						local m = src:match('"(both[^"]*)"') or src:match("'(both[^']*)'")
						if m and m ~= "" then
							CONFIG.PAINT_MODE = m
							return
						end
					end
				end
			end
			return
		end
	end
end

---------------------------------------------------------------------
-- TELEPORT: only used when a brick is out of reach. Go next to it, work, come straight back.
-- Everything else happens while you stand (or walk) wherever you are.
---------------------------------------------------------------------
local currentJob = nil
local mover = { holding = false, hold = nil, origin = nil, conn = nil, saved = nil }

local function holdStart(root, ch)
	mover.origin = root.CFrame
	mover.saved = {}
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") then
			mover.saved[p] = p.CanCollide
		end
	end
	mover.conn = RunService.Heartbeat:Connect(function()
		local r = getRoot()
		if not r or not mover.hold then
			return
		end
		r.CFrame = mover.hold
		r.AssemblyLinearVelocity = Vector3.zero
		r.AssemblyAngularVelocity = Vector3.zero
		for p in pairs(mover.saved) do
			if p.Parent then
				p.CanCollide = false
			end
		end
	end)
	mover.holding = true
end

function mover.moveTo(pos)
	local root, ch = getRoot()
	if not root then
		return false
	end
	if not mover.holding then
		holdStart(root, ch)
	end
	local rot = mover.origin - mover.origin.Position
	mover.hold = CFrame.new(pos) * rot
	root.CFrame = mover.hold
	task.wait(CONFIG.TP_SETTLE)
	return true
end

local function releaseHold()
	if mover.conn then
		mover.conn:Disconnect()
		mover.conn = nil
	end
	for p, v in pairs(mover.saved or {}) do
		if p.Parent then
			p.CanCollide = v
		end
	end
	mover.hold, mover.saved, mover.holding = nil, nil, false
end

-- go back to where the visit started and hand the controls back
function mover.finish(goBack)
	if not mover.holding then
		return
	end
	local root = getRoot()
	if root and mover.origin and goBack then
		mover.hold = mover.origin
		root.CFrame = mover.origin
		root.AssemblyLinearVelocity = Vector3.zero
		task.wait(0.1)
	end
	releaseHold()
end

function mover.abort()
	if not mover.holding then
		return
	end
	local root = getRoot()
	if root and mover.origin then
		root.CFrame = mover.origin
	end
	releaseHold()
end

local function reachNow()
	return (currentJob and currentJob.reach) or CONFIG.RANGE_SAFE
end

-- Is `pos` out of reach? Only then (and only with the toggle on) do we teleport next to it.
local function ensureRange(pos, standAt, safe)
	safe = safe or reachNow()
	local root = getRoot()
	if not root then
		return
	end
	if mover.holding then
		if (mover.hold.Position - pos).Magnitude <= safe then
			return -- still close enough from where we're standing
		end
		if (mover.origin.Position - pos).Magnitude <= safe then
			mover.finish(true) -- reachable from home again: go back and walk freely
			return
		end
	elseif (root.Position - pos).Magnitude <= safe then
		return -- you can reach it from where you are: no teleport
	end
	if not state.tp then
		return
	end
	local hover = math.min(CONFIG.HOVER, math.max(2, safe * 0.5))
	local stand = standAt or pos
	if (stand - pos).Magnitude > safe * 0.6 then
		stand = pos -- the middle of the next bricks is too far from THIS one: stand over this one
	end
	mover.moveTo(stand + Vector3.new(0, hover, 0))
end

---------------------------------------------------------------------
-- HIGHLIGHTING THE SELECTED BUILD (Save tab)
---------------------------------------------------------------------
local Hl = { token = 0, light = nil }

local function overlayPart(size, cf, color, transparency)
	return make("Part", {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Locked = true,
		Material = Enum.Material.Neon,
		Transparency = transparency or 0.5,
		Color = color or C.select,
		Size = size,
		CFrame = cf,
	})
end

function Hl.clear()
	Hl.token = Hl.token + 1
	Hl.light = nil
	hlFolder:ClearAllChildren()
end

function Hl.show(g)
	Hl.clear()
	if not state.highlight or not g or #g.parts == 0 then
		return
	end
	local token = Hl.token
	local model = make("Model", { Name = "Selection" })
	local parts = g.parts
	if #parts > CONFIG.HIGHLIGHT_MAX_PARTS then
		local minV, maxV = boundsOf(parts)
		overlayPart(maxV - minV + Vector3.new(0.8, 0.8, 0.8), CFrame.new((minV + maxV) / 2), C.select, 0.6).Parent = model
	else
		for i, p in ipairs(parts) do
			if token ~= Hl.token then
				model:Destroy()
				return
			end
			if p.Parent then
				overlayPart(p.Size + Vector3.new(0.3, 0.3, 0.3), p.CFrame, C.select, 0.5).Parent = model
			end
			if i % 250 == 0 then
				task.wait()
			end
		end
	end
	if token ~= Hl.token then
		model:Destroy()
		return
	end
	-- a bright glowing fill + white outline that shows through walls
	local light = make("Highlight", {
		Adornee = model,
		FillColor = C.select,
		FillTransparency = 0.45,
		OutlineColor = Color3.new(1, 1, 1),
		OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	}, model)
	model.Parent = hlFolder
	Hl.light = light
end

---------------------------------------------------------------------
-- PRESET GHOST (holographic copy of the saved build; rotate / move it around)
---------------------------------------------------------------------
local Ghost = { model = nil, parts = {}, rels = {}, box = nil, boxRel = nil, foot = nil, footRel = nil, light = nil }

local function ghostPart(b)
	local class = (b.c == "WedgePart" or b.c == "CornerWedgePart") and b.c or "Part"
	local p = make(class, {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Locked = true,
		Material = Enum.Material.Neon,
		Transparency = 0.4,
	})
	if class == "Part" and b.sh then
		local ok, e = pcall(function()
			return Enum.PartType[b.sh]
		end)
		if ok and e then
			p.Shape = e
		end
	end
	p.Size = Vector3.new(math.max(b.s[1], 0.1), math.max(b.s[2], 0.1), math.max(b.s[3], 0.1))
	p.Color = unpackColor(b.col or 0)
	return p
end

function Ghost.clear()
	if Ghost.model then
		Ghost.model:Destroy()
	end
	Ghost.model, Ghost.parts, Ghost.rels, Ghost.box, Ghost.boxRel = nil, {}, {}, nil, nil
	Ghost.foot, Ghost.footRel, Ghost.light = nil, nil, nil
end

-- the base cell center, where origin cell (ox, oy, oz) puts the build's footprint center
local function originCFrame(ox, oy, oz, yaw)
	return CFrame.new((ox + 0.5) * G, oy * G, (oz + 0.5) * G) * CFrame.Angles(0, -yaw * math.pi / 2, 0)
end

local function relCFrame(prep, b)
	local rel = CFrame.new(b.p[1] - (prep.bx + 0.5) * G, b.p[2] - prep.by * G, b.p[3] - (prep.bz + 0.5) * G)
	if b.r then
		rel = rel * CFrame.new(0, 0, 0, b.r[1], b.r[2], b.r[3], b.r[4], b.r[5], b.r[6], b.r[7], b.r[8], b.r[9])
	end
	return rel
end

function Ghost.build(prep)
	Ghost.clear()
	if not prep then
		return
	end
	local model = make("Model", { Name = "Ghost" })
	local items = prep.items
	if #items > CONFIG.GHOST_MAX_PARTS then
		-- too many bricks: one see-through box the size of the build
		local minV = Vector3.new(math.huge, math.huge, math.huge)
		local maxV = Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, it in ipairs(items) do
			local rel = relCFrame(prep, it.b).Position
			local h = Vector3.new(it.b.s[1], it.b.s[2], it.b.s[3]) / 2
			minV = Vector3.new(math.min(minV.X, rel.X - h.X), math.min(minV.Y, rel.Y - h.Y), math.min(minV.Z, rel.Z - h.Z))
			maxV = Vector3.new(math.max(maxV.X, rel.X + h.X), math.max(maxV.Y, rel.Y + h.Y), math.max(maxV.Z, rel.Z + h.Z))
		end
		Ghost.box = overlayPart(maxV - minV, CFrame.new(), C.ghost, 0.5)
		Ghost.box.Parent = model
		Ghost.boxRel = CFrame.new((minV + maxV) / 2)
	else
		for i, it in ipairs(items) do
			local p = ghostPart(it.b)
			p.Parent = model
			Ghost.parts[i] = p
			Ghost.rels[i] = relCFrame(prep, it.b)
		end
	end
	-- flat marker on the ground showing the build's footprint
	local fx = ((prep.minCx + prep.maxCx + 1) / 2 - (prep.bx + 0.5)) * G
	local fz = ((prep.minCz + prep.maxCz + 1) / 2 - (prep.bz + 0.5)) * G
	Ghost.foot = overlayPart(Vector3.new(prep.cellsX * G + 0.8, 0.3, prep.cellsZ * G + 0.8), CFrame.new(), C.ghost, 0.4)
	Ghost.foot.Parent = model
	Ghost.footRel = CFrame.new(fx, 0.25, fz)
	-- glowing fill + white outline, visible through walls
	Ghost.light = make("Highlight", {
		Adornee = model,
		FillColor = C.ghost,
		FillTransparency = 0.6,
		OutlineColor = Color3.new(1, 1, 1),
		OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
	}, model)
	Ghost.model = model
end

-- the origin cell = aimed cell + nudge. Falls back to a spot in front of your character.
local function getOrigin()
	local rc = state.rayCell
	if rc then
		return rc[1] + state.nudge[1], rc[2] + state.nudge[2], rc[3] + state.nudge[3]
	end
	local root = getRoot()
	if root then
		local f = root.CFrame.LookVector
		local ix = math.floor((root.Position.X + f.X * 12) / G)
		local iz = math.floor((root.Position.Z + f.Z * 12) / G)
		local iy = math.floor((root.Position.Y - 2.5) / G)
		return ix + state.nudge[1], iy + state.nudge[2], iz + state.nudge[3]
	end
	return nil
end

function Ghost.pose()
	if not Ghost.model then
		return
	end
	if not (state.preview and state.windowOpen and state.prepared and state.tab == "load" and not state.busy) then
		Ghost.model.Parent = nil
		return
	end
	local ox, oy, oz = getOrigin()
	if not ox then
		Ghost.model.Parent = nil
		return
	end
	local origin = originCFrame(ox, oy, oz, state.yaw)
	if Ghost.foot then
		Ghost.foot.CFrame = origin * Ghost.footRel
	end
	if Ghost.box then
		Ghost.box.CFrame = origin * Ghost.boxRel
	else
		for i, p in ipairs(Ghost.parts) do
			p.CFrame = origin * Ghost.rels[i]
		end
	end
	if Ghost.model.Parent ~= ghostFolder then
		Ghost.model.Parent = ghostFolder
	end
end

-- gentle pulse so the highlight and the ghost are easy to spot
track(RunService.Heartbeat:Connect(function()
	local k = (math.sin(os.clock() * 4) + 1) / 2
	if Hl.light and Hl.light.Parent then
		Hl.light.FillTransparency = 0.3 + 0.35 * k
	end
	if Ghost.light and Ghost.light.Parent then
		Ghost.light.FillTransparency = 0.5 + 0.3 * k
	end
end))

local aimConns = {}
local function stopAim()
	for i, c in pairs(aimConns) do
		c:Disconnect()
		aimConns[i] = nil
	end
end

local function aimFromRay(ray)
	setFilter()
	local res = workspace:Raycast(ray.Origin, ray.Direction.Unit * CONFIG.AIM_DISTANCE, rayParams)
	if not res then
		return
	end
	local p = res.Position + res.Normal * (G * 0.5)
	local ix, iy, iz = cellOf(p)
	local rc = state.rayCell
	if rc and rc[1] == ix and rc[2] == iy and rc[3] == iz then
		return
	end
	state.rayCell = { ix, iy, iz }
	Ghost.pose()
	refreshLoadButtons()
end

local function aimActive()
	return state.windowOpen and state.tab == "load" and not state.busy
end

local function startAim()
	stopAim()
	local lastFallback = nil
	aimConns[1] = RunService.RenderStepped:Connect(function()
		if not aimActive() then
			return
		end
		-- mouse: the ghost follows the cursor until you click to lock it
		if UserInputService.MouseEnabled and not overGui and not state.locked then
			aimFromRay(mouse.UnitRay)
		end
		-- nothing aimed yet: keep the ghost in front of your character
		if not state.rayCell then
			local ox, oy, oz = getOrigin()
			local k = tostring(ox) .. "," .. tostring(oy) .. "," .. tostring(oz)
			if k ~= lastFallback then
				lastFallback = k
				Ghost.pose()
				refreshLoadButtons()
			end
		end
	end)
	local dragInput = nil
	local function aimAt(pos)
		local cam = workspace.CurrentCamera
		if cam then
			aimFromRay(cam:ScreenPointToRay(pos.X, pos.Y))
		end
	end
	aimConns[2] = UserInputService.TouchStarted:Connect(function(input, processed)
		if processed or not aimActive() then
			return
		end
		dragInput = input
		aimAt(input.Position)
	end)
	aimConns[3] = UserInputService.TouchMoved:Connect(function(input)
		if input == dragInput and aimActive() then
			aimAt(input.Position)
		end
	end)
	aimConns[4] = UserInputService.TouchEnded:Connect(function(input)
		if input == dragInput then
			dragInput = nil
		end
	end)
	aimConns[5] = UserInputService.InputBegan:Connect(function(input, processed)
		if processed or not aimActive() then
			return
		end
		if input.KeyCode == Enum.KeyCode.R then
			state.yaw = (state.yaw + 1) % 4
			Ghost.pose()
			refreshLoadButtons()
		elseif input.KeyCode == Enum.KeyCode.T then
			state.yaw = (state.yaw + 3) % 4
			Ghost.pose()
			refreshLoadButtons()
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not overGui then
			-- click = lock the ghost where it is / click again to move it again
			state.locked = not state.locked
			refreshLoadButtons()
		end
	end)
end

local function setPreview(on)
	state.preview = on and true or false
	if state.preview then
		state.locked = false
	end
	if state.preview and state.prepared then
		if not Ghost.model then
			Ghost.build(state.prepared)
		end
		startAim()
	else
		stopAim()
	end
	Ghost.pose()
	refreshLoadButtons()
end

---------------------------------------------------------------------
-- LOAD ENGINE
-- For EVERY saved brick, one after the other:
--   1. place it with the Build tool ("normal" block or "detailed" block, decided from its shape)
--   2. resize it with the Shape tool until it matches the save
--   3. paint it (color + material) and check that it took
-- and only then go on to the next brick. Whenever placing / resizing / painting stops working, the
-- script puts that tool in your hands again (re-equips it) and tries once more.
---------------------------------------------------------------------
local Tools = {}

-- "equip the tool again": what you would do by hand when a tool stops answering
function Tools.refresh(job, name)
	job.reequips[name] = (job.reequips[name] or 0) + 1
	unequipAll()
	task.wait(0.05)
	if not equipTool(name) then
		-- not in the Backpack right now (respawn?). Give the game a moment to hand it back.
		local t0 = os.clock()
		while not getToolRemote(name) and os.clock() - t0 < 2 and not job.cancelled do
			task.wait(0.1)
		end
		equipTool(name)
	end
	return getToolRemote(name)
end

local function fmtTime(s)
	s = math.max(0, math.floor(s + 0.5))
	if s >= 3600 then
		return string.format("%dh %02dm", math.floor(s / 3600), math.floor((s % 3600) / 60))
	elseif s >= 60 then
		return string.format("%dm %02ds", math.floor(s / 60), s % 60)
	end
	return s .. "s"
end

local function partsAround(center, size)
	local root = bricksRoot()
	if not root then
		return {}
	end
	overlapParams.FilterDescendantsInstances = { root }
	return workspace:GetPartBoundsInBox(CFrame.new(center), size, overlapParams)
end

local overlapAll = OverlapParams.new()
overlapAll.FilterType = Enum.RaycastFilterType.Exclude

local function insideBox(p, c, s, slack)
	return math.abs(p.X - c.X) <= s.X / 2 + slack
		and math.abs(p.Y - c.Y) <= s.Y / 2 + slack
		and math.abs(p.Z - c.Z) <= s.Z / 2 + slack
end

---------------------------------------------------------------------
-- WHAT TO "CLICK": look at the real world around a brick's target box and find a surface
-- (a brick you already placed, or the ground) that touches it.
---------------------------------------------------------------------
local AXES = { "X", "Y", "Z" }
local DIRS = {
	{ Vector3.new(0, -1, 0), "Y", -1 }, -- something under it (best)
	{ Vector3.new(-1, 0, 0), "X", -1 },
	{ Vector3.new(1, 0, 0), "X", 1 },
	{ Vector3.new(0, 0, -1), "Z", -1 },
	{ Vector3.new(0, 0, 1), "Z", 1 },
	{ Vector3.new(0, 1, 0), "Y", 1 }, -- hanging from something above
}
local TANGENTS = {
	X = { Vector3.new(0, 1, 0), Vector3.new(0, 0, 1), "Y", "Z" },
	Y = { Vector3.new(1, 0, 0), Vector3.new(0, 0, 1), "X", "Z" },
	Z = { Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), "X", "Y" },
}

local function normalFace(inst, worldNormal)
	local n = inst.CFrame:VectorToObjectSpace(worldNormal)
	local ax, ay, az = math.abs(n.X), math.abs(n.Y), math.abs(n.Z)
	if ay >= ax and ay >= az then
		return n.Y > 0 and Enum.NormalId.Top or Enum.NormalId.Bottom
	elseif ax >= az then
		return n.X > 0 and Enum.NormalId.Right or Enum.NormalId.Left
	end
	return n.Z > 0 and Enum.NormalId.Back or Enum.NormalId.Front
end

-- Where this brick touches the bricks that are already standing next to it (from the saved layout):
-- for every side, the middle of each contact patch, as an offset from the brick's middle.
local function patchOffsets(it)
	local res = {}
	local tp, half = it.tpos, it.tsize / 2
	for _, n in ipairs(it.nbr or {}) do
		local nb = n.brick
		if nb and nb.Parent then
			local np, nh = n.tpos, n.tsize / 2
			local contact, sign, clean = nil, 0, true
			for _, a in ipairs(AXES) do
				local gap = math.max((tp[a] - half[a]) - (np[a] + nh[a]), (np[a] - nh[a]) - (tp[a] + half[a]))
				if gap > -0.1 then
					if contact then
						clean = false -- only touches along an edge
					end
					contact = a
					sign = (np[a] > tp[a]) and 1 or -1
				end
			end
			if clean and contact then
				local k = contact .. sign
				local list = res[k]
				if not list then
					list = {}
					res[k] = list
				end
				if #list < 3 then
					local off = {}
					for _, t in ipairs(AXES) do
						if t ~= contact then
							local lo = math.max(tp[t] - half[t], np[t] - nh[t])
							local hi = math.min(tp[t] + half[t], np[t] + nh[t])
							off[t] = (lo + hi) / 2 - tp[t]
						end
					end
					list[#list + 1] = off
				end
			end
		end
	end
	return res
end

-- candidates = list of { inst, face, hit, dir } best first. Empty = nothing to attach to (yet).
local function probe(it)
	setFilter()
	local tp, half = it.tpos, it.tsize / 2
	local out = {}
	local haveDown = false
	local patches = patchOffsets(it)
	for _, d in ipairs(DIRS) do
		local dir, ax = d[1], d[2]
		local tg = TANGENTS[ax]
		local o1 = math.min(half[tg[3]] * 0.6, 6)
		local o2 = math.min(half[tg[4]] * 0.6, 6)
		local inset = math.min(0.3, half[ax] * 0.5)
		local samples = {}
		for _, off in ipairs(patches[ax .. d[3]] or {}) do
			samples[#samples + 1] = { off[tg[3]], off[tg[4]] } -- aim at a real contact patch first
		end
		for _, s in ipairs({ { 0, 0 }, { o1, 0 }, { -o1, 0 }, { 0, o2 }, { 0, -o2 } }) do
			samples[#samples + 1] = s
		end
		for _, s in ipairs(samples) do
			local origin = tp + dir * (half[ax] - inset) + tg[1] * s[1] + tg[2] * s[2]
			local res = workspace:Raycast(origin, dir * (inset + 0.6), rayParams)
			if res and res.Instance then
				out[#out + 1] = {
					inst = res.Instance,
					face = normalFace(res.Instance, res.Normal),
					hit = res.Position,
					dir = ax .. d[3],
				}
				if ax == "Y" and d[3] == -1 then
					haveDown = true
				end
				break
			end
		end
	end
	if not haveDown then
		-- ground that reaches up into the bottom of the box: no ray can start inside it, ask the overlap query
		local bottom = tp.Y - half.Y
		overlapAll.FilterDescendantsInstances = { ghostFolder, hlFolder, player.Character }
		local parts = workspace:GetPartBoundsInBox(
			CFrame.new(tp.X, bottom - 0.2, tp.Z),
			Vector3.new(math.min(it.tsize.X, 3), 0.5, math.min(it.tsize.Z, 3)),
			overlapAll
		)
		local p = parts[1]
		if p then
			table.insert(out, 1, {
				inst = p,
				face = Enum.NormalId.Top,
				hit = Vector3.new(tp.X, bottom, tp.Z),
				dir = "Y-1",
			})
		end
	end
	return out
end

---------------------------------------------------------------------
-- NORMAL or DETAILED block, chosen from the brick's shape
---------------------------------------------------------------------
-- A normal block is a full 4x4x4 cube. If the brick is thinner / smaller than that in any direction,
-- or the cube would stick out of where the brick belongs (and into its neighbours), a normal block is
-- no good: it is placed as a detailed block and then resized. Big chunky bricks that line up with the
-- grid are placed as normal blocks and grown.
local function cubeFits(it, cand)
	local ax = string.sub(cand.dir, 1, 1)
	local sign = tonumber(string.sub(cand.dir, 2))
	local tp, half = it.tpos, it.tsize / 2
	for _, a in ipairs(AXES) do
		local lo, hi
		if a == ax then
			local plane = tp[a] + sign * half[a] -- the face that touches the support
			if sign < 0 then
				lo, hi = plane, plane + G
			else
				lo, hi = plane - G, plane
			end
		else
			lo = math.floor(cand.hit[a] / G) * G -- the grid cell under the click
			hi = lo + G
		end
		if lo < tp[a] - half[a] - 0.5 or hi > tp[a] + half[a] + 0.5 then
			return false
		end
	end
	return true
end

local function chooseMode(job, it, cand)
	local want = "normal"
	if CONFIG.SMART_MODE then
		local s = it.tsize
		if math.min(s.X, s.Y, s.Z) < G - 0.5 or not cubeFits(it, cand) then
			want = "detailed"
		end
	end
	local other = (want == "normal") and "detailed" or "normal"
	-- a mode the server never accepted is not used again while the other one works
	if job.failMode[want] >= 3 and job.okMode[want] == 0 and job.okMode[other] > 0 then
		return other, want
	end
	return want, other
end

local function modeWord(mode)
	return mode == "detailed" and CONFIG.MODE_DETAILED or CONFIG.MODE_NORMAL
end

---------------------------------------------------------------------
-- LOOKING THINGS UP
---------------------------------------------------------------------
-- the brick for this item. The server may swap the instance when it resizes/paints, so look it up again
local function liveBrick(it)
	local b = it.brick
	if b and b.Parent then
		return b
	end
	local function find(pos)
		if not pos then
			return nil
		end
		return partsAround(pos, Vector3.new(0.5, 0.5, 0.5))[1]
	end
	local nb = find(it.lastPos) or find(it.tpos)
	if nb then
		it.brick = nb
	end
	return nb
end

local function brickPainted(it, b)
	if not b:IsA("BasePart") then
		return it.paintFired
	end
	local colorOk = colorClose(b.Color, it.color) or colorClose(b.Color, it.snapped)
	local matOk = (not it.matEnum) or b.Material == it.matEnum
	return colorOk and matOk
end

-- is something of ours (or of the world) already at this brick's spot?
local function findExisting(it)
	local ts = it.tsize
	local core = Vector3.new(math.clamp(ts.X * 0.5, 0.2, 6), math.clamp(ts.Y * 0.5, 0.2, 6), math.clamp(ts.Z * 0.5, 0.2, 6))
	local found = partsAround(it.tpos, core)
	if #found == 0 then
		return nil
	end
	for _, p in ipairs(found) do
		if (p.Position - it.tpos).Magnitude < 0.8 and (p.Size - ts).Magnitude < 1.0 then
			return "done", p
		end
	end
	local root = bricksRoot()
	local mine = root and root:FindFirstChild(player.Name)
	for _, p in ipairs(found) do
		if mine and p:IsDescendantOf(mine) and insideBox(p.Position, it.tpos, ts, 0.5) then
			return "stub", p -- one of our own half-finished bricks (an interrupted load)
		end
	end
	return "blocked"
end

---------------------------------------------------------------------
-- STEP 1: PLACE
---------------------------------------------------------------------
local REGION = Vector3.new(14, 14, 14)

local function newBrickNear(job, center, before, seconds, region)
	local t0 = os.clock()
	repeat
		local best, bestD
		for _, p in ipairs(partsAround(center, region or REGION)) do
			if not before[p] and p.Parent then
				local d = (p.Position - center).Magnitude
				if not bestD or d < bestD then
					best, bestD = p, d
				end
			end
		end
		if best then
			return best
		end
		task.wait()
	until job.cancelled or os.clock() - t0 >= seconds
	return nil
end

-- learn how far the server really lets you reach: remember the farthest success, and when something
-- fails from farther away than that, assume it was out of reach and work from closer next time
local function reachNote(job, ok, pos)
	local root = getRoot()
	if not root then
		return
	end
	local dist = (root.Position - pos).Magnitude
	if ok then
		job.okDist = math.max(job.okDist, dist)
	elseif dist > job.okDist + 2 then
		job.reach = math.max(6, math.min(job.reach, dist - 2))
	end
end

---------------------------------------------------------------------
-- COPY A NEIGHBOUR: clicking a placed brick with the Build tool makes a brick of the same size
-- against the face you clicked. So when a same-size brick already stands right next to the target,
-- one click finishes the shape and the Shape tool isn't needed at all.
---------------------------------------------------------------------
local Copy = { TOL = 0.15, AXES = { "X", "Y", "Z" }, RANK = { Z1 = 1, ["Z-1"] = 2, X1 = 3, ["X-1"] = 4, Y1 = 5, ["Y-1"] = 6 } }

function Copy.sameSize(a, b)
	return math.abs(a.X - b.X) <= Copy.TOL and math.abs(a.Y - b.Y) <= Copy.TOL and math.abs(a.Z - b.Z) <= Copy.TOL
end

-- same size, face to face and lined up? returns the axis and direction from the first box to the second
function Copy.beside(fromPos, fromSize, toPos, toSize)
	if not Copy.sameSize(fromSize, toSize) then
		return nil
	end
	local d = toPos - fromPos
	local axis
	for _, a in ipairs(Copy.AXES) do
		if math.abs(d[a]) > Copy.TOL then
			if axis or math.abs(math.abs(d[a]) - toSize[a]) > Copy.TOL then
				return nil
			end
			axis = a
		end
	end
	if not axis then
		return nil
	end
	return axis, (d[axis] > 0) and 1 or -1
end

-- a brick in the world that can be clicked to get this one. Looks below first, then the sides.
function Copy.find(it)
	local root = bricksRoot()
	local mine = root and root:FindFirstChild(player.Name)
	local backup
	for _, dir in ipairs({
		Vector3.new(0, -1, 0), Vector3.new(-1, 0, 0), Vector3.new(1, 0, 0),
		Vector3.new(0, 0, -1), Vector3.new(0, 0, 1), Vector3.new(0, 1, 0),
	}) do
		local spot = it.tpos + dir * it.tsize
		for _, p in ipairs(partsAround(spot, Vector3.new(0.2, 0.2, 0.2))) do
			if p:IsA("BasePart")
				and math.abs(p.CFrame.RightVector.X) > 0.999
				and math.abs(p.CFrame.UpVector.Y) > 0.999
				and Copy.beside(p.Position, p.Size, it.tpos, it.tsize)
			then
				local toward = dir * -1
				local cand = {
					inst = p,
					face = normalFace(p, toward),
					hit = p.Position + toward * p.Size / 2, -- middle of the face that looks at the target
				}
				if mine and p:IsDescendantOf(mine) then
					return cand
				end
				backup = backup or cand
			end
		end
	end
	return backup
end

-- returns brick, how  |  nil, "notool"  |  nil, nil, late (nothing copied: place it the normal way)
function Copy.place(job, it)
	if not CONFIG.CLONE_NEIGHBORS then
		return nil
	end
	local s = it.tsize
	local full = math.abs(s.X - G) < 0.1 and math.abs(s.Y - G) < 0.1 and math.abs(s.Z - G) < 0.1
	local c = job.copy[full and "full" or "sized"]
	if c.off then
		return nil
	end
	local cand = Copy.find(it)
	if not cand then
		return nil
	end
	-- which Build mode copies? try "normal" (what a click on a brick sends) and "detailed", keep the winner
	local mode = c.mode or ((c.miss.detailed < c.miss.normal) and "detailed" or "normal")
	local remote = getToolRemote("Build") or Tools.refresh(job, "Build")
	if not remote then
		return nil, "notool"
	end
	ensureRange(cand.hit, job.standAt)
	local region = Vector3.new(math.max(14, s.X + 8), math.max(14, s.Y + 8), math.max(14, s.Z + 8))
	local before = {}
	for _, p in ipairs(partsAround(it.tpos, region)) do
		before[p] = true
	end
	remote:FireServer(cand.inst, cand.face, cand.hit, modeWord(mode))
	local brick = newBrickNear(job, it.tpos, before, CONFIG.BUILD_WAIT, region)
	local exact = brick ~= nil and Copy.sameSize(brick.Size, s) and (brick.Position - it.tpos).Magnitude <= Copy.TOL * 2
	if exact then
		c.mode, c.bad = mode, 0
		job.copied = job.copied + 1
		reachNote(job, true, cand.hit)
		return brick, "copy"
	end
	c.miss[mode] = c.miss[mode] + 1
	c.bad = c.bad + 1
	local give = CONFIG.CLONE_GIVE_UP
	if (not c.mode and c.miss.normal >= give and c.miss.detailed >= give) or c.bad >= give * 2 then
		c.off = true -- this game / server doesn't copy these: stop trying
	end
	reachNote(job, brick ~= nil, cand.hit)
	if brick then
		return brick, "new" -- it is there but the wrong shape: the Shape tool fixes it
	end
	return nil, nil, { before = before, center = it.tpos, region = region }
end

-- returns brick, how    or   nil, "unsupported" | "failed" | "notool" | "cancelled"
local function placeItem(job, it)
	local kind, existing = findExisting(it)
	if kind == "done" or kind == "stub" then
		return existing, kind
	end
	local late
	if kind ~= "blocked" then
		local brick, how, pending = Copy.place(job, it)
		if brick or how then
			return brick, how
		end
		late = pending
	end
	local cands = probe(it)
	if #cands == 0 then
		return nil, "unsupported"
	end
	local mode, other = chooseMode(job, it, cands[1])
	local tries = (kind == "blocked") and 1 or CONFIG.BUILD_TRIES
	local firstBefore, firstHit, firstRegion
	if late then
		firstBefore, firstHit, firstRegion = late.before, late.center, late.region
	end
	for attempt = 1, tries do
		if job.cancelled then
			return nil, "cancelled"
		end
		local useMode, cand, safe = mode, cands[1], nil
		if attempt == 2 or attempt == 4 then
			Tools.refresh(job, "Build") -- it didn't work: equip the Build tool again
		end
		if firstBefore then
			-- a slow server may have placed the first try after we stopped waiting: don't place a second one on top
			local slow = newBrickNear(job, firstHit, firstBefore, 0, firstRegion)
			if slow then
				job.okMode[mode] = job.okMode[mode] + 1
				return slow, "new"
			end
		end
		if attempt == 3 then
			useMode = other
			cand = cands[2] or cands[1]
		elseif attempt == 4 then
			safe = CONFIG.RETRY_SAFE
		end
		local remote = getToolRemote("Build") or Tools.refresh(job, "Build")
		if not remote then
			return nil, "notool"
		end
		ensureRange(cand.hit, job.standAt, safe)
		local before = {}
		for _, p in ipairs(partsAround(cand.hit, REGION)) do
			before[p] = true
		end
		if attempt == 1 and not firstBefore then
			firstBefore, firstHit = before, cand.hit
		end
		remote:FireServer(cand.inst, cand.face, cand.hit, modeWord(useMode))
		local brick = newBrickNear(job, cand.hit, before, CONFIG.BUILD_WAIT)
		if brick then
			job.okMode[useMode] = job.okMode[useMode] + 1
			reachNote(job, true, cand.hit)
			return brick, "new"
		end
		job.failMode[useMode] = job.failMode[useMode] + 1
		reachNote(job, false, cand.hit)
	end
	return nil, "failed"
end

---------------------------------------------------------------------
-- STEP 2: RESIZE.  The game's Shape tool is a resize tool:
--   Shape.Script.Event:FireServer(brick, NormalId, hitPosition, "increase" | "decrease")
-- Each call pushes one face of the brick out or in. We don't know the step size or exactly how
-- the server moves the brick, so we MEASURE what every call did and keep correcting the face
-- that is furthest from its saved position until the brick matches.
---------------------------------------------------------------------
local FACE_OF = {
	X = { [1] = Enum.NormalId.Right, [-1] = Enum.NormalId.Left },
	Y = { [1] = Enum.NormalId.Top, [-1] = Enum.NormalId.Bottom },
	Z = { [1] = Enum.NormalId.Back, [-1] = Enum.NormalId.Front },
}

local function faceCoord(b, axis, sign)
	return b.Position[axis] + sign * b.Size[axis] / 2
end

-- how far each of the 6 faces is from where it should be (positive = has to move outward)
local function faceErrors(b, tpos, tsize)
	local list, total = {}, 0
	for _, axis in ipairs(AXES) do
		for _, sign in ipairs({ -1, 1 }) do
			local err = ((tpos[axis] + sign * tsize[axis] / 2) - faceCoord(b, axis, sign)) * sign
			list[#list + 1] = { axis = axis, sign = sign, err = err }
			total = total + math.abs(err)
		end
	end
	return list, total
end

local function needsResize(it)
	local b = liveBrick(it)
	if not b or not b:IsA("BasePart") then
		return false
	end
	local _, total = faceErrors(b, it.tpos, it.tsize)
	return total > CONFIG.RESIZE_TOL * 2
end

-- returns true when the brick matches its saved box (or is as close as the server's step allows)
local function resizeBrick(job, it)
	local b = liveBrick(it)
	if not b or not b:IsA("BasePart") then
		return false
	end
	local errs, total = faceErrors(b, it.tpos, it.tsize)
	local calls, stuck, worse = 0, 0, 0
	while true do
		if job.cancelled then
			return false
		end
		it.lastPos = b.Position
		-- the face that is furthest off (ignoring errors smaller than half a step: can't be fixed)
		local need = math.max(CONFIG.RESIZE_TOL, (job.resizeStep or 0) * 0.5)
		local pick
		for _, f in ipairs(errs) do
			local a = math.abs(f.err)
			if a > need and (not pick or a > math.abs(pick.err)) then
				pick = f
			end
		end
		if not pick then
			return true
		end
		if calls >= CONFIG.RESIZE_MAX then
			return false
		end

		local remote = getToolRemote("Shape") or Tools.refresh(job, "Shape")
		if not remote then
			return false
		end
		-- Once we know how far one call moves a face, fix every wrong face in the same round: growing
		-- faces first, so no face is ever pushed past the opposite one. Before that (or if a round
		-- ever overshoots) change one face by one step and measure.
		local plan, total_k = {}, 0
		local function add(f, k)
			local face = FACE_OF[f.axis][f.sign]
			plan[#plan + 1] = {
				axis = f.axis, sign = f.sign, err = f.err, k = k, face = face,
				hit = b.CFrame:PointToWorldSpace(Vector3.FromNormalId(face) * (b.Size / 2)),
				word = ((f.err > 0) ~= job.invert) and "increase" or "decrease",
				from = faceCoord(b, f.axis, f.sign),
			}
			total_k = total_k + k
		end
		if job.learned and not job.careful and job.resizeStep and job.resizeStep > 0.01 then
			for _, outward in ipairs({ true, false }) do
				for _, f in ipairs(errs) do
					local budget = CONFIG.RESIZE_BURST - total_k
					if budget > 0 and math.abs(f.err) > need and (f.err > 0) == outward then
						add(f, math.clamp(math.floor(math.abs(f.err) / job.resizeStep + 0.5), 1, budget))
					end
				end
			end
		else
			add(pick, 1)
		end
		ensureRange(plan[1].hit)
		calls = calls + total_k
		local sigPos, sigSize = b.Position, b.Size
		local sent = 0
		for _, q in ipairs(plan) do
			for _ = 1, q.k do
				remote:FireServer(b, q.face, q.hit, q.word)
				sent = sent + 1
				if sent < total_k then
					task.wait(CONFIG.RESIZE_GAP)
				end
			end
		end

		-- wait for the server to apply it (and, after a burst, for it to stop moving)
		local changed, lastChange = false, 0
		local t0 = os.clock()
		while os.clock() - t0 < 0.9 do
			task.wait()
			local nb = liveBrick(it)
			if nb and nb:IsA("BasePart") then
				if nb ~= b or nb.Position ~= sigPos or nb.Size ~= sigSize then
					b, sigPos, sigSize = nb, nb.Position, nb.Size
					changed, lastChange = true, os.clock()
				end
				if changed then
					if total_k == 1 then
						break
					end
					local all = true
					for _, q in ipairs(plan) do
						if (faceCoord(b, q.axis, q.sign) - q.from) * q.sign * (q.err > 0 and 1 or -1) < q.k * job.resizeStep - 0.01 then
							all = false
							break
						end
					end
					if all or os.clock() - lastChange > 0.15 then
						break -- every call of the burst has been applied (or no more are coming)
					end
				end
			end
		end

		reachNote(job, changed, plan[1].hit)
		if not changed then
			stuck = stuck + 1
			if stuck == 1 then
				Tools.refresh(job, "Shape") -- nothing happened: equip the Shape tool again and retry
			elseif stuck == 2 and not job.learned and not job.flipTried then
				-- still nothing and we don't know the words yet: maybe they mean the opposite here
				job.flipTried = true
				job.invert = not job.invert
			else
				return false
			end
		else
			stuck = 0
			local q = plan[1]
			local moved = (faceCoord(b, q.axis, q.sign) - q.from) * q.sign -- > 0: that face moved outward
			if total_k == 1 and math.abs(moved) > 0.01 then
				if not job.learned then
					-- learn what the words really do from what we saw
					job.learned = true
					job.invert = ((q.word == "increase") ~= (moved > 0))
				end
				job.resizeStep = job.resizeStep and math.min(job.resizeStep, math.abs(moved)) or math.abs(moved)
			end
			local newErrs, newTotal = faceErrors(b, it.tpos, it.tsize)
			if total_k > 1 then
				-- a face that went past its target means bursts aren't safe in this game: go one by one
				for _, f in ipairs(newErrs) do
					for _, old in ipairs(errs) do
						if old.axis == f.axis and old.sign == f.sign and old.err * f.err < 0 and math.abs(f.err) > need then
							job.careful = true
						end
					end
				end
			end
			if newTotal >= total - 0.001 then
				worse = worse + 1
				if total_k > 1 then
					job.careful = true
				end
				if worse >= 3 then
					return false
				end
			else
				worse = 0
			end
			errs, total = newErrs, newTotal
		end
		if CONFIG.RESIZE_DELAY > 0 then
			task.wait(CONFIG.RESIZE_DELAY)
		end
	end
end

---------------------------------------------------------------------
-- STEP 3: PAINT (and check the brick really changed)
---------------------------------------------------------------------
local function paintItem(job, it)
	local b = liveBrick(it)
	if not b then
		return false
	end
	if brickPainted(it, b) then
		return true
	end
	for try = 1, CONFIG.PAINT_TRIES do
		if job.cancelled then
			return false
		end
		b = liveBrick(it)
		if not b then
			return false
		end
		if try > 1 and it.matEnum and b:IsA("BasePart") and b.Material ~= it.matEnum then
			if colorClose(b.Color, it.color) or colorClose(b.Color, it.snapped) then
				it.matTry = it.matTry + 1 -- the color took but not the material: try the next material word
			end
		end
		if try == 2 then
			Tools.refresh(job, "Paint") -- not painting: equip the Paint tool again
		end
		local remote = getToolRemote("Paint") or Tools.refresh(job, "Paint")
		if not remote then
			return false
		end
		local word = it.matName and matWord(it.matName, it.matTry) or "plastic"
		it.lastWord = word
		local hit = brickTopHit(b) or brickPosition(b)
		if not hit then
			return false
		end
		ensureRange(hit)
		local color = (try == 2) and it.snapped or it.color
		remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.PAINT_MODE, color, word, "")
		it.paintFired = true
		local t0 = os.clock()
		while os.clock() - t0 < CONFIG.PAINT_WAIT do
			task.wait()
			local nb = liveBrick(it)
			if nb and brickPainted(it, nb) then
				if it.matName and it.lastWord then
					matLearned[it.matName] = it.lastWord
				end
				reachNote(job, true, hit)
				return true
			end
		end
		reachNote(job, false, hit)
	end
	return false
end

-- Send the paint and move on; Paint.check() looks at the result a moment later.
local Paint = {}

-- true = handled; false = use paintItem (waits for the result)
function Paint.send(job, it)
	local b = liveBrick(it)
	if not b then
		return false
	end
	if brickPainted(it, b) then
		job.painted = job.painted + 1
		return true
	end
	-- the first brick of each material is painted the slow way, to learn the game's word for it
	if not CONFIG.FAST_PAINT or (it.matName and not matLearned[it.matName]) then
		return false
	end
	local remote = getToolRemote("Paint")
	local hit = brickTopHit(b) or brickPosition(b)
	if not remote or not hit then
		return false
	end
	ensureRange(hit)
	local word = it.matName and matWord(it.matName, it.matTry) or "plastic"
	it.lastWord = word
	remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.PAINT_MODE, it.color, word, "")
	it.paintFired = true
	job.pending[#job.pending + 1] = { it = it, t = os.clock() }
	return true
end

-- count the paints that took; the ones that didn't in time go to job.unpainted. drain = wait for all
function Paint.check(job, drain)
	repeat
		local keep = {}
		for _, e in ipairs(job.pending) do
			local b = liveBrick(e.it)
			if b and brickPainted(e.it, b) then
				job.painted = job.painted + 1
			elseif os.clock() - e.t < CONFIG.PAINT_WAIT then
				keep[#keep + 1] = e
			else
				job.unpainted[#job.unpainted + 1] = e.it
			end
		end
		job.pending = keep
		if drain and #keep > 0 then
			task.wait()
		end
	until not drain or #job.pending == 0 or job.cancelled
end

---------------------------------------------------------------------
-- THE ORDER: low bricks first, and every brick after something it touches.
-- Linear time (a spatial hash instead of comparing every brick with every brick), so a build with
-- tens of thousands of bricks is ordered in a moment.
---------------------------------------------------------------------
local function orderItems(job, items)
	local n = #items
	local TOL = 0.3
	local x0, y0, z0, x1, y1, z1 = {}, {}, {}, {}, {}, {}
	local grid, bigs = {}, {}
	local function cid(ix, iy, iz)
		return ((ix + 32768) * 65536 + (iz + 32768)) * 8192 + (iy + 4096)
	end
	local lowest = math.huge
	for i, it in ipairs(items) do
		local p, h = it.tpos, it.tsize / 2
		x0[i], y0[i], z0[i] = p.X - h.X, p.Y - h.Y, p.Z - h.Z
		x1[i], y1[i], z1[i] = p.X + h.X, p.Y + h.Y, p.Z + h.Z
		lowest = math.min(lowest, y0[i])
		-- register the brick in every grid cell it covers (giant bricks go in a separate list)
		local ax, bx = math.floor(x0[i] / G), math.floor((x1[i] - 0.01) / G)
		local ay, by = math.floor(y0[i] / G), math.floor((y1[i] - 0.01) / G)
		local az, bz = math.floor(z0[i] / G), math.floor((z1[i] - 0.01) / G)
		if (bx - ax + 1) * (by - ay + 1) * (bz - az + 1) > 600 then
			bigs[#bigs + 1] = i
		else
			for ix = ax, bx do
				for iy = ay, by do
					for iz = az, bz do
						local k = cid(ix, iy, iz)
						local cell = grid[k]
						if not cell then
							cell = {}
							grid[k] = cell
						end
						cell[#cell + 1] = i
					end
				end
			end
		end
		if i % 3000 == 0 then
			task.wait()
		end
	end

	-- do boxes i and j share a face?
	local function touch(i, j)
		local gx = math.max(x0[i] - x1[j], x0[j] - x1[i])
		local gy = math.max(y0[i] - y1[j], y0[j] - y1[i])
		local gz = math.max(z0[i] - z1[j], z0[j] - z1[i])
		if gx > TOL or gy > TOL or gz > TOL then
			return false
		end
		local overlapping = 0
		if gx < -0.1 then
			overlapping = overlapping + 1
		end
		if gy < -0.1 then
			overlapping = overlapping + 1
		end
		if gz < -0.1 then
			overlapping = overlapping + 1
		end
		return overlapping >= 2
	end

	local adj = {}
	local function neighbors(i)
		local list = adj[i]
		if list then
			return list
		end
		list = {}
		adj[i] = list
		local ax, bx = math.floor((x0[i] - TOL) / G), math.floor((x1[i] + TOL) / G)
		local ay, by = math.floor((y0[i] - TOL) / G), math.floor((y1[i] + TOL) / G)
		local az, bz = math.floor((z0[i] - TOL) / G), math.floor((z1[i] + TOL) / G)
		local seen = { [i] = true }
		if (bx - ax + 1) * (by - ay + 1) * (bz - az + 1) <= 20000 then
			for ix = ax, bx do
				for iy = ay, by do
					for iz = az, bz do
						local cell = grid[cid(ix, iy, iz)]
						if cell then
							for _, j in ipairs(cell) do
								if not seen[j] then
									seen[j] = true
									if touch(i, j) then
										list[#list + 1] = j
									end
								end
							end
						end
					end
				end
			end
		end
		for _, j in ipairs(bigs) do
			if not seen[j] then
				seen[j] = true
				if touch(i, j) then
					list[#list + 1] = j
				end
			end
		end
		return list
	end

	-- bricks that stand on the ground (or on something already in the world) can go first
	setFilter()
	local seed = {}
	for i, it in ipairs(items) do
		if y0[i] <= lowest + 0.5 then
			seed[i] = true
		else
			local h = y1[i] - y0[i]
			local oy = y0[i] + math.min(0.3, h * 0.5)
			local res = workspace:Raycast(
				Vector3.new((x0[i] + x1[i]) / 2, oy, (z0[i] + z1[i]) / 2),
				Vector3.new(0, -(oy - y0[i] + 0.7), 0),
				rayParams
			)
			if res then
				seed[i] = true
			end
		end
		if i % 1500 == 0 then
			task.wait()
		end
	end

	local sorted = {}
	for i = 1, n do
		sorted[i] = i
	end
	table.sort(sorted, function(a, b)
		if y0[a] ~= y0[b] then
			return y0[a] < y0[b]
		end
		if x0[a] ~= x0[b] then
			return x0[a] < x0[b]
		end
		if z0[a] ~= z0[b] then
			return z0[a] < z0[b]
		end
		return a < b
	end)
	task.wait()

	local order, placed, deferred = {}, {}, {}
	local function release(i)
		local stack = { i }
		while #stack > 0 do
			local k = table.remove(stack)
			if not placed[k] then
				placed[k] = true
				order[#order + 1] = items[k]
				for _, m in ipairs(neighbors(k)) do
					if deferred[m] and not placed[m] then
						deferred[m] = nil
						stack[#stack + 1] = m
					end
				end
			end
		end
	end
	local function hasPlacedNeighbor(i)
		for _, m in ipairs(neighbors(i)) do
			if placed[m] then
				return true
			end
		end
		return false
	end
	for c, i in ipairs(sorted) do
		if not placed[i] then
			if seed[i] or hasPlacedNeighbor(i) then
				release(i)
			else
				deferred[i] = true
			end
		end
		if c % 1500 == 0 then
			task.wait()
		end
	end
	-- every brick keeps the list of bricks it touches (used later to aim at real contact patches)
	for i = 1, n do
		local refs = {}
		for k, j in ipairs(neighbors(i)) do
			refs[k] = items[j]
		end
		items[i].nbr = refs
		if i % 1500 == 0 then
			task.wait()
		end
	end
	-- whatever is left only touches other leftovers (floating islands): last, in height order
	local islands = 0
	for _, i in ipairs(sorted) do
		if not placed[i] then
			placed[i] = true
			order[#order + 1] = items[i]
			islands = islands + 1
		end
	end
	return order, islands
end

-- Pull same-size neighbours together: after a brick comes the one touching it face to face, row by
-- row (there and back), so each can be copied from the one just built.
function Copy.chain(queue)
	local out, done = {}, {}
	for c, first in ipairs(queue) do
		if not done[first] then
			local stack = { first }
			while #stack > 0 do
				local it = table.remove(stack)
				if not done[it] then
					done[it] = true
					out[#out + 1] = it
					local nxt = {}
					for _, nb in ipairs(it.nbr or {}) do
						if not done[nb] then
							local axis, sign = Copy.beside(it.tpos, it.tsize, nb.tpos, nb.tsize)
							if axis then
								nxt[#nxt + 1] = { nb, Copy.RANK[axis .. sign] }
							end
						end
					end
					table.sort(nxt, function(a, b)
						return a[2] > b[2] -- the best direction goes on the stack last, so it is taken first
					end)
					for _, e in ipairs(nxt) do
						stack[#stack + 1] = e[1]
					end
				end
			end
		end
		if c % 1500 == 0 then
			task.wait()
		end
	end
	return out
end

---------------------------------------------------------------------
-- ONE BRICK: place -> resize -> paint
---------------------------------------------------------------------
-- returns "ok" | "unsupported" | "failed" | "notool" | "cancelled"
local function processItem(job, it)
	local brick, how = placeItem(job, it)
	if not brick then
		return how
	end
	it.brick, it.lastPos = brick, brick.Position
	if how == "new" or how == "stub" or how == "copy" then
		job.placed = job.placed + 1
	else
		job.skipped = job.skipped + 1
	end
	if needsResize(it) then
		-- the next bricks lean on this one, so don't leave it half-size: try again (with the Shape tool re-equipped)
		local fine = false
		for round = 1, 3 do
			if resizeBrick(job, it) then
				fine = true
				break
			end
			if job.cancelled then
				break
			end
			if round < 3 then
				Tools.refresh(job, "Shape")
			end
		end
		if fine then
			job.sized = job.sized + 1
		else
			job.unsized[#job.unsized + 1] = it
		end
	end
	if job.cancelled then
		return "cancelled"
	end
	if not Paint.send(job, it) then
		if paintItem(job, it) then
			job.painted = job.painted + 1
		else
			job.unpainted[#job.unpainted + 1] = it
		end
	end
	Paint.check(job)
	return "ok"
end

local function finishJob(job)
	job.done = true
	currentJob = nil
	state.busy = false
	setProgress(1, "")
	refreshLoadButtons()
end

local function runLoad(job)
	local ok, err = pcall(function()
		local root = bricksRoot() or workspace:WaitForChild("Bricks", 3)
		if not root then
			notify("Couldn't find workspace.Bricks.", 4)
			return
		end
		detectPaintMode()

		-- put each of the game's tools in your hands once (like a player would), then put them away
		setStatus("Getting your tools ready...")
		for _, name in ipairs({ "Build", "Paint", "Shape" }) do
			if equipTool(name) then
				task.wait(0.1)
			end
		end
		unequipAll()
		task.wait(0.1)
		if not getToolRemote("Build") then
			notify("Couldn't find the game's Build tool in your Backpack.", 4)
			return
		end
		if not getToolRemote("Shape") then
			notify("No Shape tool found: bricks can't be resized.", 4)
		end
		if not getToolRemote("Paint") then
			notify("No Paint tool found: bricks can't be painted.", 4)
		end

		setStatus("Preparing the bricks...")
		local items = buildCells(job.prep, job.ox, job.oy, job.oz, job.yaw)
		local total = #items
		setStatus("Ordering " .. fmtInt(total) .. " bricks...")
		local queue, islands = orderItems(job, items)
		items = nil
		if CONFIG.CLONE_NEIGHBORS then
			queue = Copy.chain(queue)
		end
		job.t0 = os.clock()

		local streak, lastUi = 0, 0
		local abortMsg

		local function ui(done, count, label)
			local now = os.clock()
			if now - lastUi < 0.25 and done < count then
				return
			end
			lastUi = now
			local eta = ""
			local el = now - job.t0
			if job.done_n >= 5 and el > 5 and label ~= "Fixing" then
				eta = "   ~" .. fmtTime(el / job.done_n * (total - job.done_n)) .. " left"
			end
			setProgress(done / math.max(1, count), string.format("%s  %s / %s%s", label, fmtInt(done), fmtInt(count), eta))
		end

		-- runs place -> resize -> paint for every brick in the list, one brick at a time.
		-- returns the bricks that couldn't be placed: { unsupported = {...}, failed = {...} }
		local function runList(list, label)
			local out = { unsupported = {}, failed = {} }
			local n = #list
			for i, it in ipairs(list) do
				if job.cancelled or abortMsg then
					break
				end
				-- if we have to teleport, stand over the next few bricks
				local sum, cnt = Vector3.zero, 0
				for j = i, math.min(i + CONFIG.LOOKAHEAD - 1, n) do
					sum = sum + list[j].tpos
					cnt = cnt + 1
				end
				job.standAt = sum / cnt

				local res = processItem(job, it)
				if res == "ok" then
					streak = 0
					job.anyOk = true
					job.done_n = job.done_n + 1
				elseif res == "unsupported" then
					out.unsupported[#out.unsupported + 1] = it
				elseif res == "failed" then
					out.failed[#out.failed + 1] = it
					streak = streak + 1
					if streak >= CONFIG.FAIL_ABORT and not job.anyOk then
						abortMsg = "The server ignored the first "
							.. streak
							.. " Build calls, so I stopped. Check that the Build tool is in your Backpack, try swapping CONFIG.MODE_NORMAL / MODE_DETAILED, and stand closer."
					elseif streak >= CONFIG.FAIL_ABORT * 3 then
						abortMsg = streak
							.. " bricks in a row couldn't be placed (build limit reached, or the spot is blocked?), so I stopped."
					end
				elseif res == "notool" then
					abortMsg = "The game's Build tool disappeared from your inventory."
				elseif res == "cancelled" then
					break
				end
				ui(i, n, label)
				if CONFIG.BUILD_DELAY > 0 then
					task.wait(CONFIG.BUILD_DELAY)
				elseif i % 50 == 0 then
					task.wait() -- bricks that were already there don't wait on anything: don't freeze the game
				end
			end
			return out
		end

		-- bricks that didn't reach their size / didn't take their paint get another go. Done before every
		-- retry pass, because the bricks waiting for support lean on these ones.
		local function fixLeftovers()
			Paint.check(job, true)
			for _ = 1, CONFIG.RESIZE_PASSES do
				if #job.unsized == 0 or job.cancelled then
					break
				end
				local still, fixed = {}, 0
				for i, it in ipairs(job.unsized) do
					if job.cancelled then
						break
					end
					if not needsResize(it) or resizeBrick(job, it) then
						job.sized = job.sized + 1
						fixed = fixed + 1
					else
						still[#still + 1] = it
					end
					ui(i, #job.unsized, "Fixing")
				end
				job.unsized = still
				if fixed == 0 then
					break
				end
			end
			for _ = 1, 2 do
				if #job.unpainted == 0 or job.cancelled then
					break
				end
				local still, fixed = {}, 0
				for i, it in ipairs(job.unpainted) do
					if job.cancelled then
						break
					end
					if paintItem(job, it) then
						job.painted = job.painted + 1
						fixed = fixed + 1
					else
						still[#still + 1] = it
					end
					ui(i, #job.unpainted, "Fixing")
				end
				job.unpainted = still
				if fixed == 0 then
					break
				end
			end
		end

		-- MAIN PASS
		local out = runList(queue, "Building")
		local unsupported, failed = out.unsupported, out.failed

		-- bricks that had nothing to attach to: the brick they lean on may exist by now
		for _ = 1, CONFIG.UNSUPPORTED_PASSES do
			if #unsupported == 0 or job.cancelled or abortMsg then
				break
			end
			fixLeftovers()
			local before = job.done_n
			local again = runList(unsupported, "Retrying")
			unsupported = again.unsupported
			for _, it in ipairs(again.failed) do
				failed[#failed + 1] = it
			end
			if job.done_n == before then
				break
			end
		end

		-- bricks the server didn't accept: one more go
		if #failed > 0 and not job.cancelled and not abortMsg then
			fixLeftovers()
			streak = 0
			local again = runList(failed, "Retrying")
			failed = again.failed
			for _, it in ipairs(again.unsupported) do
				unsupported[#unsupported + 1] = it
			end
			-- what was waiting for support may be placeable now
			if #unsupported > 0 and not job.cancelled and not abortMsg then
				local again2 = runList(unsupported, "Retrying")
				unsupported = again2.unsupported
				for _, it in ipairs(again2.failed) do
					failed[#failed + 1] = it
				end
			end
		end
		fixLeftovers()
		mover.finish(CONFIG.RETURN_AFTER) -- walk free again


		-- the report
		local good = job.placed + job.skipped
		local msg
		if job.cancelled then
			msg = string.format("Stopped. %s of %s bricks were done.", fmtInt(good), fmtInt(total))
		elseif abortMsg then
			msg = abortMsg
		else
			local bits = { string.format("Loaded '%s': %s of %s bricks", job.label, fmtInt(good), fmtInt(total)) }
			if job.skipped > 0 then
				bits[#bits + 1] = string.format("%s were already there", fmtInt(job.skipped))
			end
			bits[#bits + 1] = string.format("%s copied from a neighbour", fmtInt(job.copied))
			bits[#bits + 1] = string.format("%s resized", fmtInt(job.sized))
			bits[#bits + 1] = string.format("%s painted", fmtInt(job.painted))
			msg = table.concat(bits, ", ") .. "."
			if #unsupported > 0 then
				msg = msg
					.. string.format(
						" %s had nothing to attach to (the build has to touch the ground or one of your bricks: move the preset).",
						fmtInt(#unsupported)
					)
			end
			if #failed > 0 then
				msg = msg .. string.format(" %s never appeared.", fmtInt(#failed))
			end
			if #job.unsized > 0 then
				msg = msg .. string.format(" %s didn't reach their saved size.", fmtInt(#job.unsized))
			end
			if #job.unpainted > 0 then
				msg = msg .. string.format(" %s didn't take their color/material.", fmtInt(#job.unpainted))
			end
		end
		local equips = 0
		for _, c in pairs(job.reequips) do
			equips = equips + c
		end
		if equips > 0 and not job.cancelled then
			msg = msg .. string.format(" (tools re-equipped %d times)", equips)
		end
		notify(msg, 10)
		setStatus(msg)
	end)
	if not ok then
		warn("[BuildSaver] " .. tostring(err))
		notify("The load stopped because of an error (see the console).", 5)
		setStatus("Error: " .. tostring(err))
	end
	unequipAll()
	mover.finish(CONFIG.RETURN_AFTER)
	finishJob(job)
	-- bring the Remote Cellar tool (and its menu) back
	task.delay(0.2, function()
		if state.windowOpen then
			equipTool("Remote Cellar")
		end
	end)
end

local function startLoad()
	if currentJob then
		currentJob.cancelled = true -- the button is "Stop" while loading
		return
	end
	local prep = state.prepared
	if not prep then
		notify("Pick a saved build first.", 3)
		return
	end
	local ox, oy, oz = getOrigin()
	if not ox then
		notify("Couldn't work out where to place the build.", 3)
		return
	end
	local job = {
		cancelled = false, done = false,
		prep = prep, ox = ox, oy = oy, oz = oz, yaw = state.yaw,
		label = prep.name or "build",
		reach = CONFIG.RANGE_SAFE, invert = false, okDist = 0,
		reequips = {},
		okMode = { normal = 0, detailed = 0 }, failMode = { normal = 0, detailed = 0 },
		placed = 0, skipped = 0, sized = 0, painted = 0, done_n = 0, anyOk = false,
		unsized = {}, unpainted = {}, pending = {}, copied = 0,
		copy = {
			full = { bad = 0, miss = { normal = 0, detailed = 0 } },
			sized = { bad = 0, miss = { normal = 0, detailed = 0 } },
		},
	}
	currentJob = job
	state.busy = true
	refreshLoadButtons()
	task.spawn(runLoad, job)
end

local function stopLoad()
	if currentJob then
		currentJob.cancelled = true
	end
end

---------------------------------------------------------------------
-- GUI: root, helpers, intro text, toast
---------------------------------------------------------------------
local UI = { saveRows = {}, loadRows = {}, autoName = true, lastAuto = "", W = 380, H = 282 }

local gui = make("ScreenGui", {
	Name = "SofiBuildSaver",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	DisplayOrder = 9999,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
extras[#extras + 1] = gui
do
	local ok = pcall(function()
		gui.Parent = (type(gethui) == "function" and gethui()) or CoreGui
	end)
	if not ok or not gui.Parent then
		gui.Parent = player:WaitForChild("PlayerGui")
	end
end

local function viewport()
	local s = gui.AbsoluteSize
	if s.X < 50 or s.Y < 50 then
		local cam = workspace.CurrentCamera
		return cam and cam.ViewportSize or Vector2.new(1280, 720)
	end
	return s
end

-- the menu takes at most about 60% of the screen height, so phones get a smaller one
local function uiScaleFor()
	local vp = viewport()
	return math.clamp(math.min(vp.X / 700, (vp.Y * 0.62) / UI.H), 0.5, 1)
end

local function label(parent, p)
	return make("TextLabel", {
		BackgroundTransparency = 1,
		Font = p.Font or Enum.Font.Gotham,
		TextSize = p.Size or 11,
		TextColor3 = p.Color or C.text,
		Text = p.Text or "",
		TextXAlignment = p.AlignX or Enum.TextXAlignment.Left,
		TextYAlignment = p.AlignY or Enum.TextYAlignment.Center,
		Position = p.Position or UDim2.new(),
		Size = p.SizeU or UDim2.new(1, 0, 0, 14),
		TextTruncate = p.Wrapped and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
		TextWrapped = p.Wrapped or false,
		RichText = p.Rich or false,
		LayoutOrder = p.Order or 0,
	}, parent)
end

-- a button with a gradient background. Its icon + text live in a child so the gradient doesn't tint them.
local function gradButton(parent, iconName, text, c0, c1, height, order)
	local b = make("TextButton", {
		Text = "",
		AutoButtonColor = false,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Size = UDim2.new(1, 0, 0, height or 30),
		LayoutOrder = order or 0,
	}, parent)
	corner(b, 8)
	local g = gradient(b, c0, c1, 0)
	local content = addContent(b, iconName, text, { color = Color3.new(1, 1, 1), textSize = 12, iconSize = 14 })
	track(b.MouseEnter:Connect(function()
		tween(b, { BackgroundTransparency = 0.15 })
	end))
	track(b.MouseLeave:Connect(function()
		tween(b, { BackgroundTransparency = 0 })
	end))
	local function setColors(a, bb)
		g.Color = ColorSequence.new(a, bb)
	end
	return b, setColors, content
end

local function makeScroll(parent, pos, size)
	local sf = make("ScrollingFrame", {
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		Position = pos,
		Size = size,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.accent,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, parent)
	corner(sf, 8)
	stroke(sf, C.stroke, 1, 0.3)
	pad(sf, 5, 5, 7, 5)
	make("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, sf)
	return sf
end

-- Drag `target` by `handle`. Positions are Scale-only so the menu's UIScale never throws the math off.
local function makeDraggable(handle, target)
	local dragging, dragInput, startPos, startFrame = false, nil, nil, nil
	track(handle.InputBegan:Connect(function(input)
		local t = input.UserInputType
		if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
			dragging, dragInput = true, input
			startPos, startFrame = input.Position, target.Position
			local c
			c = input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then
					c:Disconnect()
					dragging = false
				end
			end)
		end
	end))
	track(UserInputService.InputChanged:Connect(function(input)
		if not dragging then
			return
		end
		local isMove = input.UserInputType == Enum.UserInputType.MouseMovement
			and dragInput.UserInputType == Enum.UserInputType.MouseButton1
		if input == dragInput or isMove then
			local d = input.Position - startPos
			local vp = viewport()
			target.Position = UDim2.fromScale(
				math.clamp(startFrame.X.Scale + d.X / vp.X, 0.05, 0.95),
				math.clamp(startFrame.Y.Scale + d.Y / vp.Y, 0.08, 0.95)
			)
		end
	end))
end

-- the only thing that shows when the script is executed
do
	local intro = make("TextLabel", {
		Name = "Intro",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.14, 0),
		Size = UDim2.fromOffset(600, 60),
		BackgroundTransparency = 1,
		RichText = true,
		Text = 'Use <font color="#FFD878">"/autobuild"</font> to use the tool. It will be in your inventory.',
		Font = Enum.Font.GothamBold,
		TextSize = 20,
		TextColor3 = C.text,
		TextWrapped = true,
		TextStrokeColor3 = Color3.new(0, 0, 0),
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = 70,
	}, gui)
	make("UIScale", { Scale = math.clamp(viewport().X / 950, 0.6, 1) }, intro)
	TweenService:Create(intro, TweenInfo.new(0.6), { TextTransparency = 0, TextStrokeTransparency = 0.4 }):Play()
	task.delay(7, function()
		pcall(function()
			TweenService:Create(intro, TweenInfo.new(0.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end)
		task.delay(1, function()
			pcall(function()
				intro:Destroy()
			end)
		end)
	end)
end

-- small pop-up messages (save finished, errors...)
do
	local toast = make("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, -200),
		Size = UDim2.fromOffset(300, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.panel,
		BorderSizePixel = 0,
		ZIndex = 60,
	}, gui)
	corner(toast, 10)
	stroke(toast, C.accent, 1.5, 0.25)
	pad(toast, 12, 8, 12, 8)
	local tScale = make("UIScale", { Scale = uiScaleFor() }, toast)
	local text = make("TextLabel", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = C.text,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}, toast)
	local token = 0
	notify = function(msg, secs)
		token = token + 1
		local my = token
		text.Text = tostring(msg)
		tScale.Scale = uiScaleFor()
		tween(toast, { Position = UDim2.new(0.5, 0, 0, 12) }, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
		task.delay(secs or 4, function()
			if my == token and toast.Parent then
				tween(toast, { Position = UDim2.new(0.5, 0, 0, -200) }, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In))
			end
		end)
	end
end

---------------------------------------------------------------------
-- GUI: main window (no close button: unequip the tool to put it away)
---------------------------------------------------------------------
do
	local W, H = UI.W, UI.H
	local window = make("Frame", {
		Name = "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.78, 0.5),
		Size = UDim2.fromOffset(W, H),
		BackgroundColor3 = C.bg,
		BorderSizePixel = 0,
		Visible = false,
		Active = true,
		ZIndex = 10,
	}, gui)
	corner(window, 12)
	stroke(window, C.stroke, 1.5)
	local winScale = make("UIScale", { Scale = uiScaleFor() }, window)
	UI.window, UI.winScale = window, winScale

	-- header (drag the menu by it)
	local header = make("Frame", { Name = "Header", BackgroundColor3 = C.panel, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 32) }, window)
	corner(header, 12)
	make("Frame", { BackgroundColor3 = C.panel, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -12), Size = UDim2.new(1, 0, 0, 12) }, header)
	local hline = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.new(0, 0, 0, 32), Size = UDim2.new(1, 0, 0, 2) }, window)
	gradient(hline, C.accent, C.accent2, 0)
	local badge = Icons.make("phone", header, 18, C.accent)
	badge.Position = UDim2.fromOffset(10, 7)
	label(header, { Text = "Remote Cellar", Size = 13, Font = Enum.Font.GothamBlack, Position = UDim2.fromOffset(34, 0), SizeU = UDim2.new(0, 120, 1, 0) })
	label(header, { Text = "Build Saver", Size = 10, Color = C.dim, Font = Enum.Font.GothamMedium, AlignX = Enum.TextXAlignment.Right, Position = UDim2.new(0, 0, 0, 0), SizeU = UDim2.new(1, -12, 1, 0) })
	makeDraggable(header, window)

	-- tabs
	local tabs = make("Frame", { Name = "Tabs", BackgroundColor3 = C.panel, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 28) }, window)
	local function tabButton(iconName, text, x)
		local b = make("TextButton", {
			Text = "", BackgroundTransparency = 1, AutoButtonColor = false, BorderSizePixel = 0,
			Position = UDim2.new(x, 0, 0, 0), Size = UDim2.new(0.5, 0, 1, -2),
		}, tabs)
		local content = addContent(b, iconName, text, { color = C.dim, textSize = 11, iconSize = 13, gap = 6 })
		return b, content
	end
	local tabSave, tabSaveContent = tabButton("disk", "Save Builds", 0)
	local tabLoad, tabLoadContent = tabButton("folder", "Load / Saved Builds", 0.5)
	local underline = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(0.5, 0, 0, 2) }, tabs)
	gradient(underline, C.accent, C.accent2, 0)
	UI.tabSave, UI.tabLoad, UI.underline = tabSave, tabLoad, underline
	UI.tabSaveContent, UI.tabLoadContent = tabSaveContent, tabLoadContent

	-- body
	local body = make("Frame", { Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 1, -84) }, window)
	UI.saveTab = make("Frame", { Name = "SaveTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, body)
	pad(UI.saveTab, 8)
	UI.loadTab = make("Frame", { Name = "LoadTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, body)
	pad(UI.loadTab, 8)

	-- footer: progress bar + status line
	local footer = make("Frame", { Name = "Footer", BackgroundColor3 = C.panel, BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 22) }, window)
	corner(footer, 12)
	make("Frame", { BackgroundColor3 = C.panel, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 12) }, footer)
	local barBack = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 3) }, footer)
	local barFill = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Size = UDim2.new(0, 0, 1, 0) }, barBack)
	gradient(barFill, C.accent, C.accent2, 0)
	local status = label(footer, { Text = "Ready.", Size = 10, Color = C.dim, Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(10, 4), SizeU = UDim2.new(1, -20, 1, -4) })

	setStatus = function(t)
		status.Text = tostring(t or "")
	end
	local barToken = 0
	setProgress = function(f, text)
		barToken = barToken + 1
		local my = barToken
		tween(barFill, { Size = UDim2.new(math.clamp(f or 0, 0, 1), 0, 1, 0) }, TweenInfo.new(0.12))
		if text and text ~= "" then
			setStatus(text)
		end
		if (f or 0) >= 1 then
			task.delay(1.4, function()
				if my == barToken and barFill.Parent then
					tween(barFill, { Size = UDim2.new(0, 0, 1, 0) }, TweenInfo.new(0.2))
				end
			end)
		end
	end

	track(tabSave.Activated:Connect(function()
		UI.setTab("save")
	end))
	track(tabLoad.Activated:Connect(function()
		UI.setTab("load")
	end))
end

-- is the cursor over the menu? (the preset ghost stops following the mouse there)
track(RunService.RenderStepped:Connect(function()
	local f = UI.window
	if not f.Visible then
		overGui = false
		return
	end
	local m = UserInputService:GetMouseLocation()
	local p, s = f.AbsolutePosition, f.AbsoluteSize
	overGui = m.X >= p.X and m.X <= p.X + s.X and m.Y >= p.Y and m.Y <= p.Y + s.Y
end))

track(gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	UI.winScale.Scale = uiScaleFor()
end))

---------------------------------------------------------------------
-- SAVE TAB
---------------------------------------------------------------------
do
	local tab = UI.saveTab
	local LEFT = 132
	local left = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, LEFT, 1, 0) }, tab)
	label(left, { Text = "BUILDERS", Size = 10, Font = Enum.Font.GothamBold, Color = C.dim, Position = UDim2.fromOffset(2, 0), SizeU = UDim2.new(1, -30, 0, 16) })
	local refreshBtn = makeButton(left, { Icon = "refresh", Size = UDim2.fromOffset(24, 16), Position = UDim2.new(1, -24, 0, 0), Color = C.card, Radius = 5, IconSize = 12 })
	local list = makeScroll(left, UDim2.fromOffset(0, 20), UDim2.new(1, 0, 1, -20))
	UI.saveList = list
	UI.saveEmpty = label(left, {
		Text = "Scanning the bricks...", Size = 11, Color = C.dim, AlignX = Enum.TextXAlignment.Center,
		Position = UDim2.fromOffset(8, 60), SizeU = UDim2.new(1, -16, 0, 60), Wrapped = true,
	})

	local right = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, LEFT + 8, 0, 0), Size = UDim2.new(1, -(LEFT + 8), 1, 0) }, tab)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, right)

	-- info card
	local info = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 1 }, right)
	corner(info, 8)
	stroke(info, C.stroke, 1, 0.4)
	UI.siTitle = label(info, { Text = "Nothing selected", Size = 12, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(26, 5), SizeU = UDim2.new(1, -34, 0, 15) })
	UI.siCount = label(info, { Text = "", Size = 11, Color = C.accent, Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(8, 22), SizeU = UDim2.new(1, -16, 0, 13) })
	UI.siSize = label(info, { Text = "", Size = 10, Color = C.dim, Position = UDim2.fromOffset(8, 35), SizeU = UDim2.new(1, -16, 0, 12) })
	UI.siSrc = label(info, { Text = "", Size = 9, Color = C.dim, Position = UDim2.fromOffset(8, 46), SizeU = UDim2.new(1, -16, 0, 11) })
	UI.siInfo = info

	makeToggle(right, "Highlight selected build", true, function(v)
		state.highlight = v
		if v and state.selected and state.windowOpen and state.tab == "save" then
			task.spawn(Hl.show, state.selected)
		else
			Hl.clear()
		end
	end, 2)

	local nameBox = make("TextBox", {
		BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 3,
		Font = Enum.Font.GothamMedium, TextSize = 11, TextColor3 = C.text, PlaceholderText = "Name this save...",
		PlaceholderColor3 = C.dim, Text = "", ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
	}, right)
	corner(nameBox, 7)
	stroke(nameBox, C.stroke, 1, 0.3)
	pad(nameBox, 8, 0, 8, 0)
	UI.nameBox = nameBox
	track(nameBox.FocusLost:Connect(function()
		if nameBox.Text ~= UI.lastAuto then
			UI.autoName = (nameBox.Text == "")
		end
	end))

	local saveBtn, setSaveColors, saveContent = gradButton(right, "disk", "Save build", C.accent, C.accent2, 30, 4)
	UI.saveBtn = saveBtn
	label(right, {
		Text = "Saves position, size, color and material of every brick.", Size = 9, Color = C.dim,
		SizeU = UDim2.new(1, 0, 0, 22), Wrapped = true, Order = 5, AlignY = Enum.TextYAlignment.Top,
	})

	function UI.refreshSaveButton()
		if UI.saving then
			setSaveColors(C.off, C.off)
			saveContent.setIcon(nil)
			saveContent.setText("Saving...")
		elseif not state.selected then
			setSaveColors(C.off, C.off)
			saveContent.setIcon(nil)
			saveContent.setText("Pick a builder first")
		else
			setSaveColors(C.accent, C.accent2)
			saveContent.setIcon("disk")
			saveContent.setText("Save build")
		end
	end

	function UI.updateSaveInfo()
		local g = state.selected
		if UI.siIcon then
			UI.siIcon:Destroy()
			UI.siIcon = nil
		end
		if not g then
			UI.siTitle.Text = "Nothing selected"
			UI.siCount.Text = ""
			UI.siSize.Text = ""
			UI.siSrc.Text = "Pick a builder on the left."
			UI.refreshSaveButton()
			return
		end
		UI.siIcon = Icons.make(g.isAll and "globe" or "person", UI.siInfo, 13, C.accent)
		UI.siIcon.Position = UDim2.fromOffset(8, 6)
		UI.siTitle.Text = g.label
		UI.siCount.Text = fmtInt(#g.parts) .. " bricks"
		if not g.size then
			local mn, mx = boundsOf(g.parts)
			g.size = mx - mn
		end
		local function n(v)
			return math.floor(v + 0.5)
		end
		UI.siSize.Text = string.format("%d x %d x %d studs", n(g.size.X), n(g.size.Y), n(g.size.Z))
		UI.siSrc.Text = g.isAll and "Every player's bricks in workspace.Bricks"
			or ("Found by: " .. ((UI.scan and UI.scan.method) or "?"))
		UI.refreshSaveButton()
	end

	function UI.paintSaveRows()
		for _, r in ipairs(UI.saveRows) do
			local sel = (state.selected == r.g)
			r.bar.Visible = sel
			r.stroke.Transparency = sel and 0.2 or 1
			r.base = sel and C.cardHi or C.card
			tween(r.row, { BackgroundColor3 = r.base })
		end
	end

	function UI.selectGroup(g)
		state.selected = g
		UI.paintSaveRows()
		UI.updateSaveInfo()
		if g and (UI.autoName or nameBox.Text == "") then
			UI.lastAuto = cleanName(g.label)
			nameBox.Text = UI.lastAuto
			UI.autoName = true
		end
		if g and state.windowOpen and state.tab == "save" then
			task.spawn(Hl.show, g)
		else
			Hl.clear()
		end
	end

	local function addRow(g, order)
		local row = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = C.card, BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 34), LayoutOrder = order,
		}, list)
		corner(row, 7)
		local st = stroke(row, C.accent, 1.2, 1)
		local bar = make("Frame", { BackgroundColor3 = C.accent, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0.5, -8), Size = UDim2.fromOffset(3, 16), Visible = false }, row)
		corner(bar, 2)
		local r = { g = g, row = row, bar = bar, stroke = st, base = C.card }
		local av = make("Frame", { BackgroundColor3 = C.cardHi, BorderSizePixel = 0, Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(22, 22) }, row)
		corner(av, 11)
		if g.isAll then
			local ic = Icons.make("globe", av, 14, C.accent)
			ic.Position = UDim2.fromOffset(4, 4)
		else
			local ini = label(av, {
				Text = string.upper(string.sub(g.label, 1, 1)), Size = 11, Font = Enum.Font.GothamBold,
				AlignX = Enum.TextXAlignment.Center, SizeU = UDim2.fromScale(1, 1),
			})
			if g.userId then
				task.spawn(function()
					local ok, img = pcall(function()
						return Players:GetUserThumbnailAsync(g.userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
					end)
					if ok and img and av.Parent then
						local im = make("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = img }, av)
						corner(im, 11)
						ini.Visible = false
					end
				end)
			end
		end
		label(row, { Text = g.label, Size = 11, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(36, 3), SizeU = UDim2.new(1, -40, 0, 14) })
		label(row, {
			Text = fmtInt(#g.parts) .. " bricks" .. ((g.player == player) and "  (you)" or ""),
			Size = 9, Color = C.dim, Position = UDim2.fromOffset(36, 18), SizeU = UDim2.new(1, -40, 0, 12),
		})
		row.MouseEnter:Connect(function()
			tween(row, { BackgroundColor3 = lighten(r.base, 0.08) })
		end)
		row.MouseLeave:Connect(function()
			tween(row, { BackgroundColor3 = r.base })
		end)
		row.Activated:Connect(function()
			UI.selectGroup(g)
		end)
		UI.saveRows[#UI.saveRows + 1] = r
	end

	local function clearRows()
		for _, ch in ipairs(list:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		UI.saveRows = {}
	end

	-- read workspace.Bricks and rebuild the list of builders
	function UI.rescan()
		if UI.scanning then
			return
		end
		UI.scanning = true
		UI.saveEmpty.Text = "Scanning the bricks..."
		UI.saveEmpty.Visible = true
		setStatus("Scanning the bricks...")
		task.spawn(function()
			local ok, res, err = pcall(scanBuilds)
			UI.scanning = false
			if not ok then
				err, res = res, nil
			end
			if not res then
				UI.groups, UI.scan = nil, nil
				clearRows()
				state.selected = nil
				UI.updateSaveInfo()
				UI.saveEmpty.Text = tostring(err or "Couldn't read the bricks.")
				UI.saveEmpty.Visible = true
				setStatus(tostring(err or "Scan failed."))
				return
			end
			UI.scan = res
			UI.scanAt = os.clock()
			local groups = { { key = "all", label = "Entire Server", isAll = true, parts = res.all } }
			for _, g in ipairs(res.groups) do
				groups[#groups + 1] = g
			end
			UI.groups = groups

			local keepKey = state.selected and state.selected.key
			clearRows()
			state.selected = nil
			if #res.all == 0 then
				UI.saveEmpty.Text = "No bricks in the world yet."
				UI.saveEmpty.Visible = true
				UI.updateSaveInfo()
				setStatus("No bricks found.")
				return
			end
			UI.saveEmpty.Visible = false
			for i, g in ipairs(groups) do
				addRow(g, i)
			end
			local pick
			for _, g in ipairs(groups) do
				if keepKey and g.key == keepKey then
					pick = g
				end
			end
			if not pick then
				for _, g in ipairs(groups) do
					if g.player == player then
						pick = g
					end
				end
			end
			UI.selectGroup(pick or groups[1])
			setStatus(string.format("%s bricks found  (%s).", fmtInt(#res.all), res.method))
		end)
	end

	track(refreshBtn.Activated:Connect(function()
		UI.rescan()
	end))

	-- SAVE
	local function doSave()
		if UI.saving then
			return
		end
		local g = state.selected
		if not g or #g.parts == 0 then
			notify("Pick a builder (or the entire server) first.", 3)
			return
		end
		UI.saving = true
		UI.refreshSaveButton()
		task.spawn(function()
			local typed = nameBox.Text
			local base = cleanName((typed ~= "" and typed) or g.label)
			local name = FS.uniqueName(base)
			setProgress(0.02, "Reading " .. fmtInt(#g.parts) .. " bricks...")
			local ok, n, a, b = pcall(Library.save, name, g.parts, g.label, function(f)
				setProgress(f * 0.95, string.format("Saving...  %d%%", math.floor(f * 100)))
			end)
			if ok and n then
				setProgress(1, string.format("Saved '%s' - %s bricks, %.1f KB", n, fmtInt(a), b / 1024))
				notify(string.format("Saved '%s' (%s bricks). Open the Load tab to place it.", n, fmtInt(a)), 5)
				refreshSaves()
				if UI.autoName then
					UI.lastAuto = cleanName(g.label)
					nameBox.Text = UI.lastAuto
				end
			else
				local msg = ok and tostring(a) or tostring(n)
				notify("Couldn't save: " .. msg, 6)
				setStatus("Couldn't save: " .. msg)
			end
			UI.saving = false
			UI.refreshSaveButton()
		end)
	end
	track(saveBtn.Activated:Connect(doSave))
	UI.refreshSaveButton()
end

---------------------------------------------------------------------
-- LOAD TAB
---------------------------------------------------------------------
do
	local tab = UI.loadTab
	local LEFT = 132
	local left = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, LEFT, 1, 0) }, tab)
	label(left, { Text = "SAVED BUILDS", Size = 10, Font = Enum.Font.GothamBold, Color = C.dim, Position = UDim2.fromOffset(2, 0), SizeU = UDim2.new(1, -30, 0, 16) })
	local refreshBtn = makeButton(left, { Icon = "refresh", Size = UDim2.fromOffset(24, 16), Position = UDim2.new(1, -24, 0, 0), Color = C.card, Radius = 5, IconSize = 12 })
	local list = makeScroll(left, UDim2.fromOffset(0, 20), UDim2.new(1, 0, 1, -20))
	UI.loadList = list
	local empty = label(left, {
		Text = "No saves yet.\nSave a build on the first tab and it will show up here.", Size = 10, Color = C.dim,
		AlignX = Enum.TextXAlignment.Center, Position = UDim2.fromOffset(8, 56), SizeU = UDim2.new(1, -16, 0, 70), Wrapped = true,
	})

	local right = make("Frame", { BackgroundTransparency = 1, Position = UDim2.new(0, LEFT + 8, 0, 0), Size = UDim2.new(1, -(LEFT + 8), 1, 0) }, tab)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, right)

	-- info card
	local info = make("Frame", { BackgroundColor3 = C.card, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 1 }, right)
	corner(info, 8)
	stroke(info, C.stroke, 1, 0.4)
	UI.liName = label(info, { Text = "Select a saved build", Size = 12, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(8, 4), SizeU = UDim2.new(1, -16, 0, 14) })
	UI.liCount = label(info, { Text = "", Size = 10, Color = C.accent, Font = Enum.Font.GothamMedium, Position = UDim2.fromOffset(8, 19), SizeU = UDim2.new(1, -16, 0, 12) })
	UI.liPlace = label(info, { Text = "", Size = 10, Color = C.text, Position = UDim2.fromOffset(8, 31), SizeU = UDim2.new(1, -16, 0, 12) })
	UI.liHint = label(info, { Text = "", Size = 9, Color = C.dim, Position = UDim2.fromOffset(8, 42), SizeU = UDim2.new(1, -16, 0, 11) })

	local function hrow(order, height)
		local r = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, height), LayoutOrder = order }, right)
		make("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4),
			SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Center,
		}, r)
		return r
	end

	-- preset + rotate
	local presetRow = hrow(2, 24)
	local presetBtn, setPresetColor, presetContent = makeButton(presetRow, {
		Icon = "eye", Text = "Preset", Size = UDim2.new(1, -56, 1, 0), Color = C.card, Stroke = C.stroke, TextSize = 11, LayoutOrder = 1,
	})
	local rotL = makeButton(presetRow, { Icon = "rotl", Size = UDim2.fromOffset(24, 24), Color = C.card, Stroke = C.stroke, LayoutOrder = 2, IconSize = 14 })
	local rotR = makeButton(presetRow, { Icon = "rotr", Size = UDim2.fromOffset(24, 24), Color = C.card, Stroke = C.stroke, LayoutOrder = 3, IconSize = 14 })

	-- nudge the ghost one brick at a time
	local nudgeRow = hrow(3, 20)
	local NUDGES = {
		{ "X-", -1, 0, 0 }, { "X+", 1, 0, 0 }, { "Z-", 0, 0, -1 }, { "Z+", 0, 0, 1 },
		{ "Y-", 0, -1, 0 }, { "Y+", 0, 1, 0 },
	}
	local nSize = UDim2.new(1 / 7, -(4 * 6) / 7, 1, 0)
	for i, nd in ipairs(NUDGES) do
		local b = makeButton(nudgeRow, { Text = nd[1], Size = nSize, Color = C.card, TextSize = 10, Radius = 5, LayoutOrder = i })
		track(b.Activated:Connect(function()
			state.nudge[1] = state.nudge[1] + nd[2]
			state.nudge[2] = state.nudge[2] + nd[3]
			state.nudge[3] = state.nudge[3] + nd[4]
			Ghost.pose()
			refreshLoadButtons()
		end))
	end
	local resetBtn = makeButton(nudgeRow, { Icon = "target", Size = nSize, Color = C.cardHi, Radius = 5, LayoutOrder = 7, IconSize = 12 })
	track(resetBtn.Activated:Connect(function()
		state.nudge = { 0, 0, 0 }
		state.rayCell = nil
		state.locked = false
		Ghost.pose()
		refreshLoadButtons()
	end))

	-- teleport toggle: only used for bricks that are out of reach
	makeToggle(right, "Teleport to unreachable blocks", true, function(v)
		state.tp = v
	end, 4)

	-- load + delete
	local loadRow = hrow(5, 28)
	local loadBtn, setLoadColors, loadContent = gradButton(loadRow, "play", "Load build", C.accent, C.accent2, 28, 1)
	loadBtn.Size = UDim2.new(1, -62, 1, 0)
	local delBtn, _, delContent = makeButton(loadRow, {
		Icon = "trash", Text = "Delete", Size = UDim2.fromOffset(58, 28), Color = Color3.fromRGB(110, 44, 52),
		TextSize = 10, Radius = 8, LayoutOrder = 2, IconSize = 12,
	})

	UI.loadReady = true

	-- ---------- list ----------
	local function paintRows()
		local sel = state.selectedSave and state.selectedSave.name
		for _, r in ipairs(UI.loadRows) do
			local on = (r.meta.name == sel)
			r.bar.Visible = on
			r.stroke.Transparency = on and 0.2 or 1
			r.base = on and C.cardHi or C.card
			tween(r.row, { BackgroundColor3 = r.base })
		end
	end

	local selectToken = 0
	local function selectSave(meta)
		state.selectedSave = meta
		paintRows()
		selectToken = selectToken + 1
		local my = selectToken
		state.prepared = nil
		Ghost.clear()
		refreshLoadButtons()
		if not meta then
			return
		end
		setStatus("Reading '" .. meta.name .. "'...")
		task.spawn(function()
			local data, err = Library.load(meta.name)
			if my ~= selectToken then
				return
			end
			if not data then
				notify(err or "Couldn't read that save.", 5)
				setStatus(err or "Couldn't read that save.")
				return
			end
			data.name = meta.name
			task.wait()
			local ok, prep = pcall(prepareBuild, data)
			if my ~= selectToken then
				return
			end
			if not ok then
				notify("That save looks damaged.", 5)
				setStatus("That save looks damaged.")
				return
			end
			state.prepared = prep
			state.nudge = { 0, 0, 0 }
			if state.preview then
				Ghost.build(prep)
				startAim()
			end
			Ghost.pose()
			refreshLoadButtons()
			setStatus(string.format("'%s' is ready: %s bricks. Press Preset to see where it will go.", meta.name, fmtInt(#prep.items)))
		end)
	end
	UI.selectSave = selectSave

	local function addRow(meta, order)
		local row = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundColor3 = C.card, BorderSizePixel = 0,
			Size = UDim2.new(1, 0, 0, 36), LayoutOrder = order,
		}, list)
		corner(row, 7)
		local st = stroke(row, C.accent, 1.2, 1)
		local bar = make("Frame", { BackgroundColor3 = C.accent, BorderSizePixel = 0, Position = UDim2.new(0, 0, 0.5, -9), Size = UDim2.fromOffset(3, 18), Visible = false }, row)
		corner(bar, 2)
		local r = { meta = meta, row = row, bar = bar, stroke = st, base = C.card }
		local ic = Icons.make("file", row, 16, C.dim)
		ic.Position = UDim2.fromOffset(8, 10)
		label(row, { Text = meta.name, Size = 11, Font = Enum.Font.GothamBold, Position = UDim2.fromOffset(30, 4), SizeU = UDim2.new(1, -34, 0, 14) })
		local when = ""
		if meta.date then
			local ok, s = pcall(os.date, "%b %d, %H:%M", meta.date)
			when = ok and s or ""
		end
		label(row, {
			Text = fmtInt(meta.count or 0) .. " bricks" .. (when ~= "" and ("  -  " .. when) or ""),
			Size = 9, Color = C.dim, Position = UDim2.fromOffset(30, 19), SizeU = UDim2.new(1, -34, 0, 12),
		})
		row.MouseEnter:Connect(function()
			tween(row, { BackgroundColor3 = lighten(r.base, 0.08) })
		end)
		row.MouseLeave:Connect(function()
			tween(row, { BackgroundColor3 = r.base })
		end)
		row.Activated:Connect(function()
			if state.busy then
				return
			end
			selectSave(meta)
		end)
		UI.loadRows[#UI.loadRows + 1] = r
	end

	refreshSaves = function()
		local ok, saves = pcall(Library.list)
		if not ok then
			saves = {}
		end
		for _, ch in ipairs(list:GetChildren()) do
			if ch:IsA("GuiObject") then
				ch:Destroy()
			end
		end
		UI.loadRows = {}
		UI.saves = saves
		empty.Visible = #saves == 0
		if not hasFS then
			empty.Text = "No saves yet.\n(Your executor has no file functions, so saves are kept in memory until you leave.)"
		end
		local still = nil
		for i, meta in ipairs(saves) do
			addRow(meta, i)
			if state.selectedSave and state.selectedSave.name == meta.name then
				still = meta
			end
		end
		if state.selectedSave and not still then
			selectSave(nil)
		elseif still then
			state.selectedSave = still
			paintRows()
		end
		refreshLoadButtons()
	end

	track(refreshBtn.Activated:Connect(function()
		refreshSaves()
	end))

	-- ---------- buttons ----------
	track(presetBtn.Activated:Connect(function()
		if not state.prepared then
			notify("Pick a saved build first.", 3)
			return
		end
		setPreview(not state.preview)
	end))
	track(rotL.Activated:Connect(function()
		state.yaw = (state.yaw + 3) % 4
		Ghost.pose()
		refreshLoadButtons()
	end))
	track(rotR.Activated:Connect(function()
		state.yaw = (state.yaw + 1) % 4
		Ghost.pose()
		refreshLoadButtons()
	end))
	track(loadBtn.Activated:Connect(function()
		if state.busy then
			stopLoad()
			setStatus("Stopping...")
		elseif state.prepared then
			startLoad()
		else
			notify("Pick a saved build first.", 3)
		end
	end))

	local confirmUntil = 0
	track(delBtn.Activated:Connect(function()
		local meta = state.selectedSave
		if not meta or state.busy then
			return
		end
		if os.clock() > confirmUntil then
			confirmUntil = os.clock() + 3
			delContent.setText("Sure?")
			task.delay(3.1, function()
				if os.clock() >= confirmUntil and delBtn.Parent then
					delContent.setText("Delete")
				end
			end)
			return
		end
		confirmUntil = 0
		delContent.setText("Delete")
		pcall(Library.delete, meta.name)
		state.selectedSave, state.prepared = nil, nil
		Ghost.clear()
		setPreview(false)
		refreshSaves()
		notify("Deleted '" .. meta.name .. "'.", 3)
	end))

	-- ---------- live labels / button states ----------
	refreshLoadButtons = function()
		local meta = state.selectedSave
		local prep = state.prepared
		if meta then
			UI.liName.Text = meta.name
			local sz = ""
			if meta.size then
				sz = string.format("  -  %d x %d x %d studs", math.floor(meta.size[1] + 0.5), math.floor(meta.size[2] + 0.5), math.floor(meta.size[3] + 0.5))
			end
			UI.liCount.Text = fmtInt(meta.count or 0) .. " bricks" .. sz
			if prep then
				local ox, oy, oz = getOrigin()
				if ox then
					UI.liPlace.Text = string.format("Place at  X %d  Y %d  Z %d  -  turn %d deg", ox * G, oy * G, oz * G, state.yaw * 90)
				else
					UI.liPlace.Text = ""
				end
				if state.preview then
					UI.liHint.Text = UserInputService.MouseEnabled
						and (state.locked and "Locked. Click the map to move it again." or "Move the mouse to aim, click to lock.  R / T turn")
						or "Tap or drag on the map to place it."
				else
					UI.liHint.Text = "Press Preset to see a ghost of it."
				end
			else
				UI.liPlace.Text = "Reading file..."
				UI.liHint.Text = ""
			end
		else
			UI.liName.Text = "Select a saved build"
			UI.liCount.Text = ""
			UI.liPlace.Text = ""
			UI.liHint.Text = ""
		end

		if state.preview then
			presetContent.setText("Preset on")
			setPresetColor(C.accent)
		else
			presetContent.setText("Preset")
			setPresetColor(C.card)
		end

		if state.busy then
			setLoadColors(C.bad, Color3.fromRGB(190, 60, 90))
			loadContent.setIcon("stop")
			loadContent.setText("Stop")
		elseif not prep then
			setLoadColors(C.off, C.off)
			loadContent.setIcon(nil)
			loadContent.setText(meta and "Reading..." or "Pick a build")
		else
			setLoadColors(C.accent, C.accent2)
			loadContent.setIcon("play")
			loadContent.setText("Load build")
		end
		delBtn.BackgroundTransparency = (meta and not state.busy) and 0 or 0.6
	end
	refreshLoadButtons()
end

---------------------------------------------------------------------
-- OPEN / CLOSE / TABS  (the menu follows the tool: equip = open, unequip = closed)
---------------------------------------------------------------------
function UI.setTab(name)
	state.tab = name
	UI.saveTab.Visible = (name == "save")
	UI.loadTab.Visible = (name == "load")
	tween(UI.underline, { Position = UDim2.new(name == "save" and 0 or 0.5, 0, 1, -2) }, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	UI.tabSaveContent.setColor(name == "save" and C.text or C.dim)
	UI.tabLoadContent.setColor(name == "load" and C.text or C.dim)
	if name == "save" then
		if not UI.groups or (os.clock() - (UI.scanAt or 0)) > 20 then
			UI.rescan()
		elseif state.selected and state.windowOpen then
			task.spawn(Hl.show, state.selected)
		end
		UI.updateSaveInfo()
	else
		Hl.clear()
		refreshSaves()
	end
	Ghost.pose()
end

function UI.openWindow()
	local window = UI.window
	local s = uiScaleFor()
	if not UI.placed then
		UI.placed = true
		local vp = viewport()
		window.Position = UDim2.fromScale(math.clamp((vp.X - 10 - UI.W * s / 2) / vp.X, 0.3, 0.97), 0.5)
	end
	if not window.Visible then
		UI.winScale.Scale = s * 0.9
		window.Visible = true
		tween(UI.winScale, { Scale = s }, TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out))
	end
	state.windowOpen = true
	UI.setTab(state.tab)
	if not hasFS and not UI.warnedFS then
		UI.warnedFS = true
		notify("Your executor has no file functions, so saves are kept in memory until you leave the game.", 7)
	end
end

function UI.closeWindow()
	UI.window.Visible = false
	state.windowOpen = false
	Hl.clear()
	Ghost.pose()
end

---------------------------------------------------------------------
-- THE "REMOTE CELLAR" TOOL  (a phone with a radio on top)
---------------------------------------------------------------------
local function buildTool()
	local tool = make("Tool", {
		Name = "Remote Cellar",
		RequiresHandle = true,
		CanBeDropped = false,
		ToolTip = "Build Saver",
		GripPos = Vector3.new(0, -0.3, 0),
	})
	local handle = make("Part", {
		Name = "Handle",
		Size = Vector3.new(0.9, 1.7, 0.16),
		Color = Color3.fromRGB(26, 29, 38),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false, CanQuery = false, CanTouch = false, Massless = true,
		TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
	}, tool)

	-- adds a part welded to the handle at offset `cf`
	local function add(props, cf)
		local p = make("Part", {
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false, CanQuery = false, CanTouch = false, Massless = true,
			TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth,
		})
		for k, v in pairs(props) do
			p[k] = v
		end
		make("Weld", { Part0 = handle, Part1 = p, C0 = cf }, p)
		p.Parent = tool
		return p
	end
	local function cylinderZ(len, diam, pos, color, mat)
		-- a Cylinder's axis is X: turn it so it points out of the phone's front (+Z)
		return add({
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, diam, diam),
			Color = color, Material = mat or Enum.Material.SmoothPlastic,
		}, CFrame.new(pos) * CFrame.Angles(0, math.pi / 2, 0))
	end

	-- the screen with an audio-visualizer
	add({ Size = Vector3.new(0.74, 0.62, 0.03), Color = Color3.fromRGB(70, 200, 255), Material = Enum.Material.Neon }, CFrame.new(0, 0.42, 0.085))
	local bars = { 0.12, 0.3, 0.2, 0.42, 0.26, 0.16, 0.32 }
	for i, h in ipairs(bars) do
		add({ Size = Vector3.new(0.05, h, 0.012), Color = Color3.fromRGB(10, 40, 70) }, CFrame.new(-0.27 + (i - 1) * 0.09, 0.42, 0.106))
	end
	-- 3x3 keypad
	for row = 0, 2 do
		for col = 0, 2 do
			cylinderZ(0.03, 0.15, Vector3.new(-0.23 + col * 0.23, -0.05 - row * 0.23, 0.095), Color3.fromRGB(205, 210, 224))
		end
	end

	-- the radio on top
	local radioY = 0.85 + 0.32
	add({ Size = Vector3.new(1.12, 0.64, 0.36), Color = Color3.fromRGB(222, 172, 78) }, CFrame.new(0, radioY, 0))
	for i = 0, 4 do
		add({ Size = Vector3.new(0.52, 0.035, 0.02), Color = Color3.fromRGB(92, 60, 30) }, CFrame.new(-0.2, radioY + 0.2 - i * 0.1, 0.19))
	end
	for _, dy in ipairs({ 0.17, -0.13 }) do
		cylinderZ(0.05, 0.2, Vector3.new(0.33, radioY + dy, 0.205), Color3.fromRGB(245, 240, 225))
		add({ Size = Vector3.new(0.02, 0.09, 0.02), Color = Color3.fromRGB(40, 30, 24) }, CFrame.new(0.33, radioY + dy + 0.045, 0.232))
	end
	-- LED
	add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.07, 0.07, 0.07), Color = Color3.fromRGB(80, 255, 140), Material = Enum.Material.Neon }, CFrame.new(-0.43, radioY + 0.24, 0.19))

	-- tilted antenna with a red tip
	local tilt = 0.28
	local base = Vector3.new(0.42, radioY + 0.32, 0)
	local dir = Vector3.new(math.sin(tilt), math.cos(tilt), 0)
	add({
		Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.1, 0.04, 0.04),
		Color = Color3.fromRGB(190, 196, 208), Material = Enum.Material.Metal,
	}, CFrame.new(base + dir * 0.55) * CFrame.Angles(0, 0, math.pi / 2 - tilt))
	add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.1, 0.1, 0.1), Color = Color3.fromRGB(255, 60, 60), Material = Enum.Material.Neon }, CFrame.new(base + dir * 1.12))

	return tool
end

do
	local tool = nil
	local given = false -- once you have asked for it, it comes back after you respawn

	local function haveTool()
		local bp = player:FindFirstChildOfClass("Backpack")
		return (bp and bp:FindFirstChild("Remote Cellar")) or (player.Character and player.Character:FindFirstChild("Remote Cellar"))
	end

	function UI.giveTool(silent)
		given = true
		if haveTool() then
			if not silent then
				notify("You already have the Remote Cellar. Equip it to open Build Saver.", 4)
			end
			return
		end
		local bp = player:FindFirstChildOfClass("Backpack") or player:WaitForChild("Backpack", 3)
		if not bp then
			notify("Couldn't find your Backpack.", 4)
			return
		end
		tool = buildTool()
		tool.Equipped:Connect(function()
			UI.openWindow()
		end)
		tool.Unequipped:Connect(function()
			-- the game's own tools get equipped while loading; keep the menu up until that's done
			if not state.busy then
				UI.closeWindow()
			end
		end)
		tool.Parent = bp
		extras[#extras + 1] = tool
		if not silent then
			notify("Remote Cellar added to your inventory. Equip it to open Build Saver.", 5)
		end
	end

	track(player.CharacterAdded:Connect(function()
		if given then
			task.wait(1)
			UI.giveTool(true)
		end
	end))
end

---------------------------------------------------------------------
-- CHAT COMMAND:  /autobuild  (gives you the tool)
---------------------------------------------------------------------
do
	local lastTime = 0
	local function runCommand()
		-- chat can deliver the same message twice (old chat + new chat): only act once
		local now = os.clock()
		if now - lastTime < 0.6 then
			return
		end
		lastTime = now
		UI.giveTool()
	end

	local function isCommand(text)
		if type(text) ~= "string" then
			return false
		end
		local t = text:lower():gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
		return t == "/autobuild" or t == "-remote cellar" or t == "-remotecellar"
	end

	track(player.Chatted:Connect(function(msg)
		if isCommand(msg) then
			runCommand()
		end
	end))
	pcall(function()
		track(TextChatService.MessageReceived:Connect(function(msg)
			local src = msg.TextSource
			if src and src.UserId == player.UserId and isCommand(msg.Text) then
				runCommand()
			end
		end))
	end)
	-- the new chat needs real slash commands registered
	pcall(function()
		if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then
			return
		end
		local cmd = Instance.new("TextChatCommand")
		cmd.Name = "SofiBuildSaver_autobuild"
		cmd.PrimaryAlias = "/autobuild"
		cmd.Parent = TextChatService
		extras[#extras + 1] = cmd
		track(cmd.Triggered:Connect(runCommand))
	end)
end

---------------------------------------------------------------------
-- CLEANUP + START
---------------------------------------------------------------------
local destroyed = false
env.SofiBuildSaver = {
	Destroy = function()
		if destroyed then
			return
		end
		destroyed = true
		if currentJob then
			currentJob.cancelled = true
		end
		pcall(mover.abort)
		stopAim()
		for _, c in ipairs(connections) do
			pcall(function()
				c:Disconnect()
			end)
		end
		pcall(Hl.clear)
		pcall(Ghost.clear)
		for _, inst in ipairs(extras) do
			pcall(function()
				inst:Destroy()
			end)
		end
		pcall(function()
			ghostFolder:Destroy()
			hlFolder:Destroy()
		end)
	end,
}

