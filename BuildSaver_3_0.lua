local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TweenService = game:GetService("TweenService")
local TextChatService = game:GetService("TextChatService")
local HttpService = game:GetService("HttpService")
local CoreGui = game:GetService("CoreGui")

local player = Players.LocalPlayer
local mouse = player:GetMouse()

local env = (getgenv and getgenv()) or _G
if env.SofiBuildSaver and env.SofiBuildSaver.Destroy then
	pcall(env.SofiBuildSaver.Destroy)
end

local CONFIG = {
	FOLDER = "BuildSaver",
	GRID = 4,
	SCAN_YIELD = 400,

	MODE_NORMAL = "normal",
	MODE_DETAILED = "detailed",
	SMART_MODE = true,
	BUILD_WAIT = 1.0,
	BUILD_TRIES = 4,
	BUILD_DELAY = 0,
	FAIL_ABORT = 10,
	PAINT_MODE = "both \u{1F91D}",
	PAINT_WAIT = 0.6,
	PAINT_TRIES = 3,

	COLLIDE_MODE = "material",
	COLLIDE_WORD = "collide",
	COLLIDE_WAIT = 1.5,
	CHECK_PASSES = 2,

	RESIZE_DELAY = 0.04,
	RESIZE_TOL = 0.01,
	RESIZE_MAX = 400,
	RESIZE_BURST = 8,
	RESIZE_PASSES = 2,

	UNSUPPORTED_PASSES = 4,

	COPY_NEIGHBOR = true,
	COPY_TRIES = 3,
	PATTERN_RUN = 3,

	DELETE_TOOL = "Delete",
	DELETE_BURST = 5, -- delete calls sent at once
	DELETE_DELAY = 0.05, -- pause between bursts (raise it if the game lags)

	RANGE_SAFE = 20,
	RETRY_SAFE = 8,
	HOVER = 6,
	MOVE_SPEED = 150,
	SLOW_SPEED = 40,
	TP_DISTANCE = 300,
	TP_SETTLE = 0.15,
	LOOKAHEAD = 6,
	RETURN_AFTER = true,

	AIM_DISTANCE = 3000,
	GHOST_MAX_PARTS = 1500,
	HIGHLIGHT_MAX_PARTS = 2500,
	AUTO_DETECT = true,

	CHAT_MESSAGE = "Akira Inc. Auto Building Script!",

	INTRO_CREDIT = "Created By: Sofiakira",
	INTRO_LOGO = "91573019090673",
	INTRO_SECOND = "130156127082640",
	INTRO_FRAMES = { "99624962473339", "112640496743714", "91884788557414", "76322789652613", "105053980616067" },
	INTRO_FRAME_TIME = 0.12,
	INTRO_LOOPS = 3,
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

local Icons = {}

function Icons.make(name, parent, s, color)
	color = color or C.text
	local t = math.max(1, math.floor(s / 10 + 0.5))
	local box = make("Frame", { Name = "Icon", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromOffset(s, s) }, parent)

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
	elseif name == "gear" then
		for i = 0, 7 do
			local a = i * math.pi / 4
			shape(0.42 + 0.37 * math.cos(a), 0.42 + 0.37 * math.sin(a), 0.16, 0.16, { fill = true, rot = i * 45 })
		end
		shape(0.26, 0.26, 0.48, 0.48, { circle = true, th = t + 1 })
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

local state = {
	tab = "save",
	selected = nil,
	highlight = true,
	selectedSave = nil,
	prepared = nil,
	preview = false,
	yaw = 0,
	nudge = { 0, 0, 0 },
	rayCell = nil,
	tp = true,
	busy = false,
	windowOpen = false,
}

local notify = function() end
local setStatus = function() end
local setProgress = function() end
local refreshLoadButtons = function() end
local refreshSaves = function() end
local overGui = false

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
				pcall(writefile, p, "")
			end
		end
	else
		memStore[name .. ext] = nil
	end
end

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

local Settings = { autoMessage = true }
do
	local text = FS.read("settings", ".cfg")
	if text then
		local ok, data = pcall(function()
			return HttpService:JSONDecode(text)
		end)
		if ok and type(data) == "table" and data.autoMessage == false then
			Settings.autoMessage = false
		end
	end
end

local function saveSettings()
	pcall(function()
		FS.write("settings", ".cfg", HttpService:JSONEncode(Settings))
	end)
end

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
	return math.abs(a.R - b.R) < 0.004 and math.abs(a.G - b.G) < 0.004 and math.abs(a.B - b.B) < 0.004
end

local MATERIAL_WORDS = {
	SmoothPlastic = { "smooth" }, Plastic = { "plastic" }, Slate = { "tiles", "slate" },
	Brick = { "bricks", "brick" }, WoodPlanks = { "planks" }, Ice = { "ice" }, Grass = { "grass" },
	Sand = { "sand" }, Snow = { "snow" }, Glass = { "glass" }, Wood = { "wood" },
	Cobblestone = { "stone", "cobblestone" }, Rock = { "stone", "rock" }, Pebble = { "pebble" },
	Marble = { "marble" }, Granite = { "granite" }, Metal = { "metal" }, DiamondPlate = { "steel", "diamondplate" },
	CorrodedMetal = { "rust", "corrodedmetal" }, Asphalt = { "asphalt" }, Concrete = { "concrete" },
	Pavement = { "pavement" }, Fabric = { "fabric" }, Foil = { "foil" }, Neon = { "neon" },
}
local matLearned = {}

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

local PART_PROPS = {
	"Anchored", "CanTouch", "CanQuery", "CastShadow", "Massless", "Locked", "MaterialVariant",
	"TopSurface", "BottomSurface", "LeftSurface", "RightSurface", "FrontSurface", "BackSurface",
}

local LIGHT = { "Brightness", "Color", "Range", "Shadows", "Enabled", "Angle", "Face" }
local CHILD_PROPS = {
	PointLight = LIGHT, SpotLight = LIGHT, SurfaceLight = LIGHT,
	Fire = { "Color", "SecondaryColor", "Size", "Heat", "Enabled" },
	Smoke = { "Color", "Size", "Opacity", "RiseVelocity", "Enabled" },
	Sparkles = { "SparkleColor", "Enabled" },
	ParticleEmitter = { "Texture", "Rate", "Enabled" },
	SurfaceGui = { "Face", "Enabled" },
	BillboardGui = { "Size", "Enabled" },
	TextLabel = { "Text", "TextColor3", "BackgroundColor3", "BackgroundTransparency", "Font", "TextSize", "TextScaled" },
	ImageLabel = { "Image", "ImageColor3" },
	Sound = { "SoundId", "Volume", "Looped", "Playing" },
}
local defaultPart = nil

local function encodeValue(v)
	local t = typeof(v)
	if t == "number" then
		if v ~= v or v == math.huge or v == -math.huge then
			return tostring(v)
		end
		return v
	elseif t == "string" or t == "boolean" then
		return v
	elseif t == "Color3" then
		return { "Color3", v.R, v.G, v.B }
	elseif t == "Vector3" then
		return { "Vector3", v.X, v.Y, v.Z }
	elseif t == "Vector2" then
		return { "Vector2", v.X, v.Y }
	end
	return { t, tostring(v) }
end

local function readProp(inst, name)
	local ok, v = pcall(function()
		return inst[name]
	end)
	if ok then
		return v
	end
	return nil
end

local function serializePart(p)
	local x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.CFrame:GetComponents()
	local col = p.Color
	local d = {
		c = p.ClassName,
		s = { p.Size.X, p.Size.Y, p.Size.Z },
		p = { x, y, z },
		col = packColor(col),
		c3 = { col.R, col.G, col.B },
		m = p.Material.Name,
		cc = p.CanCollide,
	}
	local function off(v)
		return math.abs(v) > 0.00001
	end
	if off(r00 - 1) or off(r11 - 1) or off(r22 - 1) or off(r01) or off(r02) or off(r10) or off(r12) or off(r20) or off(r21) then
		d.r = { r00, r01, r02, r10, r11, r12, r20, r21, r22 }
	end
	if p.Transparency ~= 0 then
		d.t = p.Transparency
	end
	if p.Reflectance ~= 0 then
		d.rf = p.Reflectance
	end
	if p:IsA("Part") and p.Shape ~= Enum.PartType.Block then
		d.sh = p.Shape.Name
	end
	if p.Name ~= "Brick" then
		d.n = p.Name
	end

	defaultPart = defaultPart or Instance.new("Part")
	for _, name in ipairs(PART_PROPS) do
		local v = readProp(p, name)
		if v ~= nil and v ~= readProp(defaultPart, name) then
			d.pp = d.pp or {}
			d.pp[name] = encodeValue(v)
		end
	end
	local okA, attrs = pcall(function()
		return p:GetAttributes()
	end)
	if okA and attrs then
		for name, v in pairs(attrs) do
			d.at = d.at or {}
			d.at[name] = encodeValue(v)
		end
	end
	local okT, tags = pcall(function()
		return p:GetTags()
	end)
	if okT and tags and #tags > 0 then
		d.tg = tags
	end

	for _, ch in ipairs(p:GetDescendants()) do
		local direct = ch.Parent == p
		if direct and ch:IsA("SpecialMesh") then
			d.ex = d.ex or {}
			d.ex[#d.ex + 1] = {
				k = "Mesh", mt = ch.MeshType.Name, id = ch.MeshId, tx = ch.TextureId,
				sc = { ch.Scale.X, ch.Scale.Y, ch.Scale.Z },
				off = { ch.Offset.X, ch.Offset.Y, ch.Offset.Z },
			}
		elseif direct and ch:IsA("Decal") then
			local e = { k = ch.ClassName, id = ch.Texture, f = ch.Face.Name, t = ch.Transparency, col = packColor(ch.Color3) }
			if ch:IsA("Texture") then
				e.su, e.sv = ch.StudsPerTileU, ch.StudsPerTileV
			end
			d.ex = d.ex or {}
			d.ex[#d.ex + 1] = e
		elseif not ch:IsA("BasePart") then
			local e = { k = ch.ClassName, n = ch.Name }
			if not direct then
				e.up = ch.Parent.Name
			end
			if ch:IsA("ValueBase") then
				e.v = encodeValue(ch.Value)
			end
			for _, name in ipairs(CHILD_PROPS[ch.ClassName] or {}) do
				local v = readProp(ch, name)
				if v ~= nil then
					e[name] = encodeValue(v)
				end
			end
			d.x = d.x or {}
			d.x[#d.x + 1] = e
		end
	end
	return d
end

local function hasExtra(b)
	if b.t or b.rf or b.sh or b.ex or b.c == "WedgePart" or b.c == "CornerWedgePart" or b.c == "TrussPart" then
		return true
	end
	for _, e in ipairs(b.x or {}) do
		if CHILD_PROPS[e.k] then
			return true
		end
	end
	for _, v in ipairs(b.r or {}) do
		local a = math.abs(v)
		if a > 0.001 and math.abs(a - 1) > 0.001 then
			return true
		end
	end
	return false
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
		v = 2, name = name, src = src, date = os.time(), place = game.PlaceId,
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
	local rok, back = pcall(function()
		return HttpService:JSONDecode(FS.read(name, ".json"))
	end)
	if not (rok and type(back) == "table" and type(back.bricks) == "table" and #back.bricks == #bricks) then
		return nil, "The file didn't read back completely. Please save again."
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
		local color = b.c3 and Color3.new(b.c3[1], b.c3[2], b.c3[3]) or unpackColor(b.col or 0)
		local matName = b.m
		cells[i] = {
			tpos = origin:PointToWorldSpace(rel),
			tsize = Vector3.new(sx, sy, sz),
			color = color,
			snapped = snapColor(color),
			matName = matName,
			matEnum = matName and matEnum(matName) or nil,
			matTry = 1,
			collide = b.cc,
			extra = hasExtra(b),
		}
		if i % 2000 == 0 then
			task.wait()
		end
	end
	return cells
end

local ghostFolder = make("Folder", { Name = "SofiBuildSaverGhost" }, workspace)
local hlFolder = make("Folder", { Name = "SofiBuildSaverSelect" }, workspace)

local function key(x, y, z)
	return (x + 0) .. "," .. (y + 0) .. "," .. (z + 0)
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

local currentJob = nil
local mover = { holding = false, pos = nil, target = nil, origin = nil, root = nil, conn = nil, noclip = nil, saved = nil, speed = CONFIG.MOVE_SPEED, catchUp = false }

local function releaseHold()
	if mover.conn then
		mover.conn:Disconnect()
		mover.conn = nil
	end
	if mover.noclip then
		mover.noclip:Disconnect()
		mover.noclip = nil
	end
	for p, v in pairs(mover.saved or {}) do
		if p.Parent then
			p.CanCollide = v
		end
	end
	mover.pos, mover.target, mover.root, mover.saved, mover.holding = nil, nil, nil, nil, false
end

local function holdStart(root, ch)
	mover.root = root
	mover.origin = root.CFrame
	mover.pos = root.Position
	mover.target = root.Position
	mover.saved = {}
	for _, p in ipairs(ch:GetDescendants()) do
		if p:IsA("BasePart") then
			mover.saved[p] = p.CanCollide
		end
	end

	mover.noclip = RunService.Stepped:Connect(function()
		for p in pairs(mover.saved or {}) do
			p.CanCollide = false
		end
	end)
	mover.conn = RunService.Heartbeat:Connect(function(dt)
		if getRoot() ~= mover.root then
			releaseHold()
			return
		end
		local delta = mover.target - mover.pos
		local step = (mover.catchUp and CONFIG.MOVE_SPEED or mover.speed) * dt
		if delta.Magnitude <= step then
			mover.pos = mover.target
		else
			mover.pos = mover.pos + delta.Unit * step
		end
		local rot = mover.origin - mover.origin.Position
		mover.root.CFrame = CFrame.new(mover.pos) * rot
		mover.root.AssemblyLinearVelocity = Vector3.zero
		mover.root.AssemblyAngularVelocity = Vector3.zero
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
	mover.target = pos
	if (pos - mover.pos).Magnitude > CONFIG.TP_DISTANCE then
		mover.pos = pos
		root.CFrame = CFrame.new(pos) * (mover.origin - mover.origin.Position)
		task.wait(CONFIG.TP_SETTLE)
	end
	return true
end

local function glideUntil(done)
	while mover.holding and (mover.target - mover.pos).Magnitude > 0.1 and not done() do
		RunService.Heartbeat:Wait()
	end
end

function mover.finish(goBack)
	if not mover.holding then
		return
	end
	mover.speed = CONFIG.MOVE_SPEED
	if goBack and mover.moveTo(mover.origin.Position) then
		glideUntil(function()
			return false
		end)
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

local function distTo(pos)
	local root = getRoot()
	return root and (root.Position - pos).Magnitude
end

local function ensureRange(pos, standAt, safe)
	safe = safe or reachNow()
	local root = getRoot()
	if not root or (currentJob and currentJob.cancelled) then
		return
	end
	if not state.tp then
		releaseHold()
		return
	end
	if not mover.holding and (root.Position - pos).Magnitude <= safe then
		return
	end

	local stand = standAt or (currentJob and currentJob.standAt) or pos
	local lead = stand - pos
	if lead.Magnitude > safe * 0.4 then
		stand = pos + lead.Unit * (safe * 0.4)
	end
	local hover = math.min(CONFIG.HOVER, math.max(2, safe * 0.5))
	if not mover.moveTo(stand + Vector3.new(0, hover, 0)) then
		return
	end

	mover.catchUp = true
	glideUntil(function()
		return (mover.pos - pos).Magnitude <= safe * 0.7
	end)
	mover.catchUp = false
end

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

	local fx = ((prep.minCx + prep.maxCx + 1) / 2 - (prep.bx + 0.5)) * G
	local fz = ((prep.minCz + prep.maxCz + 1) / 2 - (prep.bz + 0.5)) * G
	Ghost.foot = overlayPart(Vector3.new(prep.cellsX * G + 0.8, 0.3, prep.cellsZ * G + 0.8), CFrame.new(), C.ghost, 0.4)
	Ghost.foot.Parent = model
	Ghost.footRel = CFrame.new(fx, 0.25, fz)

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

		if UserInputService.MouseEnabled and not overGui and not state.locked then
			aimFromRay(mouse.UnitRay)
		end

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

local Tools = {}

function Tools.refresh(job, name)
	job.reequips[name] = (job.reequips[name] or 0) + 1
	unequipAll()
	task.wait(0.05)
	if not equipTool(name) then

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

local AXES = { "X", "Y", "Z" }
local DIRS = {
	{ Vector3.new(0, -1, 0), "Y", -1 },
	{ Vector3.new(-1, 0, 0), "X", -1 },
	{ Vector3.new(1, 0, 0), "X", 1 },
	{ Vector3.new(0, 0, -1), "Z", -1 },
	{ Vector3.new(0, 0, 1), "Z", 1 },
	{ Vector3.new(0, 1, 0), "Y", 1 },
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
						clean = false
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
			samples[#samples + 1] = { off[tg[3]], off[tg[4]] }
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

local function cubeFits(it, cand)
	local ax = string.sub(cand.dir, 1, 1)
	local sign = tonumber(string.sub(cand.dir, 2))
	local tp, half = it.tpos, it.tsize / 2
	for _, a in ipairs(AXES) do
		local lo, hi
		if a == ax then
			local plane = tp[a] + sign * half[a]
			if sign < 0 then
				lo, hi = plane, plane + G
			else
				lo, hi = plane - G, plane
			end
		else
			lo = math.floor(cand.hit[a] / G) * G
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

	if job.failMode[want] >= 3 and job.okMode[want] == 0 and job.okMode[other] > 0 then
		return other, want
	end
	return want, other
end

local function modeWord(mode)
	return mode == "detailed" and CONFIG.MODE_DETAILED or CONFIG.MODE_NORMAL
end

local claimed = {}

local function claim(it, b)
	it.brick = b
	claimed[b] = it
end

local function freeFor(it, p)
	return claimed[p] == nil or claimed[p] == it
end

local function myFolder()
	local root = bricksRoot()
	return root and root:FindFirstChild(player.Name)
end

local function liveBrick(it)
	local b = it.brick
	if b and b.Parent then
		return b
	end
	local mine = myFolder()
	local function find(pos)
		if not pos then
			return nil
		end
		local best, bestD
		for _, p in ipairs(partsAround(pos, Vector3.new(0.5, 0.5, 0.5))) do
			if freeFor(it, p) and (not mine or p:IsDescendantOf(mine)) then
				local d = (p.Position - pos).Magnitude + (p.Size - (it.lastSize or it.tsize)).Magnitude
				if not bestD or d < bestD then
					best, bestD = p, d
				end
			end
		end
		return best
	end
	local nb = find(it.lastPos) or find(it.tpos)
	if nb then
		claim(it, nb)
	end
	return nb
end

local serverSnaps = false

local function brickPainted(it, b, loose)
	if not b:IsA("BasePart") then
		return it.paintFired
	end
	local colorOk = colorClose(b.Color, it.color) or ((loose or serverSnaps) and colorClose(b.Color, it.snapped))
	local matOk = (not it.matEnum) or b.Material == it.matEnum
	return colorOk and matOk
end

local function collideOk(it, b)
	return it.collide == nil or not b:IsA("BasePart") or b.CanCollide == it.collide
end

local function findExisting(it)
	local ts = it.tsize
	local core = Vector3.new(math.clamp(ts.X * 0.5, 0.2, 6), math.clamp(ts.Y * 0.5, 0.2, 6), math.clamp(ts.Z * 0.5, 0.2, 6))
	local found = {}
	for _, p in ipairs(partsAround(it.tpos, core)) do
		if freeFor(it, p) then
			found[#found + 1] = p
		end
	end
	if #found == 0 then
		return nil
	end
	for _, p in ipairs(found) do
		if (p.Position - it.tpos).Magnitude < 0.1 and (p.Size - ts).Magnitude < 0.2 then
			return "done", p
		end
	end
	local root = bricksRoot()
	local mine = root and root:FindFirstChild(player.Name)
	for _, p in ipairs(found) do
		if mine and p:IsDescendantOf(mine) and insideBox(p.Position, it.tpos, ts, 0.5) then
			return "stub", p
		end
	end
	return "blocked"
end

local function isTwin(it, p)
	local root = bricksRoot()
	return root ~= nil and p:IsA("BasePart") and p:IsDescendantOf(root) and brickPainted(it, p) and collideOk(it, p)
end

local function preferTwin(it, cands)
	local fits = cubeFits(it, cands[1])
	local function score(c)
		if not isTwin(it, c.inst) or cubeFits(it, c) ~= fits then
			return 0
		end
		return (c.inst.Size - it.tsize).Magnitude < 0.1 and 2 or 1
	end
	local best = 1
	for i = 2, #cands do
		if score(cands[i]) > score(cands[best]) then
			best = i
		end
	end
	table.insert(cands, 1, table.remove(cands, best))
end

local REGION = Vector3.new(14, 14, 14)

local function newBrickNear(job, center, before, seconds)
	local t0 = os.clock()
	repeat
		local best, bestD
		local mine = myFolder()
		for _, p in ipairs(partsAround(center, REGION)) do
			if not before[p] and p.Parent and not claimed[p] and (not mine or p:IsDescendantOf(mine)) then
				local d = (p.Position - center).Magnitude
				if not bestD or d < bestD then
					best, bestD = p, d
				end
			end
		end
		if best then
			return best
		end
		task.wait(0.03)
	until job.cancelled or os.clock() - t0 >= seconds
	return nil
end

local function reachNote(job, ok, dist)
	if not dist then
		return
	end
	if ok then
		job.okDist = math.max(job.okDist, dist)
	elseif dist > job.okDist + 2 then
		job.reach = math.max(6, math.min(job.reach, dist - 2))
	end
end

-- Kept in one table: Luau allows only 200 local variables at the top level.
local Smart = {}

function Smart.sameSpot(a, b)
	return (a - b).Magnitude < 0.05
end

-- True when n is the same size as it and sits directly against one of its faces.
-- Returns the axis and direction that lead from n to it.
function Smart.flushSide(it, n)
	if not Smart.sameSpot(it.tsize, n.tsize) then
		return nil
	end
	local d = it.tpos - n.tpos
	local axis, sign
	for _, a in ipairs(AXES) do
		if math.abs(d[a]) > 0.05 then
			if axis or math.abs(math.abs(d[a]) - it.tsize[a]) > 0.05 then
				return nil
			end
			axis, sign = a, (d[a] > 0) and 1 or -1
		end
	end
	return axis, sign
end

function Smart.exactBrick(it, b)
	return b:IsA("BasePart") and Smart.sameSpot(b.Size, it.tsize) and Smart.sameSpot(b.Position, it.tpos)
end

-- My blocks of the same size that already sit directly against this spot.
-- Looks at the world, so paint and build order don't matter. Matching paint goes first.
function Smart.findSources(it)
	local list = {}
	local mine = myFolder()
	if not mine then
		return list
	end
	for _, d in ipairs(DIRS) do
		local dir, axis = d[1], d[2]
		local spot = it.tpos + dir * it.tsize[axis]
		for _, p in ipairs(partsAround(spot, Vector3.new(0.2, 0.2, 0.2))) do
			if p:IsDescendantOf(mine) and Smart.sameSpot(p.Size, it.tsize) and Smart.sameSpot(p.Position, spot) then
				local score = (brickPainted(it, p) and 2 or 0) + (collideOk(it, p) and 1 or 0)
				list[#list + 1] = { brick = p, toward = -dir, score = score }
				break
			end
		end
	end
	table.sort(list, function(x, y)
		return x.score > y.score
	end)
	return list
end

-- Build in normal mode on a matching neighbor, so the new block needs no resize.
-- An unanswered call is retried (on another neighbor if there is one).
function Smart.copyNeighbor(job, it)
	if not CONFIG.COPY_NEIGHBOR then
		return nil
	end
	local sources = Smart.findSources(it)
	if #sources == 0 then
		return nil
	end
	local before
	for attempt = 1, CONFIG.COPY_TRIES do
		if job.cancelled then
			return nil
		end
		if before then
			local late = newBrickNear(job, it.tpos, before, 0)
			if late then
				return late
			end
		end
		if attempt > 1 then
			Tools.refresh(job, "Build")
		end
		local remote = getToolRemote("Build") or Tools.refresh(job, "Build")
		if not remote then
			return nil
		end
		local src = sources[(attempt - 1) % #sources + 1]
		local source = src.brick
		if source.Parent then
			local hit = source.Position + src.toward * (it.tsize / 2)
			mover.speed = CONFIG.MOVE_SPEED
			ensureRange(hit, job.standAt, attempt > 1 and CONFIG.RETRY_SAFE or nil)
			if job.cancelled then
				return nil
			end
			if not before then
				before = {}
				for _, p in ipairs(partsAround(it.tpos, REGION)) do
					before[p] = true
				end
			end
			local dist = distTo(hit)
			remote:FireServer(source, normalFace(source, src.toward), hit, modeWord("normal"))
			local brick = newBrickNear(job, it.tpos, before, CONFIG.BUILD_WAIT)
			if brick then
				reachNote(job, true, dist)
				local t0 = os.clock()
				while not Smart.exactBrick(it, brick) and os.clock() - t0 < 0.2 do
					task.wait(0.03)
				end
				if Smart.exactBrick(it, brick) then
					job.copied = job.copied + 1
				end
				return brick
			end
			reachNote(job, false, dist)
		end
	end
	if before then
		return newBrickNear(job, it.tpos, before, 0.3)
	end
	return nil
end

local function placeItem(job, it)
	local kind, existing = findExisting(it)
	if kind == "done" or kind == "stub" then
		return existing, kind
	end
	if not kind then
		local brick = Smart.copyNeighbor(job, it)
		if brick then
			return brick, "new"
		end
		if job.cancelled then
			return nil, "cancelled"
		end
	end
	local cands = probe(it)
	if #cands == 0 then
		return nil, "unsupported"
	end
	preferTwin(it, cands)

	local s = it.tsize
	local fullCube = math.abs(s.X - G) < 0.1 and math.abs(s.Y - G) < 0.1 and math.abs(s.Z - G) < 0.1
	local quick = fullCube and job.copies and isTwin(it, cands[1].inst)
	mover.speed = quick and CONFIG.MOVE_SPEED or CONFIG.SLOW_SPEED
	local mode, other = chooseMode(job, it, cands[1])
	local tries = (kind == "blocked") and 1 or CONFIG.BUILD_TRIES
	local firstBefore, firstHit
	for attempt = 1, tries do
		if job.cancelled then
			return nil, "cancelled"
		end
		local useMode, cand, safe = mode, cands[1], nil
		if attempt == 2 or attempt == 4 then
			Tools.refresh(job, "Build")
		end
		if firstBefore then

			local late = newBrickNear(job, firstHit, firstBefore, 0)
			if late then
				job.okMode[mode] = job.okMode[mode] + 1
				return late, "new"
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
		if attempt == 1 then
			firstBefore, firstHit = before, cand.hit
		end
		local dist = distTo(cand.hit)
		remote:FireServer(cand.inst, cand.face, cand.hit, modeWord(useMode))
		local brick = newBrickNear(job, cand.hit, before, CONFIG.BUILD_WAIT)
		if brick then
			job.okMode[useMode] = job.okMode[useMode] + 1
			reachNote(job, true, dist)
			if isTwin(it, cand.inst) then
				job.copies = brickPainted(it, brick)
			end
			return brick, "new"
		end
		job.failMode[useMode] = job.failMode[useMode] + 1
		reachNote(job, false, dist)
	end
	return nil, "failed"
end

local FACE_OF = {
	X = { [1] = Enum.NormalId.Right, [-1] = Enum.NormalId.Left },
	Y = { [1] = Enum.NormalId.Top, [-1] = Enum.NormalId.Bottom },
	Z = { [1] = Enum.NormalId.Back, [-1] = Enum.NormalId.Front },
}

local function faceCoord(b, axis, sign)
	return b.Position[axis] + sign * b.Size[axis] / 2
end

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
		it.lastPos, it.lastSize = b.Position, b.Size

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
		local face = FACE_OF[pick.axis][pick.sign]
		local hit = b.CFrame:PointToWorldSpace(Vector3.FromNormalId(face) * (b.Size / 2))
		ensureRange(hit)
		local word = ((pick.err > 0) ~= job.invert) and "increase" or "decrease"

		local k = 1
		if job.learned and job.resizeStep and job.resizeStep > 0.01 then
			k = math.clamp(math.floor(math.abs(pick.err) / job.resizeStep) - 1, 1, CONFIG.RESIZE_BURST)
		end
		calls = calls + k
		local before = faceCoord(b, pick.axis, pick.sign)
		local sigPos, sigSize = b.Position, b.Size
		local dist = distTo(hit)
		for n = 1, k do
			remote:FireServer(b, face, hit, word)
			if n < k then
				task.wait(0.02)
			end
		end

		local changed, lastChange = false, 0
		local t0 = os.clock()
		while os.clock() - t0 < 0.9 do
			task.wait(0.04)
			local nb = liveBrick(it)
			if nb and nb:IsA("BasePart") then
				if nb ~= b or nb.Position ~= sigPos or nb.Size ~= sigSize then
					b, sigPos, sigSize = nb, nb.Position, nb.Size
					changed, lastChange = true, os.clock()
					if k == 1 then
						break
					end
					local mv = math.abs((faceCoord(b, pick.axis, pick.sign) - before) * pick.sign)
					if mv >= k * job.resizeStep - 0.01 then
						break
					end
				elseif changed and os.clock() - lastChange > 0.15 then
					break
				end
			end
		end

		reachNote(job, changed, dist)
		if not changed then
			stuck = stuck + 1
			if stuck == 1 then
				Tools.refresh(job, "Shape")
			elseif stuck == 2 and not job.learned and not job.flipTried then

				job.flipTried = true
				job.invert = not job.invert
			else
				return false
			end
		else
			stuck = 0
			local moved = (faceCoord(b, pick.axis, pick.sign) - before) * pick.sign
			if k == 1 and math.abs(moved) > 0.01 then
				if not job.learned then

					job.learned = true
					job.invert = ((word == "increase") ~= (moved > 0))
				end
				job.resizeStep = job.resizeStep and math.min(job.resizeStep, math.abs(moved)) or math.abs(moved)
			end
			local newErrs, newTotal = faceErrors(b, it.tpos, it.tsize)
			if newTotal >= total - 0.001 then
				worse = worse + 1
				if worse >= 3 then
					return false
				end
			else
				worse = 0
			end
			errs, total = newErrs, newTotal
		end
		task.wait(CONFIG.RESIZE_DELAY)
	end
end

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
				it.matTry = it.matTry + 1
			end
		end
		if try == 2 then
			Tools.refresh(job, "Paint")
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
		local dist = distTo(hit)
		local was = b.Color
		remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.PAINT_MODE, it.color, word, "")
		it.paintFired = true
		local t0 = os.clock()
		while os.clock() - t0 < CONFIG.PAINT_WAIT do
			task.wait(0.04)
			local nb = liveBrick(it)
			if nb and brickPainted(it, nb) then
				if it.matName and it.lastWord then
					matLearned[it.matName] = it.lastWord
				end
				reachNote(job, true, dist)
				return true
			end
		end
		local nb = liveBrick(it)
		if nb and nb:IsA("BasePart") and not colorClose(nb.Color, was) and brickPainted(it, nb, true) then
			serverSnaps = true
			return true
		end
		reachNote(job, false, dist)
	end
	return false
end

local function setCollide(job, it)
	for try = 1, 2 do
		local b = liveBrick(it)
		if not b then
			return false
		end
		if collideOk(it, b) then
			return true
		end
		if job.cancelled or (not job.collideWorks and job.collideFails >= 3) then
			return false
		end
		if try == 2 then
			Tools.refresh(job, "Paint")
		end
		local remote = getToolRemote("Paint") or Tools.refresh(job, "Paint")
		if not remote then
			return false
		end
		local hit = brickTopHit(b) or brickPosition(b)
		ensureRange(hit)
		remote:FireServer(b, Enum.NormalId.Top, hit, CONFIG.COLLIDE_MODE, it.color, CONFIG.COLLIDE_WORD, "")
		local t0 = os.clock()
		while os.clock() - t0 < CONFIG.COLLIDE_WAIT do
			task.wait(0.04)
			local nb = liveBrick(it)
			if nb and collideOk(it, nb) then
				job.collideWorks = true
				return true
			end
		end
	end
	job.collideFails = job.collideFails + 1
	return false
end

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

-- Pull touching same-size blocks forward so each one has a finished neighbor to copy.
-- Among the blocks that are ready, the earliest in the normal order goes first.
function Smart.groupTwins(order)
	local rank, taken, out, heap = {}, {}, {}, {}
	for i, it in ipairs(order) do
		rank[it] = i
	end
	local function push(v)
		local i = #heap + 1
		heap[i] = v
		while i > 1 do
			local p = math.floor(i / 2)
			if heap[p] <= heap[i] then
				break
			end
			heap[p], heap[i] = heap[i], heap[p]
			i = p
		end
	end
	local function pop()
		local top = heap[1]
		local last = table.remove(heap)
		if #heap > 0 then
			heap[1] = last
			local i = 1
			while true do
				local l, r, m = i * 2, i * 2 + 1, i
				if heap[l] and heap[l] < heap[m] then
					m = l
				end
				if heap[r] and heap[r] < heap[m] then
					m = r
				end
				if m == i then
					break
				end
				heap[i], heap[m] = heap[m], heap[i]
				i = m
			end
		end
		return top
	end
	for _, first in ipairs(order) do
		if not taken[first] then
			taken[first] = true
			push(rank[first])
			while #heap > 0 do
				local it = order[pop()]
				out[#out + 1] = it
				for _, n in ipairs(it.nbr or {}) do
					if not taken[n] and Smart.flushSide(it, n) then
						taken[n] = true
						push(rank[n])
					end
				end
				if #out % 1500 == 0 then
					task.wait()
				end
			end
		end
	end
	return out
end

function Smart.paintKey(it)
	local c = it.color
	return string.format(
		"%d,%d,%d,%s",
		math.floor(c.R * 255 + 0.5),
		math.floor(c.G * 255 + 0.5),
		math.floor(c.B * 255 + 0.5),
		tostring(it.matName)
	)
end

-- A pattern block (white, black, white...) has no touching block with the same paint,
-- and lies in a line where the paint changes on every block. Those are painted last.
-- Everything else is painted right away, so the next copy starts with the right paint.
function Smart.markPatterns(list)
	local side, keys, count = {}, {}, 0
	for _, it in ipairs(list) do
		keys[it] = Smart.paintKey(it)
		side[it] = {}
		for _, n in ipairs(it.nbr or {}) do
			local axis, sign = Smart.flushSide(it, n)
			if axis then
				side[it][axis .. -sign] = n
			end
		end
	end
	for i, it in ipairs(list) do
		it.pattern = false
		local alone = true
		for _, n in pairs(side[it]) do
			if keys[n] == keys[it] then
				alone = false
				break
			end
		end
		if alone then
			for _, axis in ipairs(AXES) do
				local run = 1
				for _, dir in ipairs({ -1, 1 }) do
					local cur = it
					while run < CONFIG.PATTERN_RUN do
						local n = side[cur][axis .. dir]
						if not n or keys[n] == keys[cur] then
							break
						end
						run = run + 1
						cur = n
					end
				end
				if run >= CONFIG.PATTERN_RUN then
					it.pattern = true
					count = count + 1
					break
				end
			end
		end
		if i % 1500 == 0 then
			task.wait()
		end
	end
	return count
end

local function processItem(job, it)
	local brick, how = placeItem(job, it)
	if not brick then
		return how
	end
	claim(it, brick)
	it.lastPos, it.lastSize = brick.Position, brick.Size
	if how == "new" or how == "stub" then
		job.placed = job.placed + 1
	else
		job.skipped = job.skipped + 1
	end
	local work = needsResize(it) or (not it.pattern and (not brickPainted(it, brick) or not collideOk(it, brick)))
	mover.speed = work and CONFIG.SLOW_SPEED or CONFIG.MOVE_SPEED
	if needsResize(it) then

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
	-- Pattern blocks wait until every block is built (see paintPass).
	if not it.pattern then
		if paintItem(job, it) then
			job.painted = job.painted + 1
		else
			job.unpainted[#job.unpainted + 1] = it
		end
		if not job.cancelled then
			setCollide(job, it)
		end
	end
	return "ok"
end

local function finishJob(job)
	job.done = true
	currentJob = nil
	state.busy = false
	setProgress(1, "")
	Smart.endLoad(job)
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
		Smart.watchLoad(job)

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
		local extras, oldSave = 0, (job.prep.data.v or 1) < 2
		for _, it in ipairs(items) do
			if it.extra then
				extras = extras + 1
			end
		end
		setStatus("Ordering " .. fmtInt(total) .. " bricks...")
		local queue, islands = orderItems(job, items)
		items = nil
		if CONFIG.COPY_NEIGHBOR then
			queue = Smart.groupTwins(queue)
		end
		local patterned = Smart.markPatterns(queue)

		claimed = {}
		for i, it in ipairs(queue) do
			local kind, existing = findExisting(it)
			if kind == "done" then
				claim(it, existing)
			end
			if i % 500 == 0 then
				task.wait()
			end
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
			if job.done_n >= 5 and el > 5 and label ~= "Fixing" and label ~= "Painting" then
				eta = "   ~" .. fmtTime(el / job.done_n * (total - job.done_n)) .. " left"
			end
			setProgress(done / math.max(1, count), string.format("%s  %s / %s%s", label, fmtInt(done), fmtInt(count), eta))
		end

		local function runList(list, label)
			local out = { unsupported = {}, failed = {} }
			local n = #list
			for i, it in ipairs(list) do
				if job.cancelled or abortMsg then
					break
				end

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
				elseif i % 25 == 0 then
					task.wait()
				end
			end
			return out
		end

		local function fixLeftovers()
			mover.speed = CONFIG.SLOW_SPEED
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

		-- Paint (and set collide on) every built block that doesn't match the save yet.
		local function paintPass()
			mover.speed = CONFIG.SLOW_SPEED
			local todo = {}
			for i, it in ipairs(queue) do
				local b = it.brick and liveBrick(it)
				if b and (not brickPainted(it, b) or not collideOk(it, b)) then
					todo[#todo + 1] = it
				end
				if i % 500 == 0 then
					task.wait()
				end
			end
			job.unpainted = {}
			for i, it in ipairs(todo) do
				if job.cancelled then
					break
				end
				local sum, cnt = Vector3.zero, 0
				for j = i, math.min(i + CONFIG.LOOKAHEAD - 1, #todo) do
					sum = sum + todo[j].tpos
					cnt = cnt + 1
				end
				job.standAt = sum / cnt
				local b = liveBrick(it)
				if b then
					if not brickPainted(it, b) then
						if paintItem(job, it) then
							job.painted = job.painted + 1
						else
							job.unpainted[#job.unpainted + 1] = it
						end
					end
					if not job.cancelled then
						setCollide(job, it)
					end
				end
				ui(i, #todo, "Painting")
				if i % 25 == 0 then
					task.wait()
				end
			end
		end

		local out = runList(queue, "Building")
		local unsupported, failed = out.unsupported, out.failed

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

		if #failed > 0 and not job.cancelled and not abortMsg then
			fixLeftovers()
			streak = 0
			local again = runList(failed, "Retrying")
			failed = again.failed
			for _, it in ipairs(again.unsupported) do
				unsupported[#unsupported + 1] = it
			end

			if #unsupported > 0 and not job.cancelled and not abortMsg then
				local again2 = runList(unsupported, "Retrying")
				unsupported = again2.unsupported
				for _, it in ipairs(again2.failed) do
					failed[#failed + 1] = it
				end
			end
		end
		fixLeftovers()
		if not job.cancelled then
			paintPass()
			fixLeftovers()
		end

		local function check()
			local bad = { missing = {}, size = {}, paint = {}, collide = {}, count = 0 }
			local function add(list, it)
				list[#list + 1] = it
				bad.count = bad.count + 1
			end
			for i, it in ipairs(queue) do
				local b = it.brick and liveBrick(it)
				if not b then
					add(bad.missing, it)
				else
					if needsResize(it) then
						add(bad.size, it)
					end
					if not brickPainted(it, b) then
						add(bad.paint, it)
					end
					if not collideOk(it, b) then
						add(bad.collide, it)
					end
				end
				if i % 500 == 0 then
					task.wait()
				end
			end
			return bad
		end

		local bad = nil
		if not job.cancelled and not abortMsg then
			setStatus("Checking every brick against the save...")
			bad = check()
			for _ = 1, CONFIG.CHECK_PASSES do
				if bad.count == 0 or job.cancelled then
					break
				end
				local before = bad.count
				streak = 0
				runList(bad.missing, "Adding missed")
				mover.speed = CONFIG.SLOW_SPEED
				for i, it in ipairs(bad.size) do
					if job.cancelled then
						break
					end
					resizeBrick(job, it)
					ui(i, #bad.size, "Fixing")
				end
				if not job.cancelled then
					paintPass()
				end
				bad = check()
				if bad.count >= before then
					break
				end
			end
		end
		mover.finish(CONFIG.RETURN_AFTER)

		local msg
		if job.cancelled then
			msg = string.format("Stopped. %s of %s bricks were done.", fmtInt(job.placed + job.skipped), fmtInt(total))
		elseif not bad then
			msg = abortMsg
		else
			msg = string.format("Loaded '%s': %s of %s bricks.", job.label, fmtInt(total - #bad.missing), fmtInt(total))
			local left = {}
			local function note(list, text)
				if #list > 0 then
					left[#left + 1] = fmtInt(#list) .. " " .. text
				end
			end
			note(bad.missing, #unsupported > 0 and "missing (some have nothing to attach to: move the preset)" or "missing")
			note(bad.size, "not the exact size or spot")
			note(bad.paint, "with the wrong color or material")
			note(bad.collide, "with the wrong collide setting")
			if #left > 0 then
				msg = msg .. " Still off: " .. table.concat(left, ", ") .. "."
			else
				msg = msg .. (oldSave and " Checked: size, spot, color and material match."
					or " Checked: size, spot, color, material and collide all match.")
			end
			if extras > 0 then
				msg = msg .. string.format(" See-through, shape, decal, light or tilt details are saved but can't be rebuilt (bricks affected: %s).", fmtInt(extras))
			end
			if oldSave then
				msg = msg .. " Old save with no collide info: save the build again."
			end
		end
		if job.copied > 0 then
			msg = msg .. string.format(" (%s built straight from a matching neighbor, no resize)", fmtInt(job.copied))
		end
		if patterned > 0 and not job.cancelled then
			msg = msg .. string.format(" (%s pattern blocks left to paint after building)", fmtInt(patterned))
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

	task.delay(0.2, function()
		if state.windowOpen then
			equipTool("Remote Cellar")
		end
	end)
end

local function startLoad()
	if currentJob then
		currentJob.cancelled = true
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
		reach = CONFIG.RANGE_SAFE, invert = false, okDist = 0, copies = true, collideWorks = false, collideFails = 0,
		reequips = {},
		okMode = { normal = 0, detailed = 0 }, failMode = { normal = 0, detailed = 0 },
		placed = 0, skipped = 0, sized = 0, painted = 0, done_n = 0, anyOk = false,
		copied = 0,
		unsized = {}, unpainted = {},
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

local function showHint()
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

do
	local ContentProvider = game:GetService("ContentProvider")

	local introGui = make("ScreenGui", {
		Name = "SofiBuildSaverIntro",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 10000,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	pcall(function()
		introGui.ScreenInsets = Enum.ScreenInsets.None
	end)
	introGui.Parent = gui.Parent
	extras[#extras + 1] = introGui

	local black = make("Frame", {
		BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
		Size = UDim2.fromScale(1, 1),
	}, introGui)

	local vp = viewport()
	local side = math.floor(math.min(vp.X, vp.Y) * 0.6)

	local ids = { CONFIG.INTRO_LOGO, CONFIG.INTRO_SECOND }
	for _, id in ipairs(CONFIG.INTRO_FRAMES) do
		ids[#ids + 1] = id
	end

	local function thumbnail(id)
		return "rbxthumb://type=Asset&id=" .. id .. "&w=420&h=420"
	end

	local function imageFor(id)
		local ok, image = pcall(function()
			local object = game:GetObjects("rbxassetid://" .. id)[1]
			local found = object:IsA("Decal") and object.Texture or nil
			object:Destroy()
			return found
		end)
		if ok and type(image) == "string" and image ~= "" then
			return image
		end
		return thumbnail(id)
	end

	local pictures = {}
	for i, id in ipairs(ids) do
		pictures[i] = make("ImageLabel", {
			BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(side, side),
			ScaleType = Enum.ScaleType.Fit, Image = thumbnail(id), ImageTransparency = 1, ZIndex = 2,
		}, introGui)
	end

	local credit = make("TextLabel", {
		BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.45, math.floor(side / 2) + 8), Size = UDim2.new(1, 0, 0, 34),
		Font = Enum.Font.GothamBlack, TextSize = math.clamp(math.floor(side / 12), 16, 30),
		TextColor3 = Color3.new(1, 1, 1), TextTransparency = 1, Text = CONFIG.INTRO_CREDIT, ZIndex = 3,
	}, introGui)

	local function alive()
		return introGui.Parent ~= nil
	end

	local function fade(obj, goal, seconds)
		if alive() then
			tween(obj, goal, TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
			task.wait(seconds)
		end
	end

	local function loadPictures()
		local left, done = #ids, false
		for i, id in ipairs(ids) do
			task.spawn(function()
				pictures[i].Image = imageFor(id)
				left = left - 1
			end)
		end
		task.spawn(function()
			while left > 0 do
				task.wait()
			end
			pcall(function()
				ContentProvider:PreloadAsync(pictures)
			end)
			done = true
		end)
		local t0 = os.clock()
		while not done and os.clock() - t0 < 6 do
			task.wait()
		end
	end

	task.spawn(function()
		local ok, err = pcall(function()
			fade(black, { BackgroundTransparency = 0 }, 0.4)
			loadPictures()

			tween(credit, { TextTransparency = 0 }, TweenInfo.new(0.6))
			fade(pictures[1], { ImageTransparency = 0 }, 0.6)
			task.wait(1.6)
			tween(credit, { TextTransparency = 1 }, TweenInfo.new(0.5))
			fade(pictures[1], { ImageTransparency = 1 }, 0.5)

			fade(pictures[2], { ImageTransparency = 0 }, 0.6)
			task.wait(1.2)
			fade(pictures[2], { ImageTransparency = 1 }, 0.4)

			local shown = nil
			for _ = 1, CONFIG.INTRO_LOOPS do
				for i = 3, #pictures do
					if not alive() then
						return
					end
					pictures[i].ImageTransparency = 0
					if shown and shown ~= pictures[i] then
						shown.ImageTransparency = 1
					end
					shown = pictures[i]
					task.wait(CONFIG.INTRO_FRAME_TIME)
				end
			end

			fade(black, { BackgroundTransparency = 1 }, 1.8)
			task.wait(0.6)
			if shown then
				fade(shown, { ImageTransparency = 1 }, 1.2)
			end
		end)
		if not ok then
			warn("[BuildSaver] intro: " .. tostring(err))
		end
		if alive() then
			introGui:Destroy()
			showHint()
		end
	end)
end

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

	local tabs = make("Frame", { Name = "Tabs", BackgroundColor3 = C.panel, BorderSizePixel = 0, Position = UDim2.fromOffset(0, 34), Size = UDim2.new(1, 0, 0, 28) }, window)
	local function tabButton(iconName, text, x, width)
		local b = make("TextButton", {
			Text = "", BackgroundTransparency = 1, AutoButtonColor = false, BorderSizePixel = 0,
			Position = UDim2.new(x, 0, 0, 0), Size = UDim2.new(width, 0, 1, -2),
		}, tabs)
		local content = addContent(b, iconName, text, { color = C.dim, textSize = 11, iconSize = 13, gap = 6 })
		return b, content
	end
	local tabSave, tabSaveContent = tabButton("disk", "Save Builds", 0, 0.34)
	local tabLoad, tabLoadContent = tabButton("folder", "Load / Saved Builds", 0.34, 0.4)
	local tabSettings, tabSettingsContent = tabButton("gear", "Settings", 0.74, 0.26)
	local underline = make("Frame", { BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(0.34, 0, 0, 2) }, tabs)
	gradient(underline, C.accent, C.accent2, 0)
	UI.tabSave, UI.tabLoad, UI.underline = tabSave, tabLoad, underline
	UI.tabSaveContent, UI.tabLoadContent = tabSaveContent, tabLoadContent
	UI.tabSettingsContent = tabSettingsContent

	local body = make("Frame", { Name = "Body", BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 62), Size = UDim2.new(1, 0, 1, -84) }, window)
	UI.saveTab = make("Frame", { Name = "SaveTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, body)
	pad(UI.saveTab, 8)
	UI.loadTab = make("Frame", { Name = "LoadTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, body)
	pad(UI.loadTab, 8)

	UI.settingsTab = make("Frame", { Name = "SettingsTab", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Visible = false }, body)
	pad(UI.settingsTab, 8)
	make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, UI.settingsTab)
	makeToggle(UI.settingsTab, "Auto chat message when executed", Settings.autoMessage, function(v)
		Settings.autoMessage = v
		saveSettings()
		setStatus(v and "The message will be sent next time." or "The message is off from now on.")
	end, 1)
	label(UI.settingsTab, {
		Text = 'Message: "' .. CONFIG.CHAT_MESSAGE .. '"', Size = 10, Color = C.dim, Wrapped = true,
		SizeU = UDim2.new(1, 0, 0, 30), Order = 2,
	})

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
	track(tabSettings.Activated:Connect(function()
		UI.setTab("settings")
	end))
end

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

-- Everything below hangs off the Smart table (no new top-level locals).

---------------------------------------------------------------- smart saving area
Smart.Area = { on = false, held = false, points = {}, token = 0 }

-- The box that covers the 4 positions, widened to whole grid cells.
function Smart.areaRect()
	local pts = Smart.Area.points
	if #pts < 4 then
		return nil
	end
	local x0, z0, x1, z1, base = math.huge, math.huge, -math.huge, -math.huge, math.huge
	for _, p in ipairs(pts) do
		local cx, cz = math.floor(p.X / G), math.floor(p.Z / G)
		x0, z0 = math.min(x0, cx * G), math.min(z0, cz * G)
		x1, z1 = math.max(x1, (cx + 1) * G), math.max(z1, (cz + 1) * G)
		base = math.min(base, p.Y - 3)
	end
	return x0, z0, x1, z1, base
end

-- Every brick whose center is inside the box, at any height.
function Smart.areaParts()
	local x0, z0, x1, z1 = Smart.areaRect()
	local root = bricksRoot()
	local all, inside = {}, {}
	if not x0 or not root then
		return inside
	end
	partsIn(root, all)
	for i, p in ipairs(all) do
		local pos = p.Position
		if pos.X > x0 and pos.X < x1 and pos.Z > z0 and pos.Z < z1 then
			inside[#inside + 1] = p
		end
		if i % CONFIG.SCAN_YIELD == 0 then
			task.wait()
		end
	end
	return inside
end

function Smart.areaPart(size, cf, transparency)
	local p = overlayPart(size, cf, C.ghost, transparency)
	p.Parent = Smart.Area.folder
	return p
end

function Smart.areaDraw()
	local A = Smart.Area
	if not A.folder then
		A.folder = make("Folder", { Name = "SofiBuildSaverArea" }, workspace)
		extras[#extras + 1] = A.folder
	end
	A.folder:ClearAllChildren()
	A.token = A.token + 1
	A.parts = nil
	if not A.on then
		return
	end
	for i, p in ipairs(A.points) do
		local post = Smart.areaPart(Vector3.new(0.6, 8, 0.6), CFrame.new(p.X, p.Y + 1, p.Z), 0.25)
		local tag = make("BillboardGui", { Size = UDim2.fromOffset(26, 26), StudsOffset = Vector3.new(0, 5.5, 0), AlwaysOnTop = true }, post)
		label(tag, {
			Text = tostring(i), Size = 18, Font = Enum.Font.GothamBlack, Color = C.select,
			AlignX = Enum.TextXAlignment.Center, SizeU = UDim2.fromScale(1, 1),
		})
	end
	local x0, z0, x1, z1, base = Smart.areaRect()
	if not x0 then
		return
	end
	local token = A.token
	task.spawn(function()
		local parts = Smart.areaParts()
		if token ~= A.token then
			return
		end
		local top = base + 24
		for _, p in ipairs(parts) do
			top = math.max(top, p.Position.Y + p.Size.Y / 2 + 2)
		end
		local h, y = top - base, (top + base) / 2
		local mx, mz = (x0 + x1) / 2, (z0 + z1) / 2
		Smart.areaPart(Vector3.new(x1 - x0, h, 0.2), CFrame.new(mx, y, z0), 0.8)
		Smart.areaPart(Vector3.new(x1 - x0, h, 0.2), CFrame.new(mx, y, z1), 0.8)
		Smart.areaPart(Vector3.new(0.2, h, z1 - z0), CFrame.new(x0, y, mz), 0.8)
		Smart.areaPart(Vector3.new(0.2, h, z1 - z0), CFrame.new(x1, y, mz), 0.8)
		A.parts = parts
		setStatus(fmtInt(#parts) .. " bricks inside the area.")
		Hl.show({ parts = parts })
	end)
end

-- While the area is up, the yellow highlight shows the bricks inside it.
Smart.plainShow = Hl.show
function Hl.show(g)
	local A = Smart.Area
	if A.on and A.parts then
		g = { parts = A.parts }
	end
	return Smart.plainShow(g)
end

function Smart.areaSync()
	local A = Smart.Area
	if not A.frame then
		return
	end
	A.frame.Visible = A.on and A.held
	A.title.Text = "AREA  " .. #A.points .. "/4"
end

function Smart.setPos()
	local A = Smart.Area
	if #A.points >= 4 then
		notify("All 4 positions are set. Press Undo pos. to change one.", 3)
		return
	end
	local root = getRoot()
	if not root then
		return
	end
	A.points[#A.points + 1] = root.Position
	Smart.areaSync()
	Smart.areaDraw()
	notify(#A.points < 4 and string.format("Position %d of 4 set. Walk to the next corner.", #A.points)
		or "Area ready. Press Save build.", 2)
end

function Smart.undoPos()
	local A = Smart.Area
	if #A.points == 0 then
		notify("There's no position to undo.", 2)
		return
	end
	table.remove(A.points)
	Hl.clear()
	Smart.areaSync()
	Smart.areaDraw()
	if state.selected and state.windowOpen and state.tab == "save" then
		task.spawn(Hl.show, state.selected)
	end
	notify(string.format("Removed position %d.", #A.points + 1), 2)
end

function Smart.saveArea()
	if UI.saving then
		return
	end
	if #Smart.Area.points < 4 then
		notify(string.format("Set all 4 positions first (%d of 4).", #Smart.Area.points), 3)
		return
	end
	UI.saving = true
	UI.refreshSaveButton()
	task.spawn(function()
		local ok, err = pcall(function()
			local parts = Smart.areaParts()
			if #parts == 0 then
				notify("There are no bricks inside the area.", 3)
				return
			end
			local typed = UI.nameBox.Text
			local base = (not UI.autoName and typed ~= "") and typed or "Area"
			local name = FS.uniqueName(cleanName(base))
			local saved, count = Library.save(name, parts, "Smart area", function(f)
				setProgress(f * 0.95, string.format("Saving...  %d%%", math.floor(f * 100)))
			end)
			if not saved then
				notify("Couldn't save: " .. tostring(count), 6)
				return
			end
			setProgress(1, string.format("Saved '%s' - %s bricks", saved, fmtInt(count)))
			notify(string.format("Saved '%s' (%s bricks inside the area).", saved, fmtInt(count)), 5)
			refreshSaves()
		end)
		if not ok then
			notify("Couldn't save: " .. tostring(err), 6)
		end
		UI.saving = false
		UI.refreshSaveButton()
	end)
end

function Smart.areaToggle(v)
	local A = Smart.Area
	A.on = v
	if not A.frame then
		local frame = make("Frame", {
			Name = "AreaButtons", BackgroundColor3 = C.panel, BorderSizePixel = 0, Active = true, Visible = false,
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.09, 0.45), Size = UDim2.fromOffset(104, 120),
		}, gui)
		corner(frame, 10)
		stroke(frame, C.stroke, 1.2)
		-- The title doubles as a drag handle.
		local title = make("TextButton", {
			Text = "", AutoButtonColor = false, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18),
			Font = Enum.Font.GothamBold, TextSize = 10, TextColor3 = C.dim,
		}, frame)
		makeDraggable(title, frame)
		for i, spec in ipairs({
			{ "Set pos.", C.accent, Smart.setPos },
			{ "Save build", C.good, Smart.saveArea },
			{ "Undo pos.", C.cardHi, Smart.undoPos },
		}) do
			local b = makeButton(frame, {
				Text = spec[1], Color = spec[2], TextSize = 11,
				Size = UDim2.new(1, -10, 0, 28), Position = UDim2.fromOffset(5, 20 + (i - 1) * 32),
			})
			track(b.Activated:Connect(spec[3]))
		end
		A.frame, A.title = frame, title
	end
	Smart.areaSync()
	Hl.clear()
	Smart.areaDraw()
	if not v and state.selected and state.windowOpen and state.tab == "save" then
		task.spawn(Hl.show, state.selected)
	end
	setStatus(v and "Smart saving on: stand on a corner and press Set pos." or "Smart saving off.")
end

---------------------------------------------------------------- undo the last load
-- Records every brick that appears in your folder while a load is running.
function Smart.watchLoad(job)
	local made = {}
	job.made = made
	job.key = table.concat({ tostring(job.prep.name), job.ox, job.oy, job.oz, job.yaw }, "|")
	local root = bricksRoot()
	if root then
		job.watch = root.DescendantAdded:Connect(function(d)
			local mine = myFolder()
			if mine and d:IsA("BasePart") and d:IsDescendantOf(mine) then
				made[#made + 1] = d
			end
		end)
	end
end

function Smart.endLoad(job)
	local conn, made = job.watch, job.made
	if not conn then
		return
	end
	job.watch = nil
	if #made > 0 then
		local last = Smart.lastLoad
		if last and last.key == job.key then
			-- Same build in the same spot (a resumed load): undo removes both runs.
			for _, p in ipairs(last.bricks) do
				made[#made + 1] = p
			end
		end
		Smart.lastLoad = { key = job.key, bricks = made }
	end
	task.delay(0.5, function()
		conn:Disconnect()
	end)
end

-- The game's delete tool remote, wherever the tool is. It never needs to be in your hand.
function Smart.deleteRemote()
	local wanted = string.lower(CONFIG.DELETE_TOOL)
	for _, name in ipairs({ wanted, "delet", "remov", "eras", "destroy" }) do
		for _, box in ipairs({ player:FindFirstChildOfClass("Backpack"), player.Character }) do
			for _, tool in ipairs(box:GetChildren()) do
				if tool:IsA("Tool") and string.find(string.lower(tool.Name), name, 1, true) then
					local remote = findIn(box, tool.Name)
					if not remote then
						for _, d in ipairs(tool:GetDescendants()) do
							if d:IsA("RemoteEvent") then
								remote = d
								break
							end
						end
					end
					if remote then
						return remote, tool.Name
					end
				end
			end
		end
	end
	return nil
end

-- The call the game's Delete tool makes: the brick, then the point that was tapped.
function Smart.deletePoint(p)
	return p.Position + Vector3.new(0, p.Size.Y / 2, 0)
end

function Smart.liveOnes(list)
	local out = {}
	for _, p in ipairs(list) do
		if p.Parent then
			out[#out + 1] = p
		end
	end
	return out
end

-- Delete one brick and wait to see whether the game accepted it.
function Smart.tryDelete(remote, p)
	remote:FireServer(p, Smart.deletePoint(p))
	local t0 = os.clock()
	while p.Parent and os.clock() - t0 < 0.8 do
		task.wait(0.03)
	end
	return not p.Parent
end

function Smart.fireDelete(job, remote, group, total)
	for _, p in ipairs(group) do
		if job.cancelled then
			return
		end
		if p.Parent then
			remote:FireServer(p, Smart.deletePoint(p))
			job.sent = job.sent + 1
			if job.sent % CONFIG.DELETE_BURST == 0 then
				local n = math.min(job.sent, total)
				setProgress(n / total, string.format("Undoing  %s / %s", fmtInt(n), fmtInt(total)))
				task.wait(CONFIG.DELETE_DELAY)
			end
		end
	end
end

-- Wait until removals stop arriving from the server.
function Smart.settle(list)
	local count = #Smart.liveOnes(list)
	local t0, quiet = os.clock(), os.clock()
	while count > 0 and os.clock() - quiet < 0.8 and os.clock() - t0 < 6 do
		task.wait(0.05)
		local now = #Smart.liveOnes(list)
		if now < count then
			count, quiet = now, os.clock()
		end
	end
end

function Smart.nearestBrick(list)
	local root = getRoot()
	local best, bestD
	for _, p in ipairs(list) do
		if p.Parent then
			local d = root and (p.Position - root.Position).Magnitude or 0
			if not bestD or d < bestD then
				best, bestD = p, d
			end
		end
	end
	return best
end

-- Infinite range: every brick is fired at from where you stand. Your character never moves.
-- Returns false only if the game would not accept the delete call at all.
function Smart.deleteAll(job, list, name)
	local total = #list
	local remote = Smart.deleteRemote()
	local first = Smart.nearestBrick(list)
	if first and not Smart.tryDelete(remote, first) then
		-- A tool's script may only start once it has been held, so hold it for a moment.
		equipTool(name)
		task.wait(0.2)
		unequipAll()
		task.wait(0.1)
		if not Smart.tryDelete(remote, first) then
			return false
		end
	end
	-- Send everything, then send again whatever the server missed.
	for _ = 1, 3 do
		local left = Smart.liveOnes(list)
		if #left == 0 or job.cancelled then
			break
		end
		Smart.fireDelete(job, remote, left, total)
		Smart.settle(left)
		if #Smart.liveOnes(left) == #left then
			break
		end
	end
	return true
end

function Smart.startUndo(record)
	local remote, name = Smart.deleteRemote()
	if not remote then
		notify("Couldn't find the game's Delete tool in your Backpack.", 5)
		setStatus("No Delete tool found.")
		return
	end
	local job = { cancelled = false, reequips = {}, sent = 0 }
	currentJob = job
	state.busy = true
	refreshLoadButtons()
	task.spawn(function()
		-- Newest first, so upper bricks go before the ones under them.
		local list = {}
		for i = #record.bricks, 1, -1 do
			if record.bricks[i].Parent then
				list[#list + 1] = record.bricks[i]
			end
		end
		local t0 = os.clock()
		local ok, accepted = pcall(Smart.deleteAll, job, list, name)
		local left = Smart.liveOnes(record.bricks)
		local gone = #list - #Smart.liveOnes(list)
		record.bricks = left
		unequipAll()
		currentJob = nil
		state.busy = false
		setProgress(1, "")
		refreshLoadButtons()
		local msg
		if not ok then
			warn("[BuildSaver] " .. tostring(accepted))
			msg = "Undo stopped because of an error (see the console)."
		elseif not accepted and not job.cancelled then
			msg = "The game ignored the " .. name .. " tool, so nothing was removed. It may be checking distance."
		elseif #left > 0 then
			msg = string.format("Removed %s bricks, %s still there.", fmtInt(gone), fmtInt(#left))
		else
			msg = string.format("Removed %s bricks in %s.", fmtInt(gone), fmtTime(os.clock() - t0))
		end
		notify(msg, 8)
		setStatus(msg)
		task.delay(0.2, function()
			if state.windowOpen then
				equipTool("Remote Cellar")
			end
		end)
	end)
end

-- One tap: no confirmation. The Load button turns into Stop while it runs.
function Smart.undoPressed()
	if state.busy then
		return
	end
	local record = Smart.lastLoad
	if not record or #record.bricks == 0 then
		notify("There's no loaded build to undo yet.", 3)
		return
	end
	Smart.startUndo(record)
end

function Smart.makeUndoButton(row)
	local b = makeButton(row, {
		Icon = "rotl", Text = "Undo", Size = UDim2.fromOffset(52, 28), Color = C.cardHi,
		TextSize = 10, Radius = 8, LayoutOrder = 2, IconSize = 12,
	})
	Smart.undoButton = b
	track(b.Activated:Connect(Smart.undoPressed))
end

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
	makeToggle(right, "Smart saving mode", false, Smart.areaToggle, 5)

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

			setStatus("Scanning the bricks...")
			local parts = g.parts
			local sok, res = pcall(scanBuilds)
			if sok and res then
				if g.isAll then
					parts = res.all
				else
					for _, fresh in ipairs(res.groups) do
						if fresh.key == g.key then
							parts = fresh.parts
						end
					end
				end
			end
			setProgress(0.02, "Reading " .. fmtInt(#parts) .. " bricks...")
			local ok, n, a, b = pcall(Library.save, name, parts, g.label, function(f)
				setProgress(f * 0.95, string.format("Saving...  %d%%", math.floor(f * 100)))
			end)
			if ok and n then
				setProgress(1, string.format("Saved '%s' - %s bricks, %.1f KB", n, fmtInt(a), b / 1024))
				local streamed = false
				pcall(function()
					streamed = workspace.StreamingEnabled
				end)
				notify(string.format("Saved '%s' (%s bricks). Open the Load tab to place it.", n, fmtInt(a))
					.. (streamed and " This game only loads nearby parts, so walk around big builds before saving." or ""), streamed and 9 or 5)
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

	local presetRow = hrow(2, 24)
	local presetBtn, setPresetColor, presetContent = makeButton(presetRow, {
		Icon = "eye", Text = "Preset", Size = UDim2.new(1, -56, 1, 0), Color = C.card, Stroke = C.stroke, TextSize = 11, LayoutOrder = 1,
	})
	local rotL = makeButton(presetRow, { Icon = "rotl", Size = UDim2.fromOffset(24, 24), Color = C.card, Stroke = C.stroke, LayoutOrder = 2, IconSize = 14 })
	local rotR = makeButton(presetRow, { Icon = "rotr", Size = UDim2.fromOffset(24, 24), Color = C.card, Stroke = C.stroke, LayoutOrder = 3, IconSize = 14 })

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

	makeToggle(right, "Glide to unreachable blocks", true, function(v)
		state.tp = v
	end, 4)

	local loadRow = hrow(5, 28)
	local loadBtn, setLoadColors, loadContent = gradButton(loadRow, "play", "Load build", C.accent, C.accent2, 28, 1)
	loadBtn.Size = UDim2.new(1, -118, 1, 0)
	Smart.makeUndoButton(loadRow)
	local delBtn, _, delContent = makeButton(loadRow, {
		Icon = "trash", Text = "Delete", Size = UDim2.fromOffset(58, 28), Color = Color3.fromRGB(110, 44, 52),
		TextSize = 10, Radius = 8, LayoutOrder = 3, IconSize = 12,
	})

	UI.loadReady = true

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
		Smart.undoButton.BackgroundTransparency = (Smart.lastLoad and #Smart.lastLoad.bricks > 0 and not state.busy) and 0 or 0.6
	end
	refreshLoadButtons()
end

function UI.setTab(name)
	state.tab = name
	UI.saveTab.Visible = (name == "save")
	UI.loadTab.Visible = (name == "load")
	UI.settingsTab.Visible = (name == "settings")
	local spot = (name == "save" and { 0, 0.34 }) or (name == "load" and { 0.34, 0.4 }) or { 0.74, 0.26 }
	tween(UI.underline, { Position = UDim2.new(spot[1], 0, 1, -2), Size = UDim2.new(spot[2], 0, 0, 2) }, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out))
	UI.tabSettingsContent.setColor(name == "settings" and C.text or C.dim)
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
		if name == "load" then
			refreshSaves()
		end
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

		return add({
			Shape = Enum.PartType.Cylinder, Size = Vector3.new(len, diam, diam),
			Color = color, Material = mat or Enum.Material.SmoothPlastic,
		}, CFrame.new(pos) * CFrame.Angles(0, math.pi / 2, 0))
	end

	add({ Size = Vector3.new(0.74, 0.62, 0.03), Color = Color3.fromRGB(70, 200, 255), Material = Enum.Material.Neon }, CFrame.new(0, 0.42, 0.085))
	local bars = { 0.12, 0.3, 0.2, 0.42, 0.26, 0.16, 0.32 }
	for i, h in ipairs(bars) do
		add({ Size = Vector3.new(0.05, h, 0.012), Color = Color3.fromRGB(10, 40, 70) }, CFrame.new(-0.27 + (i - 1) * 0.09, 0.42, 0.106))
	end

	for row = 0, 2 do
		for col = 0, 2 do
			cylinderZ(0.03, 0.15, Vector3.new(-0.23 + col * 0.23, -0.05 - row * 0.23, 0.095), Color3.fromRGB(205, 210, 224))
		end
	end

	local radioY = 0.85 + 0.32
	add({ Size = Vector3.new(1.12, 0.64, 0.36), Color = Color3.fromRGB(222, 172, 78) }, CFrame.new(0, radioY, 0))
	for i = 0, 4 do
		add({ Size = Vector3.new(0.52, 0.035, 0.02), Color = Color3.fromRGB(92, 60, 30) }, CFrame.new(-0.2, radioY + 0.2 - i * 0.1, 0.19))
	end
	for _, dy in ipairs({ 0.17, -0.13 }) do
		cylinderZ(0.05, 0.2, Vector3.new(0.33, radioY + dy, 0.205), Color3.fromRGB(245, 240, 225))
		add({ Size = Vector3.new(0.02, 0.09, 0.02), Color = Color3.fromRGB(40, 30, 24) }, CFrame.new(0.33, radioY + dy + 0.045, 0.232))
	end

	add({ Shape = Enum.PartType.Ball, Size = Vector3.new(0.07, 0.07, 0.07), Color = Color3.fromRGB(80, 255, 140), Material = Enum.Material.Neon }, CFrame.new(-0.43, radioY + 0.24, 0.19))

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
	local given = false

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
			Smart.Area.held = true
			Smart.areaSync()
		end)
		tool.Unequipped:Connect(function()
			Smart.Area.held = false
			Smart.areaSync()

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
			Smart.Area.held = false
			Smart.areaSync()
			task.wait(1)
			UI.giveTool(true)
		end
	end))
end

do
	local lastTime = 0
	local function runCommand()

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

if Settings.autoMessage then
	task.spawn(function()
		local ok, err = pcall(function()
			if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
				local channels = TextChatService:WaitForChild("TextChannels", 5)
				local channel = channels and channels:WaitForChild("RBXGeneral", 5)
				channel = channel or TextChatService.ChatInputBarConfiguration.TargetTextChannel
				channel:SendAsync(CONFIG.CHAT_MESSAGE)
			else
				local events = game:GetService("ReplicatedStorage"):WaitForChild("DefaultChatSystemChatEvents", 5)
				events:WaitForChild("SayMessageRequest", 5):FireServer(CONFIG.CHAT_MESSAGE, "All")
			end
		end)
		if not ok then
			warn("[BuildSaver] couldn't send the chat message: " .. tostring(err))
		end
	end)
end
