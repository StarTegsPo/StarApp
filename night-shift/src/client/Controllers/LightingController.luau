--!strict
-- LightingController: five visual states for the store, blended smoothly.
--   Normal    - cold fluorescent store at night: readable, slightly desaturated
--   Partial   - many dead tubes (later days): darker pockets, more contrast
--   Emergency - power failure after the backup kicks in: red emergency light
--   Blackout  - the first seconds of a power failure: almost nothing visible
--   Alert     - the creature is investigating / searching
--   Hunt      - an active chase: the store lights sag, colours drain
--   Final     - escape phase (list complete): red glow until the crew clocks out
--   + a subtle "danger" overlay from the client's own proximity estimate
-- The server picks the base state (MatchState.LightingState); danger comes
-- from the client's own danger estimate. Lobby / menu use the "Outside" profile.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local ClientState = require(script.Parent.Parent.ClientState)

local LightingController = {}
local S: any

type Profile = {
	ambient: Color3,
	outdoor: Color3,
	brightness: number,
	exposure: number,
	tint: Color3,
	saturation: number,
	contrast: number,
	gradeBrightness: number,
	bloom: number,
	fixtures: number, -- multiplier for the store's light fixtures
}

local PROFILES: { [string]: Profile } = {
	Outside = { ambient = Color3.fromRGB(10, 10, 14), outdoor = Color3.fromRGB(28, 30, 40), brightness = 0.35, exposure = 0.15, tint = Color3.fromRGB(225, 232, 245), saturation = -0.2, contrast = 0.1, gradeBrightness = -0.02, bloom = 0.6, fixtures = 1 },
	Normal = { ambient = Color3.fromRGB(14, 15, 19), outdoor = Color3.fromRGB(20, 21, 26), brightness = 0.3, exposure = 0.1, tint = Color3.fromRGB(222, 232, 246), saturation = -0.28, contrast = 0.12, gradeBrightness = -0.02, bloom = 0.55, fixtures = 1 },
	Partial = { ambient = Color3.fromRGB(9, 10, 13), outdoor = Color3.fromRGB(14, 15, 19), brightness = 0.25, exposure = 0.0, tint = Color3.fromRGB(215, 225, 238), saturation = -0.34, contrast = 0.2, gradeBrightness = -0.05, bloom = 0.6, fixtures = 0.85 },
	Emergency = { ambient = Color3.fromRGB(26, 6, 6), outdoor = Color3.fromRGB(18, 4, 4), brightness = 0.2, exposure = 0.05, tint = Color3.fromRGB(255, 200, 195), saturation = -0.15, contrast = 0.24, gradeBrightness = -0.06, bloom = 0.8, fixtures = 0 },
	-- Chapter 1 build-up before the blackout: slightly dimmer, greener fluorescents
	Tension = { ambient = Color3.fromRGB(12, 14, 15), outdoor = Color3.fromRGB(16, 18, 20), brightness = 0.27, exposure = 0.04, tint = Color3.fromRGB(215, 232, 222), saturation = -0.36, contrast = 0.17, gradeBrightness = -0.03, bloom = 0.6, fixtures = 0.9 },
	-- the creature is investigating / searching: colder, a touch darker
	Alert = { ambient = Color3.fromRGB(11, 13, 18), outdoor = Color3.fromRGB(16, 18, 24), brightness = 0.27, exposure = 0.03, tint = Color3.fromRGB(210, 225, 248), saturation = -0.34, contrast = 0.18, gradeBrightness = -0.03, bloom = 0.55, fixtures = 0.92 },
	-- active hunt: the store's lights sag, contrast bites, colours drain
	Hunt = { ambient = Color3.fromRGB(8, 9, 14), outdoor = Color3.fromRGB(10, 11, 16), brightness = 0.22, exposure = -0.05, tint = Color3.fromRGB(205, 215, 245), saturation = -0.5, contrast = 0.28, gradeBrightness = -0.06, bloom = 0.7, fixtures = 0.72 },
	-- escape / final scene: the list is done - warm red alarm glow over a dim store
	Final = { ambient = Color3.fromRGB(20, 8, 8), outdoor = Color3.fromRGB(16, 6, 6), brightness = 0.24, exposure = 0.0, tint = Color3.fromRGB(255, 210, 200), saturation = -0.2, contrast = 0.24, gradeBrightness = -0.04, bloom = 0.75, fixtures = 0.7 },
	Blackout = { ambient = Color3.fromRGB(3, 3, 5), outdoor = Color3.fromRGB(4, 4, 6), brightness = 0.1, exposure = -0.2, tint = Color3.fromRGB(200, 205, 220), saturation = -0.5, contrast = 0.1, gradeBrightness = -0.1, bloom = 0.3, fixtures = 0 },
}
LightingController.Profiles = PROFILES

local current: Profile = table.clone(PROFILES.Outside)
local grade: ColorCorrectionEffect? = nil
local bloom: BloomEffect? = nil

local function lerpProfile(target: Profile, alpha: number)
	current.ambient = current.ambient:Lerp(target.ambient, alpha)
	current.outdoor = current.outdoor:Lerp(target.outdoor, alpha)
	current.tint = current.tint:Lerp(target.tint, alpha)
	for _, key in { "brightness", "exposure", "saturation", "contrast", "gradeBrightness", "bloom", "fixtures" } do
		(current :: any)[key] += ((target :: any)[key] - (current :: any)[key]) * alpha
	end
end

function LightingController:GetStateName(): string
	if not ClientState.inMatch() then
		return "Outside"
	end
	local name = ClientState.match("LightingState") or "Normal"
	return if PROFILES[name] then name else "Normal"
end

function LightingController:Init(services)
	S = services
end

function LightingController:Start()
	grade = Lighting:WaitForChild("Grade", 10) :: ColorCorrectionEffect?
	bloom = Lighting:WaitForChild("Bloom", 10) :: BloomEffect?
	RunService.Heartbeat:Connect(function(dt)
		local target = PROFILES[self:GetStateName()]
		-- blackouts hit instantly; everything else fades over ~1.5 s
		local speed = if target == PROFILES.Blackout then 6 else 1.6
		lerpProfile(target, math.clamp(dt * speed, 0, 1))
		-- danger overlay (the creature is near / hunting)
		local danger = if ClientState.inMatch() then (ClientState.get("danger") or 0) else 0
		Lighting.Ambient = current.ambient:Lerp(Color3.fromRGB(4, 5, 9), danger * 0.5)
		Lighting.OutdoorAmbient = current.outdoor
		Lighting.Brightness = current.brightness
		Lighting.ExposureCompensation = current.exposure - danger * 0.15
		if grade then
			grade.TintColor = current.tint:Lerp(Color3.fromRGB(200, 215, 240), danger * 0.6)
			grade.Saturation = current.saturation - danger * 0.2
			grade.Contrast = current.contrast + danger * 0.12
			grade.Brightness = current.gradeBrightness - danger * 0.04
		end
		if bloom then
			bloom.Intensity = current.bloom
		end
		ClientState.setQuiet("fixtureMultiplier", current.fixtures)
		ClientState.setQuiet("emergencyLights", ClientState.inMatch() and ClientState.match("LightingState") == "Emergency")
	end)
end

return LightingController
