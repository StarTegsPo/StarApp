--!strict
-- MainMenu: PLAY · HOW TO PLAY · SETTINGS · CREDITS, plus the player's profile.
-- Shown over a slow cinematic shot of the lobby (CameraController).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local GameConfig = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local Components = require(script.Parent.Parent.Components)
local Net = require(Shared.Util.Net)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local MainMenu = {}

export type Callbacks = { onAchievements: (() -> ())?, onAdmin: (() -> ())?, onLanguage: (() -> ())?, onPlay: () -> (), onSettings: () -> (), onArchive: (() -> ())?, onShop: (() -> ())?, onCodes: (() -> ())? }

local root: Frame
local menu: Frame
local howTo: Frame
local credits: Frame
local profileLabel: TextLabel
local titleLabel: TextLabel

local HOW_TO = {
	{ "THE JOB", "Every shift you start with a cart (it holds 5 products). Find the products on the list - they are outlined and marked - and scan them at the checkout by the exit. When the list is complete, the whole crew gathers in the SAFE ZONE by the exit." },
	{ "THE STOCKER", "Something lives in the store. It hears EVERYTHING - footsteps, carts, crashes, doors - and sees what is in front of it. The louder you are, the farther it hears you; shelves and corners break its line of sight." },
	{ "NOISE", "Watch the NOISE meter. Sneak (C / Ctrl) to stay silent, walk normally, run (Shift) only when you must. Sprinting is fast but deafening." },
	{ "CARTS", "Products you take go straight into your cart. You never let go of it (after hiding, Q takes it back). A cart that crashes into anything is the LOUDEST sound in the store - it will come running." },
	{ "SURVIVE", "You have 5 lives: when it catches you, you wake up at the entrance with one life less. The SAFE ZONE by the exit always protects you. Hide in lockers, stalls and box forts. Batteries and spicy chips (faster run) lie on the shelves." },
	{ "DAYS", "Each shift needs more products, the creature gets faster and its hearing sharper. It is faster than you walking - only running gets you away. When the lights go out, it hunts." },
}

local function section(parent: Instance, heading: string, body: string, order: number)
	local frame = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = order, Parent = parent })
	Components.list(4).Parent = frame
	Components.label({ Text = heading, Font = F.Heading, TextSize = 15, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = frame })
	Components.label({ Text = body, Font = F.Body, TextSize = 15, TextColor3 = C.White, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = frame })
end

