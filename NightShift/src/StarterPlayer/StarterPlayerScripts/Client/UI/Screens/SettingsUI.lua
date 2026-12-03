--!strict
-- SettingsUI: audio / controls / graphics / camera / interface settings.
-- Every change is applied instantly and saved (debounced) to the DataStore.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Components = require(script.Parent.Parent.Components)
local ClientState = require(script.Parent.Parent.Parent.ClientState)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local SettingsUI = {}

local root: Frame
local panel: Frame
local content: ScrollingFrame
local controller: any
local onClosed: () -> () = function() end
local onLeave: () -> () = function() end
local leaveButton: TextButton? = nil
local confirmLeave: Frame

local function heading(text: string, order: number)
	Components.label({ Text = text, Font = F.Heading, TextSize = 13, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order, Parent = content })
end

local function percent(v: number): string
	return string.format("%d%%", math.floor(v * 100 + 0.5))
end

local TABS = { { "Graphics", "GRAPHICS" }, { "Audio", "AUDIO" }, { "Controls", "CONTROLS" }, { "Gameplay", "GAMEPLAY" }, { "Accessibility", "ACCESSIBILITY" } }
local currentTab = "Graphics"
local tabButtons: { [string]: TextButton } = {}

local function rebuild()
	for _, child in content:GetChildren() do
		if not child:IsA("UIListLayout") and not child:IsA("UIPadding") then
			child:Destroy()
		end
	end
	for id, b in tabButtons do
		local stroke = b:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if id == currentTab then C.RedBright else C.Stroke
			stroke.Thickness = if id == currentTab then 2 else 1
		end
	end
	local s = ClientState.get("settings")
	if currentTab == "Graphics" then
		heading("QUALITY", 1)
		Components.selector(content, "Quality", { "Low", "Medium", "High", "Ultra" }, s.quality, function(v)
			controller:Set("quality", v)
		end, 2)
		Components.label({ Text = "Low: no shadows, particles or bloom, fewer lights and ambience sources - for phones and weak PCs.", Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 3, Parent = content })
		Components.toggle(content, "Atmospheric effects (dust, steam, fog)", s.effects ~= false, function(v)
			controller:Set("effects", v)
		end, 4)
		Components.slider(content, "Field of view", 60, 95, s.fieldOfView, 1, function(v)
			return tostring(math.floor(v)) .. "°"
		end, function(v)
			controller:Set("fieldOfView", v)
		end, 5)
		heading("CAMERA", 10)
		Components.toggle(content, "Camera effects (shake, FOV pulse)", s.cameraEffects, function(v)
			controller:Set("cameraEffects", v)
		end, 11)
		Components.toggle(content, "Head bob", s.headBob, function(v)
			controller:Set("headBob", v)
		end, 12)
	elseif currentTab == "Audio" then
		heading("VOLUME", 1)
		Components.slider(content, "Master volume", 0, 1, s.masterVolume or 1, 0.05, percent, function(v)
			controller:Set("masterVolume", v)
		end, 2)
		Components.toggle(content, "Music", s.musicEnabled ~= false, function(v)
			controller:Set("musicEnabled", v)
		end, 3)
		Components.slider(content, "Music volume", 0, 1, s.musicVolume, 0.05, percent, function(v)
			controller:Set("musicVolume", v)
		end, 4)
		Components.slider(content, "Sound volume", 0, 1, s.sfxVolume, 0.05, percent, function(v)
			controller:Set("sfxVolume", v)
		end, 5)
		Components.slider(content, "Ambience volume", 0, 1, s.ambientVolume or 0.8, 0.05, percent, function(v)
			controller:Set("ambientVolume", v)
		end, 6)
		Components.slider(content, "Creature volume", 0.3, 1, s.monsterVolume or 1, 0.05, percent, function(v)
			controller:Set("monsterVolume", v)
		end, 7)
		Components.slider(content, "Interface volume", 0, 1, s.uiVolume or 0.8, 0.05, percent, function(v)
			controller:Set("uiVolume", v)
		end, 8)
		Components.label({ Text = "The creature can't be muted completely: you find it by ear.", Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 9, Parent = content })
	elseif currentTab == "Controls" then
		heading("CONTROLS", 1)
		Components.slider(content, "Mouse sensitivity", 0.2, 2.5, s.sensitivity, 0.05, function(v)
			return string.format("%.2fx", v)
		end, function(v)
			controller:Set("sensitivity", v)
		end, 2)
		local modeNames = { "Hold", "Tap to toggle" }
		local modeIds = { "hold", "toggle" }
		Components.selector(content, "Run button", modeNames, modeNames[table.find(modeIds, s.runMode or "hold") or 1], function(v)
			controller:Set("runMode", modeIds[table.find(modeNames, v) or 1])
		end, 3)
		Components.selector(content, "Sneak button", modeNames, modeNames[table.find(modeIds, s.sneakMode or "toggle") or 2], function(v)
			controller:Set("sneakMode", modeIds[table.find(modeNames, v) or 1])
		end, 4)
		Components.slider(content, "Touch button opacity", 0.3, 1, s.buttonOpacity or 1, 0.05, percent, function(v)
			controller:Set("buttonOpacity", v)
		end, 5)
	elseif currentTab == "Gameplay" then
		heading("LANGUAGE", 1)
		local languageNames = { "Auto", "English", "Русский" }
		local languageIds = { "auto", "en", "ru" }
		Components.selector(content, "Language", languageNames, languageNames[table.find(languageIds, s.language or "auto") or 1], function(v)
			controller:Set("language", languageIds[table.find(languageNames, v) or 1])
		end, 2)
		heading("INTERFACE", 10)
		Components.slider(content, "UI scale", 0.7, 1.3, s.uiScale, 0.05, percent, function(v)
			controller:Set("uiScale", v)
		end, 11)
		Components.toggle(content, "Show noise percentage", s.showNoiseNumbers, function(v)
			controller:Set("showNoiseNumbers", v)
		end, 12)
		Components.toggle(content, "Outline all needed products", s.productHighlights ~= false, function(v)
			controller:Set("productHighlights", v)
		end, 13)
		Components.toggle(content, "Show your arms and legs (first person)", s.showBody ~= false, function(v)
			controller:Set("showBody", v)
		end, 14)
	elseif currentTab == "Accessibility" then
		heading("ACCESSIBILITY", 1)
		Components.toggle(content, "Sound captions (with direction)", s.captions == true, function(v)
			controller:Set("captions", v)
		end, 2)
		Components.toggle(content, "Jumpscare on death", s.jumpscares ~= false, function(v)
			controller:Set("jumpscares", v)
		end, 3)
		Components.toggle(content, "Camera effects (shake, FOV pulse)", s.cameraEffects, function(v)
			controller:Set("cameraEffects", v)
		end, 4)
	end
	local profile = ClientState.get("profile")
	if profile and profile.saving == false then
		Components.label({ Text = "Settings can't be saved this session (data service unavailable).", TextColor3 = C.Amber, TextSize = 13, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 50, Parent = content })
	end
