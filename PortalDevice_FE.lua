local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")
local Workspace = game:GetService("Workspace")
local MarketplaceService = game:GetService("MarketplaceService")
local HttpService = game:GetService("HttpService")
local TeleportService = game:GetService("TeleportService")

local player = Players.LocalPlayer
local env = (getgenv and getgenv()) or _G

if env.__PortalGunCleanup then
	pcall(env.__PortalGunCleanup)
end

local V = Vector3.new
local WHITE = Color3.new(1, 1, 1)
local RED = Color3.fromRGB(175, 35, 40)           -- dark red
local RED_HI = Color3.fromRGB(235, 235, 235)     -- white
local NAVY = Color3.fromRGB(25, 45, 115)           -- navy blue
local NAVY_HI = Color3.fromRGB(85, 120, 215)     -- light navy blue

local ORANGE = RED_HI
local BLUE = NAVY_HI
local C = {
	dark = Color3.fromRGB(25, 25, 25),
	-- GUI small-detail accents (same dark red / navy blue as the Portal A / B rings)
	red     = Color3.fromRGB(175, 35, 40),
	redMid  = Color3.fromRGB(100, 24, 28),
	redDk   = Color3.fromRGB(38, 9, 11),
	navy    = Color3.fromRGB(85, 120, 215),
	navyMid = Color3.fromRGB(30, 48, 105),
	navyDk  = Color3.fromRGB(10, 16, 40),
	-- softens a colour toward gray (used for toast text)
	gray = function(c)
		local v = c.R * 0.299 + c.G * 0.587 + c.B * 0.114
		v = math.clamp(0.35 + v * 0.65, 0, 1)
		return Color3.new(v, v, v)
	end,
}

---------------------------------------------------------------------
-- CONFIGURATION
---------------------------------------------------------------------

local CONFIG = {
	GunName = "Portal Device",

	ToolScale = 1,
	GauntletZ = 1.0,

	Range = 9999,
	BoltSpeed = 9999,
	FireDelay = 0.5,
	ChargeTime = 0.10,
	TeleportCooldown = 0.9,

	PortalHeight = 8,
	PortalWidthRatio = 1,   -- 1 = round portal (8 made a 64 stud wide hitbox)
	HitboxScale = 0.35,     -- walk-through size as a fraction of the portal (smaller = tighter)

	-- teleport points / players open a portal instead of instantly jumping
	PortalTeleport = true,   -- true = open a portal, false = instant jump like before
	PortalLifetime = 20,     -- seconds before an unused pair closes itself

	-- Falling from a great height: CLICK/TAP to open your SELECTED portal
	-- (A or B) under your feet and drop out of the OTHER placed portal.
	-- It also makes the TELEPORT points / PLAYERS portal open under you
	-- instead of in front while you fall.
	FallPortal = {
		Enabled = true,
		MinHeight = 35,
		FallSpeed = 30,
		Delay = 0.15,
		Cooldown = 2,
		Lifetime = 3,   -- seconds the falling portal stays open before it closes
	},

	-- How far past the portal edge you land (so you never land inside it).
	ExitGap = 3,

	-- portals pop open / shut almost instantly (seconds)
	PortalOpenTime = 0.1,
	PortalCloseTime = 0.15,

	Performance = {
		-- infinite simulation radius makes your client simulate every loose part
		-- around you (big lag source). Leave off unless far portals desync.
		BoostSimulation = false,
		HudFps = 20,        -- how often the HUD status / charge bar refreshes
		BlinkFps = 30,      -- BLINK animation frame rate
	},

	-- "Pointer" = shoot where you click/tap. "Center" = shoot at screen center.
	AimMode = "Pointer",

	Grips = {
		R15 = { pos = Vector3.new(0, 0, 1.2), rot = Vector3.new(0, 0, 0) },
		R6  = { pos = Vector3.new(0, 0, 1.2), rot = Vector3.new(0, 0, 0) },
	},

	-----------------------------------------------------------------
	-- OUTERDIMENSIONAL (game travel panel)
	-----------------------------------------------------------------
	OuterDimensional = {
		SaveFile = "PortalDevice_GameTravel.json", -- recents + favorites (needs writefile, optional)

		-- the script is wiped every time you change games, so it queues itself to
		-- run again in the next game (needs queue_on_teleport). It reloads from:
		--   1) Url   (a raw link to this script, e.g. a raw github / pastebin link), or
		--   2) File  (this script saved in your executor's workspace folder)
		AutoReload = {
			Enabled = true,
			Url = "",
			File = "PortalDevice_FE.lua",
		},
		MaxRecent = 15,

		-- joining a game picks the best public server for you automatically:
		-- lowest ping, penalised when the server fps is under MinFps
		BestServer = {
			Enabled = true,
			MaxPages = 2,       -- pages of 100 servers to look through
			MinFps = 55,        -- servers below this fps get a ping penalty
			RoomLeft = 2,       -- prefer servers with at least this many free slots
			WaitTime = 4,       -- max seconds to wait for the list when you walk in
		},
	},

	-----------------------------------------------------------------
	-- ANIMATIONS
	-- R6  = built-in procedural animations (no IDs needed)
	-- R15 = paste your own "rbxassetid://..." animation IDs (empty = skip)
	-----------------------------------------------------------------
	Animations = {
		R6 = {
			Enabled = true,
			Intensity = 1,     -- 0 = off, 1 = normal, 2 = extra wild
			ArmRaise = 0,      -- raise the arm if it hangs low (try 1.4)
			GunFX = true,      -- smooth equip / mode change + recoil on the gun itself (works on R15 too)
		},
		R15 = {
			Idle = "",      -- loops while the device is equipped
			Equip = "",     -- plays when you equip it
			Fire = "",      -- plays every shot
			Switch = "",    -- plays when you change mode
			Teleport = "",  -- plays when you go through a portal / teleport
		},
		-- procedural R15 pose (works with no animation IDs, other players see it)
		R15Pose = {
			Enabled = true,
			Intensity = 1,
			ArmRaise = 0,      -- raise the arm if it hangs low (try 0.3)
		},
	},

	-----------------------------------------------------------------
	-- ACCESSORIES (your own avatar items are the gun and the portal)
	-- Wear both on your avatar. The script finds them by name.
	-- Nothing found? set ExactName to the exact item name, or AssetId
	-- to load it locally (then only YOU see it).
	-----------------------------------------------------------------
	Accessories = {
		Gun = {
			Require = { "blaster" },   -- words the accessory name must contain
			Prefer = { "nano" },       -- words that win ties
			ExactName = "",            -- exact accessory name (overrides Require)
			AssetId = 0,               -- optional: load by asset id if not worn
			FlipBarrel = false,        -- true if the shots come out of the BACK
			Hold = {
				Up = 0.25,             -- raise / lower the gun in the hand
				Side = 0,              -- shift left / right
				Forward = 0,           -- shift forward / back
				GripAlong = 0.2,       -- 0 = hand at the middle, 0.5 = hand at the rear end
				Rotation = Vector3.new(0, 0, 0), -- extra degrees; Z = roll around the barrel
			},
		},
		Portal = {
			Require = { "portal" },
			Prefer = { "glitch" },
			ExactName = "",
			AssetId = 0,
			Fit = 1,                   -- portal size multiplier (on your screen)
			HideWhenClosed = true,     -- hide the worn portal accessory on YOUR screen until a portal opens
			GlowBrightness = 1.7,       -- glow strength (was about 2.6)
			Tilt = 12,                 -- degrees the accessory leans (0 = straight, negative = other way)
		},
	},

	-- Put your own "rbxassetid://..." sounds here (empty = built-in sounds)
	CustomSounds = {
		Charge = "", Fire = "", Impact = "", Open = "", Close = "",
		Teleport = "", Equip = "", Zap = "", Deny = "",
	},
}

local PORTAL_W = CONFIG.PortalHeight * CONFIG.PortalWidthRatio

local MODES = { "LINK", "BLINK" }

local state = {
	mode = 1,
	nextSlot = 1,
	manual = true,    -- always locked: shots only ever replace the slot picked in the HUD
	blinks = 0,       -- blink counter (drives the BLINK animation burst)
	lastBlink = 0,    -- distance of the last blink in studs
	armed = true,
	lastTeleport = 0,
	outerTab = false,  -- true while the OUTERDIMENSIONAL panel is open (interdimensional panel disabled)
}

---------------------------------------------------------------------
-- CLEANUP / SHARED STATE
---------------------------------------------------------------------

local connections = {}

local function bind(signal, callback)
	local connection = signal:Connect(callback)
	table.insert(connections, connection)
	return connection
end

-- re-run this script in the next game after any teleport
env.__PortalGunQueued = nil

local reloadWarned = false

local function queueReload()
	local cfg = CONFIG.OuterDimensional.AutoReload

	if not cfg or cfg.Enabled == false or env.__PortalGunQueued then return true end

	local queue = queue_on_teleport
		or (syn and syn.queue_on_teleport)
		or (fluxus and fluxus.queue_on_teleport)

	if not queue then return false end

	local code

	if cfg.Url and cfg.Url ~= "" then
		code = string.format("loadstring(game:HttpGet(%q))()", cfg.Url)
	elseif cfg.File and cfg.File ~= "" and isfile and isfile(cfg.File) then
		code = string.format("loadstring(readfile(%q))()", cfg.File)
	end

	if not code then return false end

	local ok = pcall(queue, "task.wait(1)\n" .. code)

	if ok then
		env.__PortalGunQueued = true
	end

	return ok
end

local currentGun
local equipped = false
local portals = {}
local active = {}

local cycleMode
local clearPortals
local refreshUI
local toast
local applyTint
local warp
local burstAt
local playAnim
local openPortalTo
local openGatePortal
local playTeleportFire

local portalFolder = Instance.new("Folder")
portalFolder.Name = "CyberGauntletPortals"
portalFolder.Parent = Workspace

---------------------------------------------------------------------
-- SOUNDS
---------------------------------------------------------------------

local SOUND_IDS = {
	Charge   = { "rbxasset://sounds/electronicpingshort.wav", "rbxasset://sounds/bass.wav" },
	Fire     = { "rbxasset://sounds/impact_water.mp3", "rbxasset://sounds/snap.mp3" },
	Impact   = { "rbxasset://sounds/snap.mp3", "rbxasset://sounds/bass.wav" },
	Open     = { "rbxasset://sounds/impact_water.mp3", "rbxasset://sounds/electronicpingshort.wav", "rbxasset://sounds/bass.wav" },
	Close    = { "rbxasset://sounds/electronicpingshort.wav", "rbxasset://sounds/impact_water.mp3" },
	Teleport = { "rbxasset://sounds/electronicpingshort.wav", "rbxasset://sounds/bass.wav", "rbxasset://sounds/snap.mp3" },
	Equip    = { "rbxasset://sounds/switch.wav" },
	Zap      = { "rbxasset://sounds/electronicpingshort.wav" },
	Deny     = { "rbxasset://sounds/bass.wav", "rbxasset://sounds/button.wav" },
}

local function cue(name, parent)
	if not parent then return end

	local custom = CONFIG.CustomSounds[name]

	if custom and custom ~= "" then
		local sound = Instance.new("Sound")
		sound.SoundId = custom
		sound.Volume = 1
		sound.Parent = parent
		sound:Play()
		Debris:AddItem(sound, 8)
		return
	end

	local sounds = SOUND_IDS[name]
	if not sounds then return end

	for index, soundId in ipairs(sounds) do
		task.delay((index - 1) * 0.055, function()
			if not parent or not parent.Parent then return end

			local sound = Instance.new("Sound")
			sound.SoundId = soundId
			sound.Volume = 0.8
			sound.RollOffMaxDistance = 140
			sound.PlaybackSpeed = index == 1 and 1.4 or (index == 2 and 0.7 or 1)
			sound.Parent = parent
			sound:Play()

			Debris:AddItem(sound, 7)
		end)
	end
end

local function cueAt(name, position)
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = V(0.2, 0.2, 0.2)
	part.Position = position
	part.Parent = Workspace

	cue(name, part)
	Debris:AddItem(part, 8)
end

local function startHum(parent)
	local sound = Instance.new("Sound")
	sound.SoundId = "rbxasset://sounds/bass.wav"
	sound.Volume = 0.2
	sound.PlaybackSpeed = 0.55
	sound.Looped = true
	sound.Parent = parent
	sound:Play()
	return sound
end

---------------------------------------------------------------------
-- UI  (cyberpunk HUD: slanted buttons, chamfered panels, corner
-- brackets, hazard stripes, segment bars)
---------------------------------------------------------------------

local function buildUI()
	local R     = Color3.fromRGB(150, 150, 150)  -- mid gray (accent A)
	local R_HI  = Color3.fromRGB(240, 240, 240)  -- white
	local R_MID = Color3.fromRGB(85, 85, 85)     -- dark gray
	local R_DK  = Color3.fromRGB(24, 24, 24)     -- near black
	local N     = Color3.fromRGB(205, 205, 205)  -- light gray (accent B)
	local N_DK  = Color3.fromRGB(14, 14, 14)     -- black
	local N_MID = Color3.fromRGB(55, 55, 55)     -- charcoal
	local BG    = Color3.fromRGB(8, 8, 8)        -- black
	local DIM   = Color3.fromRGB(150, 150, 150)  -- gray
	local DIM_N = Color3.fromRGB(135, 135, 135)  -- gray

	local LEFT = Enum.TextXAlignment.Left
	local RIGHT = Enum.TextXAlignment.Right

	local FONT = Enum.Font.SciFi
	local TITLE = Enum.Font.SciFi
	pcall(function()
		TITLE = Enum.Font.Michroma
	end)

	-----------------------------------------------------------------
	-- drawing helpers
	-----------------------------------------------------------------

	local function make(class, props, parent)
		local obj = Instance.new(class)
		for key, value in pairs(props) do
			obj[key] = value
		end
		obj.Parent = parent
		return obj
	end

	local function rect(parent, x, y, w, h, color, transparency)
		return make("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = color,
			BackgroundTransparency = transparency or 0,
			BorderSizePixel = 0,
		}, parent)
	end

	local function text(parent, str, size, color, x, y, w, h, align, font)
		return make("TextLabel", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
			Font = font or FONT,
			TextSize = size,
			Text = str,
			TextColor3 = color,
			TextXAlignment = align or LEFT,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, parent)
	end

	local function stroke(parent, color, thickness, transparency)
		return make("UIStroke", {
			Color = color,
			Thickness = thickness or 1,
			Transparency = transparency or 0,
		}, parent)
	end

	local function recolor(parts, color)
		for _, part in ipairs(parts) do
			part.BackgroundColor3 = color
		end
	end

	-- thin rotated line (used for diagonals)
	local function diag(parent, cx, cy, len, thick, rotation, color)
		return make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(cx, cy),
			Size = UDim2.fromOffset(thick, len),
			Rotation = rotation,
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, parent)
	end

	-- four corner brackets  [ ]
	local function brackets(parent, w, h, color, len, thick)
		len = len or 8
		thick = thick or 2

		local parts = {}

		local function add(x, y, pw, ph)
			table.insert(parts, rect(parent, x, y, pw, ph, color))
		end

		add(0, 0, len, thick)
		add(0, 0, thick, len)
		add(w - len, 0, len, thick)
		add(w - thick, 0, thick, len)
		add(0, h - thick, len, thick)
		add(0, h - len, thick, len)
		add(w - len, h - thick, len, thick)
		add(w - thick, h - len, thick, len)

		return parts
	end

	-- panel with cut top-left and bottom-right corners
	local function chamfer(parent, w, h, cut, color, thick, fill, fillT)
		local parts = {}

		if fill then
			local function f(x, y, fw, fh)
				rect(parent, x, y, fw, fh, fill, fillT).Active = true
			end

			f(cut - 1, 0, w - cut + 1, cut + 1)
			f(0, cut - 1, w, h - 2 * cut + 2)
			f(0, h - cut - 1, w - cut + 1, cut + 1)
		end

		local function add(x, y, pw, ph)
			table.insert(parts, rect(parent, x, y, pw, ph, color))
		end

		add(cut, 0, w - cut, thick)
		add(w - thick, 0, thick, h - cut)
		add(0, h - thick, w - cut, thick)
		add(0, cut, thick, h - cut)

		table.insert(parts, diag(parent, cut / 2, cut / 2, cut * 1.4143, thick, 45, color))
		table.insert(parts, diag(parent, w - cut / 2, h - cut / 2, cut * 1.4143, thick, 45, color))

		return parts
	end

	-- slanted parallelogram outline
	local function slantBox(parent, w, h, color, slant, thick)
		local holder = make("Frame", {
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
		}, parent)

		local angle = math.deg(math.atan2(slant, h))
		local len = math.sqrt(h * h + slant * slant)
		local parts = {}

		local function seg(cx, cy, sw, sh, rotation)
			table.insert(parts, make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(cx, cy),
				Size = UDim2.fromOffset(sw, sh),
				Rotation = rotation or 0,
				BackgroundColor3 = color,
				BorderSizePixel = 0,
			}, holder))
		end

		seg((w + slant) / 2, thick / 2, w - slant, thick)
		seg((w - slant) / 2, h - thick / 2, w - slant, thick)
		seg(slant / 2, h / 2, thick, len, angle)
		seg(w - slant / 2, h / 2, thick, len, angle)

		return holder, parts
	end

	-- diagonal warning stripes
	local function hazard(parent, x, y, w, h, stripe, bg)
		local holder = make("Frame", {
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = bg,
			BorderSizePixel = 0,
			ClipsDescendants = true,
		}, parent)

		for i = -1, math.ceil(w / 9) + 1 do
			make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(i * 9, h / 2),
				Size = UDim2.fromOffset(4, h * 2),
				Rotation = 35,
				BackgroundColor3 = stripe,
				BorderSizePixel = 0,
			}, holder)
		end

		return holder
	end

	local function segBar(parent, x, y, w, h, count)
		local segs = {}
		local gap = 2
		local sw = (w - gap * (count - 1)) / count

		for i = 1, count do
			segs[i] = rect(parent, x + (i - 1) * (sw + gap), y, sw, h, R_DK)
		end

		return segs
	end

	local function slantButton(parent, label, w, h, accent, dark, key, order)
		local holder = make("Frame", {
			LayoutOrder = order or 0,
			Size = UDim2.fromOffset(w, h),
			BackgroundTransparency = 1,
		}, parent)

		local slant = math.floor(h * 0.3)
		local fill = rect(holder, slant, 2, w - 2 * slant, h - 4, dark, 0.1)
		local _, parts = slantBox(holder, w, h, accent, slant, 1.5)

		local button = make("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Font = FONT,
			TextSize = 12,
			TextColor3 = accent:Lerp(WHITE, 0.5),
			Text = label,
		}, holder)

		if key then
			make("TextLabel", {
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -slant - 6, 0.5, 0),
				Size = UDim2.fromOffset(26, 14),
				BackgroundTransparency = 1,
				Font = FONT,
				TextSize = 10,
				Text = "[" .. key .. "]",
				TextColor3 = accent,
			}, button)
		end

		local hot = accent:Lerp(WHITE, 0.55)

		bind(button.MouseEnter, function()
			recolor(parts, hot)
			fill.BackgroundTransparency = 0
		end)

		bind(button.MouseLeave, function()
			recolor(parts, accent)
			fill.BackgroundTransparency = 0.1
		end)

		bind(button.Activated, function()
			recolor(parts, WHITE)
			task.delay(0.12, function()
				recolor(parts, accent)
			end)
		end)

		return holder, button
	end

	local function makeDraggable(handle, target)
		local dragging = false
		local dragStart
		local startPos

		bind(handle.InputBegan, function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startPos = target.Position

				local conn
				conn = input.Changed:Connect(function()
					if input.UserInputState == Enum.UserInputState.End then
						dragging = false
						conn:Disconnect()
					end
				end)
			end
		end)

		bind(UserInputService.InputChanged, function(input)
			if dragging and (
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			) then
				local delta = input.Position - dragStart

				target.Position = UDim2.new(
					startPos.X.Scale, startPos.X.Offset + delta.X,
					startPos.Y.Scale, startPos.Y.Offset + delta.Y
				)
			end
		end)
	end

	local function getGuiParent()
		local ok, result = pcall(function()
			return gethui and gethui()
		end)

		if ok and result then
			return result
		end

		return player:WaitForChild("PlayerGui")
	end

	-----------------------------------------------------------------
	-- screen gui
	-----------------------------------------------------------------

	local gui = make("ScreenGui", {
		Name = "PortalDeviceUI",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		DisplayOrder = 50,
	}, getGuiParent())

	-----------------------------------------------------------------
	-- toast  ( /// MESSAGE /// banner with hazard cap )
	-----------------------------------------------------------------

	local toastGroup = make("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.08, 0),
		Size = UDim2.fromOffset(400, 36),
		BackgroundTransparency = 1,
		GroupTransparency = 1,
		Visible = false,
	}, gui)

	rect(toastGroup, 10, 2, 380, 32, R_DK, 0.1)
	local toastHazard = hazard(toastGroup, 14, 5, 38, 26, C.redDk, C.red)
	local toastText = text(toastGroup, "", 13, WHITE, 62, 0, 322, 36, LEFT)