local function modal(name: string, heading: string): (Frame, Frame)
	local panel = Components.panel({ Name = name, Size = UDim2.fromOffset(560, 560), Position = UDim2.new(0.5, 120, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Visible = false, Parent = root })
	Components.label({ Text = heading, Font = F.Title, TextSize = 34, Size = UDim2.new(1, -40, 0, 50), Position = UDim2.fromOffset(24, 16), Parent = panel })
	local scroll = create("ScrollingFrame", {
		Size = UDim2.new(1, -48, 1, -140),
		Position = UDim2.fromOffset(24, 74),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = C.Red,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = panel,
	})
	Components.list(14).Parent = scroll
	Components.button({ text = "BACK", size = UDim2.fromOffset(160, 42), position = UDim2.new(1, -24, 1, -18), anchor = Vector2.new(1, 1), style = "ghost", parent = panel, onClick = function()
		Components.hide(panel)
	end })
	return panel, scroll
end

function MainMenu.build(parent: Frame, callbacks: Callbacks)
	root = create("Frame", { Name = "MainMenu", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = true, Parent = parent })
	-- left darkening gradient for readability
	local shade = create("Frame", { Size = UDim2.fromScale(0.62, 1), BackgroundColor3 = C.Black, BorderSizePixel = 0, Parent = root })
	create("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(0.7, 0.45), NumberSequenceKeypoint.new(1, 1) }), Parent = shade })
	-- subtle CCTV scanlines (pure UI, no assets)
	local scan = create("Frame", { Name = "Scanlines", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = root })
	for i = 0, 59 do
		create("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromScale(0, i / 60), BackgroundColor3 = C.Black, BackgroundTransparency = 0.82, BorderSizePixel = 0, Parent = scan })
	end
	local bottom = create("Frame", { Size = UDim2.fromScale(1, 0.3), Position = UDim2.fromScale(0, 0.7), BackgroundColor3 = C.Black, BorderSizePixel = 0, Parent = root })
	-- language switch (top right): EN <-> RU, same setting as Settings > Language
	if callbacks.onLanguage then
		local langButton = Components.button({ text = "EN / RU", size = UDim2.fromOffset(110, 38), position = UDim2.new(1, -130, 0, 20), style = "ghost", textSize = 14, parent = root, onClick = function()
			callbacks.onLanguage()
		end })
		langButton.Name = "LanguageToggle"
	end
	create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) }), Parent = bottom })

	menu = create("Frame", { Name = "Menu", Size = UDim2.fromOffset(420, 630), Position = UDim2.new(0, 90, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1, Parent = root })
	titleLabel = Components.label({ Text = GameConfig.GameName, Font = F.Title, TextSize = 82, Size = UDim2.new(1, 200, 0, 90), TextColor3 = C.White, TextWrapped = false, Parent = menu })
	create("UIStroke", { Color = C.RedDark, Thickness = 2, Transparency = 0.3, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = titleLabel })
	Components.label({ Text = "A CO-OP HORROR SHIFT  ·  1-6 PLAYERS", Font = F.Bold, TextSize = 15, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(4, 92), Parent = menu })
	local buttons = create("Frame", { Size = UDim2.new(1, 0, 0, 372), Position = UDim2.fromOffset(0, 150), BackgroundTransparency = 1, Parent = menu })
	Components.list(12).Parent = buttons
	Components.button({ text = "PLAY", style = "primary", size = UDim2.fromOffset(300, 54), textSize = 20, layoutOrder = 1, parent = buttons, onClick = callbacks.onPlay })
	Components.button({ text = "HOW TO PLAY", size = UDim2.fromOffset(300, 46), layoutOrder = 2, parent = buttons, onClick = function()
		Components.hide(credits, true)
		Components.show(howTo)
	end })
	Components.button({ text = "SETTINGS", size = UDim2.fromOffset(300, 46), layoutOrder = 3, parent = buttons, onClick = callbacks.onSettings })
	-- shop + codes share one row to keep the menu compact
	local row = create("Frame", { Size = UDim2.fromOffset(300, 46), BackgroundTransparency = 1, LayoutOrder = 4, Parent = buttons })
	Components.button({ text = "SHOP", size = UDim2.new(0.5, -5, 1, 0), parent = row, onClick = function()
		Components.hide(howTo, true)
		Components.hide(credits, true)
		if callbacks.onShop then
			callbacks.onShop()
		end
	end })
	Components.button({ text = "CODES", size = UDim2.new(0.5, -5, 1, 0), position = UDim2.new(0.5, 5, 0, 0), parent = row, onClick = function()
		Components.hide(howTo, true)
		Components.hide(credits, true)
		if callbacks.onCodes then
			callbacks.onCodes()
		end
	end })
	-- archive + achievements share one row
	local row2 = create("Frame", { Size = UDim2.fromOffset(300, 46), BackgroundTransparency = 1, LayoutOrder = 5, Parent = buttons })
	Components.button({ text = "ARCHIVE", size = UDim2.new(0.5, -5, 1, 0), parent = row2, onClick = function()
		Components.hide(howTo, true)
		Components.hide(credits, true)
		if callbacks.onArchive then
			callbacks.onArchive()
		end
	end })
	Components.button({ text = "ACHIEVEMENTS", size = UDim2.new(0.5, -5, 1, 0), position = UDim2.new(0.5, 5, 0, 0), textSize = 13, parent = row2, onClick = function()
		Components.hide(howTo, true)
		Components.hide(credits, true)
		if callbacks.onAchievements then
			callbacks.onAchievements()
		end
	end })
	Components.button({ text = "CREDITS", size = UDim2.fromOffset(300, 46), layoutOrder = 6, parent = buttons, onClick = function()
		Components.hide(howTo, true)
		Components.show(credits)
	end })
	-- reconnect: back to the crew's running shift (offered by the server)
	local rejoinButton = Components.button({ text = "REJOIN SHIFT", style = "primary", size = UDim2.fromOffset(300, 46), layoutOrder = 0, parent = buttons, onClick = function()
		Net.fire("Rejoin")
	end })
	local function refreshRejoin()
		rejoinButton.Visible = game:GetService("Players").LocalPlayer:GetAttribute("RejoinAvailable") == true
	end
	refreshRejoin()
	game:GetService("Players").LocalPlayer:GetAttributeChangedSignal("RejoinAvailable"):Connect(refreshRejoin)
	-- admin panel: only for admins (attribute set by the server, re-checked there)
	local adminButton = Components.button({ text = "ADMIN", style = "danger", size = UDim2.fromOffset(300, 40), layoutOrder = 7, parent = buttons, onClick = function()
		Components.hide(howTo, true)
		Components.hide(credits, true)
		if callbacks.onAdmin then
			callbacks.onAdmin()
		end
	end })
	local localPlayer = game:GetService("Players").LocalPlayer
	local function refreshAdmin()
		adminButton.Visible = localPlayer:GetAttribute("IsAdmin") == true
	end
	refreshAdmin()
	localPlayer:GetAttributeChangedSignal("IsAdmin"):Connect(refreshAdmin)
	profileLabel = Components.label({ Text = "Loading profile...", Font = F.Body, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 80), Position = UDim2.fromOffset(4, 530), Parent = menu })
	Components.label({ Text = "v" .. GameConfig.Version, Font = F.Mono, TextSize = 12, TextColor3 = C.TextFaint, Size = UDim2.fromOffset(200, 16), Position = UDim2.new(1, -20, 1, -16), AnchorPoint = Vector2.new(1, 1), TextXAlignment = Enum.TextXAlignment.Right, Parent = root })

	local _howToPanel, howToScroll = modal("HowToPlay", "HOW TO PLAY")
	howTo = _howToPanel
	for i, entry in HOW_TO do
		section(howToScroll, entry[1], entry[2], i)
	end
	section(howToScroll, "CONTROLS (PC)", "WASD move · Shift run · C/Ctrl sneak · E take / interact · Q take your cart back (after hiding) · F flashlight · P settings · Q/E switch player while spectating", 20)
	section(howToScroll, "CONTROLS (MOBILE)", "Thumbstick to move · on-screen buttons for RUN, SNEAK, LIGHT and CART · tap prompts to interact · gear button = settings", 21)

	local _creditsPanel, creditsScroll = modal("Credits", "CREDITS")
	credits = _creditsPanel
	section(creditsScroll, "NIGHT SHIFT", "An original co-op horror experience built entirely with Luau and Roblox primitives.", 1)
	section(creditsScroll, "DESIGN & CODE", "Game design, systems, AI, UI and level generation: the NIGHT SHIFT team.", 2)
	section(creditsScroll, "AUDIO", "All sounds are Roblox built-in client sounds, reshaped with pitch, reverb and distortion effects. Plug your own uploaded audio into AudioConfig.", 3)
	section(creditsScroll, "THANK YOU", "...for working the night shift. Please stay quiet.", 4)

	-- slow neon flicker on the title
	task.spawn(function()
		local rng = Random.new()
		while root.Parent do
			task.wait(rng:NextNumber(2, 6))
			if root.Visible then
				for _ = 1, rng:NextInteger(1, 3) do
					titleLabel.TextTransparency = 0.6
					task.wait(0.05)
					titleLabel.TextTransparency = 0
					task.wait(rng:NextNumber(0.04, 0.12))
				end
			end
		end
	end)
