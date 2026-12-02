--!strict
-- WeatherController: a rainy night (client-only, cosmetic).
--   outside (parking-lot lobby, outside the store): rain particles around the
--   camera, full rain sound; inside the store: no particles, the rain is a
--   muffled drumming on the roof, louder near the storefront.
--   Now and then distant thunder with a short lightning flash (never during
--   a blackout - it must not light up the store for free).
-- Particles follow Settings > Graphics > Atmospheric effects and quality.
-- Shift conditions (MatchState.Weather, ShiftDirector):
--   Storm  heavy rain; the SERVER sends each thunderclap (it really muffles
--          the crew's noise for a few seconds) - the random thunder is off
--   Steam  a broken pipe: thick haze (EnvironmentController owns the fog)

local Lighting = game:GetService("Lighting")
local Net = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Util.Net)
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ClientState = require(script.Parent.Parent.ClientState)

local WeatherController = {}
local S: any

local STORE_HALF = 500 -- the store occupies -500..500 on X and Z
local rainPart: BasePart? = nil
local rainEmitter: ParticleEmitter? = nil
local rainSound: Sound? = nil
local nextThunder = 0
local rng = Random.new()

-- pure: rain volume / particle multiplier for a weather state (unit-tested)
function WeatherController.intensity(weather: string?): number
	if weather == "Storm" then
		return 1.8
	end
	return 1
end

-- pure: how much rain the listener hears (unit-tested)
function WeatherController.rainLevel(position: Vector3): (boolean, number)
	local outside = math.abs(position.X) > STORE_HALF or math.abs(position.Z) > STORE_HALF
	if outside then
		return true, 1
	end
	-- inside: on the roof, a little louder near the glass storefront (z = 500)
	local nearFront = math.clamp((position.Z - 300) / 200, 0, 1)
	return false, 0.12 + nearFront * 0.25
end

local function build()
	local part = Instance.new("Part")
	part.Name = "RainVolume"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(120, 1, 120)
	part.Parent = workspace.CurrentCamera
	local e = Instance.new("ParticleEmitter")
	e.Rate = 400
	e.Lifetime = NumberRange.new(1.2, 1.6)
	e.Speed = NumberRange.new(70, 85)
	e.EmissionDirection = Enum.NormalId.Bottom
	e.SpreadAngle = Vector2.new(4, 4)
	e.Size = NumberSequence.new(0.06)
	e.Squash = NumberSequence.new(-4) -- long thin streaks
	e.Transparency = NumberSequence.new(0.55)
	e.Color = ColorSequence.new(Color3.fromRGB(190, 200, 215))
	e.LightInfluence = 1
	e.Orientation = Enum.ParticleOrientation.VelocityParallel
	e.Parent = part
	rainPart, rainEmitter = part, e
	local sound = AudioPlayer.create("Rain")
	if sound then
		sound.Volume = 0
		sound:Play()
		rainSound = sound
	end
end

local function thunder()
	AudioPlayer.play("Thunder", nil, rng:NextNumber(0.6, 1))
	-- lightning flash (outside light only, short)
	local before = Lighting.OutdoorAmbient
	Lighting.OutdoorAmbient = before:Lerp(Color3.fromRGB(200, 210, 230), 0.6)
	task.delay(0.08, function()
		Lighting.OutdoorAmbient = before
	end)
end

function WeatherController:Init(services)
	S = services
end

function WeatherController:Start()
	build()
	Net.listen("MatchEvent", function(name)
		if name == "Thunder" then
			thunder()
		end
	end)
	nextThunder = os.clock() + rng:NextNumber(40, 90)
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local outside, level = WeatherController.rainLevel(camera.CFrame.Position)
		if rainPart then
			rainPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 45, 0))
		end
		local weather = if ClientState.inMatch() then ClientState.match("Weather") else "Clear"
		acc += dt
		if acc >= 0.5 then
			acc = 0
			local settings = S.SettingsController:Get()
			local quality = S.SettingsController:QualityProfile()
			if rainEmitter then
				rainEmitter.Enabled = outside and quality.particles and settings.effects ~= false
				rainEmitter.Rate = if settings.quality == "Ultra" then 600 elseif settings.quality == "High" then 400 else 200
			end
			if rainEmitter and weather == "Storm" then
				rainEmitter.Rate *= 1.8
			end
			-- in a STORM shift the server owns the thunder (gameplay effect)
			if weather ~= "Storm" and os.clock() >= nextThunder then
				nextThunder = os.clock() + rng:NextNumber(50, 120)
				if ClientState.match("PowerOn") ~= false then
					thunder()
				end
			end
		end
		local intensity = WeatherController.intensity(weather)
		if rainSound then
			rainSound.Volume += (0.5 * level * intensity - rainSound.Volume) * math.clamp(dt * 1.5, 0, 1)
		end
	end)
end

return WeatherController
