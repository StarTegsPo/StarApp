--!strict
-- SettingsController: applies + persists player settings.
--   music / sfx volume      -> SoundGroups
--   mouse sensitivity        -> UserInputService.MouseDeltaSensitivity
--   field of view            -> Camera.FieldOfView (CameraController reads it)
--   graphics quality         -> post-processing, light shadows, light culling distance
--   camera effects / head bob-> read by CameraController / EffectsController
--   UI scale                 -> every ScreenGui root
-- Saved to the DataStore through the SaveSettings remote (debounced).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)

local SettingsController = {}

local saveToken = 0

local QUALITY = {
	Low = { cullDistance = 110, shadows = false, bloom = false, dof = false, particles = false },
	Medium = { cullDistance = 170, shadows = false, bloom = true, dof = false, particles = true },
	High = { cullDistance = 240, shadows = true, bloom = true, dof = true, particles = true },
	-- Ultra: farther lights, more shadow-casting lamps, all effects (strong PCs)
	Ultra = { cullDistance = 340, shadows = true, bloom = true, dof = true, particles = true, shadowDistance = 100 },
}
SettingsController.Quality = QUALITY

function SettingsController:Get(): any
	return ClientState.get("settings")
end

function SettingsController:QualityProfile(): any
	return QUALITY[self:Get().quality] or QUALITY.High
end

function SettingsController:Apply()
	local settings = self:Get()
	-- Master scales every group; Music can be switched off on its own
	local master = settings.masterVolume or 1
	local music = SoundService:FindFirstChild("Music")
	if music and music:IsA("SoundGroup") then
		music.Volume = if settings.musicEnabled == false then 0 else settings.musicVolume * master
	end
	local sfx = SoundService:FindFirstChild("SFX")
	if sfx and sfx:IsA("SoundGroup") then
		sfx.Volume = settings.sfxVolume * master
	end
	-- Ambient and Monster are independent of SFX (each has its own slider)
	for name, value in { Ambient = settings.ambientVolume, Monster = settings.monsterVolume } do
		local group = SoundService:FindFirstChild(name)
		if group and group:IsA("SoundGroup") then
			group.Volume = value * master
		end
	end
	local ui = SoundService:FindFirstChild("UI")
	if ui and ui:IsA("SoundGroup") then
		ui.Volume = (settings.uiVolume or 0.8) * master
	end
	pcall(function()
		UserInputService.MouseDeltaSensitivity = settings.sensitivity
	end)
	local quality = self:QualityProfile()
	local bloom = Lighting:FindFirstChild("Bloom")
	if bloom and bloom:IsA("BloomEffect") then
		bloom.Enabled = quality.bloom
	end
	local dof = Lighting:FindFirstChild("DepthOfField")
	if dof and dof:IsA("DepthOfFieldEffect") then
		dof.Enabled = quality.dof and ClientState.inMatch()
	end
	Lighting.GlobalShadows = quality.shadows
	-- the "particles" quality flag really controls particle effects
	for _, emitter in game:GetService("CollectionService"):GetTagged("QualityParticles") do
		if emitter:IsA("ParticleEmitter") then
			emitter.Enabled = quality.particles and settings.effects ~= false
		end
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		for _, gui in playerGui:GetChildren() do
			if gui:IsA("ScreenGui") and gui:GetAttribute("RefreshScale") ~= nil then
				gui:SetAttribute("RefreshScale", not gui:GetAttribute("RefreshScale"))
			end
		end
	end
	-- mobile on-screen buttons: user opacity (the stroke stays visible)
	local opacity = math.clamp(settings.buttonOpacity or 1, 0.3, 1)
	for _, button in game:GetService("CollectionService"):GetTagged("MobileButton") do
		if button:IsA("TextButton") then
			button.BackgroundTransparency = 1 - opacity * 0.75
			button.TextTransparency = 1 - opacity
		end
	end
	ClientState.Changed:Fire("settingsApplied", settings)
end

function SettingsController:Set(key: string, value: any)
	local settings = table.clone(self:Get())
	settings[key] = value
	ClientState.set("settings", settings)
	self:Apply()
	-- debounce saving (rate limited on the server as well)
	saveToken += 1
	local token = saveToken
	task.delay(2.5, function()
		if token == saveToken then
			Net.fire("SaveSettings", self:Get())
		end
	end)
end

function SettingsController:Init() end

function SettingsController:Start()
	-- particle emitters created later (new rooms / lobby) follow the setting too
	game:GetService("CollectionService"):GetInstanceAddedSignal("QualityParticles"):Connect(function(emitter)
		if emitter:IsA("ParticleEmitter") then
			emitter.Enabled = self:QualityProfile().particles and self:Get().effects ~= false
		end
	end)
	local settingsApplied = false
	Net.listen("ProfileUpdate", function(newProfile)
		if type(newProfile) ~= "table" then
			return
		end
		ClientState.set("profile", newProfile)
		-- the first update from a loaded profile carries the SAVED settings:
		-- apply them once (later updates must not undo local, unsaved changes)
		if not settingsApplied and newProfile.state ~= "Loading" and type(newProfile.settings) == "table" then
			settingsApplied = true
			self:MergeSettings(newProfile.settings)
		end
	end)
	self:Apply()
	-- re-apply DoF when entering / leaving a match
	Players.LocalPlayer:GetAttributeChangedSignal("InMatch"):Connect(function()
		self:Apply()
	end)
	task.spawn(function()
		self:LoadProfile()
	end)
end

function SettingsController:MergeSettings(saved: any)
	local merged = table.clone(self:Get())
	for k, v in saved do
		if merged[k] ~= nil and typeof(merged[k]) == typeof(v) then
			merged[k] = v
		end
	end
	ClientState.set("settings", merged)
	self:Apply()
end

function SettingsController:LoadProfile()
	local profile = Net.invoke("GetProfile")
	if profile then
		ClientState.set("profile", profile)
		if type(profile.settings) == "table" then
			local merged = table.clone(self:Get())
			for k, v in profile.settings do
				if merged[k] ~= nil and typeof(merged[k]) == typeof(v) then
					merged[k] = v
				end
			end
			ClientState.set("settings", merged)
		end
	end
	self:Apply()
end

return SettingsController