end

function MainMenu.setProfile(profile: any)
	if not profileLabel then
		return
	end
	if not profile then
		profileLabel.Text = "Profile unavailable"
		return
	end
	local stats = profile.stats or {}
	local best = if (stats.bestDay or 0) > #GameConfig.Days then "ALL DAYS SURVIVED" elseif (stats.bestDay or 0) > 0 then "best: day " .. stats.bestDay else "no shifts yet"
	local fastest = if (stats.fastestDay or 0) > 0 then "  ·  fastest day " .. Format.time(stats.fastestDay) else ""
	local notes = 0
	for _ in profile.notes or {} do
		notes += 1
	end
	fastest ..= string.format("\n%d / 12 notes found", notes)
	profileLabel.Text = string.format(
		'<font color="#CD2D30">%s</font>  ·  LVL %d  ·  %d tokens\n%s  ·  %d wins  ·  %d products%s%s',
		string.upper(profile.title or "Trainee"),
		profile.level or 1,
		profile.tokens or 0,
		best,
		stats.wins or 0,
		stats.productsCollected or 0,
		fastest,
		if profile.state == "Loading" then "\nloading profile..." elseif profile.saving == false then "\n(progress is not being saved this session)" elseif profile.saveState == "Error" then "\nsave failed - retrying..." else "\nprogress saved"
	)
end

function MainMenu.show()
	root.Visible = true
	Components.show(menu, 30)
end

function MainMenu.hide()
	Components.hide(howTo, true)
	Components.hide(credits, true)
	root.Visible = false
end

function MainMenu.isVisible(): boolean
	return root.Visible
end

return MainMenu
