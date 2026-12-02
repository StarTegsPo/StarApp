--!strict
-- UIController: builds every ScreenGui and decides what is visible.
--
-- ScreenGuis (PlayerGui):  MainMenu · LobbyUI · GameHUD ·
--                          SettingsUI · ResultsUI · Transition
-- Flow:
--   join -> MainMenu (cinematic camera) -> PLAY -> LobbyUI (rooms)
--   close LobbyUI -> walk around the parking lot (SHIFT TERMINAL reopens it)
--   match -> GameHUD (+ spectator bar when dead) -> ResultsUI between days
--   -> victory / defeat -> back to the lobby

local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)
local UI = script.Parent.Parent.UI
local Components = require(UI.Components)
local MainMenu = require(UI.Screens.MainMenu)
local LobbyUI = require(UI.Screens.LobbyUI)
local GameHUD = require(UI.Screens.GameHUD)
local AdminUI = require(UI.Screens.AdminUI)
local AchievementsUI = require(UI.Screens.AchievementsUI)
local SettingsUI = require(UI.Screens.SettingsUI)
local ResultsUI = require(UI.Screens.ResultsUI)
local Transition = require(UI.Screens.Transition)
local NoteUI = require(UI.Screens.NoteUI)
local ShopUI = require(UI.Screens.ShopUI)
local PromoUI = require(UI.Screens.PromoUI)
local DeathScreen = require(UI.Screens.DeathScreen)
local Notifications = require(UI.Notifications)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local player = Players.LocalPlayer

local UIController = {}
UIController.HUD = GameHUD
UIController.Transition = Transition

local S: any
local lobbyHint: Frame
local roots: { [string]: Frame } = {}

local function uiScale(): number
	local settings = ClientState.get("settings")
	return if settings then settings.uiScale else 1
end

local function makeScreen(name: string, order: number, playerGui: PlayerGui): Frame
	local gui = Components.screen(name, order, playerGui)
	local root = Components.responsiveRoot(gui, uiScale)
	roots[name] = root
	return root
end

-- A Modal button frees the mouse while first-person is locked.
local function addModal(frame: GuiObject)
	Components.create("TextButton", { Name = "ModalUnlock", Modal = true, BackgroundTransparency = 1, Text = "", Size = UDim2.fromOffset(1, 1), Parent = frame })
end

local function disableCoreGui()
	for _ = 1, 20 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
			StarterGui:SetCore("ResetButtonCallback", false)
		end)
		if ok then
			return
		end
		task.wait(0.5)
	end
end

----------------------------------------------------------------------
-- navigation
----------------------------------------------------------------------
function UIController:OpenMenu()
	LobbyUI.hide()
	lobbyHint.Visible = false
	MainMenu.show()
	MainMenu.setProfile(ClientState.get("profile"))
	ClientState.set("screen", "Menu")
end

function UIController:OpenLobby()
	if ClientState.inMatch() then
		return
	end
	MainMenu.hide()
	NoteUI.hideArchive()
	ShopUI.hide()
	PromoUI.hide()
	lobbyHint.Visible = false
	LobbyUI.show()
	ClientState.set("screen", "Lobby")
end

function UIController:CloseLobby()
	LobbyUI.hide()
	lobbyHint.Visible = not ClientState.inMatch()
	ClientState.set("screen", "Roam")
end

function UIController:TogglePause()
	if not ClientState.inMatch() or ResultsUI.isVisible() then
		return
	end
	-- there is no pause in a co-op shift: P / the gear button opens the
	-- settings (with LEAVE SHIFT) and closes them again
	if SettingsUI.isVisible() then
		SettingsUI.hide()
		return
	end
	ClientState.set("paused", true)
	SettingsUI.show(function()
		ClientState.set("paused", false)
	end)
end

function UIController:IsResultsVisible(): boolean
	return ResultsUI.isVisible()
end

function UIController:IsShopVisible(): boolean
	return ShopUI.isVisible()
end

function UIController:ShowDeathScreen(info: any, survivors: number)
	DeathScreen.show(info, survivors)
end

function UIController:HideDeathScreen()
	DeathScreen.hide()
end

function UIController:OpenSettings(returnTo: (() -> ())?)
	SettingsUI.show(returnTo)
end

local function refreshForMatchState()
	local inMatch = ClientState.inMatch()
	if inMatch then
		MainMenu.hide()
		LobbyUI.hide()
		lobbyHint.Visible = false
		local out = ClientState.isOut()
		GameHUD.setVisible(not out)
		ClientState.set("screen", if out then "Spectate" else "Game")
	else
		GameHUD.setVisible(false)
		GameHUD.setSpectating(nil)
			ClientState.set("paused", false)
		if not MainMenu.isVisible() and not LobbyUI.isVisible() then
			lobbyHint.Visible = true
			ClientState.set("screen", "Roam")
		end
	end
