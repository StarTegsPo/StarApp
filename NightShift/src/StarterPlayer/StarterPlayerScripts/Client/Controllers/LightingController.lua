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
	-- Readability first: a fairly high indoor ambient keeps shelves, products
	-- and the creature visible everywhere; the mood comes from colour grading,
	-- contrast and the lamps, and darkness grows phase by phase.
	Outside = { ambient = Color3.fromRGB(40, 42, 50), outdoor = Color3.fromRGB(46, 50, 62), brightness = 0.6, exposure = 0.25, tint = Color3.fromRGB(225, 232, 245), saturation = -0.15, contrast = 0.08, gradeBrightness = 0.0, bloom = 0.5, fixtures = 1 },
	Normal = { ambient = Color3.fromRGB(78, 80, 86), outdoor = Color3.fromRGB(54, 56, 62), brightness = 1, exposure = 0.3, tint = Color3.fromRGB(236, 240, 248), saturation = -0.1, contrast = 0.06, gradeBrightness = 0.02, bloom = 0.45, fixtures = 1.1 },
	Partial = { ambient = Color3.fromRGB(62, 64, 70), outdoor = Color3.fromRGB(44, 46, 52), brightness = 0.85, exposure = 0.22, tint = Color3.fromRGB(228, 234, 244), saturation = -0.16, contrast = 0.1, gradeBrightness = 0.0, bloom = 0.5, fixtures = 1.0 },
	Emergency = { ambient = Color3.fromRGB(58, 22, 22), outdoor = Color3.fromRGB(34, 12, 12), brightness = 0.5, exposure = 0.18, tint = Color3.fromRGB(255, 205, 200), saturation = -0.1, contrast = 0.16, gradeBrightness = -0.02, bloom = 0.75, fixtures = 0 },
	-- Chapter 1 build-up before the blackout: slightly dimmer, greener fluorescents
	Tension = { ambient = Color3.fromRGB(62, 68, 66), outdoor = Color3.fromRGB(44, 48, 46), brightness = 0.85, exposure = 0.2, tint = Color3.fromRGB(222, 238, 228), saturation = -0.22, contrast = 0.1, gradeBrightness = 0.0, bloom = 0.5, fixtures = 1.0 },
	-- the creature is investigating / searching: colder, a touch darker
	Alert = { ambient = Color3.fromRGB(60, 64, 74), outdoor = Color3.fromRGB(42, 46, 56), brightness = 0.85, exposure = 0.18, tint = Color3.fromRGB(218, 230, 250), saturation = -0.22, contrast = 0.12, gradeBrightness = -0.01, bloom = 0.5, fixtures = 1.0 },
	-- active hunt: the lamps sag, contrast bites, colours drain - still readable
	Hunt = { ambient = Color3.fromRGB(44, 46, 56), outdoor = Color3.fromRGB(30, 32, 40), brightness = 0.7, exposure = 0.1, tint = Color3.fromRGB(212, 222, 248), saturation = -0.38, contrast = 0.18, gradeBrightness = -0.03, bloom = 0.6, fixtures = 0.85 },
	-- escape / final scene: the list is done - warm red alarm glow over a dim store
	Final = { ambient = Color3.fromRGB(62, 34, 32), outdoor = Color3.fromRGB(40, 20, 20), brightness = 0.7, exposure = 0.12, tint = Color3.fromRGB(255, 215, 205), saturation = -0.15, contrast = 0.16, gradeBrightness = -0.02, bloom = 0.7, fixtures = 0.8 },
	-- power cut: dark, but shapes stay visible (the flashlight does the rest)
	Blackout = { ambient = Color3.fromRGB(22, 22, 30), outdoor = Color3.fromRGB(16, 16, 22), brightness = 0.3, exposure = -0.05, tint = Color3.fromRGB(205, 210, 228), saturation = -0.45, contrast = 0.08, gradeBrightness = -0.04, bloom = 0.3, fixtures = 0 },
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
		Lighting.Ambient = current.ambient:Lerp(Color3.fromRGB(14, 16, 22), danger * 0.3) -- darker when it is close, never pitch black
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
