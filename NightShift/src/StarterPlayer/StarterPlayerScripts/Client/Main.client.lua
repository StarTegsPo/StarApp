--!strict
-- NIGHT SHIFT - client bootstrap. Init every controller, then Start them.

local Controllers = script.Parent:WaitForChild("Controllers")

local ORDER = {
	"SettingsController",
	"LocaleController", -- before the UI is built: every label gets translated
	"UIController",
	"NoiseController",
	"InteractionController",
	"CameraController",
	"BodyViewController", -- your own arms / legs in first person
	"PlayerAnimator",
	"PlayerAnimationController",
	"AudioController",
	"AmbienceController",
	"AtmosphereController", -- V12: slow mood shifts (hush / hum / cold), chase aftermath
	"WeatherController",
	"MusicSequencer",
	"MonsterAnimator",
	"LightingController",
	"EnvironmentController",
	"CartFeelController", -- held cart inertia + solid hull (after EnvironmentController: wheels)
	"ProductMarkers",
	"SpectateController",
	"FearController",
	"EffectsController",
	"DeathController",
	"DiagnosticsController",
}

-- re-initialisation guard (e.g. the script being cloned twice by a plugin)
if script:GetAttribute("Started") then
	warn("[NightShift] client already started - ignoring duplicate bootstrap")
	return
end
script:SetAttribute("Started", true)

local registry: { [string]: any } = {}
for _, name in ORDER do
	registry[name] = require(Controllers:WaitForChild(name) :: ModuleScript)
end
for _, name in ORDER do
	local ok, err = pcall(function()
		registry[name]:Init(registry)
	end)
	if not ok then
		warn("[NightShift] init failed: " .. name .. " - " .. tostring(err))
	end
end
-- sequential start (later controllers use UI built by UIController);
-- controllers that need to wait for something do it in their own threads
for _, name in ORDER do
	local ok, err = pcall(function()
		registry[name]:Start()
	end)
	if not ok then
		warn("[NightShift] start failed: " .. name .. " - " .. tostring(err))
	end
end
