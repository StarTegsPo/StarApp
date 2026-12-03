--!strict
-- InteractionController: input + interaction UI.
--   PC:      Shift run · C/Ctrl sneak (toggle) · F flashlight ·
--            Q release cart · E leave hiding spot · P pause · Q/E spectate
--   Mobile:  on-screen RUN / SNEAK / LIGHT / CART / EXIT buttons
--   Prompts: custom-styled ProximityPrompts (key chip, action, hold bar),
--            tappable on touch screens.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)
local Components = require(script.Parent.Parent.UI.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create
local player = Players.LocalPlayer

local InteractionController = {}
local S: any

local runHeld = false
local sneakToggled = false
local sentMode = ""
local promptGuis: { [ProximityPrompt]: BillboardGui } = {}

local function controlMode(key: string, default: string): string
	local settings = ClientState.get("settings")
	local value = if type(settings) == "table" then settings[key] else nil
	return if value == "hold" or value == "toggle" then value else default
end
-- press / release of the run or sneak control, honouring Hold / Toggle
local function runInput(down: boolean)
	if controlMode("runMode", "hold") == "toggle" then
		if down then
			runHeld = not runHeld
		end
	else
		runHeld = down
	end
	if runHeld then
		sneakToggled = false
	end
end
local function sneakInput(down: boolean)
	if controlMode("sneakMode", "toggle") == "toggle" then
		if down then
			sneakToggled = not sneakToggled
		end
	else
		sneakToggled = down
	end
	if sneakToggled then
		runHeld = false
	end
end

local function updateMovement()
	local mode = if runHeld then "Run" elseif sneakToggled then "Sneak" else "Walk"
	if mode ~= sentMode then
		sentMode = mode
		Net.fire("SetMovement", mode)
	end
	ClientState.set("moveIntent", mode)
end

local function inGame(): boolean
	return ClientState.inMatch() and ClientState.isAlive() and not ClientState.get("paused")
end

----------------------------------------------------------------------
-- actions
----------------------------------------------------------------------
local function toggleFlashlight()
	if inGame() then
		Net.fire("ToggleFlashlight")
	end
end

local function releaseCart()
	if inGame() then
		Net.fire("CartAction", "Toggle") -- let go of the cart / take it back
	end
end

local function exitHide()
	if player:GetAttribute("Hidden") then
		Net.fire("ExitHide")
	end
end

----------------------------------------------------------------------
-- shift tools + team signals (the server validates everything)
----------------------------------------------------------------------
local function useItem()
	if not ClientState.inMatch() or player:GetAttribute("Hidden") then
		return
	end
	local camera = workspace.CurrentCamera
	local aim = if camera then camera.CFrame.LookVector else Vector3.new(0, 0, -1)
	local ItemConfig = require(game:GetService("ReplicatedStorage").Shared.Config.ItemConfig)
	local profile = ClientState.get("profile")
	for _, id in ItemConfig.Order do
		if profile and profile.items and (profile.items[id] or 0) > 0 then
			Net.fire("UseItem", id, aim)
			return
		end
	end
	S.UIController.HUD.toast("You have no shift tools. Buy them in the SHOP (TOOLS).", "info", 3)
end

local function sendSignal(kind: string)
	if ClientState.inMatch() and ClientState.isAlive() then
		Net.fire("TeamSignal", kind)
	end
end

local SIGNAL_KEYS = {
	[Enum.KeyCode.Z] = "Danger",
	[Enum.KeyCode.X] = "Found",
	[Enum.KeyCode.V] = "Help",
	[Enum.KeyCode.B] = "Done",
}

----------------------------------------------------------------------
-- keyboard
----------------------------------------------------------------------
local function onInputBegan(input: InputObject, processed: boolean)
	-- Space is bound to jumping (ContextActionService) and may arrive as
	-- "processed": handle hold-breath before the processed check
	if (input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.ButtonA) and player:GetAttribute("Hidden") and not UserInputService:GetFocusedTextBox() then
		Net.fire("HoldBreath", true)
		return
	end
	if processed then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.LeftShift or key == Enum.KeyCode.RightShift or key == Enum.KeyCode.ButtonL3 then
		runInput(true)
		updateMovement()
	elseif key == Enum.KeyCode.C or key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.ButtonR3 then
		sneakInput(true)
		updateMovement()
	elseif key == Enum.KeyCode.F or key == Enum.KeyCode.DPadUp then
		toggleFlashlight()
	elseif key == Enum.KeyCode.Q then
		if ClientState.get("screen") == "Spectate" then
			S.SpectateController:Cycle(-1)
		else
			releaseCart()
		end
	elseif key == Enum.KeyCode.E then
		if ClientState.get("screen") == "Spectate" then
			S.SpectateController:Cycle(1)
		elseif player:GetAttribute("Hidden") then
			exitHide()
		end
	elseif key == Enum.KeyCode.P or key == Enum.KeyCode.ButtonStart then
		S.UIController:TogglePause()
	elseif key == Enum.KeyCode.G or key == Enum.KeyCode.DPadLeft then
		useItem()
	elseif key == Enum.KeyCode.DPadRight then
		sendSignal("Danger")
	elseif SIGNAL_KEYS[key] then
		sendSignal(SIGNAL_KEYS[key])
	end
end

local function onInputEnded(input: InputObject)
	local key = input.KeyCode
	if (key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonA) and player:GetAttribute("Hidden") then
		Net.fire("HoldBreath", false)
	end
	if key == Enum.KeyCode.LeftShift or key == Enum.KeyCode.RightShift or key == Enum.KeyCode.ButtonL3 then
		runInput(false)
		updateMovement()
	elseif key == Enum.KeyCode.C or key == Enum.KeyCode.LeftControl or key == Enum.KeyCode.ButtonR3 then
		sneakInput(false)
		updateMovement()
	end
end

----------------------------------------------------------------------
-- mobile buttons
----------------------------------------------------------------------
local function mobileButton(parent: Instance, text: string, position: UDim2, size: number): TextButton
	local button = create("TextButton", {
		Name = text,
		Size = UDim2.fromOffset(size, size),
		Position = position,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 0.25,
		Text = text,
		Font = F.Bold,
		TextSize = 13,
		TextColor3 = C.White,
		AutoButtonColor = false,
		Parent = parent,
	})
	Components.corner(size // 2).Parent = button
	Components.stroke(C.Stroke, 1.5, 0.2).Parent = button
	-- user opacity (Settings > Controls), applied by SettingsController
	game:GetService("CollectionService"):AddTag(button, "MobileButton")
	local opacity = math.clamp((S.SettingsController:Get() or {}).buttonOpacity or 1, 0.3, 1)
	button.BackgroundTransparency = 1 - opacity * 0.75
	button.TextTransparency = 1 - opacity
	return button
end

local function buildMobile()
	local container = S.UIController.HUD.MobileContainer :: Frame?
	if not container then
		return
	end
	local run = mobileButton(container, "RUN", UDim2.new(1, -50, 1, -50), 84)
	local sneak = mobileButton(container, "SNEAK", UDim2.new(1, -150, 1, -30), 64)
	local function paint()
		run.BackgroundColor3 = if runHeld then C.Red else C.Background
		sneak.BackgroundColor3 = if sneakToggled then C.Red else C.Background
	end
	-- Settings > Run button / Sneak button: Hold or Tap to toggle
	for _, entry in { { run, runInput }, { sneak, sneakInput } } do
		local button, handler = entry[1] :: GuiButton, entry[2] :: (boolean) -> ()
		button.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				handler(true)
				paint()
				updateMovement()
			end
		end)
		button.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.Touch then
				handler(false)
				paint()
				updateMovement()
			end
		end)
	end
	mobileButton(container, "LIGHT", UDim2.new(1, -40, 1, -150), 58).Activated:Connect(toggleFlashlight)
	local cart = mobileButton(container, "CART", UDim2.new(1, -210, 1, -100), 58)
	cart.Activated:Connect(releaseCart)
	local exit = mobileButton(container, "EXIT", UDim2.new(1, -150, 1, -200), 70)
	exit.Activated:Connect(exitHide)
	-- shift tool + team signals (thumb-sized, away from RUN / SNEAK)
	local item = mobileButton(container, "ITEM", UDim2.new(1, -225, 1, -170), 58)
	item.Activated:Connect(useItem)
	local signal = mobileButton(container, "SIGNAL", UDim2.new(1, -40, 1, -225), 54)
	signal.TextSize = 11
	local options: { TextButton } = {}
	local optionToken = 0
	local function closeOptions()
		for _, b in options do
			b.Visible = false
		end
	end
	for i, kind in { "Danger", "Found", "Help", "Done" } do
		local label = ({ Danger = "DANGER", Found = "FOUND", Help = "HELP", Done = "DONE" })[kind]
		local b = mobileButton(container, label, UDim2.new(1, -40 - i * 58, 1, -225), 52) -- a row left of SIGNAL
		b.TextSize = 10
		b.Visible = false
		b.Activated:Connect(function()
			sendSignal(kind)
			closeOptions()
		end)
		table.insert(options, b)
	end
	signal.Activated:Connect(function()
		local open = not options[1].Visible
		for _, b in options do
			b.Visible = open
		end
		optionToken += 1
		local my = optionToken
		task.delay(4, function()
			if my == optionToken then
				closeOptions()
			end
		end)
	end)
	local breath = mobileButton(container, "BREATH", UDim2.new(1, -50, 1, -50), 84)
	breath.Visible = false
	breath.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			Net.fire("HoldBreath", true)
			breath.BackgroundColor3 = C.Red
		end
	end)
	breath.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch then
			Net.fire("HoldBreath", false)
			breath.BackgroundColor3 = C.Background
		end
	end)
	local function refresh()
		local hidden = player:GetAttribute("Hidden") == true
		cart.Visible = player:GetAttribute("Pushing") ~= true and ClientState.inMatch() -- only to take your cart BACK
		exit.Visible = hidden
		breath.Visible = hidden
		run.Visible = not hidden
		local profile = ClientState.get("profile")
		local hasItem = false
		for _, n in (profile and profile.items) or {} do
			if n > 0 then
				hasItem = true
			end
		end
		item.Visible = hasItem and not hidden and ClientState.inMatch()
		signal.Visible = ClientState.inMatch() and ClientState.isAlive() and not hidden
		if not signal.Visible then
			closeOptions()
		end
	end
	player:GetAttributeChangedSignal("Pushing"):Connect(refresh)
	player:GetAttributeChangedSignal("InMatch"):Connect(refresh)
	player:GetAttributeChangedSignal("Alive"):Connect(refresh)
	ClientState.Changed:Connect(function(key)
		if key == "profile" then
			refresh()
		end
	end)
	player:GetAttributeChangedSignal("Hidden"):Connect(refresh)
	refresh()
	-- spectator controls (on the HUD's spectator bar)
	local hud = S.UIController.HUD
	if hud.SpectatePrev then
		hud.SpectatePrev.Activated:Connect(function()
			S.SpectateController:Cycle(-1)
		end)
		hud.SpectateNext.Activated:Connect(function()
			S.SpectateController:Cycle(1)
		end)
	end
end

----------------------------------------------------------------------
-- custom proximity prompts
----------------------------------------------------------------------
local function keyText(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType): string
	if inputType == Enum.ProximityPromptInputType.Touch then
		return "TAP"
	elseif inputType == Enum.ProximityPromptInputType.Gamepad then
		local name = prompt.GamepadKeyCode.Name
		return (string.gsub(name, "Button", ""))
	end
	return prompt.KeyboardKeyCode.Name
end

local function onPromptShown(prompt: ProximityPrompt, inputType: Enum.ProximityPromptInputType)
	if prompt.Style ~= Enum.ProximityPromptStyle.Custom then
		return
	end
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local adornee = prompt.Parent
	if not adornee or not (adornee:IsA("BasePart") or adornee:IsA("Attachment") or adornee:IsA("Model")) then
		return
	end
	local gui = create("BillboardGui", {
		Name = "Prompt",
		Adornee = adornee,
		Size = UDim2.fromOffset(240, 58),
		StudsOffset = Vector3.new(0, 1.4, 0),
		AlwaysOnTop = true,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Active = true,
		Parent = playerGui,
	})
	local frame = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Background, BackgroundTransparency = 0.15, AutoButtonColor = false, Text = "", Parent = gui })
	Components.corner(6).Parent = frame
	Components.stroke(C.Stroke, 1, 0.3).Parent = frame
	local chip = create("Frame", { Size = UDim2.fromOffset(42, 42), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = C.Red, BorderSizePixel = 0, Parent = frame })
	Components.corner(6).Parent = chip
	Components.label({ Text = keyText(prompt, inputType), Font = F.Bold, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = chip })
	local action = Components.label({ Text = string.upper(prompt.ActionText), Font = F.Bold, TextSize = 16, Size = UDim2.new(1, -66, 0, 22), Position = UDim2.fromOffset(60, 8), TextWrapped = false, Parent = frame })
	local object = Components.label({ Text = prompt.ObjectText, Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -66, 0, 18), Position = UDim2.fromOffset(60, 30), TextWrapped = false, Parent = frame })
	local progressTrack = create("Frame", { Size = UDim2.new(1, -16, 0, 3), Position = UDim2.new(0, 8, 1, -6), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Visible = prompt.HoldDuration > 0, Parent = frame })
	local progress = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.RedBright, BorderSizePixel = 0, Parent = progressTrack })
	local scale = create("UIScale", { Scale = 0.85, Parent = frame })
	Components.tween(scale, UIConfig.Tween.Normal, { Scale = 1 })
	local connections = {}
	table.insert(connections, prompt.PromptButtonHoldBegan:Connect(function()
		progress.Size = UDim2.fromScale(0, 1)
		Components.tween(progress, TweenInfo.new(prompt.HoldDuration, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1, 1) })
		Components.tween(scale, UIConfig.Tween.Fast, { Scale = 0.95 })
	end))
	table.insert(connections, prompt.PromptButtonHoldEnded:Connect(function()
		Components.tween(progress, UIConfig.Tween.Fast, { Size = UDim2.fromScale(0, 1) })
		Components.tween(scale, UIConfig.Tween.Fast, { Scale = 1 })
	end))
	table.insert(connections, prompt.Triggered:Connect(function()
		chip.BackgroundColor3 = C.White
		Components.tween(chip, UIConfig.Tween.Normal, { BackgroundColor3 = C.Red })
	end))
	table.insert(connections, prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
		action.Text = string.upper(prompt.ActionText)
	end))
	table.insert(connections, prompt:GetPropertyChangedSignal("ObjectText"):Connect(function()
		object.Text = prompt.ObjectText
	end))
	-- touch: tap/hold the prompt itself
	frame.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldBegin()
		end
	end)
	frame.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			prompt:InputHoldEnd()
		end
	end)
	gui.Destroying:Connect(function()
		for _, c in connections do
			c:Disconnect()
		end
	end)
	promptGuis[prompt] = gui