end

----------------------------------------------------------------------
-- events from the server
----------------------------------------------------------------------
local EVENT_BANNERS = {
	PowerOutage = { "POWER FAILURE", "Find the main breaker in the ELECTRICAL room", C.RedBright },
	PowerRestored = { "POWER RESTORED", nil, C.Green },
	Alarm = { "ALARM", "The noise covers your steps... and draws it in", C.Amber },
	StorageNoise = { "", nil, nil },
	Frenzy = { "IT IS ENRAGED", "Time is up. Finish the list. Get out.", C.RedBright },
	QuotaComplete = { "LIST COMPLETE", "Everyone to the SAFE ZONE by the exit", C.Green },
	HideCheck = { "DON'T. MOVE.", nil, C.RedBright },
	Restless = { "IT'S RESTLESS", "It roams faster and follows the noise", C.Amber },
	PAMusic = { "", nil, nil },
	Anomaly = { "", nil, nil },
	Phantom = { "", nil, nil },
	LightsSweep = { "", nil, nil },
}

local function onMatchEvent(name: string, data: any)
	if name == "OpenLobby" then
		UIController:OpenLobby()
		return
	end
	if name == "Stage" and type(data) == "table" then
		local STAGES = {
			Preparation = { "PREPARE", "Read your list. Pick roles. Grab a cart.", C.White },
			Shopping = { "SHOPPING", "The lights are on - but it is already walking the aisles. Stay quiet.", C.White },
			Tension = { "SOMETHING IS WRONG", "The lights flicker. Something moves in the back.", C.Amber },
			Hunt = { "LIGHTS OUT", "It hunts by sound. Move carefully. Hide when it's close.", C.RedBright },
			Escape = { "GET OUT", "Everyone to the SAFE ZONE by the exit.", C.Green },
		}
		local entry = STAGES[data.stage]
		if entry then
			GameHUD.banner(entry[1], entry[2], entry[3])
		end
		return
	end
	if name == "Intercom" and type(data) == "table" then
		GameHUD.toast("INTERCOM: " .. tostring(data.text), "info", 6)
		return
	end
	if name == "PowerRestored" and type(data) == "table" and data.by then
		GameHUD.banner("POWER RESTORED", "by " .. tostring(data.by), C.Green)
		return
	end
	local entry = EVENT_BANNERS[name]
	if entry and entry[1] ~= "" then
		GameHUD.banner(entry[1], entry[2], entry[3])
	end
end

function UIController:Init(services)
	S = services
end

