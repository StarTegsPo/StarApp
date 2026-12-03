--!strict
-- ClientState: small reactive store shared by all client controllers.
-- Server-replicated match data is read from ReplicatedStorage.MatchState
-- attributes; local UI state lives here.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Signal = require(Shared.Util.Signal)

local ClientState = {}

ClientState.Changed = Signal.new() -- (key, value)
ClientState.MatchChanged = Signal.new() -- (attribute, value)
ClientState.Player = Players.LocalPlayer

local store: { [string]: any } = {
	profile = nil,
	settings = {
		musicVolume = 0.7,
		sfxVolume = 0.85,
		sensitivity = 1,
		quality = "High",
		cameraEffects = true,
		headBob = true,
		uiScale = 1,
		showNoiseNumbers = true,
		fieldOfView = 75,
		ambientVolume = 0.8,
		monsterVolume = 1,
		captions = false,
		productHighlights = true,
		jumpscares = true,
		language = "auto",
		runMode = "hold",
		sneakMode = "toggle",
		masterVolume = 1,
		musicEnabled = true,
		effects = true,
		uiVolume = 0.8,
		buttonOpacity = 1,
		showBody = true,
	},
	lobby = nil,
	screen = "Menu", -- Menu | Lobby | Game | Spectate
	paused = false,
	noise = 0, -- smoothed noise meter value
	danger = 0, -- 0..1 how close / alert the monster is (audio + effects)
}

function ClientState.get(key: string): any
	return store[key]
end

function ClientState.set(key: string, value: any)
	if store[key] == value and type(value) ~= "table" then
		return
	end
	store[key] = value
	ClientState.Changed:Fire(key, value)
end

-- per-frame values (noise, danger): stored without firing Changed so that
-- subscribers don't run every frame; readers poll with ClientState.get
function ClientState.setQuiet(key: string, value: any)
	store[key] = value
end

local matchFolder = ReplicatedStorage:WaitForChild("MatchState")
ClientState.MatchFolder = matchFolder

matchFolder.AttributeChanged:Connect(function(attribute)
	ClientState.MatchChanged:Fire(attribute, matchFolder:GetAttribute(attribute))
end)

function ClientState.match(key: string): any
	return matchFolder:GetAttribute(key)
end

function ClientState.required(): { any }
	local raw = matchFolder:GetAttribute("Required")
	if type(raw) ~= "string" or raw == "" then
		return {}
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return if ok and type(decoded) == "table" then decoded else {}
end

function ClientState.carrying(): { string }
	local raw = ClientState.Player:GetAttribute("Carrying")
	if type(raw) ~= "string" or raw == "" then
		return {}
	end
	local ok, decoded = pcall(function()
		return HttpService:JSONDecode(raw)
	end)
	return if ok and type(decoded) == "table" then decoded else {}
end

function ClientState.inMatch(): boolean
	return ClientState.Player:GetAttribute("InMatch") == true
end

function ClientState.isAlive(): boolean
	return ClientState.Player:GetAttribute("Alive") == true
end

-- Out of the shift for good: dead with no lives left. Only then the
-- spectator camera / "watch your crew" exist (never while still playing).
function ClientState.isOut(): boolean
	local p = ClientState.Player
	return p:GetAttribute("Alive") == false and (p:GetAttribute("Lives") or 0) <= 0
end

return ClientState
