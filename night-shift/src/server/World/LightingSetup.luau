--!strict
-- LightingSetup: global night lighting + post-processing.
-- The client fine-tunes atmosphere density per zone and per graphics setting.

local Lighting = game:GetService("Lighting")

local LightingSetup = {}

local function ensure(className: string, name: string): Instance
	local existing = Lighting:FindFirstChild(name)
	if existing and existing:IsA(className) then
		return existing
	end
	local instance = Instance.new(className)
	instance.Name = name
	instance.Parent = Lighting
	return instance
end

function LightingSetup.apply()
	Lighting.ClockTime = 0.4
	Lighting.Brightness = 0.6
	Lighting.Ambient = Color3.fromRGB(40, 42, 50) -- the client blends per phase (LightingController)
	Lighting.OutdoorAmbient = Color3.fromRGB(46, 50, 62)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.35
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.4
	Lighting.ExposureCompensation = 0.15
	Lighting.FogEnd = 100000

	local atmosphere = ensure("Atmosphere", "NightAtmosphere") :: Atmosphere
	atmosphere.Density = 0.22
	atmosphere.Offset = 0.1
	atmosphere.Color = Color3.fromRGB(60, 66, 78)
	atmosphere.Decay = Color3.fromRGB(30, 30, 36)
	atmosphere.Glare = 0
	atmosphere.Haze = 1.6

	local sky = ensure("Sky", "NightSky") :: Sky
	sky.StarCount = 2200
	sky.CelestialBodiesShown = true
	sky.MoonAngularSize = 9

	local bloom = ensure("BloomEffect", "Bloom") :: BloomEffect
	bloom.Intensity = 0.6
	bloom.Size = 30
	bloom.Threshold = 1.4

	local color = ensure("ColorCorrectionEffect", "Grade") :: ColorCorrectionEffect
	color.Saturation = -0.28
	color.Contrast = 0.12
	color.Brightness = -0.02
	color.TintColor = Color3.fromRGB(225, 232, 245)

	local dof = ensure("DepthOfFieldEffect", "DepthOfField") :: DepthOfFieldEffect
	dof.Enabled = false
	dof.FarIntensity = 0.25
	dof.FocusDistance = 40
	dof.InFocusRadius = 40
	dof.NearIntensity = 0

	-- per-player effects created by the client: DamageGrade, DangerBlur
end

return LightingSetup