function UIController:Start()
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	task.spawn(disableCoreGui)

	local hudRoot = makeScreen("GameHUD", 5, playerGui)
	local menuRoot = makeScreen("MainMenu", 10, playerGui)
	local lobbyRoot = makeScreen("LobbyUI", 20, playerGui)
	local resultsRoot = makeScreen("ResultsUI", 45, playerGui)
	local settingsRoot = makeScreen("SettingsUI", 50, playerGui)
	local noteRoot = makeScreen("NoteUI", 47, playerGui)
	NoteUI.build(noteRoot)
	ShopUI.build(menuRoot)
	DeathScreen.build(resultsRoot, {
		onSpectate = function()
			ClientState.set("screen", "Spectate")
		end,
		onLobby = function()
			Net.fire("LeaveMatch")
		end,
	})
	PromoUI.build(menuRoot)
	AdminUI.build(menuRoot)
	AchievementsUI.build(menuRoot)
	Transition.build(playerGui)
	Notifications.build(playerGui, uiScale)

	GameHUD.build(hudRoot)
	GameHUD.connect()
	MainMenu.build(menuRoot, {
		onPlay = function()
			self:OpenLobby()
		end,
		onSettings = function()
			self:OpenSettings()
		end,
		onArchive = function()
			ShopUI.hide()
			PromoUI.hide()
			local profile = ClientState.get("profile")
			NoteUI.showArchive(profile and profile.notes)
		end,
		onShop = function()
			AdminUI.hide()
			PromoUI.hide()
			NoteUI.hideArchive()
			ShopUI.show(ClientState.get("profile"))
		end,
		onCodes = function()
			ShopUI.hide()
			NoteUI.hideArchive()
			PromoUI.show()
		end,
		onAchievements = function()
			ShopUI.hide()
			PromoUI.hide()
			AdminUI.hide()
			NoteUI.hideArchive()
			AchievementsUI.show(ClientState.get("profile"))
		end,
		onAdmin = function()
			ShopUI.hide()
			PromoUI.hide()
			NoteUI.hideArchive()
			AdminUI.show()
		end,
		onLanguage = function()
			local current = if S.LocaleController then S.LocaleController:GetLanguage() else "en"
			S.SettingsController:Set("language", if current == "ru" then "en" else "ru")
		end,
	})
	LobbyUI.build(lobbyRoot, function()
		self:CloseLobby()
	end)
	SettingsUI.build(settingsRoot, S.SettingsController)
	SettingsUI.setLeaveHandler(function()
		ClientState.set("paused", false)
		Net.fire("LeaveMatch")
	end)
	ResultsUI.build(resultsRoot)
	for _, root in { menuRoot, lobbyRoot, resultsRoot, settingsRoot } do
		addModal(root:FindFirstChildWhichIsA("Frame") :: Frame)
	end

	-- small persistent hint while roaming the parking lot
	lobbyHint = Components.panel({ Size = UDim2.fromOffset(330, 64), Position = UDim2.new(0, 24, 1, -24), AnchorPoint = Vector2.new(0, 1), Visible = false, Parent = hudRoot })
	Components.label({ Text = "Walk to the <b>SHIFT TERMINAL</b> to find a shift", Font = F.Body, TextSize = 14, Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(14, 0), Parent = lobbyHint })
	Components.button({ text = "MENU", size = UDim2.fromOffset(80, 40), position = UDim2.new(1, -12, 0.5, 0), anchor = Vector2.new(1, 0.5), style = "ghost", parent = lobbyHint, onClick = function()
		self:OpenMenu()
	end })

	-- pause / spectate buttons on touch devices
	if GameHUD.PauseButton then
		GameHUD.PauseButton.Activated:Connect(function()
			self:TogglePause()
		end)
	end

	-- remotes
	Net.listen("Notify", function(text, kind, duration)
		Notifications.push(text, kind, duration)
	end)
	-- team signals: a message + a marker in the world at the sender's spot
	Net.listen("Signal", function(fromName, kind, position)
		if type(fromName) == "string" and type(kind) == "string" then
			GameHUD.showSignal(fromName, kind, if typeof(position) == "Vector3" then position else nil)
		end
	end)
	Net.listen("LobbyUpdate", function(snapshot)
		if type(snapshot) == "table" then
			ClientState.set("lobby", snapshot)
			LobbyUI.update(snapshot)
		end
	end)
	Net.listen("Countdown", function(seconds)
		if type(seconds) == "number" then
			LobbyUI.countdown(seconds)
		end
	end)
	Net.listen("Transition", function(title, subtitle, duration)
		Transition.play(title or "", subtitle, duration)
	end)
	Net.listen("Results", function(payload)
		if type(payload) == "table" then
					SettingsUI.hide()
			ResultsUI.show(payload)
		end
	end)
	Net.listen("MatchEvent", onMatchEvent)
	Net.listen("ShowNote", function(noteId, isNew)
		if type(noteId) == "string" then
			NoteUI.show(noteId, isNew == true)
			if isNew then
				GameHUD.toast("NEW NOTE ADDED TO THE ARCHIVE", "success", 3)
			end
		end
	end)

	ClientState.Changed:Connect(function(key, value)
		if key == "profile" then
			MainMenu.setProfile(value)
			ShopUI.setProfile(value)
			AchievementsUI.setProfile(value)
		end
	end)
	for _, attribute in { "InMatch", "Alive", "Lives" } do
		player:GetAttributeChangedSignal(attribute):Connect(refreshForMatchState)
	end
	ClientState.MatchChanged:Connect(function(attribute, value)
		if attribute == "Phase" and value == "Day" then
			ResultsUI.hide()
		end
		-- a shift ends / a new one starts: no message survives the transition
		if attribute == "Phase" and (value == "Intro" or value == "Results" or value == "Victory" or value == "Defeat" or value == "Lobby") then
			Notifications.clear()
		end
	end)
	-- moving between main screens (menu, lobby, game, spectate) clears them too
	local lastScreen = ClientState.get("screen")
	ClientState.Changed:Connect(function(key, value)
		if key == "screen" and value ~= lastScreen then
			local wasMatch = lastScreen == "Game" or lastScreen == "Spectate"
			local isMatch = value == "Game" or value == "Spectate"
			if wasMatch ~= isMatch then
				Notifications.clear()
			end
			lastScreen = value
		end
	end)

	-- keyboard shortcut to reopen the main menu while roaming
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.M and not ClientState.inMatch() then
			if MainMenu.isVisible() then
				MainMenu.hide()
				refreshForMatchState()
			else
				self:OpenMenu()
			end
		end
	end)

	if ClientState.inMatch() then
		refreshForMatchState()
	elseif game:GetService("ReplicatedStorage"):GetAttribute("ServerMode") == "GamePlace" then
		ClientState.set("screen", "Roam") -- no lobby in the game place
		Transition.play("NIGHT SHIFT", "Waiting for your crew...", 6)
	else
		self:OpenMenu()
	end
	Net.fire("ClientReady")
end

return UIController
