--!strict
-- NIGHT SHIFT - client bootstrap. Init every controller, then Start them.

local Controllers = script.Parent:WaitForChild("Controllers")

local ORDER = {
	"SettingsController",
	"UIController",
	"NoiseController",
	"InteractionController",
	"CameraController",
	"AudioController",
	"MonsterAnimator",
	"LightingController",
	"EnvironmentController",
	"ProductMarkers",
	"SpectateController",
	"EffectsController",
}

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