end

local function onPromptHidden(prompt: ProximityPrompt)
	local gui = promptGuis[prompt]
	if gui then
		promptGuis[prompt] = nil
		gui:Destroy()
	end
end

function InteractionController:Init(services)
	S = services
end

function InteractionController:Start()
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	ProximityPromptService.PromptShown:Connect(onPromptShown)
	ProximityPromptService.PromptHidden:Connect(onPromptHidden)
	ProximityPromptService.MaxPromptsVisible = 3
	if UserInputService.TouchEnabled then
		buildMobile()
	else
		-- spectate buttons are still clickable with a mouse
		local hud = S.UIController.HUD
		if hud.SpectatePrev then
			hud.SpectatePrev.Activated:Connect(function()
				S.SpectateController:Cycle(-1)
			end)
			hud.SpectateNext.Activated:Connect(function()
				S.SpectateController:Cycle(1)
			end)
		end
	end
	-- reset intent when a new match/day starts
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		runHeld = false
		sneakToggled = false
		updateMovement()
	end)
	-- prompts are useless while hidden / dead / paused
	ClientState.Changed:Connect(function(key)
		if key == "paused" or key == "screen" then
			ProximityPromptService.Enabled = not ClientState.get("paused") and ClientState.get("screen") ~= "Spectate"
		end
	end)
	updateMovement()
end

return InteractionController