end

function SettingsUI.build(parent: Frame, settingsController: any)
	controller = settingsController
	root = create("Frame", { Name = "SettingsUI", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 5, Parent = parent })
	Components.backdrop(root, 0.4)
	panel = Components.panel({ Size = UDim2.fromOffset(620, 600), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = root })
	Components.label({ Text = "SETTINGS", Font = F.Title, TextSize = 36, Size = UDim2.new(1, -40, 0, 50), Position = UDim2.fromOffset(28, 16), Parent = panel })
	-- section tabs
	local tabRow = create("Frame", { Size = UDim2.new(1, -56, 0, 34), Position = UDim2.fromOffset(28, 72), BackgroundTransparency = 1, Parent = panel })
	Components.list(6, Enum.FillDirection.Horizontal).Parent = tabRow
	for i, entry in TABS do
		tabButtons[entry[1]] = Components.button({ text = entry[2], size = UDim2.new(0.2, -5, 1, 0), textSize = 11, layoutOrder = i, parent = tabRow, onClick = function()
			currentTab = entry[1]
			rebuild()
		end })
	end
	content = create("ScrollingFrame", {
		Size = UDim2.new(1, -56, 1, -190),
		Position = UDim2.fromOffset(28, 116),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = C.Red,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = panel,
	})
	Components.list(2).Parent = content
	create("UIPadding", { PaddingRight = UDim.new(0, 12), Parent = content })
	Components.button({ text = "DONE", style = "primary", size = UDim2.fromOffset(180, 46), position = UDim2.new(1, -28, 1, -20), anchor = Vector2.new(1, 1), parent = panel, onClick = function()
		SettingsUI.hide()
	end })
	-- in a shift the settings replace the pause menu: leave the shift from here
	leaveButton = Components.button({ text = "LEAVE SHIFT", style = "danger", size = UDim2.fromOffset(180, 46), position = UDim2.new(0, 28, 1, -20), anchor = Vector2.new(0, 1), parent = panel, onClick = function()
		confirmLeave.Visible = true
		Components.show(confirmLeave)
	end })
	confirmLeave = Components.panel({ Size = UDim2.fromOffset(380, 190), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 8, Parent = root })
	Components.label({ Text = "Leave the shift? Your crew will continue without you.", Font = F.Body, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -40, 0, 60), Position = UDim2.fromOffset(20, 24), Parent = confirmLeave })
	Components.button({ text = "STAY", size = UDim2.fromOffset(150, 46), position = UDim2.new(0.5, -8, 1, -24), anchor = Vector2.new(1, 1), parent = confirmLeave, onClick = function()
		Components.hide(confirmLeave)
	end })
	Components.button({ text = "LEAVE", style = "danger", size = UDim2.fromOffset(150, 46), position = UDim2.new(0.5, 8, 1, -24), anchor = Vector2.new(0, 1), parent = confirmLeave, onClick = function()
		Components.hide(confirmLeave, true)
		SettingsUI.hide()
		onLeave()
	end })
end

function SettingsUI.setLeaveHandler(fn: () -> ())
	onLeave = fn
end

function SettingsUI.show(closedCallback: (() -> ())?)
	onClosed = closedCallback or function() end
	rebuild()
	if leaveButton then
		leaveButton.Visible = ClientState.inMatch()
		confirmLeave.Visible = false
	end
	root.Visible = true
	Components.show(panel)
end

function SettingsUI.hide()
	Components.hide(panel)
	task.delay(0.15, function()
		root.Visible = false
	end)
	onClosed()
end

function SettingsUI.isVisible(): boolean
	return root ~= nil and root.Visible
end

return SettingsUI