toastText.TextScaled = true
make("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 8 }, toastText)

	local toastId = 0
	local toastTween

	toast = function(message, color)
		toastId += 1
		local id = toastId

		color = color or R_HI

		if toastTween then
			toastTween:Cancel()
			toastTween = nil
		end

		toastText.Text = "/// " .. string.upper(tostring(message)) .. " ///"
		toastText.TextColor3 = C.gray(color):Lerp(WHITE, 0.55)
		toastHazard.BackgroundColor3 = color
		toastGroup.Visible = true
		toastGroup.Position = UDim2.new(0.5, 0, 0.055, 0)
		toastGroup.GroupTransparency = 1

		toastTween = TweenService:Create(
			toastGroup,
			TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{
				GroupTransparency = 0,
				Position = UDim2.new(0.5, 0, 0.08, 0),
			}
		)

		toastTween:Play()

		task.delay(2.5, function()
			if id ~= toastId then
				return
			end

			if toastTween then
				toastTween:Cancel()
			end

			toastTween = TweenService:Create(
				toastGroup,
				TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ GroupTransparency = 1 }
			)

			toastTween:Play()
			toastTween.Completed:Wait()

			if id == toastId then
				toastGroup.Visible = false
			end
		end)
	end

	-----------------------------------------------------------------
	-- dock = header (two tab buttons) + interdimensional panel + outerdimensional panel
	-- both panels are the same size and sit under the same header
	-----------------------------------------------------------------

	local PW, PH = 214, 342
	local HH = 32

	local dock = make("Frame", {
		Name = "Dock",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 8, 0.5, 0),
		Size = UDim2.fromOffset(PW, HH + 4 + PH),
		BackgroundTransparency = 1,
		Active = true,
		Visible = false,
	}, gui)

	local dockScale = make("UIScale", {}, dock)

	local header = make("Frame", {
		Name = "Header",
		Size = UDim2.fromOffset(PW, HH),
		BackgroundTransparency = 1,
	}, dock)

	rect(header, 0, 0, PW, HH, BG, 0.1)
	brackets(header, PW, HH, C.red, 8, 2)

	local tabMainHolder, tabMainBtn = slantButton(header, "INTERDIMENSIONAL", 104, 24, R, R_DK)
	tabMainHolder.Position = UDim2.fromOffset(4, 4)

	local tabGameHolder, tabGameBtn = slantButton(header, "OUTERDIMENSIONAL", 104, 24, N, N_DK)
	tabGameHolder.Position = UDim2.fromOffset(106, 4)

	local indMain = rect(header, 12, HH - 3, 88, 2, WHITE)
	local indGame = rect(header, 114, HH - 3, 88, 2, WHITE)

	-- long tab names: scale the text down to fit the button
	for _, tabBtn in ipairs({ tabMainBtn, tabGameBtn }) do
		tabBtn.TextScaled = true
		make("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 6 }, tabBtn)
		make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }, tabBtn)
	end

	makeDraggable(header, dock)

	-----------------------------------------------------------------
	-- interdimensional panel
	-----------------------------------------------------------------

	local panel = make("Frame", {
		Name = "Panel",
		Position = UDim2.fromOffset(0, HH + 4),
		Size = UDim2.fromOffset(PW, PH),
		BackgroundTransparency = 1,
		Active = true,
		Visible = true,
	}, dock)

	rect(panel, 0, 0, PW, PH, BG, 0.1)
	brackets(panel, PW, PH, C.red, 10, 2)

	local content = make("Frame", {
		Size = UDim2.fromOffset(PW, PH),
		BackgroundTransparency = 1,
	}, panel)

	make("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
	}, content)

	make("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, content)

	local function cell(h, order)
		return make("Frame", {
			LayoutOrder = order,
			Size = UDim2.fromOffset(190, h),
			BackgroundTransparency = 1,
		}, content)
	end

	-- header (drag handle)
	local head = cell(34, 0)
	text(head, "Interdimensional", 12, R, 0, 0, 190, 17, LEFT, TITLE)
	text(head, "PORTAL DEVICE", 9, DIM, 0, 17, 120, 11, LEFT)

	rect(head, 0, 32, 190, 1, C.redMid)
	rect(head, 0, 31, 56, 3, C.red)

	makeDraggable(head, dock)

	-- info box
	local info = cell(46, 1)
	local infoLines = chamfer(info, 190, 46, 8, R, 1.5, N_DK, 0.25)
	text(info, "INFO", 9, C.navy, 8, 3, 40, 10)
	local modeDesc = text(info, "", 9, DIM, 56, 3, 126, 10, RIGHT)
	local modeValue = text(info, "LINK", 16, R_HI, 10, 17, 170, 24, LEFT, TITLE)

	-- portal rings (LINK mode) / blink animation (BLINK mode)
	-- LINK : tap PORTAL A or PORTAL B to lock the next shots onto that one
	--        portal (the other stays open). Tap it again to go back to auto.
	-- BLINK: text-free animated blink drive display
	local ringRow = cell(48, 2)
	local slotUI = {}

	local linkRow = make("Frame", {
		Size = UDim2.fromOffset(190, 48),
		BackgroundTransparency = 1,
	}, ringRow)

	for index = 1, 2 do
		local x = (index - 1) * 96
		local c1 = index == 1 and C.red or C.navy
		local c2 = index == 1 and C.redDk or C.navyDk

		local ring = make("Frame", {
			Position = UDim2.fromOffset(x, 5),
			Size = UDim2.fromOffset(38, 38),
			BackgroundTransparency = 1,
		}, linkRow)

		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, ring)

		local ringStroke = stroke(ring, index == 1 and C.redMid or C.navyMid, 5)

		local ringGrad = make("UIGradient", {
			Enabled = false,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, c1),
				ColorSequenceKeypoint.new(0.499, c1),
				ColorSequenceKeypoint.new(0.5, c2),
				ColorSequenceKeypoint.new(1, c2),
			}),
		}, ringStroke)

		make("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Font = TITLE,
			TextSize = 12,
			Text = index == 1 and "A" or "B",
			TextColor3 = DIM,
		}, ring)

		local label = text(linkRow, index == 1 and "PORTAL A" or "PORTAL B", 9, DIM, x + 44, 12, 52, 10)
		local status = text(linkRow, "OFFLINE", 11, DIM, x + 44, 24, 52, 14)

		-- selection brackets (shows which portal the next shot goes to)
		local sel = make("Frame", {
			Position = UDim2.fromOffset(x - 3, 1),
			Size = UDim2.fromOffset(94, 46),
			BackgroundTransparency = 1,
			Visible = false,
		}, linkRow)

		local selParts = brackets(sel, 94, 46, c1, 7, 2)

		-- invisible tap area over the whole slot
		local pick = make("TextButton", {
			Position = UDim2.fromOffset(x - 3, 1),
			Size = UDim2.fromOffset(94, 46),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Text = "",
			ZIndex = 5,
		}, linkRow)

		bind(pick.Activated, function()
			if MODES[state.mode] ~= "LINK" then return end

			local name = index == 1 and "A" or "B"

			state.nextSlot = index
			toast("PORTAL " .. name .. " SELECTED", c1)
		end)

		slotUI[index] = {
			stroke = ringStroke,
			grad = ringGrad,
			status = status,
			label = label,
			sel = sel,
			selParts = selParts,
			c1 = c1,
			offColor = index == 1 and C.redMid or C.navyMid,
		}
	end

	local BLINK_CY = Color3.fromRGB(215, 215, 215)

	-- blink drive visual (no text, animation only)
	local blinkUI = {}
	local BX, BY = 95, 24

	blinkUI.holder = make("Frame", {
		Size = UDim2.fromOffset(190, 48),
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		Visible = false,
	}, ringRow)

	local function arcGradient(s)
		return make("UIGradient", {
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.5, 0),
				NumberSequenceKeypoint.new(0.501, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
		}, s)
	end

	local function ringFrame(size, thick, color, round)
		local f = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(BX, BY),
			Size = UDim2.fromOffset(size, size),
			BackgroundTransparency = 1,
		}, blinkUI.holder)

		if round then
			make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, f)
		end

		return f, stroke(f, color, thick)
	end

	local r1, s1 = ringFrame(44, 3, BLINK_CY, true)
	local r2, s2 = ringFrame(32, 2, BLINK_CY:Lerp(WHITE, 0.45), true)
	local r3 = ringFrame(22, 2, BLINK_CY, false)
	local shock, shockStroke = ringFrame(20, 2, WHITE, true)
	shockStroke.Transparency = 1

	local g1 = arcGradient(s1)
	local g2 = arcGradient(s2)

	-- center core: a circle
	local core = make("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(BX, BY),
		Size = UDim2.fromOffset(10, 10),
		Rotation = 0,
		BackgroundColor3 = BLINK_CY,
		BorderSizePixel = 0,
	}, blinkUI.holder)

	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, core)

	local dots = {}
	for i = 1, 6 do
		dots[i] = make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(4, 4),
			BackgroundColor3 = BLINK_CY:Lerp(WHITE, 0.4),
			BorderSizePixel = 0,
		}, blinkUI.holder)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, dots[i])
	end

	local streaks = {}
	for side = 1, 2 do
		streaks[side] = {}
		for i = 1, 6 do
			streaks[side][i] = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Size = UDim2.fromOffset(16, 2),
				BackgroundColor3 = BLINK_CY,
				BorderSizePixel = 0,
			}, blinkUI.holder)
		end
	end

	local segTop, segBottom = {}, {}
	for i = 1, 24 do
		local x = (i - 1) * 7.9 + 1
		segTop[i] = rect(blinkUI.holder, x, 0, 6, 2, BLINK_CY)
		segBottom[i] = rect(blinkUI.holder, x, 46, 6, 2, BLINK_CY)
	end

	blinkUI.flashAt = -10
	blinkUI.seen = 0

	function blinkUI.animate(t)
		-- a new blink triggers the burst
		if state.blinks ~= blinkUI.seen then
			blinkUI.seen = state.blinks
			blinkUI.flashAt = t
		end

		local since = t - blinkUI.flashAt
		local flash = math.clamp(1 - since / 0.6, 0, 1)
		local pulse = 0.5 + 0.5 * math.sin(t * 4)

		g1.Rotation = (t * 220) % 360
		g2.Rotation = (-t * 300) % 360
		r3.Rotation = (t * 120) % 360

		local coreSize = 10 + pulse * 4 + flash * 12
		core.Size = UDim2.fromOffset(coreSize, coreSize)
		core.BackgroundColor3 = BLINK_CY:Lerp(WHITE, flash)

		-- shockwave
		local a = math.clamp(since / 0.5, 0, 1)
		if a < 1 then
			local size = 20 + a * 170
			shock.Size = UDim2.fromOffset(size, size)
			shockStroke.Transparency = 1 - (1 - a) * 0.9
		else
			shockStroke.Transparency = 1
		end

		-- orbiting dots (front half brighter and bigger)
		for i, dot in ipairs(dots) do
			local ang = t * (2.5 + flash * 5) + i * math.pi / 3
			local depth = math.sin(ang)

			dot.Position = UDim2.fromOffset(
				BX + math.cos(ang) * (36 + flash * 30),
				BY + depth * (15 + flash * 6)
			)

			local size = 3 + (depth + 1) * 1.5
			dot.Size = UDim2.fromOffset(size, size)
			dot.BackgroundTransparency = math.clamp(0.5 - 0.45 * depth, 0, 0.95)
		end

		-- streaks flying in from both sides
		for side = 1, 2 do
			local dir = side == 1 and -1 or 1

			for i, bar in ipairs(streaks[side]) do
				local phase = (t * (1.1 + flash * 3) + i / 6 + side * 0.13) % 1

				bar.Position = UDim2.fromOffset(
					BX + dir * (96 - phase * 62),
					BY + (i - 3.5) * 6
				)
				bar.BackgroundTransparency = 1 - math.sin(phase * math.pi) * 0.9
			end
		end

		-- traveling wave on the top and bottom segment bars
		for i = 1, 24 do
			local wave = 0.5 + 0.5 * math.sin(t * 6 - i * 0.5)
			local tr = 1 - math.clamp(wave * 0.85 + flash * 0.3, 0, 1)

			segTop[i].BackgroundTransparency = tr
			segBottom[i].BackgroundTransparency = tr
		end
	end

	-- charge segments (colour follows the gun's charge cells)
	local chargeCell = cell(26, 3)
	local chargeTitle = text(chargeCell, "CHARGE", 9, WHITE, 0, 0, 80, 10)
	local chargeStatus = text(chargeCell, "READY", 9, WHITE, 90, 0, 100, 10, RIGHT)
	local chargeSegs = segBar(chargeCell, 0, 13, 190, 9, 14)

	-- buttons
	local _, modeBtn = slantButton(content, "SWITCH MODE", 190, 30, R, R_DK, "E", 5)
	local _, clearBtn = slantButton(content, "REMOVE PORTALS", 190, 30, R, R_DK, "F", 6)
	local _, pointsBtn = slantButton(content, "TELEPORT", 190, 30, N, N_DK, "G", 7)
	local _, playersBtn = slantButton(content, "PLAYERS", 190, 30, N, N_DK, "H", 8)

	bind(modeBtn.Activated, function()
		cycleMode()
	end)

	bind(clearBtn.Activated, function()
		clearPortals()
	end)

	-----------------------------------------------------------------
	-- OUTERDIMENSIONAL panel  (join other games)
	-- Same size as the main panel. Uses TeleportService from the client,
	-- so it works on Delta and other executors. Game info / search / server
	-- lists use the executor's request function (with fallbacks).
	-----------------------------------------------------------------

	local gpanel = make("Frame", {
		Name = "GamePanel",
		Position = UDim2.fromOffset(0, HH + 4),
		Size = UDim2.fromOffset(PW, PH),
		BackgroundTransparency = 1,
		Active = true,
		Visible = false,
	}, dock)

	rect(gpanel, 0, 0, PW, PH, BG, 0.1)
	brackets(gpanel, PW, PH, C.navy, 10, 2)

	local gcontent = make("Frame", {
		Size = UDim2.fromOffset(PW, PH),
		BackgroundTransparency = 1,
	}, gpanel)

	make("UIPadding", {
		PaddingTop = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
	}, gcontent)

	make("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, gcontent)

	local function gcell(h, order)
		return make("Frame", {
			LayoutOrder = order,
			Size = UDim2.fromOffset(190, h),
			BackgroundTransparency = 1,
		}, gcontent)
	end

	-- header (drag handle)
	local ghead = gcell(34, 0)
	text(ghead, "Outerdimensional", 12, N, 0, 0, 190, 17, LEFT, TITLE)
	text(ghead, "OUTERDIMENSIONAL", 9, DIM_N, 0, 17, 150, 11, LEFT)
	rect(ghead, 0, 32, 190, 1, N_MID)
	rect(ghead, 0, 31, 56, 3, C.navy)
	makeDraggable(ghead, dock)

	-----------------------------------------------------------------
	-- state, saves, helpers
	-----------------------------------------------------------------

	local GT = {
		target = nil,        -- { placeId, name, universeId, playing, maxPlayers, favs, visits, likes, loaded }
		tab = "RECENT",
		results = {},
		note = nil,
		busy = false,
		currentName = game.Name,
	}

	local SAVE_FILE = CONFIG.OuterDimensional.SaveFile
	local store = { recent = {}, favorites = {} }

	pcall(function()
		if isfile and readfile and isfile(SAVE_FILE) then
			local data = HttpService:JSONDecode(readfile(SAVE_FILE))

			if type(data) == "table" then
				if type(data.recent) == "table" then store.recent = data.recent end
				if type(data.favorites) == "table" then store.favorites = data.favorites end
			end
		end
	end)

	local function saveStore()
		pcall(function()
			if writefile then
				writefile(SAVE_FILE, HttpService:JSONEncode(store))
			end
		end)
	end

	local function findIn(list, placeId)
		for index, entry in ipairs(list) do
			if entry.placeId == placeId then
				return index
			end
		end
	end

	local function isFav(placeId)
		return findIn(store.favorites, placeId) ~= nil
	end

	local function addRecent(placeId, name)
		if not placeId or placeId == 0 then return end

		local index = findIn(store.recent, placeId)

		if index then
			table.remove(store.recent, index)
		end

		table.insert(store.recent, 1, {
			placeId = placeId,
			name = name or ("PLACE " .. tostring(placeId)),
			t = os.time(),
		})

		while #store.recent > CONFIG.OuterDimensional.MaxRecent do
			table.remove(store.recent)
		end

		saveStore()
	end

	local function toggleFav(placeId, name)
		local index = findIn(store.favorites, placeId)

		if index then
			table.remove(store.favorites, index)
			saveStore()
			return false
		end

		table.insert(store.favorites, 1, {
			placeId = placeId,
			name = name or ("PLACE " .. tostring(placeId)),
			t = os.time(),
		})

		saveStore()
		return true
	end

	local function short(n)
		n = tonumber(n)

		if not n then return "--" end

		if n >= 1e9 then
			return string.format("%.1fB", n / 1e9)
		elseif n >= 1e6 then
			return string.format("%.1fM", n / 1e6)
		elseif n >= 1e3 then
			return string.format("%.1fK", n / 1e3)
		end

		return tostring(math.floor(n))
	end

	local function timeAgo(stamp)
		if type(stamp) ~= "number" then return "" end

		local diff = math.max(os.time() - stamp, 0)

		if diff < 60 then return "NOW" end
		if diff < 3600 then return math.floor(diff / 60) .. "M AGO" end
		if diff < 86400 then return math.floor(diff / 3600) .. "H AGO" end

		return math.floor(diff / 86400) .. "D AGO"
	end

	-----------------------------------------------------------------
	-- http (executor request function, then fallbacks, then roproxy)
	-----------------------------------------------------------------

	local function isRobloxHost(url)
		return string.match(url, "^https?://[%w%.%-]*roblox%.com") ~= nil
	end

	local function rawGet(url)
		local requestFn

		pcall(function()
			requestFn = (syn and syn.request)
				or (http and http.request)
				or http_request
				or request
				or (fluxus and fluxus.request)
		end)

		if requestFn then
			local ok, res = pcall(requestFn, { Url = url, Method = "GET" })

			if ok and type(res) == "table" then
				local code = res.StatusCode or res.Status

				if type(res.Body) == "string" and res.Body ~= ""
					and res.Success ~= false and (code == nil or code == 200) then
					return res.Body
				end

				-- the request worked but the server said no: don't retry through
				-- game:HttpGet (that only prints "HTTP 404" errors in the console)
				return nil
			end
		end

		-- the game client can't HttpGet roblox.com links (it only logs a 404)
		if isRobloxHost(url) then
			return nil
		end

		local ok2, body2 = pcall(function()
			return game:HttpGet(url)
		end)

		if ok2 and type(body2) == "string" and body2 ~= "" then
			return body2
		end

		local ok3, body3 = pcall(function()
			return HttpService:GetAsync(url)
		end)

		if ok3 and type(body3) == "string" and body3 ~= "" then
			return body3
		end

		return nil
	end

	local function getJson(url)
		local proxied = url:gsub("^https://(%w+)%.roblox%.com", "https://%1.roproxy.com")
		local tries = { url }

		if proxied ~= url then
			table.insert(tries, proxied)
		end

		for _, address in ipairs(tries) do
			local body = rawGet(address)

			if body then
				local ok, data = pcall(function()
					return HttpService:JSONDecode(body)
				end)

				if ok and type(data) == "table" then
					return data
				end
			end
		end

		return nil
	end

	-- game info for a place id (name, players, server size, favorites, visits, likes)
	local function fetchInfo(placeId, callback)
		task.spawn(function()
			local info = {}
			local universe = getJson("https://apis.roblox.com/universes/v1/places/" .. tostring(placeId) .. "/universe")
			local universeId = universe and universe.universeId

			if universeId then
				info.universeId = universeId

				local games = getJson("https://games.roblox.com/v1/games?universeIds=" .. tostring(universeId))
				local data = games and games.data and games.data[1]

				if data then
					info.name = data.name
					info.playing = data.playing
					info.maxPlayers = data.maxPlayers
					info.visits = data.visits
					info.favs = data.favoritedCount
				end

				local votes = getJson("https://games.roblox.com/v1/games/votes?universeIds=" .. tostring(universeId))
				local vote = votes and votes.data and votes.data[1]

				if vote then
					local up = tonumber(vote.upVotes) or 0
					local down = tonumber(vote.downVotes) or 0

					if up + down > 0 then
						info.likes = math.floor(up / (up + down) * 100 + 0.5)
					end
				end
			end

			if not info.name then
				local ok, product = pcall(function()
					return MarketplaceService:GetProductInfo(placeId)
				end)

				if ok and type(product) == "table" then
					info.name = product.Name
				end
			end

			if info.name or info.universeId then
				callback(info)
			else
				callback(nil)
			end
		end)
	end

	local function searchGames(query, callback)
		task.spawn(function()
			local results = {}
			local encoded = HttpService:UrlEncode(query)

			local data = getJson(
				"https://apis.roblox.com/search-api/omni-search?searchQuery=" .. encoded
				.. "&sessionId=" .. HttpService:GenerateGUID(false) .. "&pageType=all"
			)

			if data and type(data.searchResults) == "table" then
				for _, group in ipairs(data.searchResults) do
					for _, item in ipairs(group.contents or {}) do
						if item.rootPlaceId and #results < 20 then
							table.insert(results, {
								placeId = item.rootPlaceId,
								name = item.name,
								stat = item.playerCount,
							})
						end
					end
				end
			end

			if #results == 0 then
				local alt = getJson("https://games.roblox.com/v1/games/list?model.keyword=" .. encoded .. "&model.maxRows=16")

				for _, item in ipairs((alt and alt.games) or {}) do
					if item.placeId then
						table.insert(results, {
							placeId = item.placeId,
							name = item.name,
							stat = item.playerCount,
						})
					end
				end
			end

			callback(results)
		end)
	end

	-- mode: BEST (lowest ping + good server fps), SMALL (fewest players), PING, RANDOM
	local function pickServer(placeId, mode, callback)
		task.spawn(function()
			local cfg = CONFIG.OuterDimensional.BestServer or {}
			local pool = {}
			local cursor
			local gotList = false

			for _ = 1, math.max(cfg.MaxPages or 2, 1) do
				local url = "https://games.roblox.com/v1/games/" .. tostring(placeId)
					.. "/servers/Public?sortOrder=Asc&limit=100"

				if cursor then
					url = url .. "&cursor=" .. HttpService:UrlEncode(cursor)
				end

				local data = getJson(url)

				if not data then break end

				gotList = true

				for _, server in ipairs(data.data or {}) do
					if server.id and type(server.playing) == "number" and type(server.maxPlayers) == "number"
						and server.playing < server.maxPlayers
						and not (placeId == game.PlaceId and server.id == game.JobId) then
						table.insert(pool, server)
					end
				end

				cursor = data.nextPageCursor

				if type(cursor) ~= "string" then break end
			end

			if not gotList then
				callback(nil, "SERVER LIST BLOCKED", true)
				return
			end

			if #pool == 0 then
				callback(nil, "NO OPEN SERVERS")
				return
			end

			-- prefer servers that still have a few free slots (less likely to be full when you arrive)
			local roomy = {}

			for _, server in ipairs(pool) do
				if server.playing + (cfg.RoomLeft or 2) <= server.maxPlayers then
					table.insert(roomy, server)
				end
			end

			if #roomy > 0 then
				pool = roomy
			end

			local pick

			if mode == "BEST" then
				local minFps = cfg.MinFps or 55

				-- lower is better: ping in ms, plus a penalty for every fps under MinFps
				local function score(server)
					local ping = type(server.ping) == "number" and server.ping or 250
					local fps = type(server.fps) == "number" and server.fps or minFps

					return ping + math.max(0, minFps - fps) * 6
				end

				pick = pool[1]

				for _, server in ipairs(pool) do
					if score(server) < score(pick) then
						pick = server
					end
				end
			elseif mode == "SMALL" then
				pick = pool[1]

				for _, server in ipairs(pool) do
					if server.playing < pick.playing then
						pick = server
					end
				end
			elseif mode == "PING" then
				for _, server in ipairs(pool) do
					if type(server.ping) == "number" and (not pick or server.ping < pick.ping) then
						pick = server
					end
				end

				pick = pick or pool[math.random(#pool)]
			else
				pick = pool[math.random(#pool)]
			end

			callback(pick)
		end)
	end

	-----------------------------------------------------------------
	-- target card (icon, name, players, server size, favs, visits)
	-----------------------------------------------------------------

	local gcard = gcell(54, 1)
	chamfer(gcard, 190, 54, 8, N, 1.5, N_DK, 0.25)

	text(gcard, "INFO", 9, C.navy, 8, 3, 40, 10)
	local cardL2 = text(gcard, "ENTER A PLACE ID OR NAME", 9, DIM_N, 50, 3, 132, 10, RIGHT)
	local cardName = text(gcard, "NO TARGET", 12, N:Lerp(WHITE, 0.45), 10, 16, 132, 20, LEFT, TITLE)
	local cardL3 = text(gcard, "", 9, DIM_N, 10, 38, 172, 11)

	local favHolder = make("Frame", {
		Position = UDim2.fromOffset(148, 18),
		Size = UDim2.fromOffset(34, 16),
		BackgroundColor3 = N_MID,
		BorderSizePixel = 0,
	}, gcard)

	local favBtn = make("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = FONT,
		TextSize = 9,
		Text = "FAV",
		TextColor3 = WHITE,
	}, favHolder)

	local rebuildList

	local function refreshCard()
		local t = GT.target

		if not t then
			cardName.Text = "NO TARGET"
			cardL2.Text = "ENTER A PLACE ID OR NAME"
			cardL3.Text = ""
			favHolder.BackgroundColor3 = N_MID
			favBtn.Text = "FAV"
			return
		end

		cardName.Text = string.upper(tostring(t.name or ("PLACE " .. tostring(t.placeId))))

		if t.loaded then
			cardL2.Text = string.format("PLAYING %s  SIZE %s", short(t.playing), t.maxPlayers and tostring(t.maxPlayers) or "--")
			cardL3.Text = string.format("FAV %s  LIKE %s  VISITS %s", short(t.favs), t.likes and (t.likes .. "%") or "--", short(t.visits))
		elseif t.loadFailed then
			cardL2.Text = "PLACE " .. tostring(t.placeId)
			cardL3.Text = "INFO UNAVAILABLE // JOIN STILL WORKS"
		else
			cardL2.Text = "PLACE " .. tostring(t.placeId)
			cardL3.Text = "LOADING INFO..."
		end

		local fav = isFav(t.placeId)

		favHolder.BackgroundColor3 = fav and C.red or N_MID
		favBtn.Text = fav and "FAVED" or "FAV"
	end

	local function selectTarget(placeId, name)
		placeId = tonumber(placeId)

		if not placeId then return end

		local t = { placeId = placeId, name = name }

		GT.target = t
		refreshCard()
		rebuildList()

		fetchInfo(placeId, function(info)
			if GT.target ~= t then return end

			if info then
				for key, value in pairs(info) do
					t[key] = value
				end

				t.loaded = true
			else
				t.loadFailed = true
			end

			refreshCard()
		end)
	end

	bind(favBtn.Activated, function()
		local t = GT.target

		if not t then
			toast("NO TARGET SELECTED", R_HI)
			return
		end

		local nowFav = toggleFav(t.placeId, t.name)

		toast(nowFav and "ADDED TO FAVORITES" or "REMOVED FROM FAVORITES", nowFav and R_HI or N)
		refreshCard()
		rebuildList()
	end)

	-----------------------------------------------------------------
	-- input (place id, roblox link or game name)
	-----------------------------------------------------------------

	local ginputCell = gcell(26, 2)
	rect(ginputCell, 0, 0, 190, 26, N_DK, 0.2)
	brackets(ginputCell, 190, 26, C.navy, 5, 1.5)

	local input = make("TextBox", {
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.fromOffset(174, 26),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = FONT,
		TextSize = 11,
		Text = "",
		PlaceholderText = "PLACE ID OR GAME NAME",
		PlaceholderColor3 = DIM_N,
		TextColor3 = WHITE,
		TextXAlignment = LEFT,
	}, ginputCell)

	-----------------------------------------------------------------
	-- joining
	-----------------------------------------------------------------

	local lastAttempt

	local function doTeleport(placeId, jobId, name, detail)
		addRecent(placeId, name)

		lastAttempt = { placeId = placeId, jobId = jobId, retried = false }

		toast("JOINING " .. string.upper(tostring(name or placeId)) .. (detail and (" // " .. detail) or ""), C.navy)
		warp(C.navy)

		if not queueReload() and not reloadWarned then
			reloadWarned = true
			warn("[Portal Device] auto-reload is off: set OuterDimensional.AutoReload.Url, or save this script as '"
				.. tostring(CONFIG.OuterDimensional.AutoReload and CONFIG.OuterDimensional.AutoReload.File)
				.. "' in your executor's workspace folder")
		end

		task.delay(0.35, function()
			local ok, err = pcall(function()
				if jobId then
					TeleportService:TeleportToPlaceInstance(placeId, jobId, player)
				else
					TeleportService:Teleport(placeId, player)
				end
			end)

			-- the exact server failed: let Roblox pick one instead
			if not ok and jobId then
				ok, err = pcall(function()
					TeleportService:Teleport(placeId, player)
				end)
			end

			if not ok then
				toast("TELEPORT FAILED", R_HI)
				warn("[Portal Device] teleport failed: " .. tostring(err))
			end
		end)
	end

	-- opens a portal in front of you; the game is joined when you walk into it.
	-- While the portal is open the best server (lowest ping, good fps) is looked up in the background.
	local function teleportTo(placeId, jobId, name)
		local best = CONFIG.OuterDimensional.BestServer or {}
		local search = { done = true }

		if not jobId and best.Enabled ~= false then
			search.done = false

			pickServer(placeId, "BEST", function(server)
				search.server = server
				search.done = true
			end)
		end

		local function join()
			task.spawn(function()
				if not search.done then
					toast("FINDING BEST SERVER...", C.navy)

					local deadline = os.clock() + (best.WaitTime or 4)

					while not search.done and os.clock() < deadline do
						task.wait(0.1)
					end
				end

				local server = search.done and search.server or nil

				if server then
					local parts = {}

					if type(server.ping) == "number" then
						table.insert(parts, math.floor(server.ping + 0.5) .. " MS")
					end

					if type(server.fps) == "number" then
						table.insert(parts, math.floor(server.fps + 0.5) .. " FPS")
					end

					doTeleport(placeId, server.id, name, #parts > 0 and table.concat(parts, " ") or nil)
				else
					doTeleport(placeId, jobId, name)
				end
			end)
		end

		if CONFIG.PortalTeleport and openGatePortal then
			local opened = openGatePortal(join, name or placeId)

			if opened then return end
		end

		join()
	end

	bind(player.OnTeleport, function()
		queueReload()
	end)

	bind(TeleportService.TeleportInitFailed, function(_, result, message)
		toast("TELEPORT FAILED // " .. tostring(result), R_HI)

		if message and message ~= "" then
			warn("[Portal Device] " .. tostring(message))
		end

		-- the picked server was full / unavailable: let Roblox choose one instead
		if lastAttempt and lastAttempt.jobId and not lastAttempt.retried then
			lastAttempt.retried = true

			task.delay(1.5, function()
				toast("RETRYING // ANY SERVER", C.navy)

				pcall(function()
					TeleportService:Teleport(lastAttempt.placeId, player)
				end)
			end)
		end
	end)

	local function resolveTarget()
		local q = input.Text:match("^%s*(.-)%s*$") or ""
		local id = q:match("^%d+$") or q:match("roblox%.com/games/(%d+)")

		-- a place id / link typed in the box wins over an older target
		if id and (not GT.target or tostring(GT.target.placeId) ~= id) then
			selectTarget(tonumber(id))
			return GT.target
		end

		if GT.target then
			return GT.target
		end

		toast("NO TARGET SELECTED", R_HI)
		return nil
	end

	local function joinGame()
		local t = resolveTarget()

		if not t then return end

		teleportTo(t.placeId, nil, t.name)
	end

	local row1 = gcell(28, 3)

	local _, joinBtn = slantButton(row1, "JOIN GAME", 190, 28, N, N_DK)

	bind(joinBtn.Activated, joinGame)

	-----------------------------------------------------------------
	-- view dropdown (FAVORITES / RECENT / SEARCHED / INFO) + list + server info
	-----------------------------------------------------------------

	local tabCell = gcell(22, 5)

	local TAB_ORDER = { "FAVS", "RECENT", "FIND", "INFO" }
	local TAB_LABEL = { FAVS = "FAVORITES", RECENT = "RECENT", FIND = "SEARCHED", INFO = "INFO" }
	local tabUI = {}
	local setGTab
	local setDrop
	local dropOpen = false

	rect(tabCell, 0, 0, 190, 22, N_DK, 0.1)
	rect(tabCell, 0, 20, 190, 2, C.navy)
	text(tabCell, "VIEW", 9, DIM_N, 8, 0, 34, 20)

	local dropValue = text(tabCell, "RECENT", 11, WHITE, 44, 0, 120, 20)
	local dropArrow = text(tabCell, "V", 10, C.navy, 0, 0, 182, 20, RIGHT)

	local dropBtn = make("TextButton", {
		Size = UDim2.fromOffset(190, 22),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
	}, tabCell)

	local listCell = gcell(130, 6)

	local listFrame = make("ScrollingFrame", {
		Size = UDim2.fromOffset(190, 130),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.navy,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, listCell)

	make("UIListLayout", {
		Padding = UDim.new(0, 3),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, listFrame)

	-- server info view (same look as the INFO box on the gun panel)
	local infoView = make("Frame", {
		Size = UDim2.fromOffset(190, 130),
		BackgroundTransparency = 1,
		Visible = false,
	}, listCell)

	chamfer(infoView, 190, 130, 8, N, 1.5, N_DK, 0.25)

	text(infoView, "INFO", 9, C.navy, 8, 3, 40, 10)
	local il4 = text(infoView, "PUBLIC   UP 00:00:00", 9, DIM_N, 50, 3, 132, 10, RIGHT)

	-- game icon
	rect(infoView, 9, 17, 50, 50, N)
	local ilIcon = make("ImageLabel", {
		Position = UDim2.fromOffset(10, 18),
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = N_DK,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Crop,
		Image = "rbxthumb://type=GameIcon&id=" .. tostring(game.GameId) .. "&w=150&h=150",
	}, infoView)

	local il1 = text(infoView, "GAME", 11, N:Lerp(WHITE, 0.45), 66, 17, 116, 16, LEFT, TITLE)
	local il2 = text(infoView, "PLAYERS --", 10, WHITE, 66, 35, 116, 12)

	-- player count bar
	rect(infoView, 66, 49, 112, 4, N_DK)
	local ilFill = rect(infoView, 66, 49, 0, 4, C.navy)

	local ilPing = text(infoView, "PING -- MS", 10, WHITE, 66, 56, 80, 12)

	-- signal bars (colour follows ping)
	local ilSig = {}
	for i = 1, 4 do
		ilSig[i] = rect(infoView, 150 + (i - 1) * 7, 68 - i * 3, 5, i * 3, N_DK)
	end

	rect(infoView, 10, 74, 170, 1, N_MID)

	local il3 = text(infoView, "PLACE --", 10, DIM_N, 10, 79, 170, 12)

	text(infoView, "SERVER ID", 8, C.navy, 10, 95, 70, 10)
	text(infoView, "TAP TO COPY", 8, DIM_N, 90, 95, 80, 10, RIGHT)

	local il5 = make("TextButton", {
		Position = UDim2.fromOffset(10, 106),
		Size = UDim2.fromOffset(160, 14),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Font = FONT,
		TextSize = 10,
		Text = "--",
		TextColor3 = WHITE,
		TextXAlignment = LEFT,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, infoView)

	-- dropdown options: replace the list area while the dropdown is open
	local optionsView = make("Frame", {
		Size = UDim2.fromOffset(190, 130),
		BackgroundTransparency = 1,
		Visible = false,
	}, listCell)

	chamfer(optionsView, 190, 130, 8, N, 1.5, N_DK, 0.25)

	for index, name in ipairs(TAB_ORDER) do
		local y = 10 + (index - 1) * 29

		local fill = rect(optionsView, 10, y, 170, 25, N_DK, 0.1)
		rect(optionsView, 10, y, 3, 25, C.navy)

		local button = make("TextButton", {
			Position = UDim2.fromOffset(13, y),
			Size = UDim2.fromOffset(167, 25),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Font = FONT,
			TextSize = 11,
			Text = "  " .. TAB_LABEL[name],
			TextColor3 = DIM_N,
			TextXAlignment = LEFT,
		}, optionsView)

		tabUI[name] = { fill = fill, button = button }
	end

	setDrop = function(open)
		dropOpen = open
		optionsView.Visible = open
		dropArrow.Text = open and "^" or "V"

		if open then
			listFrame.Visible = false
			infoView.Visible = false
		else
			rebuildList()
		end
	end

	bind(dropBtn.Activated, function()
		setDrop(not dropOpen)
	end)

	local nextInfo = 0

	local function updateGameInfo(t)
		if GT.tab ~= "INFO" or t < nextInfo then return end

		nextInfo = t + 0.5

		local ping = "--"
		local okPing, value = pcall(function()
			return player:GetNetworkPing()
		end)

		if okPing and type(value) == "number" then
			ping = tostring(math.floor(value * 1000 + 0.5))
		end

		local up = math.floor(Workspace.DistributedGameTime)
		local kind = game.PrivateServerId ~= "" and "PRIVATE" or "PUBLIC"
		local jobId = game.JobId ~= "" and game.JobId or "STUDIO / LOCAL"

		local count = #Players:GetPlayers()
		local maxPlayers = math.max(Players.MaxPlayers, 1)

		il1.Text = string.upper(tostring(GT.currentName or game.Name))
		il2.Text = string.format("PLAYERS %d/%d", count, Players.MaxPlayers)
		ilFill.Size = UDim2.fromOffset(112 * math.clamp(count / maxPlayers, 0, 1), 4)
		ilPing.Text = "PING " .. ping .. " MS"

		local pv = tonumber(ping)
		local bars = 0

		if pv then
			bars = pv < 60 and 4 or (pv < 110 and 3 or (pv < 180 and 2 or 1))
		end

		local sigColor = bars >= 3 and C.navy or (bars == 2 and Color3.fromRGB(190, 190, 190) or R_HI)

		for index, bar in ipairs(ilSig) do
			bar.BackgroundColor3 = index <= bars and sigColor or N_DK
		end

		il3.Text = "PLACE " .. tostring(game.PlaceId)
		il4.Text = string.format("%s   UP %02d:%02d:%02d", kind, math.floor(up / 3600), math.floor(up / 60) % 60, up % 60)
		il5.Text = jobId
	end

	bind(il5.Activated, function()
		local copy = setclipboard or toclipboard or set_clipboard
		local jobId = game.JobId ~= "" and game.JobId or nil

		if not jobId then
			toast("NO SERVER ID", R_HI)
			return
		end

		if copy then
			local ok = pcall(copy, jobId)
			toast(ok and "SERVER ID COPIED" or "COPY FAILED", ok and N or R_HI)
		else
			toast("CLIPBOARD NOT SUPPORTED", R_HI)
		end
	end)

	local function clearRows()
		for _, child in ipairs(listFrame:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function addRow(order, entry, stat)
		local selected = GT.target and GT.target.placeId == entry.placeId

		local row = make("Frame", {
			LayoutOrder = order,
			Size = UDim2.fromOffset(172, 20),
			BackgroundColor3 = selected and N_MID or N_DK,
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
		}, listFrame)

		rect(row, 0, 0, 3, 20, selected and WHITE or C.navy)

		local pick = make("TextButton", {
			Position = UDim2.fromOffset(3, 0),
			Size = UDim2.fromOffset(118, 20),
			BackgroundTransparency = 1,
			AutoButtonColor = false,
			Font = FONT,
			TextSize = 10,
			Text = " " .. string.upper(tostring(entry.name or entry.placeId)),
			TextColor3 = WHITE,
			TextXAlignment = LEFT,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, row)

		text(row, stat or "", 8, DIM_N, 121, 0, 49, 20, RIGHT)

		pick.Activated:Connect(function()
			input.Text = tostring(entry.name or entry.placeId)
			selectTarget(entry.placeId, entry.name)
			toast("TARGET // " .. string.upper(tostring(entry.name or entry.placeId)), C.navy)
		end)

	end

	rebuildList = function()
		clearRows()

		local tab = GT.tab

		infoView.Visible = tab == "INFO" and not dropOpen
		listFrame.Visible = tab ~= "INFO" and not dropOpen

		if tab == "INFO" then
			nextInfo = 0
			return
		end

		local entries
		local emptyText

		if tab == "RECENT" then
			entries = store.recent
			emptyText = "NO RECENT GAMES YET"
		elseif tab == "FAVS" then
			entries = store.favorites
			emptyText = "NO FAVORITES YET"
		else
			entries = GT.results
			emptyText = GT.note or "TYPE A NAME + ENTER TO SEARCH"
		end

		if #entries == 0 then
			make("TextLabel", {
				LayoutOrder = 1,
				Size = UDim2.fromOffset(172, 24),
				BackgroundTransparency = 1,
				Font = FONT,
				TextSize = 10,
				Text = emptyText,
				TextColor3 = DIM_N,
				TextWrapped = true,
			}, listFrame)

			return
		end

		for index, entry in ipairs(entries) do
			local stat = ""

			if tab == "RECENT" then
				stat = timeAgo(entry.t)
			elseif tab == "FIND" then
				stat = entry.stat and (short(entry.stat) .. " IN") or ""
			end

			addRow(index, entry, stat)
		end
	end

	setGTab = function(name)
		GT.tab = name
		dropValue.Text = TAB_LABEL[name] or name

		for tabName, ui in pairs(tabUI) do
			local on = tabName == name

			ui.fill.BackgroundColor3 = on and N_MID or N_DK
			ui.button.TextColor3 = on and WHITE or DIM_N
		end

		setDrop(false)
		rebuildList()
	end

	for name, ui in pairs(tabUI) do
		bind(ui.button.Activated, function()
			setGTab(name)
		end)
	end

	local function submitInput()
		local q = input.Text:match("^%s*(.-)%s*$") or ""

		if q == "" then return end

		local id = q:match("^%d+$") or q:match("roblox%.com/games/(%d+)")

		if id then
			selectTarget(tonumber(id))
			toast("TARGET SET // " .. id, C.navy)
			return
		end

		GT.results = {}
		GT.note = "SEARCHING..."
		setGTab("FIND")

		searchGames(q, function(results)
			GT.results = results
			GT.note = #results == 0 and "NO RESULTS (SEARCH MAY BE BLOCKED)" or nil

			if GT.tab == "FIND" then
				rebuildList()
			end
		end)
	end

	bind(input.FocusLost, function(enterPressed)
		if enterPressed then
			submitInput()
		end
	end)

	-- the game you are in right now counts as a visited game
	task.spawn(function()
		local ok, product = pcall(function()
			return MarketplaceService:GetProductInfo(game.PlaceId)
		end)

		local name = (ok and type(product) == "table" and product.Name) or game.Name

		GT.currentName = name

		if game.PlaceId ~= 0 then
			addRecent(game.PlaceId, name)

			if GT.tab == "RECENT" then
				rebuildList()
			end
		end
	end)

	setGTab("RECENT")
	refreshCard()

	-----------------------------------------------------------------
	-- tab switching (header buttons)
	-----------------------------------------------------------------

	local currentTab = "INTERDIMENSIONAL"

	local function setTab(which)
		currentTab = which

		-- while OUTERDIMENSIONAL is open the interdimensional panel stays disabled
		state.outerTab = which == "OUTERDIMENSIONAL"

		panel.Visible = which == "INTERDIMENSIONAL"
		gpanel.Visible = which == "OUTERDIMENSIONAL"

		indMain.Visible = which == "INTERDIMENSIONAL"
		indGame.Visible = which == "OUTERDIMENSIONAL"
		indMain.BackgroundColor3 = C.red
		indGame.BackgroundColor3 = C.navy

		tabMainBtn.TextColor3 = which == "INTERDIMENSIONAL" and WHITE or R:Lerp(WHITE, 0.3)
		tabGameBtn.TextColor3 = which == "OUTERDIMENSIONAL" and WHITE or N:Lerp(WHITE, 0.3)

		local shown = which == "INTERDIMENSIONAL" and panel or gpanel

		shown.Position = UDim2.fromOffset(-18, HH + 4)

		TweenService:Create(
			shown,
			TweenInfo.new(0.24, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Position = UDim2.fromOffset(0, HH + 4) }
		):Play()

		if dropOpen then
			setDrop(false)
		end

		if which == "OUTERDIMENSIONAL" then
			nextInfo = 0
			rebuildList()
		end

		-- same gun + body switch animation the mode change uses
		if equipped and currentGun then
			if playAnim then
				playAnim("Switch")
			end

			cue("Equip", currentGun.handle)
			currentGun.boot()
		end
	end

	bind(tabMainBtn.Activated, function()
		setTab("INTERDIMENSIONAL")
	end)

	bind(tabGameBtn.Activated, function()
		setTab("OUTERDIMENSIONAL")
	end)

	setTab("INTERDIMENSIONAL")

	-----------------------------------------------------------------
	-- teleport window  (set points, jump to them)
	-----------------------------------------------------------------

	local WW, WH = 306, 272

	local window = make("Frame", {
		Name = "TeleportWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WW, WH),
		BackgroundTransparency = 1,
		Active = true,
		Visible = false,
	}, gui)

	local windowScale = make("UIScale", {}, window)

	-- the gun screen reads this to switch to SERVER INFO while the panel is open
	state.teleportWindow = window

	rect(window, 0, 0, WW, WH, BG, 0.06)
	brackets(window, WW, WH, C.red, 10, 2)

	local wHead = make("Frame", {
		Size = UDim2.fromOffset(WW, 38),
		BackgroundTransparency = 1,
	}, window)

	text(wHead, "TELEPORT", 11, R_HI, 16, 0, 220, 38, LEFT, TITLE)
	makeDraggable(wHead, window)

	rect(window, 14, 38, WW - 28, 1, C.redMid)
	rect(window, 14, 37, 70, 3, C.red)

	-- close button
	local closeHolder = make("Frame", {
		Position = UDim2.fromOffset(WW - 42, 7),
		Size = UDim2.fromOffset(26, 24),
		BackgroundTransparency = 1,
	}, window)
	rect(closeHolder, 0, 0, 26, 24, R_DK, 0.2)
	brackets(closeHolder, 26, 24, C.red, 6, 1.5)

	local closeBtn = make("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 14,
		Text = "X",
		TextColor3 = R_HI,
	}, closeHolder)

	local function windowButton(label, x, y, w, accent, dark)
		local holder, button = slantButton(window, label, w, 30, accent, dark)
		holder.Position = UDim2.fromOffset(x, y)
		return button
	end

	-- three save slots: SET TP / TP TO SET
	local setBtns = {}
	local tpBtns = {}

	for i = 1, 3 do
		local y = 50 + (i - 1) * 36
		setBtns[i] = windowButton("SET TP " .. i, 14, y, 128, R, R_DK)
		tpBtns[i] = windowButton("TP TO SET " .. i, 152, y, 140, N, N_DK)
	end

	rect(window, 14, 160, 278, 1, C.redMid)

	local undoBtn = windowButton("UNDO TP", 14, 168, 128, N, N_DK)
	local clearPointsBtn = windowButton("CLEAR POINTS", 152, 168, 140, R, R_DK)
	local beaconBtn = windowButton("BEACONS: ON", 14, 204, 278, N, N_DK)

	rect(window, 14, 242, 278, 1, C.redMid)
	local statusLabel = text(window, "", 10, C.navy, 14, 249, 278, 14)

	local function setStatus(message, color)
		statusLabel.Text = "/// " .. tostring(message)
		statusLabel.TextColor3 = color or C.navy
	end

	-----------------------------------------------------------------
	-- teleport logic
	-----------------------------------------------------------------

	local SLOT_COLORS = { RED, NAVY_HI, RED_HI }

	local slots = {}        -- saved CFrames
	local beacons = {}      -- world markers for saved slots
	local beaconsOn = true
	local undoCF

	local function getRoot()
		local character = player.Character
		return character and character:FindFirstChild("HumanoidRootPart")
	end

	local function jumpTo(cf, color)
		local root = getRoot()
		if not root then return false end

		color = color or N

		undoCF = root.CFrame

		burstAt(root.Position, color, 30)

		root.CFrame = cf
		root.AssemblyLinearVelocity = V(0, 0, 0)

		burstAt(cf.Position, color, 30)
		cueAt("Teleport", cf.Position)
		warp(color)

		return true
	end

	-- opens a portal pair instead of jumping (falls back to jumpTo if disabled)
	local function goTo(cf, color)
		if not CONFIG.PortalTeleport then
			return jumpTo(cf, color)
		end

		local root = getRoot()
		if not root then return false end

		undoCF = root.CFrame
		return openPortalTo(cf, color)
	end

	-- beacons ------------------------------------------------------

	local function removeBeacon(i)
		if beacons[i] then
			beacons[i].folder:Destroy()
			beacons[i] = nil
		end
	end

	local function makeBeacon(i, cf)
		removeBeacon(i)

		local color = SLOT_COLORS[i]
		local position = cf.Position

		local folder = Instance.new("Folder")
		folder.Name = "Beacon_" .. i

		local function part(size, transparency)
			local p = Instance.new("Part")
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			p.Material = Enum.Material.Neon
			p.Color = color
			p.Size = size
			p.Transparency = transparency
			p.Parent = folder
			return p
		end

		local pillar = part(V(0.5, 7, 0.5), 0.5)
		pillar.Position = position + V(0, 1.5, 0)

		local ring = part(V(4, 0.25, 4), 0.2)
		ring.Position = position - V(0, 2.6, 0)

		local ring2 = part(V(2.4, 0.25, 2.4), 0.2)
		ring2.Position = position - V(0, 2.6, 0)

		local board = Instance.new("BillboardGui")
		board.Size = UDim2.fromOffset(110, 26)
		board.StudsOffset = V(0, 4.8, 0)
		board.AlwaysOnTop = true
		board.Adornee = pillar
		board.Parent = pillar

		local tag = Instance.new("TextLabel")
		tag.Size = UDim2.fromScale(1, 1)
		tag.BackgroundTransparency = 1
		tag.Font = FONT
		tag.TextSize = 16
		tag.Text = "TP POINT " .. i
		tag.TextColor3 = WHITE
		tag.TextStrokeTransparency = 0.4
		tag.TextStrokeColor3 = color
		tag.Parent = board

		folder.Parent = beaconsOn and portalFolder or nil

		beacons[i] = {
			folder = folder,
			pillar = pillar,
			ring = ring,
			ring2 = ring2,
			position = position,
		}
	end

	-- buttons -------------------------------------------------------

	for i = 1, 3 do
		bind(setBtns[i].Activated, function()
			local root = getRoot()
			if not root then return end

			slots[i] = root.CFrame
			makeBeacon(i, root.CFrame)

			burstAt(root.Position, SLOT_COLORS[i], 25)
			cueAt("Open", root.Position)

			toast("TP POINT " .. i .. " SAVED", SLOT_COLORS[i])
			setStatus("POINT " .. i .. " SET AT YOUR POSITION", C.navy)
		end)

		bind(tpBtns[i].Activated, function()
			if not slots[i] then
				toast("NO POINT " .. i .. " SET", R_HI)
				setStatus("PRESS SET TP " .. i .. " FIRST", R_HI)
				return
			end

			if goTo(slots[i], SLOT_COLORS[i]) then
				toast("PORTAL OPENED // POINT " .. i, SLOT_COLORS[i])
			end
		end)
	end

	bind(undoBtn.Activated, function()
		if not undoCF then
			toast("NOTHING TO UNDO", R_HI)
			return
		end

		if goTo(undoCF, C.navy) then
			toast("PORTAL OPENED // BACK", C.navy)
		end
	end)

	bind(clearPointsBtn.Activated, function()
		for i = 1, 3 do
			slots[i] = nil
			removeBeacon(i)
		end

		toast("POINTS CLEARED", R_HI)
		setStatus("ALL SAVED POINTS REMOVED", R_HI)
	end)

	bind(beaconBtn.Activated, function()
		beaconsOn = not beaconsOn
		beaconBtn.Text = beaconsOn and "BEACONS: ON" or "BEACONS: OFF"

		for _, beacon in pairs(beacons) do
			beacon.folder.Parent = beaconsOn and portalFolder or nil
		end
	end)

	-- animate beacons -------------------------------------------------

	bind(RunService.Heartbeat, function()
		local now = os.clock()

		for index, beacon in pairs(beacons) do
			beacon.ring.CFrame = CFrame.new(beacon.ring.Position) * CFrame.Angles(0, now * 2, 0)
			beacon.ring2.CFrame = CFrame.new(beacon.ring2.Position) * CFrame.Angles(0, -now * 3, 0)
			beacon.pillar.Transparency = 0.45 + 0.15 * math.sin(now * 3 + index)
		end
	end)

	local function setWindowOpen(open)
		if open then
			local count = 0

			for i = 1, 3 do
				if slots[i] then
					count += 1
				end
			end

			setStatus(count .. " OF 3 POINTS SAVED", DIM)
		end

		window.Visible = open
	end

	bind(pointsBtn.Activated, function()
		setWindowOpen(not window.Visible)
	end)

	bind(closeBtn.Activated, function()
		setWindowOpen(false)
	end)

	-----------------------------------------------------------------
	-- players window  (tap a name to open a portal to that player)
	-----------------------------------------------------------------

	local PWW, PWH = 270, 300

	local pwin = make("Frame", {
		Name = "PlayersWindow",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 36, 0.5, 18),
		Size = UDim2.fromOffset(PWW, PWH),
		BackgroundTransparency = 1,
		Active = true,
		Visible = false,
	}, gui)

	local pwinScale = make("UIScale", {}, pwin)

	rect(pwin, 0, 0, PWW, PWH, BG, 0.06)
	brackets(pwin, PWW, PWH, C.red, 10, 2)

	local pHead = make("Frame", {
		Size = UDim2.fromOffset(PWW, 38),
		BackgroundTransparency = 1,
	}, pwin)

	text(pHead, "PLAYERS", 11, R_HI, 16, 0, 190, 38, LEFT, TITLE)
	makeDraggable(pHead, pwin)

	rect(pwin, 14, 38, PWW - 28, 1, C.redMid)
	rect(pwin, 14, 37, 70, 3, C.red)

	local pCloseHolder = make("Frame", {
		Position = UDim2.fromOffset(PWW - 42, 7),
		Size = UDim2.fromOffset(26, 24),
		BackgroundTransparency = 1,
	}, pwin)
	rect(pCloseHolder, 0, 0, 26, 24, R_DK, 0.2)
	brackets(pCloseHolder, 26, 24, C.red, 6, 1.5)

	local pCloseBtn = make("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 14,
		Text = "X",
		TextColor3 = R_HI,
	}, pCloseHolder)

	-- search box (type a name or display name to filter the list)
	local searchQuery = ""

	local searchHolder = make("Frame", {
		Position = UDim2.fromOffset(14, 46),
		Size = UDim2.fromOffset(PWW - 28, 26),
		BackgroundTransparency = 1,
	}, pwin)

	rect(searchHolder, 0, 0, PWW - 28, 26, N_DK, 0.2)
	brackets(searchHolder, PWW - 28, 26, C.navy, 5, 1.5)

	local lens = make("Frame", {
		Position = UDim2.fromOffset(9, 6),
		Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
	}, searchHolder)
	make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, lens)
	stroke(lens, C.navy, 2)

	local lensHandle = rect(searchHolder, 17, 16, 6, 2, C.navy)
	lensHandle.Rotation = 45

	local searchBox = make("TextBox", {
		Position = UDim2.fromOffset(28, 0),
		Size = UDim2.fromOffset(PWW - 28 - 28 - 24, 26),
		BackgroundTransparency = 1,
		ClearTextOnFocus = false,
		Font = FONT,
		TextSize = 11,
		Text = "",
		PlaceholderText = "SEARCH PLAYERS",
		PlaceholderColor3 = DIM_N,
		TextColor3 = WHITE,
		TextXAlignment = LEFT,
	}, searchHolder)

	local searchClear = make("TextButton", {
		Position = UDim2.fromOffset(PWW - 28 - 24, 3),
		Size = UDim2.fromOffset(20, 20),
		BackgroundTransparency = 1,
		Font = FONT,
		TextSize = 12,
		Text = "X",
		TextColor3 = R_HI,
		Visible = false,
	}, searchHolder)

	local playerList = make("ScrollingFrame", {
		Position = UDim2.fromOffset(14, 78),
		Size = UDim2.fromOffset(PWW - 28, PWH - 78 - 34),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.red,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	}, pwin)

	make("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, playerList)

	rect(pwin, 14, PWH - 28, PWW - 28, 1, C.redMid)
	local pStatus = text(pwin, "", 10, C.navy, 14, PWH - 22, PWW - 28, 14)

	local function setPStatus(message, color)
		pStatus.Text = "/// " .. tostring(message)
		pStatus.TextColor3 = color or C.navy
	end

	local function teleportToPlayer(target)
		local character = target and target.Character
		local theirRoot = character and character:FindFirstChild("HumanoidRootPart")

		if not theirRoot then
			toast("PLAYER UNAVAILABLE", R_HI)
			setPStatus("THAT PLAYER HAS NO CHARACTER", R_HI)
			return
		end

		local look = V(theirRoot.CFrame.LookVector.X, 0, theirRoot.CFrame.LookVector.Z)

		if look.Magnitude < 0.01 then
			look = Vector3.zAxis
		end

		look = look.Unit

		-- destination: 4 studs behind them, facing the same way
		local position = theirRoot.Position - look * 4
		local destination = CFrame.lookAt(position, position + look)

		if goTo(destination, C.navy) then
			toast("PORTAL OPENED // " .. string.upper(target.DisplayName), C.navy)
			setPStatus("PORTAL TO " .. string.upper(target.DisplayName), C.navy)
		end
	end

	local function rebuildPlayers()
		for _, child in ipairs(playerList:GetChildren()) do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end

		local others = {}

		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and other.Parent then
				table.insert(others, other)
			end
		end

		table.sort(others, function(a, b)
			return string.lower(a.DisplayName) < string.lower(b.DisplayName)
		end)

		-- search filter (matches display name or username)
		local total = #others

		if searchQuery ~= "" then
			local matches = {}

			for _, other in ipairs(others) do
				local dn = string.lower(other.DisplayName)
				local un = string.lower(other.Name)

				if string.find(dn, searchQuery, 1, true) or string.find(un, searchQuery, 1, true) then
					table.insert(matches, other)
				end
			end

			others = matches
		end

		for index, other in ipairs(others) do
			local _, button = slantButton(
				playerList,
				string.upper(other.DisplayName),
				232, 28, N, N_DK, nil, index
			)

			button.TextTruncate = Enum.TextTruncate.AtEnd

			bind(button.Activated, function()
				teleportToPlayer(other)
			end)
		end

		if total == 0 then
			setPStatus("NO OTHER PLAYERS IN SERVER", DIM)
		elseif searchQuery ~= "" then
			if #others == 0 then
				setPStatus("NO MATCH FOR " .. string.upper(searchQuery), R_HI)
			else
				setPStatus(#others .. " OF " .. total .. " MATCH", C.navy)
			end
		else
			setPStatus(#others .. " PLAYER" .. (#others == 1 and "" or "S") .. " ONLINE", DIM)
		end
	end

	bind(searchBox:GetPropertyChangedSignal("Text"), function()
		searchQuery = string.lower((string.gsub(searchBox.Text, "^%s*(.-)%s*$", "%1")))
		searchClear.Visible = searchBox.Text ~= ""
		rebuildPlayers()
	end)

	bind(searchClear.Activated, function()
		searchBox.Text = ""
	end)

	local function setPlayersOpen(open)
		if open then
			rebuildPlayers()
		end

		pwin.Visible = open
	end

	bind(playersBtn.Activated, function()
		setPlayersOpen(not pwin.Visible)
	end)

	bind(pCloseBtn.Activated, function()
		setPlayersOpen(false)
	end)

	bind(Players.PlayerAdded, function()
		if pwin.Visible then
			task.delay(0.2, rebuildPlayers)
		end
	end)

	bind(Players.PlayerRemoving, function()
		if pwin.Visible then
			task.delay(0.2, rebuildPlayers)
		end
	end)

	-- keyboard shortcuts for the two windows
	bind(UserInputService.InputBegan, function(input, gameProcessed)
		if gameProcessed then return end
		if not equipped then return end
		if state.outerTab then return end

		if input.KeyCode == Enum.KeyCode.G then
			setWindowOpen(not window.Visible)
		elseif input.KeyCode == Enum.KeyCode.H then
			setPlayersOpen(not pwin.Visible)
		end
	end)

	-----------------------------------------------------------------
	-- crosshair  (lock-on brackets)
	-----------------------------------------------------------------

	local crosshair = make("Frame", {
		Name = "Crosshair",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(64, 64),
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)

	local xhParts = brackets(crosshair, 64, 64, R_HI, 14, 2)
	table.insert(xhParts, rect(crosshair, 31, 25, 2, 14, R_HI))
	table.insert(xhParts, rect(crosshair, 25, 31, 14, 2, R_HI))

	-----------------------------------------------------------------
	-- scaling for small screens
	-----------------------------------------------------------------

	local function applyScale()
		local camera = Workspace.CurrentCamera
		if not camera then return end

		dockScale.Scale = math.clamp(camera.ViewportSize.Y / 480, 0.5, 1)
		windowScale.Scale = math.clamp(camera.ViewportSize.Y / 340, 0.45, 1)
		pwinScale.Scale = math.clamp(camera.ViewportSize.Y / 380, 0.5, 1)
	end

	applyScale()

	if Workspace.CurrentCamera then
		bind(Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"), applyScale)
	end

	-----------------------------------------------------------------
	-- refresh + update loop
	-----------------------------------------------------------------

	local MODE_INFO = {
		LINK  = { desc = "A <> B PORTAL PAIR", color = R_HI, line = C.red },
		BLINK = { desc = "INSTANT JUMP", color = C.navy, line = C.navy },
	}

	refreshUI = function()
		local name = MODES[state.mode]
		local data = MODE_INFO[name]

		modeValue.Text = name
		modeValue.TextColor3 = data.color
		modeDesc.Text = data.desc
		recolor(infoLines, data.line)

		linkRow.Visible = name == "LINK"
		blinkUI.holder.Visible = name == "BLINK"
	end

	local lastSlow, lastBlinkAnim = 0, 0

	bind(RunService.RenderStepped, function()
		local t = os.clock()

		if dock.Visible and gpanel.Visible then
			updateGameInfo(t)

			if window.Visible then window.Visible = false end
			if pwin.Visible then pwin.Visible = false end
		end

		if dock.Visible and panel.Visible then
			local slow = t - lastSlow >= 1 / math.max(CONFIG.Performance.HudFps, 1)

			if slow then
				lastSlow = t
			end

			local linkMode = MODES[state.mode] == "LINK"

			if slow then
				linkRow.Visible = linkMode
				blinkUI.holder.Visible = not linkMode
			end

			if linkMode then
				for index = 1, 2 do
					local portal = portals[index]
					local ui = slotUI[index]
					local on = portal ~= nil and portal.alive == true

					if on then
						ui.grad.Rotation = (t * 160 + index * 90) % 360
					end

					if slow then
						ui.status.Text = on and "ACTIVE" or "OFFLINE"
						ui.status.TextColor3 = on and ui.c1:Lerp(WHITE, 0.4) or DIM
						ui.stroke.Color = on and WHITE or ui.offColor
						ui.grad.Enabled = on

						-- which slot the next shot goes to
						local picked = state.nextSlot == index

						ui.sel.Visible = picked
						recolor(ui.selParts, ui.c1:Lerp(WHITE, 0.35))

						if picked then
							ui.label.Text = "SELECTED"
							ui.label.TextColor3 = WHITE
						else
							ui.label.Text = index == 1 and "PORTAL A" or "PORTAL B"
							ui.label.TextColor3 = DIM
						end
					end
				end
			elseif t - lastBlinkAnim >= 1 / math.max(CONFIG.Performance.BlinkFps, 1) then
				lastBlinkAnim = t
				blinkUI.animate(t)
			end

			if slow then
				-- charge bar: same colour as the charge cells on the gun model
				local last = currentGun and currentGun.lastShot or -10
				local frac = math.clamp((t - last) / (CONFIG.FireDelay + 0.35), 0, 1)
				local lit = math.floor(frac * #chargeSegs + 0.001)

				local chargeColor = WHITE
				local chargeOff = Color3.fromRGB(34, 34, 34)

				for index, seg in ipairs(chargeSegs) do
					seg.BackgroundColor3 = index <= lit and chargeColor or chargeOff
				end

				chargeTitle.TextColor3 = WHITE
				chargeStatus.TextColor3 = WHITE
				chargeStatus.Text = frac >= 1 and "READY" or (math.floor(frac * 100) .. "%")
			end
		end

		if crosshair.Visible then
			local tint = C.red

			if MODES[state.mode] == "BLINK" or state.nextSlot == 2 then
				tint = C.navy
			end

			recolor(xhParts, tint)
		end
	end)

	return {
		gui = gui,
		panel = dock,
		crosshair = crosshair,
		closeWindow = function()
			setWindowOpen(false)
			setPlayersOpen(false)
		end,
	}
end

local UI = buildUI()
local gui = UI.gui
local panel = UI.panel
local crosshair = UI.crosshair

---------------------------------------------------------------------
-- LIGHTING / TELEPORT EFFECTS
---------------------------------------------------------------------

applyTint = function(on)
end

function warp(color)
	if playAnim then
		playAnim("Teleport")
	end
end

function burstAt(position, color, count)
end

---------------------------------------------------------------------
-- WORN ACCESSORIES
-- The gun and the portal are YOUR OWN avatar accessories (the Nano
-- Blaster waist item and the Glitched Portal back item). The script
-- finds them on your character, lets go of their welds and drives their
-- Handle every frame. Because the Handle belongs to your character and
-- you own its physics, other players see it move too.
---------------------------------------------------------------------

if CONFIG.Performance.BoostSimulation then
	pcall(function()
		sethiddenproperty(player, "SimulationRadius", math.huge)
		sethiddenproperty(player, "MaximumSimulationRadius", math.huge)
	end)
end

local ORB_RED_DEFAULT  = Color3.fromRGB(190, 40, 45)
local ORB_NAVY_DEFAULT = Color3.fromRGB(85, 125, 225)

local wornObjects = {}   -- everything we detached, so cleanup can put it back

local function sizeAxes(size)
	local axes = { { V(1, 0, 0), size.X }, { V(0, 1, 0), size.Y }, { V(0, 0, 1), size.Z } }

	table.sort(axes, function(a, b)
		return a[2] > b[2]
	end)

	return axes   -- [1] = longest, [3] = shortest
end

-- rotation that turns the local direction "axis" into -Z
local function alignAxisToNegZ(axis)
	local target = V(0, 0, -1)
	local d = axis:Dot(target)

	if d > 0.9999 then
		return CFrame.new()
	end

	if d < -0.9999 then
		return CFrame.Angles(0, math.pi, 0)
	end

	return CFrame.fromAxisAngle(axis:Cross(target).Unit, math.acos(d))
end

-- The other end of a joint (Weld / Motor6D / WeldConstraint / Constraint)
-- as seen from "part", or nil.
local function jointOther(joint, part)
	if joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
		if joint.Part0 == part then return joint.Part1 end
		if joint.Part1 == part then return joint.Part0 end
	elseif joint:IsA("Constraint") then
		local a0, a1 = joint.Attachment0, joint.Attachment1
		local p0, p1 = a0 and a0.Parent, a1 and a1.Parent

		if p0 == part then return p1 end
		if p1 == part then return p0 end
	end

	return nil
end

-- true while the part is still physically tied to your character.
-- Moving a part in that state drags YOU with it (that was the "flying").
local function connectedToCharacter(part)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	if not root or not part.Parent then return false end

	local ok, result = pcall(function()
		return part.AssemblyRootPart == root.AssemblyRootPart
	end)

	return ok and result == true
end

local function makeObj(handle, owner, localOnly)
	local obj = {
		handle = handle,
		owner = owner,
		localOnly = localOnly,
		extras = {},
		saved = {},
		hiddenLocal = false,
		detached = false,
		size = handle.Size,
		origTransparency = handle.Transparency,
		lastCF = nil,
		stuckFrames = 0,
	}

	-- every part of the accessory (not only the Handle) must be ghost-like and
	-- weightless, otherwise it shoves / flings your character when it moves
	local softParts = {}

	local function collectSoft()
		table.clear(softParts)
		table.insert(softParts, handle)

		for _, d in ipairs((owner or handle):GetDescendants()) do
			if d:IsA("BasePart") and d ~= handle then
				table.insert(softParts, d)
			end
		end
	end

	local function makeSoft()
		for _, part in ipairs(softParts) do
			if part.Parent then
				if part.CanCollide then part.CanCollide = false end
				if part.CanTouch then part.CanTouch = false end
				if not part.Massless then part.Massless = true end
			end
		end
	end

	local function isOwn(part)
		return owner ~= nil and (part == owner or part:IsDescendantOf(owner))
	end

	-- every joint that ties this accessory to something that is NOT the accessory
	-- (your body). Looks at all parts, not only the Handle.
	local function externalJoints()
		local list = {}

		for _, part in ipairs(softParts) do
			if part.Parent then
				local ok, joints = pcall(function()
					return part:GetJoints()
				end)

				if ok then
					for _, joint in ipairs(joints) do
						local other = jointOther(joint, part)

						if other and other:IsA("BasePart") and not isOwn(other) then
							table.insert(list, { joint = joint, other = other })
						end
					end
				end
			end
		end

		return list
	end

	pcall(collectSoft)

	-- remember what holds it to your body (works for Weld, Motor6D and WeldConstraint)
	local anchorPart, anchorRel, origJoint

	if not localOnly then
		local first = externalJoints()[1]

		if first then
			anchorPart = first.other

			local j = first.joint

			if j:IsA("JointInstance") then
				origJoint = { kind = "Weld", p0 = j.Part0, p1 = j.Part1, c0 = j.C0, c1 = j.C1 }
			elseif j:IsA("WeldConstraint") then
				origJoint = { kind = "WeldConstraint", p0 = j.Part0, p1 = j.Part1 }
			end
		else
			local character = player.Character
			anchorPart = character and character:FindFirstChild("HumanoidRootPart")
		end

		if anchorPart then
			anchorRel = anchorPart.CFrame:ToObjectSpace(handle.CFrame)
		end
	end

	-- where the accessory sits when worn normally (waist / back)
	function obj.homeCF()
		if localOnly then
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")

			return root and root.CFrame * CFrame.new(1, -0.9, 0.4) or nil
		end

		if anchorPart and anchorPart.Parent and anchorRel then
			return anchorPart.CFrame * anchorRel
		end

		return nil
	end

	function obj.detach()
		pcall(collectSoft)
		pcall(makeSoft)

		handle.CanCollide = false
		handle.CanTouch = false
		handle.CanQuery = false
		handle.Massless = true

		if localOnly then
			handle.Anchored = true
			obj.detached = true
			return
		end

		handle.Anchored = false

		pcall(function()
			handle.CustomPhysicalProperties = PhysicalProperties.new(0.001, 0, 0, 0, 0)
		end)

		-- cut ONLY the joints that tie it to your avatar (welds between the
		-- accessory's own parts stay, so multi-part accessories keep together)
		for _, entry in ipairs(externalJoints()) do
			pcall(function()
				entry.joint:Destroy()
			end)
		end

		-- only count it as free once nothing ties it to your body any more
		obj.detached = #externalJoints() == 0
	end

	function obj.set(cf)
		if not cf or not handle.Parent then return end

		-- something welded it back on (respawn, avatar reload)? cut it again
		if not localOnly and obj.detached and #externalJoints() > 0 then
			obj.detached = false
		end

		if not obj.detached then
			obj.detach()
		end

		if not obj.detached then
			-- still tied to your body: moving it now would drag YOU along
			obj.stuckFrames += 1

			if obj.stuckFrames == 90 and not obj.warned then
				obj.warned = true
				warn("[Portal Device] could not release accessory '" .. (owner or handle).Name
					.. "' from your avatar, so it was left alone.")
			end

			return
		end

		obj.stuckFrames = 0
		obj.lastCF = cf
		handle.CFrame = cf

		if not localOnly then
			handle.AssemblyLinearVelocity = Vector3.zero
			handle.AssemblyAngularVelocity = Vector3.zero
		end
	end

	-- called again on Heartbeat so physics never gets a chance to drift it
	function obj.reapply()
		if not (obj.detached and obj.lastCF and handle.Parent) then return end

		if not localOnly and #externalJoints() > 0 then
			obj.detached = false   -- re-attached: set() will cut it again before moving
			return
		end

		if (handle.Position - obj.lastCF.Position).Magnitude > 0.02 then
			handle.CFrame = obj.lastCF
		end

		if not localOnly and (handle.AssemblyLinearVelocity.Magnitude > 0.5
			or handle.AssemblyAngularVelocity.Magnitude > 0.5) then
			handle.AssemblyLinearVelocity = Vector3.zero
			handle.AssemblyAngularVelocity = Vector3.zero
		end

		makeSoft()
	end

	-- the engine can flip CanCollide back on; this runs before every physics step
	function obj.soften()
		if obj.detached then
			makeSoft()
		end
	end

	-- hides it on YOUR screen only (everybody else still sees it)
	function obj.setLocalHidden(hidden)
		if obj.hiddenLocal == hidden then return end
		obj.hiddenLocal = hidden

		local function visit(inst)
			if inst:IsA("ParticleEmitter") or inst:IsA("Beam") or inst:IsA("Trail")
				or inst:IsA("Light") or inst:IsA("Fire") or inst:IsA("Smoke") or inst:IsA("Sparkles") then
				if hidden then
					obj.saved[inst] = inst.Enabled
					inst.Enabled = false
				elseif obj.saved[inst] ~= nil then
					inst.Enabled = obj.saved[inst]
				end
			elseif inst:IsA("Decal") or inst:IsA("Texture") then
				if hidden then
					obj.saved[inst] = inst.Transparency
					inst.Transparency = 1
				elseif obj.saved[inst] ~= nil then
					inst.Transparency = obj.saved[inst]
				end
			end
		end

		visit(handle)

		for _, d in ipairs(handle:GetDescendants()) do
			pcall(visit, d)
		end

		handle.Transparency = hidden and 1 or obj.origTransparency
	end

	function obj.restore()
		pcall(obj.setLocalHidden, false)

		for _, extra in ipairs(obj.extras) do
			pcall(function()
				extra:Destroy()
			end)
		end

		table.clear(obj.extras)

		if localOnly then
			pcall(function()
				(owner or handle):Destroy()
			end)
		elseif handle.Parent and obj.detached then
			local home = obj.homeCF()

			if home then
				handle.CFrame = home
			end

			if origJoint and origJoint.p0 and origJoint.p1 and origJoint.p0.Parent and origJoint.p1.Parent then
				pcall(function()
					if origJoint.kind == "Weld" then
						local w = Instance.new("Weld")
						w.Name = "AccessoryWeld"
						w.Part0 = origJoint.p0
						w.Part1 = origJoint.p1
						w.C0 = origJoint.c0
						w.C1 = origJoint.c1
						w.Parent = handle
					else
						local w = Instance.new("WeldConstraint")
						w.Part0 = origJoint.p0
						w.Part1 = origJoint.p1
						w.Parent = handle
					end
				end)
			end

			obj.detached = false
		end

		for index = #wornObjects, 1, -1 do
			if wornObjects[index] == obj then
				table.remove(wornObjects, index)
			end
		end
	end

	table.insert(wornObjects, obj)

	return obj
end

local function restoreAllWorn()
	local copy = table.clone(wornObjects)

	for _, obj in ipairs(copy) do
		pcall(obj.restore)
	end
end

local function pruneWorn()
	for index = #wornObjects, 1, -1 do
		local obj = wornObjects[index]

		if not obj.handle or not obj.handle.Parent then
			table.remove(wornObjects, index)
		end
	end
end

bind(RunService.Heartbeat, function()
	for _, obj in ipairs(wornObjects) do
		pcall(obj.reapply)
	end
end)

bind(RunService.Stepped, function()
	for _, obj in ipairs(wornObjects) do
		pcall(obj.soften)
	end
end)

-- score how well a worn accessory matches the config (nil = no match)
local function wornMatches(inst, spec)
	local name = string.lower(inst.Name)

	if spec.ExactName and spec.ExactName ~= "" then
		return string.lower(spec.ExactName) == name and 3 or nil
	end

	for _, word in ipairs(spec.Require or {}) do
		if not string.find(name, string.lower(word), 1, true) then
			return nil
		end
	end

	local score = 1

	for _, word in ipairs(spec.Prefer or {}) do
		if string.find(name, string.lower(word), 1, true) then
			score += 1
		end
	end

	return score
end

-- fallback: load the item locally by asset id (only YOU can see this one)
local function loadLocalAccessory(id)
	local ok, result = pcall(function()
		local objects = game:GetObjects("rbxassetid://" .. tostring(id))
		return objects and objects[1]
	end)

	if not ok or not result then return nil end

	local accessory = result:IsA("Accessory") and result or result:FindFirstChildWhichIsA("Accessory", true)
	local handle = accessory and accessory:FindFirstChild("Handle")

	if not handle or not handle:IsA("BasePart") then return nil end

	accessory.Parent = portalFolder

	return makeObj(handle, accessory, true)
end

-- one pass over the character: returns a worn-accessory object or nil
local function scanWorn(spec)
	local character = player.Character
	if not character then return nil end

	local best, bestScore

	for _, inst in ipairs(character:GetChildren()) do
		if inst:IsA("Accessory") then
			local handle = inst:FindFirstChild("Handle")
			local score = handle and handle:IsA("BasePart") and wornMatches(inst, spec)

			-- only take it once it is really welded onto your avatar. Grabbing it
			-- before the weld exists is what used to fling the character.
			if score and not connectedToCharacter(handle) then
				score = nil
			end

			if score and (not bestScore or score > bestScore) then
				best, bestScore = inst, score
			end
		end
	end

	if best then
		return makeObj(best.Handle, best, false)
	end

	return nil
end

local function acquireAccessory(spec, waitSeconds)
	local deadline = os.clock() + (waitSeconds or 0)

	repeat
		local found = scanWorn(spec)

		if found then return found end
		if os.clock() >= deadline then break end

		task.wait(0.25)
	until false

	if spec.AssetId and spec.AssetId ~= 0 then
		return loadLocalAccessory(spec.AssetId)
	end

	return nil
end

----
-- PORTAL ACCESSORY
---------------------------------------------------------------------

local portalAcc
local portalAccMissAt = -10
local portalAccFocus   -- portal the real accessory follows (set by every teleport)

local function makeTemplate(handle)
	local ok, clone = pcall(function()
		return handle:Clone()
	end)

	if not ok or not clone then return nil end

	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("JointInstance") or d:IsA("Constraint") or d:IsA("WeldConstraint") or d:IsA("BaseScript")
			or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") or d:IsA("Fire")
			or d:IsA("Smoke") or d:IsA("Sparkles") or d:IsA("Light") or d:IsA("Highlight") then
			d:Destroy()
		end
	end

	clone.Anchored = true
	clone.CanCollide = false
	clone.CanQuery = false
	clone.CanTouch = false
	clone.Massless = true
	clone.CastShadow = false

	return clone
end

local function getPortalAcc()
	local character = player.Character

	if portalAcc then
		if portalAcc.handle.Parent and portalAcc.character == character then
			return portalAcc
		end

		portalAcc = nil
	end

	if os.clock() - portalAccMissAt < 3 then return nil end

	local obj = acquireAccessory(CONFIG.Accessories.Portal, 0)

	if not obj then
		portalAccMissAt = os.clock()
		return nil
	end

	obj.character = character
	obj.template = makeTemplate(obj.handle)   -- cloned BEFORE it is hidden / detached

	local axes = sizeAxes(obj.size)

	obj.diameter = math.max(axes[1][2], 0.05)
	obj.rot = alignAxisToNegZ(axes[3][1])   -- thinnest side = the face of the portal

	portalAcc = obj

	return obj
end

-- gives a portal the look of the accessory (returns false if you aren't wearing it)
local function attachPortalAccessory(portal, folder)
	local obj = getPortalAcc()

	if not obj or not obj.template then return false end

	local cfg = CONFIG.Accessories.Portal
	local clone = obj.template:Clone()

	clone.Name = "PortalAccessory"
	clone.Transparency = obj.origTransparency

	local factor = (CONFIG.PortalHeight * (cfg.Fit or 1)) / obj.diameter
	local baseSize = clone.Size
	local meshes = {}

	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("SpecialMesh") and d.MeshType == Enum.MeshType.FileMesh then
			table.insert(meshes, { mesh = d, scale = d.Scale })
		end
	end

	clone.Parent = folder

	-- soft white glow on the accessory (no particles)
	local glow = Instance.new("PointLight")
	glow.Name = "PortalGlow"
	glow.Color = WHITE
	glow.Brightness = CONFIG.Accessories.Portal.GlowBrightness
	glow.Range = 12
	glow.Shadows = false
	glow.Parent = clone

	local halo = Instance.new("Highlight")
	halo.Name = "PortalHalo"
	halo.Adornee = clone
	halo.FillColor = WHITE
	halo.FillTransparency = 0.92
	halo.OutlineColor = WHITE
	halo.OutlineTransparency = 0.5
	halo.DepthMode = Enum.HighlightDepthMode.Occluded
	halo.Parent = clone

	-- the glow pulse is driven from updatePortal (no per-portal loop)
	portal.glow = glow
	portal.halo = halo

	-- if the item ships with its own animation, play it
	pcall(function()
		local animator = clone:FindFirstChildWhichIsA("Animator", true)
		local controller = clone:FindFirstChildWhichIsA("AnimationController", true)

		if not animator and controller then
			animator = Instance.new("Animator")
			animator.Parent = controller
		end

		if animator then
			for _, a in ipairs(clone:GetDescendants()) do
				if a:IsA("Animation") then
					local track = animator:LoadAnimation(a)
					track.Looped = true
					track:Play()
				end
			end
		end
	end)

	function portal.accApply(scale, time)
		clone.Size = baseSize * factor * scale

		for _, m in ipairs(meshes) do
			m.mesh.Scale = m.scale * factor * scale
		end

		clone.CFrame = portal.cf * CFrame.Angles(0, 0, math.rad(cfg.Tilt or 0)) * obj.rot
	end

	portal.accClone = clone
	portal.accApply(0.02, os.clock())

	return true
end

-- the REAL accessory glides to the portal you last teleported through
-- (A or B), so other players see it; otherwise the newest portal
local function portalAccDrive(dt)
	local obj = portalAcc

	if not obj or not obj.handle.Parent then return end

	local target

	if portalAccFocus and portalAccFocus.alive and not portalAccFocus.dead and portalAccFocus.accClone then
		target = portalAccFocus
	else
		portalAccFocus = nil

		for _, p in ipairs(active) do
			if p.alive and not p.dead and p.accClone and (not target or p.openedAt > target.openedAt) then
				target = p
			end
		end
	end

	if target then
		-- a portal is open: the real accessory snaps onto it instantly (no gliding)
		obj.setLocalHidden(true)
		obj.set(target.cf * CFrame.Angles(0, 0, math.rad(CONFIG.Accessories.Portal.Tilt or 0)) * obj.rot)
	else
		-- no portal open: hide the worn accessory on your screen until you open one
		obj.setLocalHidden(CONFIG.Accessories.Portal.HideWhenClosed ~= false)

		local home = obj.homeCF()

		if home then
			obj.set(home)
		end
	end
end

---------------------------------------------------------------------
-- GUN BUILD  (your Nano Blaster accessory, held like a gun)
---------------------------------------------------------------------

local function getCharacterScale(character)
	local ok, scale = pcall(function()
		return character:GetScale()
	end)

	if ok and type(scale) == "number" and scale > 0 then
		return scale
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local heightScale = humanoid and humanoid:FindFirstChild("BodyHeightScale")

	if heightScale and heightScale:IsA("NumberValue") then
		return heightScale.Value
	end

	return 1
end

local function buildGun()
	local character = player.Character
	local playerScale = character and getCharacterScale(character) or 1
	playerScale = math.clamp(playerScale, 0.5, 2.5)

	local S = playerScale
	local spec = CONFIG.Accessories.Gun

	local tool = Instance.new("Tool")
	tool.Name = CONFIG.GunName
	tool.ToolTip = "Portal Device"
	tool.RequiresHandle = true
	tool.CanBeDropped = false

	local rigHumanoid = character and character:FindFirstChildOfClass("Humanoid")
	local isR6 = rigHumanoid and rigHumanoid.RigType == Enum.HumanoidRigType.R6
	local gripData = isR6 and CONFIG.Grips.R6 or CONFIG.Grips.R15

	local baseGrip = CFrame.new(gripData.pos * playerScale)
		* CFrame.Angles(math.rad(gripData.rot.X), math.rad(gripData.rot.Y), math.rad(gripData.rot.Z))

	tool.Grip = baseGrip

	-- invisible tool handle: Roblox puts it in your hand, the accessory follows it
	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = V(1, 1, 1)
	handle.Transparency = 1
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	-----------------------------------------------------------------
	-- find the accessory (waits a few seconds after a respawn)
	-----------------------------------------------------------------

	local acc = acquireAccessory(spec, 5)
	local missing = false

	if not acc then
		-- not wearing it: plain placeholder so the tool still works
		local ph = Instance.new("Part")
		ph.Name = "PortalDevicePlaceholder"
		ph.Size = V(0.5, 0.6, 2.2) * S
		ph.Color = Color3.fromRGB(40, 40, 40)
		ph.Material = Enum.Material.Metal
		ph.Parent = portalFolder

		acc = makeObj(ph, ph, true)
		missing = true

		warn("[Portal Device] Blaster accessory not found on your avatar. Equip it (or set Accessories.Gun.ExactName / AssetId).")
	end

	local hold = spec.Hold

	local extra = CFrame.Angles(
		math.rad(hold.Rotation.X),
		math.rad(hold.Rotation.Y),
		math.rad(hold.Rotation.Z)
	)

	-- where the accessory sits in the hand and where its muzzle is (handle space)
	local function computePlacement(a)
		local axes = sizeAxes(a.size)
		local barrel = axes[1][1]
		local len = axes[1][2]

		if spec.FlipBarrel then
			barrel = -barrel
		end

		local pre = CFrame.new(baseGrip.Position)
			* CFrame.new(hold.Side * S, hold.Up * S, -len * hold.GripAlong + hold.Forward * S)
			* extra

		return pre * alignAxisToNegZ(barrel), pre * CFrame.new(0, 0, -len / 2)
	end

	local place, muzzleLocal = computePlacement(acc)

	-----------------------------------------------------------------
	-- muzzle (invisible point the bolts leave from) + muzzle effects
	-----------------------------------------------------------------

	local muzzle = Instance.new("Part")
	muzzle.Name = "Muzzle"
	muzzle.Size = V(0.2, 0.2, 0.2)
	muzzle.Transparency = 1
	muzzle.CanCollide = false
	muzzle.CanQuery = false
	muzzle.CanTouch = false
	muzzle.Massless = true
	muzzle.CastShadow = false
	muzzle.Parent = tool

	local muzzleWeld = Instance.new("Weld")
	muzzleWeld.Part0 = handle
	muzzleWeld.Part1 = muzzle
	muzzleWeld.C0 = muzzleLocal
	muzzleWeld.Parent = muzzle

	-----------------------------------------------------------------
	-- gun object
	-----------------------------------------------------------------

	local gun = {
		tool = tool,
		baseGrip = baseGrip,
		toolScale = S,
		handle = handle,
		muzzle = muzzle,
		acc = acc,
		missing = missing,

		charge = 0,
		chargeTarget = 0,
		flash = 0,

		lastShot = -10,
		bootAt = -10,
		nextInfo = 0,
		serverView = false,
		pageAt = -10,

		shots = 0,
		lastRange = nil,
		switchZ = -0.45,
		fluidColor = ORB_RED_DEFAULT,   -- name kept so the bolt colour follows the mode

		hum = nil,
		purpleOn = false,
		purpleAmt = 0,
		redAmt = 0,
	}

	-- swap the placeholder for the real accessory once you put it on
	function gun.setAccessory(newAcc)
		local old = acc

		acc = newAcc
		place, muzzleLocal = computePlacement(newAcc)
		muzzleWeld.C0 = muzzleLocal

		gun.acc = newAcc
		gun.missing = false

		if old and old ~= newAcc then
			pcall(old.restore)
		end
	end

	function gun.checkAccessory()
		if not gun.missing then return false end

		local found = scanWorn(spec)
		if not found then return false end

		gun.setAccessory(found)
		return true
	end

	function gun.boot()
		gun.bootAt = os.clock()
	end

	function gun.beginCharge()
		gun.chargeTarget = 1
	end

	function gun.release()
		gun.chargeTarget = 0
		gun.flash = 1
		gun.shots += 1

		if playAnim then
			playAnim("Fire")
		end
	end

	-- runs EVERY frame (equipped or not): holster <-> hand
	local blend = 0
	local lastHand

	function gun.drive(dt, t)
		if not acc.handle or not acc.handle.Parent then return end

		blend += ((equipped and 1 or 0) - blend) * math.min(dt * 9, 1)

		if equipped and tool.Parent == player.Character then
			local th = tool:FindFirstChild("Handle")

			if th then
				local bootA = math.clamp((t - gun.bootAt) / 1.1, 0, 1)
				local bootPulse = math.sin(bootA * math.pi)

				local kick = CFrame.new(
					0,
					(math.sin(t * 2.2) * 0.03 + bootPulse * 0.1) * S,
					gun.flash * 0.25 * S
				) * CFrame.Angles(gun.flash * 0.12, 0, 0)

				lastHand = th.CFrame * place * kick
			end
		end

		local home = acc.homeCF()
		local cf

		if lastHand and blend > 0.003 then
			local e = TweenService:GetValue(math.clamp(blend, 0, 1), Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			cf = home and home:Lerp(lastHand, e) or lastHand
		else
			cf = home
		end

		if cf then
			acc.set(cf)
		end
	end

	-- runs only while equipped: colours, charge, flash
	function gun.update(dt, t)
		gun.charge += (gun.chargeTarget - gun.charge) * math.min(dt * 14, 1)
		gun.flash = math.max(0, gun.flash - dt * 3)

		-- the next shot's colour
		local modeName = MODES[state.mode]
		local target

		local purpleNow = state.outerTab == true
		local redNow = t < (state.tpRedUntil or 0)

		if redNow then
			target = Color3.fromRGB(150, 28, 30)
		elseif purpleNow then
			target = Color3.fromRGB(95, 140, 235)
		elseif modeName == "BLINK" then
			target = Color3.fromRGB(235, 235, 235)
		elseif state.nextSlot == 1 then
			target = ORB_RED_DEFAULT
		else
			target = ORB_NAVY_DEFAULT
		end

		gun.fluidColor = gun.fluidColor:Lerp(target, math.min(dt * 8, 1))

		gun.purpleOn = purpleNow
	end

	return gun
end



--------------------------------------------------------------------------------------------------------------------------------------
-- "EQUIP THE ACCESSORY" HINT
---------------------------------------------------------------------

local lastHintAt = -10

-- nil when both accessories are worn, otherwise the toast text
local function accessoryHint()
	local gunMissing = currentGun ~= nil and currentGun.missing == true
	local portalMissing = getPortalAcc() == nil

	if gunMissing and portalMissing then
		return "EQUIP BOTH ACCESSORIES"
	elseif gunMissing then
		return "EQUIP THE BLASTER ACCESSORY"
	elseif portalMissing then
		return "EQUIP THE PORTAL ACCESSORY"
	end

	return nil
end

local function showAccessoryHint()
	local hint = accessoryHint()

	if hint then
		lastHintAt = os.clock()
		toast(hint, RED_HI)
	end

	return hint
end

----
-- PORTAL VISUALS
---------------------------------------------------------------------

-- (removed) the old spinning image layers + backup ring are gone:
-- a portal is now ONLY your accessory with a soft white glow.

---------------------------------------------------------------------
-- PORTAL CREATION
---------------------------------------------------------------------

local function surfaceCF(position, normal)
	normal = normal.Unit

	local up = Vector3.yAxis

	if math.abs(normal:Dot(up)) > 0.98 then
		up = Vector3.xAxis
	end

	return CFrame.lookAt(position, position + normal, up)
end

local function mkPart(parent, color, transparency)
	local part = Instance.new("Part")

	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false

	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency or 0

	part.Size = V(0.7, 0.7, 0.7)
	part.Parent = parent

	return part
end

local function createPortal(slot, position, normal, style)
	local height = CONFIG.PortalHeight
	local width = PORTAL_W

	local redFirst = slot == 1

	local color = redFirst and RED or NAVY
	local color2 = redFirst and RED_HI or NAVY_HI

	-- OUTERDIMENSIONAL gate portals are purple
	if style == "outer" then
		color = Color3.fromRGB(60, 100, 210)
		color2 = Color3.fromRGB(150, 185, 255)
	end

	local cf = surfaceCF(position, normal)

	local folder = Instance.new("Folder")
	folder.Name = "Portal_" .. slot
	folder.Parent = portalFolder

	local portal = {
		slot = slot,
		cf = cf,
		normal = normal,
		H = height,
		W = width,
		rx = width * CONFIG.HitboxScale,
		ry = height * CONFIG.HitboxScale,
		color = color,
		color2 = color2,
		openedAt = os.clock(),
		folder = folder,
		alive = true,
		dead = false,
		seed = math.random() * 10,
	}

	local face = mkPart(folder, color, 1)
	face.Name = "PortalFace"
	face.Size = V(width, height, 0.08)
	face.CFrame = cf
	portal.face = face

	-- your Glitched Portal accessory is the portal; old image layers only
	-- show when you are not wearing it
	local okAcc, usedAcc = pcall(attachPortalAccessory, portal, folder)
portal.noAcc = not (okAcc and usedAcc)

	if not (okAcc and usedAcc) then
		-- accessory not worn: nothing is drawn except a faint white glow
		local glow = Instance.new("PointLight")
		glow.Name = "PortalGlow"
		glow.Color = WHITE
		glow.Brightness = CONFIG.Accessories.Portal.GlowBrightness
		glow.Range = 12
		glow.Shadows = false
		glow.Parent = face
	end

	local core = mkPart(folder, color, 1)
	core.Name = "PortalCore"
	core.Size = V(width * 0.8, height * 0.8, 0.3)
	core.CFrame = cf
	portal.core = core

	portal.hum = startHum(core)

	portal.scale = Instance.new("NumberValue")
	portal.scale.Name = "PortalScale"
	portal.scale.Value = 0
	portal.scale.Parent = folder

	portal.openTween = TweenService:Create(
		portal.scale,
		TweenInfo.new(CONFIG.PortalOpenTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = 1 }
	)

	portal.openTween:Play()

	table.insert(active, portal)

	return portal
end

local function closePortal(portal)
	if not portal or not portal.alive then return end

	portal.alive = false

	if portals[portal.slot] == portal then
		portals[portal.slot] = nil
	end

	if portal.openTween then
		portal.openTween:Cancel()
	end

	cueAt("Close", portal.cf.Position)

	TweenService:Create(
		portal.scale,
		TweenInfo.new(CONFIG.PortalCloseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{ Value = 0 }
	):Play()

	task.delay(CONFIG.PortalCloseTime + 0.05, function()
		portal.dead = true
	end)
end

local function openPortal(slot, position, normal)
	if portals[slot] then
		closePortal(portals[slot])
	end

	local portal = createPortal(slot, position, normal)

	portals[slot] = portal

	cueAt("Open", position)

	if portal.noAcc then
		toast(accessoryHint() or "EQUIP THE PORTAL ACCESSORY", RED_HI)
	else
		toast(
			slot == 1 and "A PORTAL OPENED" or "B PORTAL OPENED",
			slot == 1 and RED_HI or NAVY_HI
		)
	end

	return portal
end


local function updatePortal(portal, time)
	if not portal or not portal.scale then return end

	local scale = math.max(portal.scale.Value, 0.02)

	-- soft glow pulse (cheap, ~20 times a second)
	if portal.glow and time - (portal.lastPulse or 0) > 0.05 then
		portal.lastPulse = time

		local base = CONFIG.Accessories.Portal.GlowBrightness
		local wave = math.sin(time * 2.4)

		portal.glow.Brightness = base * (1 + wave * 0.2)

		if portal.halo then
			portal.halo.OutlineTransparency = 0.5 + (wave + 1) * 0.08
		end
	end

	-- once the portal has finished opening nothing changes, so skip the resizing
	if portal.lastScale == scale then return end
	portal.lastScale = scale

	if portal.accApply then
		portal.accApply(scale, time)
	end

	portal.face.Size = V(portal.W * scale, portal.H * scale, 0.08)
	portal.core.Size = V(portal.W * scale * 0.8, portal.H * scale * 0.8, 0.3)
end


local function destroyPortal(portal)
	if not portal then return end

	if portal.imageConnection then
		portal.imageConnection:Disconnect()
		portal.imageConnection = nil
	end

	if portal.hum then
		portal.hum:Stop()
		portal.hum:Destroy()
		portal.hum = nil
	end

	if portal.folder then
		portal.folder:Destroy()
		portal.folder = nil
	end

	if portal.scale then
		portal.scale:Destroy()
		portal.scale = nil
	end
end

---------------------------------------------------------------------
-- PORTAL TELEPORTATION
---------------------------------------------------------------------

local function inZone(portal, root)
	local relative = portal.cf:PointToObjectSpace(root.Position)

	local x = relative.X / (portal.rx + 0.5)
	local y = relative.Y / (portal.ry + 0.5)

	return x * x + y * y < 1
		and relative.Z < 0.6
		and relative.Z > -3.6
end

local function wantsIn(portal, root, humanoid)
	local normal = portal.normal

	if math.abs(normal.Y) > 0.7 then
		return true
	end

	return humanoid.MoveDirection:Dot(normal) < -0.2
		or root.AssemblyLinearVelocity:Dot(normal) < -4
end

local function flatten(vector)
	return V(vector.X, 0, vector.Z)
end

---------------------------------------------------------------------
-- TELEPORT-BY-PORTAL  (teleport points / players open a temp A+B pair)
---------------------------------------------------------------------

local tempPair
local teleportThrough

local lastFallPortal = 0
local fallPortalBusy = false

-- true while you are in freefall, dropping fast, with no ground close below
local function isFallingHigh(root, humanoid)
	local cfg = CONFIG.FallPortal

	if not cfg or not cfg.Enabled then return false end
	if humanoid:GetState() ~= Enum.HumanoidStateType.Freefall then return false end
	if root.AssemblyLinearVelocity.Y > -cfg.FallSpeed then return false end

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character, portalFolder }

	return Workspace:Raycast(root.Position, V(0, -cfg.MinHeight, 0), params) == nil
end

local function doOpenPortalTo(destCF, color)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then return false end

	local look = flatten(root.CFrame.LookVector)
	if look.Magnitude < 0.01 then look = Vector3.zAxis end
	look = look.Unit

	local fallingHigh = isFallingHigh(root, humanoid)

	-- A: 7 studs in front of you facing you, or under your feet if you are falling
	local a

	if fallingHigh then
		a = openPortal(1, root.Position - V(0, 4, 0), Vector3.yAxis)
	else
		a = openPortal(1, root.Position + look * 7, -look)
	end

	-- B: at the destination, you pop out in front of it
	local destLook = flatten(destCF.LookVector)
	if destLook.Magnitude < 0.01 then destLook = Vector3.zAxis end
	destLook = destLook.Unit

	local b = openPortal(2, destCF.Position - destLook * 4, destLook)

	local pair = { a, b }
	tempPair = pair

	-- falling from a great height: drop straight through the portal under you
	if fallingHigh then
		local startedAt = os.clock()

		lastFallPortal = startedAt
		fallPortalBusy = true

		task.delay(CONFIG.FallPortal.Delay, function()
			fallPortalBusy = false

			local char = player.Character
			local currentRoot = char and char:FindFirstChild("HumanoidRootPart")

			if currentRoot and state.lastTeleport < startedAt and a.alive and b.alive then
				teleportThrough(a, b, currentRoot)
			end
		end)
	end

	task.delay(CONFIG.PortalLifetime, function()
		closePortal(a)
		closePortal(b)
		if tempPair == pair then tempPair = nil end
	end)

	return true
end

teleportThrough = function(source, destination, root)
	local relative = source.cf:ToObjectSpace(root.CFrame)

	local flipped = destination.cf * CFrame.Angles(0, math.pi, 0) * relative

	local localPosition = destination.cf:PointToObjectSpace(flipped.Position)

	-- land OUTSIDE the walk-through zone so you never re-enter the portal
	local gap = destination.rx + 0.5 + CONFIG.ExitGap
	local flat = math.abs(destination.normal.Y) > 0.7

	local outputPosition
	local look
	local outputVelocity

	if flat then
		-- floor / ceiling portal: land BESIDE it, not on it
		local side = flatten(flipped.LookVector)

		if side.Magnitude < 0.2 then
			side = flatten(root.CFrame.LookVector)
		end

		if side.Magnitude < 0.01 then
			side = Vector3.zAxis
		end

		side = side.Unit

		outputPosition = destination.cf.Position + side * gap + destination.normal * 3.5
		look = side
		outputVelocity = side * 10
	else
		-- wall portal: land in front of it, past the zone
		local x = math.clamp(localPosition.X, -destination.rx * 0.8, destination.rx * 0.8)

		outputPosition = destination.cf:PointToWorldSpace(V(x, 0, -math.max(gap, -localPosition.Z)))
		look = flatten(destination.normal)

		if look.Magnitude < 0.01 then
			look = Vector3.zAxis
		end

		local velocity = source.cf:VectorToObjectSpace(root.AssemblyLinearVelocity)

		outputVelocity = destination.cf:VectorToWorldSpace(
			V(-velocity.X, velocity.Y, -velocity.Z)
		)

		local forwardSpeed = outputVelocity:Dot(destination.normal)

		if forwardSpeed < 12 then
			outputVelocity += destination.normal * (12 - forwardSpeed)
		end
	end

	root.CFrame = CFrame.lookAt(outputPosition, outputPosition + look.Unit)
	root.AssemblyLinearVelocity = outputVelocity

	state.armed = false
	state.lastTeleport = os.clock()

	-- the real accessory follows you out of the portal you arrive from
	portalAccFocus = destination

	burstAt(source.cf.Position + source.normal * 0.5, source.color, 40)
	burstAt(destination.cf.Position + destination.normal * 0.5, destination.color, 40)

	cueAt("Teleport", source.cf.Position)
	cueAt("Teleport", destination.cf.Position)

	warp(destination.color)

	-- if this was a teleport-point / player portal pair, close it after use
	if tempPair and (source == tempPair[1] or source == tempPair[2]) then
		local pair = tempPair
		tempPair = nil

		task.delay(1.2, function()
			closePortal(pair[1])
			closePortal(pair[2])
		end)
	end
end

-- TP points / UNDO / players: the gun fires (dark red bolt) and the portal
-- opens where the bolt lands. The gun stays dark red for 2 seconds.
openPortalTo = function(destCF, color)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then return false end

	local look = flatten(root.CFrame.LookVector)
	if look.Magnitude < 0.01 then look = Vector3.zAxis end
	look = look.Unit

	local aim = isFallingHigh(root, humanoid) and (root.Position - V(0, 4, 0))
		or (root.Position + look * 7)

	local started = playTeleportFire(aim, function()
		doOpenPortalTo(destCF, color)
	end)

	if started then
		state.tpRedUntil = os.clock() + 2
	end

	return started
end

-- GAME PORTAL: opens one portal in front of you; walking into it runs
-- the callback (used by OUTERDIMENSIONAL to join a game).
local gate

local function doOpenGatePortal(onEnter, label)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return false end

	if gate then
		closePortal(gate.portal)
		gate = nil
	end

	local look = flatten(root.CFrame.LookVector)
	if look.Magnitude < 0.01 then look = Vector3.zAxis end
	look = look.Unit

	local portal = createPortal(2, root.Position + look * 7, -look, "outer")

	cueAt("Open", portal.cf.Position)
	toast("PORTAL OPEN // WALK IN TO JOIN " .. string.upper(tostring(label or "")), NAVY_HI)

	if portal.noAcc then
		task.delay(2.6, function()
			if portal.alive then
				showAccessoryHint()
			end
		end)
	end

	gate = { portal = portal, onEnter = onEnter }

	task.delay(CONFIG.PortalLifetime, function()
		if gate and gate.portal == portal then
			gate = nil
		end

		closePortal(portal)
	end)

	return true
end

-- OUTERDIMENSIONAL: the gun fires (purple) and the portal opens where the bolt lands
openGatePortal = function(onEnter, label)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root then return false end

	local look = flatten(root.CFrame.LookVector)
	if look.Magnitude < 0.01 then look = Vector3.zAxis end

	return playTeleportFire(root.Position + look.Unit * 7, function()
		doOpenGatePortal(onEnter, label)
	end)
end

local function checkGate()
	local g = gate
	if not g then return end

	local portal = g.portal

	if not portal.alive then
		gate = nil
		return
	end

	if not portal.scale or portal.scale.Value < 0.8 then return end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")

	if not root or not humanoid or humanoid.Health <= 0 then return end

	if not (inZone(portal, root) and wantsIn(portal, root, humanoid)) then return end

	gate = nil

	burstAt(portal.cf.Position + portal.normal * 0.5, portal.color, 40)
	cueAt("Teleport", portal.cf.Position)
	warp(portal.color)

	task.delay(1.2, function()
		closePortal(portal)
	end)

	g.onEnter()
end

local function checkTeleport()
	checkGate()

	local first = portals[1]
	local second = portals[2]

	if not (first and second and first.alive and second.alive) then
		return
	end

	if not (first.scale and second.scale) then
		return
	end

	if first.scale.Value < 0.8 or second.scale.Value < 0.8 then
		return
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")

	if not root or not humanoid or humanoid.Health <= 0 then
		return
	end

	local inFirst = inZone(first, root)
	local inSecond = inZone(second, root)

	if not (inFirst or inSecond) then
		if os.clock() - state.lastTeleport > 0.25 then
			state.armed = true
		end
		return
	end

	if not state.armed then return end

	if os.clock() - state.lastTeleport < CONFIG.TeleportCooldown then
		return
	end

	if inFirst and wantsIn(first, root, humanoid) then
		teleportThrough(first, second, root)
	elseif inSecond and wantsIn(second, root, humanoid) then
		teleportThrough(second, first, root)
	end
end

---------------------------------------------------------------------
-- FALL PORTAL  (click / tap while falling from a great height)
-- Your SELECTED portal (A or B) opens under your feet and you drop out of
-- the OTHER placed portal. Called from fire() before a normal shot.
-- (Teleporting to a point / player while falling is handled in
-- openPortalTo above.)
---------------------------------------------------------------------

local function tryFallDrop()
	local cfg = CONFIG.FallPortal

	if not cfg or not cfg.Enabled or not equipped or fallPortalBusy then
		return false
	end

	local now = os.clock()

	if now - lastFallPortal < cfg.Cooldown then return false end
	if now - state.lastTeleport < CONFIG.TeleportCooldown then return false end

	-- you come out of the other portal, so it has to be placed and open
	local selected = state.nextSlot
	local destination = portals[selected == 1 and 2 or 1]

	if not (destination and destination.alive and destination.scale and destination.scale.Value >= 0.8) then
		return false
	end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")

	if not root or not humanoid or humanoid.Health <= 0 then return false end
	if not isFallingHigh(root, humanoid) then return false end

	lastFallPortal = now
	fallPortalBusy = true

	-- the selected portal opens horizontally just under your feet
	local floorPortal = openPortal(selected, root.Position - V(0, 4, 0), Vector3.yAxis)

	-- close the falling portal after its lifetime
	task.delay(cfg.Lifetime or 3, function()
		closePortal(floorPortal)
	end)

	if currentGun then
		currentGun.lastShot = now
		currentGun.release()
		cue("Fire", currentGun.handle)
	end

	task.delay(cfg.Delay, function()
		fallPortalBusy = false

		local char = player.Character
		local currentRoot = char and char:FindFirstChild("HumanoidRootPart")

		-- skip if something else already teleported you in the meantime
		if currentRoot
			and state.lastTeleport < now
			and floorPortal.alive
			and destination.alive then
			teleportThrough(floorPortal, destination, currentRoot)
		end
	end)

	return true
end

---------------------------------------------------------------------
-- ANIMATIONS
-- R6  : procedural (we offset the arm / torso joints every frame)
-- R15 : plays the animation IDs from CONFIG.Animations.R15
---------------------------------------------------------------------

local anim = {
	character = nil,
	rig = nil,        -- "R6" | "R15"
	joints = nil,     -- R6 motors + their original C0
	tracks = {},      -- R15 loaded tracks
	weight = 0,       -- 0..1 blend while equipped
	target = 0,
	equipAt = -10,
	fireAt = -10,
	twirlAt = -10,
	tpAt = -10,
}

local function animRestore()
	anim.rested = false

	if anim.joints then
		for _, entry in pairs(anim.joints) do
			if entry.motor and entry.motor.Parent then
				entry.motor.C0 = entry.c0
			end
		end
	end

	anim.joints = nil

	for _, track in pairs(anim.tracks) do
		pcall(function()
			track:Stop(0.1)
			track:Destroy()
		end)
	end

	table.clear(anim.tracks)

	anim.character = nil
	anim.rig = nil
end

local function animSetup()
	animRestore()

	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")

	if not humanoid then return end

	anim.character = character

	if humanoid.RigType == Enum.HumanoidRigType.R6 then
		anim.rig = "R6"

		local torso = character:FindFirstChild("Torso")
		local rootPart = character:FindFirstChild("HumanoidRootPart")

		if not torso then return end

		local function entry(motor)
			if motor and motor:IsA("Motor6D") then
				return { motor = motor, c0 = motor.C0 }
			end
		end

		anim.joints = {
			right = entry(torso:FindFirstChild("Right Shoulder")),
			left = entry(torso:FindFirstChild("Left Shoulder")),
			root = entry(rootPart and rootPart:FindFirstChild("RootJoint")),
		}
	else
		anim.rig = "R15"

		local function motorEntry(motor)
			if motor and motor:IsA("Motor6D") then
				return { motor = motor, c0 = motor.C0 }
			end
		end

		-- R15 Motor6Ds live inside the part they move (Part1), so search the whole rig
		anim.joints = {
			right = motorEntry(character:FindFirstChild("RightShoulder", true)),
			left = motorEntry(character:FindFirstChild("LeftShoulder", true)),
			waist = motorEntry(character:FindFirstChild("Waist", true)),
			elbow = motorEntry(character:FindFirstChild("RightElbow", true)),
		}

		local animator = humanoid:FindFirstChildOfClass("Animator")

		if not animator then
			local ok, created = pcall(function()
				local a = Instance.new("Animator")
				a.Parent = humanoid
				return a
			end)

			animator = ok and created or nil
		end

		if not animator then return end

		for name, id in pairs(CONFIG.Animations.R15) do
			if type(id) == "string" and id ~= "" then
				local animation = Instance.new("Animation")
				animation.Name = "PD_" .. name
				animation.AnimationId = id

				local ok, track = pcall(function()
					return animator:LoadAnimation(animation)
				end)

				if ok and track then
					track.Priority = name == "Idle"
						and Enum.AnimationPriority.Action
						or Enum.AnimationPriority.Action2

					if name == "Idle" then
						track.Looped = true
					end

					anim.tracks[name] = track
				end
			end
		end
	end
end

local function animEnsure()
	if anim.character ~= player.Character or not anim.rig then
		animSetup()
	end
end

local function playTrack(name)
	local track = anim.tracks[name]

	if track then
		pcall(function()
			track:Play(0.05)
		end)
	end
end

-- one-shot reactions (R6 procedural + R15 tracks)
playAnim = function(name)
	local now = os.clock()

	if name == "Equip" then
		anim.equipAt = now
	elseif name == "Fire" then
		anim.fireAt = now
	elseif name == "Switch" then
		anim.twirlAt = now
	elseif name == "Teleport" then
		anim.tpAt = now
	end

	playTrack(name)
end

local function animEquipped(on)
	anim.target = on and 1 or 0

	local idle = anim.tracks.Idle

	if on then
		playAnim("Equip")

		if idle and not idle.IsPlaying then
			pcall(function()
				idle:Play(0.2)
			end)
		end
	elseif idle then
		pcall(function()
			idle:Stop(0.2)
		end)
	end
end

local function animUpdate(dt, t)
	anim.weight += (anim.target - anim.weight) * math.min(dt * 9, 1)

	local cfg = CONFIG.Animations.R6
	local k = cfg.Intensity or 1

	-- DRAW: quick-draw from the hip. The gun starts low and tilted back,
	-- whips up fast, overshoots a little and snaps into place.
	local equipA = math.clamp((t - anim.equipAt) / 0.5, 0, 1)
	local equipEase = TweenService:GetValue(equipA, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	local lowered = 1 - TweenService:GetValue(equipA, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	-- FIRE: sharp recoil that dies off
	local fireAge = t - anim.fireAt
	local kick = fireAge < 1.2 and math.exp(-fireAge * 10) or 0

	-- MODE SWITCH: simple smooth dip and return (no flip)
	local switchA = math.clamp((t - anim.twirlAt) / 0.4, 0, 1)
	local switchDip = math.sin(switchA * math.pi)

	-- TELEPORT: quick shiver
	local tpAge = t - anim.tpAt
	local shake = tpAge < 0.8 and math.exp(-tpAge * 7) * math.sin(tpAge * 42) or 0

	-- IDLE: slow float
	local swayA = math.sin(t * 1.7) * 0.04 * k
	local swayB = math.cos(t * 1.15) * 0.03 * k

	-- gun itself (smooth equip, mode change dip, recoil). Works on R6 and R15.
	local gun = currentGun

	if gun and gun.tool and gun.baseGrip then
		local target = gun.baseGrip

		if equipped and cfg.GunFX then
			target = gun.baseGrip
				* CFrame.new(
					0.35 * lowered * gun.toolScale,
					(-0.9 * lowered - 0.15 * switchDip) * gun.toolScale,
					(0.45 * kick * k + 0.5 * lowered) * gun.toolScale
				)
				* CFrame.Angles(
					math.rad(14 * kick * k - 70 * lowered + 8 * switchDip),
					math.rad(25 * lowered),
					math.rad(-20 * lowered)
				)
		end

		if gun.tool.Grip ~= target then
			gun.tool.Grip = target
		end
	end

	-- R6 arms
	local joints = anim.joints

	if anim.rig == "R15" and joints then
		local cfg15 = CONFIG.Animations.R15Pose or {}
		local k15 = cfg15.Intensity or 1
		local w15 = cfg15.Enabled and anim.weight or 0

		local function apply15(entry, cf)
			if entry and entry.motor and entry.motor.Parent then
				entry.motor.C0 = cf
			end
		end

		-- not equipped: every joint goes back exactly how it was
		if w15 < 0.003 then
			if anim.rested then return end

			for _, entry in pairs(joints) do
				apply15(entry, entry.c0)
			end

			anim.rested = true
			return
		end

		anim.rested = false

		-- right arm holds the gun (+X rotation = forward / up)
		if joints.right then
			local raise = (cfg15.ArmRaise or 0)
				- lowered * 1.3
				+ kick * 0.35 * k15
				+ switchDip * 0.12
				+ swayA * 0.6
				+ shake * 0.08 * k15

			local side = swayB * 0.5 + switchDip * 0.05

			apply15(joints.right, joints.right.c0 * CFrame.Angles(raise * w15, 0, side * w15))
		end

		if joints.elbow then
			apply15(joints.elbow, joints.elbow.c0 * CFrame.Angles((kick * 0.4 * k15 - lowered * 0.3) * w15, 0, 0))
		end

		-- left arm: supporting guard that flares out on recoil
		if joints.left then
			local raise = 0.35 * equipEase + switchDip * 0.1
			local out = kick * 0.25 * k15 + swayA * 0.4

			apply15(joints.left, joints.left.c0 * CFrame.Angles(raise * w15, 0, -out * w15))
		end

		-- slight torso turn into the shot
		if joints.waist then
			apply15(joints.waist, joints.waist.c0 * CFrame.Angles(0, (-0.15 * equipEase + kick * 0.04 * k15) * w15, 0))
		end

		return
	end

	if anim.rig ~= "R6" or not joints then return end

	local w = cfg.Enabled and anim.weight or 0

	local function apply(entry, cf)
		if entry and entry.motor and entry.motor.Parent then
			entry.motor.C0 = cf
		end
	end

	-- not equipped: put every joint back exactly how it was
	if w < 0.003 then
		if anim.rested then return end

		for _, entry in pairs(joints) do
			apply(entry, entry.c0)
		end

		anim.rested = true
		return
	end

	anim.rested = false

	-- right arm (holds the gun)
	if joints.right then
		local raise = cfg.ArmRaise
			- lowered * 1.4
			+ kick * 0.4 * k
			+ switchDip * 0.15
			+ swayA
			+ shake * 0.1 * k

		local side = swayB + switchDip * 0.05

		apply(
			joints.right,
			joints.right.c0 * CFrame.Angles(0, 0, raise * w) * CFrame.Angles(side * w, 0, 0)
		)
	end

	-- left arm: relaxed guard that flares out for balance on recoil
	if joints.left then
		local raise = -(0.3 * equipEase) - switchDip * 0.1
		local out = -kick * 0.45 * k + swayA

		apply(
			joints.left,
			joints.left.c0 * CFrame.Angles(0, 0, raise * w) * CFrame.Angles(out * w, 0, 0)
		)
	end
end

---------------------------------------------------------------------
-- FIRING / AIMING
---------------------------------------------------------------------

local lastTouchPosition

local function trackTouch(input)
	if input.UserInputType == Enum.UserInputType.Touch then
		lastTouchPosition = Vector2.new(input.Position.X, input.Position.Y)
	end
end

bind(UserInputService.InputBegan, trackTouch)
bind(UserInputService.InputChanged, trackTouch)

local function useCenterAim()
	if CONFIG.AimMode == "Center" then
		return true
	end

	return UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
end

local function getAim()
	local camera = Workspace.CurrentCamera
	local ray

	if useCenterAim() then
		local viewport = camera.ViewportSize
		ray = camera:ViewportPointToRay(viewport.X / 2, viewport.Y / 2)
	elseif lastTouchPosition
		and UserInputService:GetLastInputType() == Enum.UserInputType.Touch then
		ray = camera:ScreenPointToRay(lastTouchPosition.X, lastTouchPosition.Y)
	else
		local mouse = UserInputService:GetMouseLocation()
		ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	end

	return ray.Origin, ray.Direction
end

local function launchBolt(from, to, color, onHit)
	local length = (to - from).Magnitude

	if length < 0.01 then
		onHit()
		return
	end

	task.delay(math.max(length / CONFIG.BoltSpeed, 0.06), onHit)
end

local function blinkTo(position, normal, color)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	if not root then return end

	local oldPosition = root.Position
	local destination = position + normal * 3

	local look = flatten(root.CFrame.LookVector)

	if look.Magnitude < 0.01 then
		look = Vector3.zAxis
	end

	burstAt(oldPosition, color, 40)

	root.CFrame = CFrame.lookAt(destination, destination + look.Unit)
	root.AssemblyLinearVelocity = V(0, 0, 0)

	-- feeds the BLINK animation burst in the HUD
	state.blinks += 1
	state.lastBlink = (destination - oldPosition).Magnitude

	burstAt(destination, color, 40)

	cueAt("Teleport", oldPosition)
	cueAt("Teleport", destination)

	warp(color)
end

local tpFireBusy = false
local tpFireLock = 0

-- charge -> recoil + muzzle flash -> bolt flies to where the portal opens -> impact -> onDone()
playTeleportFire = function(aim, onDone)
	if tpFireBusy then return false end

	local gun = currentGun

	if not equipped or not gun or not gun.tool.Parent then
		onDone()
		return true
	end

	tpFireBusy = true

	-- safety: the lock can never stay stuck (that blocked every later join)
	local lockId = (tpFireLock or 0) + 1
	tpFireLock = lockId

	task.delay(4, function()
		if tpFireLock == lockId then
			tpFireBusy = false
		end
	end)

	gun.beginCharge()
	cue("Charge", gun.handle)

	task.delay(CONFIG.ChargeTime, function()
		if not equipped or currentGun ~= gun or not gun.tool.Parent then
			gun.chargeTarget = 0
			tpFireBusy = false
			onDone()
			return
		end

		gun.release()
		gun.lastShot = os.clock()
		cue("Fire", gun.handle)

		local boltColor = gun.fluidColor or WHITE

		launchBolt(gun.muzzle.Position, aim, boltColor, function()
			burstAt(aim, boltColor, 28)
			cueAt("Impact", aim)
			tpFireBusy = false
			onDone()
		end)
	end)

	return true
end

local lastFire = 0

local function deny(message)
	lastFire = os.clock()
	toast(message, RED_HI)

	if currentGun then
		cue("Deny", currentGun.handle)
	end
end

local function fire()
	if not equipped or not currentGun then return end

	-- OUTERDIMENSIONAL tab: clicking does not shoot or fire
	if state.outerTab then
		return
	end

	local now = os.clock()

	if now - lastFire < CONFIG.FireDelay then return end

	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")

	if not root then return end

	local camera = Workspace.CurrentCamera
	if not camera then return end

	-- falling from a great height: this click opens your selected portal under you
	if MODES[state.mode] == "LINK" and tryFallDrop() then
		lastFire = now
		return
	end

	local origin, direction = getAim()

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, portalFolder }

	local result = Workspace:Raycast(origin, direction * CONFIG.Range, params)

	if not result then
		deny("NO SURFACE IN RANGE")
		return
	end

	local model = result.Instance:FindFirstAncestorOfClass("Model")

	if model and model:FindFirstChildOfClass("Humanoid") then
		deny("INVALID TARGET")
		return
	end

	lastFire = now

	local gun = currentGun
	local mode = MODES[state.mode]

	if gun.missing and now - lastHintAt > 3 then
		showAccessoryHint()
	end
	local slot = state.nextSlot

	-- no auto alternating: shots always go to the locked slot picked in the HUD

	local hitPosition = result.Position
	local hitNormal = result.Normal
	gun.lastRange = (hitPosition - origin).Magnitude

	gun.beginCharge()
	cue("Charge", gun.handle)

	task.delay(CONFIG.ChargeTime, function()
		if not equipped or currentGun ~= gun or not gun.tool.Parent then
			gun.chargeTarget = 0
			return
		end

		gun.release()
		gun.lastShot = os.clock()

		cue("Fire", gun.handle)

		launchBolt(gun.muzzle.Position, hitPosition, gun.fluidColor or RED, function()
			burstAt(hitPosition + hitNormal * 0.4, RED, 22)
			cueAt("Impact", hitPosition)

			if mode == "BLINK" then
				blinkTo(hitPosition, hitNormal, RED)
			else
				openPortal(slot, hitPosition, hitNormal)
			end
		end)
	end)
end

---------------------------------------------------------------------
-- ACTIONS
---------------------------------------------------------------------

cycleMode = function()
	state.mode = state.mode % #MODES + 1

	refreshUI()

	toast("MODE // " .. MODES[state.mode])

	playAnim("Switch")

	if currentGun then
		cue("Equip", currentGun.handle)
		currentGun.boot()
	end
end

clearPortals = function()
	tempPair = nil

	if gate then
		closePortal(gate.portal)
		gate = nil
	end

	for _, portal in ipairs(active) do
		if portal.alive then
			closePortal(portal)
		end
	end

	toast("PORTALS CLEARED")
end

---------------------------------------------------------------------
-- INPUT
---------------------------------------------------------------------

bind(UserInputService.InputBegan, function(input, gameProcessed)
	if gameProcessed or not equipped or state.outerTab then return end

	if input.KeyCode == Enum.KeyCode.E then
		cycleMode()
	elseif input.KeyCode == Enum.KeyCode.F then
		clearPortals()
	end
end)

---------------------------------------------------------------------
-- EQUIP / UNEQUIP / RESPAWN
---------------------------------------------------------------------

local function onEquip()
	equipped = true
	panel.Visible = true

	applyTint(true)
	refreshUI()

	animEnsure()
	animEquipped(true)

	-- picked the blaster up after the tool was built? swap it in now
	if currentGun then
		pcall(currentGun.checkAccessory)
	end

	if currentGun then
		if currentGun.hum then
			currentGun.hum:Stop()
			currentGun.hum:Destroy()
		end

		currentGun.hum = startHum(currentGun.handle)
		currentGun.boot()
		cue("Equip", currentGun.handle)
	end

	if not showAccessoryHint() then
		toast("PORTAL DEVICE ONLINE", RED_HI)
	end
end

local function onUnequip()
	equipped = false
	panel.Visible = false
	UI.closeWindow()
	crosshair.Visible = false

	applyTint(false)
	animEquipped(false)

	if currentGun then
		if currentGun.hum then
			currentGun.hum:Stop()
			currentGun.hum:Destroy()
			currentGun.hum = nil
		end

		currentGun.chargeTarget = 0
	end
end

local giveToken = 0

local function giveGun()
	local character = player.Character
	if not character then return end

	giveToken += 1
	local token = giveToken

	local backpack = player:FindFirstChildOfClass("Backpack")
		or player:WaitForChild("Backpack", 5)

	if not backpack then
		warn("[Cyber Gauntlet] Backpack not found")
		return
	end

	if currentGun then
		if currentGun.acc then
			pcall(currentGun.acc.restore)
		end

		pcall(function()
			currentGun.tool:Destroy()

		end)
	end

	local ok, gunOrError = pcall(buildGun)

	if not ok then
		warn("[Cyber Gauntlet] buildGun failed: " .. tostring(gunOrError))
		return
	end

	local gun = gunOrError

	-- another build started while this one waited for the accessory: drop this one
	if token ~= giveToken then
		pcall(gun.acc.restore)
		pcall(function()
			gun.tool:Destroy()
		end)
		return
	end

	currentGun = gun

	gun.tool.Equipped:Connect(onEquip)
	gun.tool.Unequipped:Connect(onUnequip)
	gun.tool.Activated:Connect(fire)

	gun.tool.Parent = backpack

	-- tell the player right away if an accessory is missing
	task.defer(showAccessoryHint)
end

bind(player.CharacterAdded, function()
	equipped = false
	panel.Visible = false
	crosshair.Visible = false
	UI.closeWindow()

	tpFireBusy = false
	fallPortalBusy = false

	applyTint(false)

	portalAcc = nil
	pruneWorn()

	-- old character's joints are gone, reset the animation system
	animRestore()
	anim.weight = 0
	anim.target = 0

	task.wait(1)
	animEnsure()
	giveGun()
end)

---------------------------------------------------------------------
-- MAIN LOOP
---------------------------------------------------------------------

local lastAccCheck = 0
local lastPortalScan = 0

bind(RunService.RenderStepped, function(dt)
	local time = os.clock()

	-- blaster was missing: keep looking so equipping it works without a respawn
	if currentGun and currentGun.missing and time - lastAccCheck > 0.5 then
		lastAccCheck = time

		local okAcc, swapped = pcall(currentGun.checkAccessory)

		if okAcc and swapped then
			toast("BLASTER ACCESSORY DETECTED", RED_HI)
		end
	end

	-- find the worn portal accessory early so it can be hidden until a portal opens
	if not portalAcc and time - lastPortalScan > 1 then
		lastPortalScan = time
		pcall(getPortalAcc)
	end

	crosshair.Visible = equipped and useCenterAim()

	if currentGun and currentGun.drive then
		pcall(currentGun.drive, dt, time)
	end

	if currentGun and equipped then
		local ok, err = pcall(currentGun.update, dt, time)

		if not ok and not env.__PortalGunWarned then
			env.__PortalGunWarned = true
			warn("[Portal Device] gun update error: " .. tostring(err))
		end
	end

	animUpdate(dt, time)

	pcall(portalAccDrive, dt)

	for index = #active, 1, -1 do
		local portal = active[index]

		if portal.dead then
			destroyPortal(portal)
			table.remove(active, index)
		else
			updatePortal(portal, time)
		end
	end

	checkTeleport()
end)

---------------------------------------------------------------------
-- CLEANUP
---------------------------------------------------------------------

env.__PortalGunCleanup = function()
	for _, connection in ipairs(connections) do
		pcall(function()
			connection:Disconnect()
		end)
	end

	pcall(restoreAllWorn)
	pcall(animRestore)

	for _, portal in ipairs(active) do
		pcall(function()
			if portal.openTween then
				portal.openTween:Cancel()
			end

			destroyPortal(portal)
		end)
	end

	table.clear(active)
	table.clear(portals)

	pcall(function() gui:Destroy() end)
	pcall(function() portalFolder:Destroy() end)

	if currentGun then
		pcall(function()
			currentGun.tool:Destroy()

		end)
	end

	env.__PortalGunCleanup = nil
	equipped = false
	currentGun = nil
end

---------------------------------------------------------------------
-- START
---------------------------------------------------------------------

refreshUI()
pcall(queueReload)

if player.Character then
	animEnsure()
	giveGun()
end

print("[Portal Device] loaded. Tap/click = fire | E mode (LINK/BLINK) | F clear portals | G teleport points | H players | tap Portal A/B in the HUD to select a slot | header buttons switch INTERDIMENSIONAL / OUTERDIMENSIONAL (walk into the portal to join a game)")
