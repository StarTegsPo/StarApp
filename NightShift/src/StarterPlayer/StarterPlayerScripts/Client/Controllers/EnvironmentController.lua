--!strict
-- EnvironmentController: all purely visual world effects (client only).
--   * light fixtures: power state, broken / flickering lamps, distance culling
--   * emergency lights during a power failure (pulsing red)
--   * flicker events (a zone stutters), neon screens flicker
--   * zone fog (warehouse / cold storage are foggy)
--   * cart wheels spin + rolling squeak loops
--   * local camera-aimed flashlight for the owner

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)

local EnvironmentController = {}
local S: any

local player = Players.LocalPlayer
local rng = Random.new()

type Fixture = { part: BasePart, light: Light?, baseColor: Color3, baseBrightness: number, on: boolean, level: number }
local fixtures: { Fixture } = {}
local flickerUntil = 0
local flickerCenter = Vector3.zero
local flickerRadius = 0
local sweepUntil = 0
local sweepDuration = 1
local sweepFrom = -180

-- "anomaly": a tall silhouette at the end of the view, gone a moment later.
-- Client-only, harmless, and never where the real creature is.
local function showAnomaly()
	local camera = workspace.CurrentCamera
	if not camera or not ClientState.inMatch() or not ClientState.isAlive() then
		return
	end
	local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.1 then
		return
	end
	local origin = camera.CFrame.Position
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance, camera }
	local hit = workspace:Raycast(origin, look.Unit * 70, params)
	local distance = if hit then hit.Distance - 3 else 60
	if distance < 25 then
		return -- too close to be ambiguous: skip
	end
	local base = origin + look.Unit * distance
	local figure = Instance.new("Model")
	figure.Name = "Anomaly"
	local function piece(size: Vector3, offset: Vector3)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.fromRGB(8, 8, 10)
		p.Size = size
		p.CFrame = CFrame.lookAt(Vector3.new(base.X, 0, base.Z) + offset, Vector3.new(origin.X, offset.Y, origin.Z))
		p.Parent = figure
	end
	piece(Vector3.new(2.2, 5, 1), Vector3.new(0, 6.5, 0))
	piece(Vector3.new(1.3, 2, 1.6), Vector3.new(0, 9.9, -0.4))
	piece(Vector3.new(0.6, 6.4, 0.6), Vector3.new(-1.5, 5.4, -0.3))
	piece(Vector3.new(0.6, 6.4, 0.6), Vector3.new(1.5, 5.4, -0.3))
	piece(Vector3.new(0.8, 4.4, 0.8), Vector3.new(-0.6, 2.2, 0))
	piece(Vector3.new(0.8, 4.4, 0.8), Vector3.new(0.6, 2.2, 0))
	figure.Parent = camera
	task.delay(1.3, function()
		figure:Destroy()
	end)
end

local OFF_COLOR = Color3.fromRGB(40, 42, 46)

local function addFixture(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local light = part:FindFirstChildWhichIsA("Light")
	table.insert(fixtures, {
		part = part,
		light = light,
		baseColor = part.Color,
		baseBrightness = if light then (light :: any).Brightness else 0,
		on = true,
		level = -2,
	})
end

local function fixtureShouldBeOn(f: Fixture, now: number, inStore: boolean): (boolean, number)
	if not inStore then
		return true, 1
	end
	if ClientState.match("PowerOn") == false then
		return false, 0
	end
	if f.part:GetAttribute("Broken") then
		return false, 0
	end
	local intensity = 1
	if f.part:GetAttribute("Flicker") then
		local n = math.noise(now * 7, f.part.Position.X * 0.1, f.part.Position.Z * 0.1)
		if n > 0.25 then
			return false, 0
		end
		intensity = 0.6 + n
	end
	-- light sweep event: a band of darkness travels across the shop floor
	if now < sweepUntil then
		local progress = 1 - (sweepUntil - now) / sweepDuration
		local bandZ = sweepFrom + (if sweepFrom < 0 then 1 else -1) * progress * 560
		local pz = f.part.Position.Z
		if math.abs(pz - bandZ) < 45 and f.part.Position.X > -445 and f.part.Position.X < 262 then
			return false, 0
		end
	end
	if now < flickerUntil and (f.part.Position - flickerCenter).Magnitude < flickerRadius then
		if rng:NextNumber() < 0.45 then
			return false, 0
		end
	end
	return true, intensity
end

local function updateFixtures()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local now = os.clock()
	local cameraPos = camera.CFrame.Position
	local quality = S.SettingsController:QualityProfile()
	local cull = quality.cullDistance
	local inMatch = ClientState.inMatch()
	for _, f in fixtures do
		local on, intensity = fixtureShouldBeOn(f, now, inMatch)
		if not f.light then
			on = false -- housings without a light never glow
		end
		-- quantize so that only real changes cause property writes (perf)
		local level = if on then math.floor(math.clamp(intensity, 0, 1) * 8 + 0.5) else -1
		if level ~= f.level then
			f.level = level
			f.part.Color = if on then f.baseColor:Lerp(OFF_COLOR, 1 - level / 8) else OFF_COLOR
			f.part.Material = if on then Enum.Material.Neon else Enum.Material.SmoothPlastic
		end
		local light = f.light
		if light then
			local distance = (f.part.Position - cameraPos).Magnitude
			local inRange = distance < cull
			local enabled = on and inRange
			local shadows = quality.shadows and inRange and distance < (quality.shadowDistance or 60)
			if light.Enabled ~= enabled then
				light.Enabled = enabled
			end
			if enabled then
				local brightness = f.baseBrightness * (ClientState.get("fixtureMultiplier") or 1) * (level / 8)
				if math.abs((light :: any).Brightness - brightness) > 0.01 then
					(light :: any).Brightness = brightness
				end
			end
			if (light :: any).Shadows ~= shadows then
				(light :: any).Shadows = shadows
			end
		end
	end
end

local function updateEmergency(now: number)
	local outage = ClientState.get("emergencyLights") == true
	for _, lamp in CollectionService:GetTagged("EmergencyLight") do
		if lamp:IsA("BasePart") then
			local light = lamp:FindFirstChildWhichIsA("PointLight")
			local pulse = 0.6 + math.sin(now * 3) * 0.4
			lamp.Material = if outage then Enum.Material.Neon else Enum.Material.SmoothPlastic
			lamp.Color = if outage then Color3.fromRGB(255, 40, 30):Lerp(Color3.fromRGB(90, 10, 10), 1 - pulse) else Color3.fromRGB(90, 20, 20)
			if light then
				if light.Enabled ~= outage then
					light.Enabled = outage
				end
				if outage then
					light.Brightness = 1.4 * pulse
				end
			end
		end
	end
end

local function updateNeon(now: number)
	for _, part in CollectionService:GetTagged("FlickerNeon") do
		if part:IsA("BasePart") then
			local base = part:GetAttribute("BaseTransparency")
			if base == nil then
				base = part.Transparency
				part:SetAttribute("BaseTransparency", base)
			end
			local n = math.noise(now * 5, part.Position.X, part.Position.Z)
			local value = if n > 0.38 then 0.9 else base :: number
			if part.Transparency ~= value then
				part.Transparency = value -- only write on change (perf)
			end
		end
	end
end

----------------------------------------------------------------------
-- fog per zone
----------------------------------------------------------------------
local function updateFog(dt: number)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmosphere then
		return
	end
	local zone = ClientState.get("zone")
	-- light haze only: the far end of an aisle must stay readable
	local target = 0.2
	if ClientState.inMatch() and zone then
		target = 0.16 + zone.fog * 0.22
		if ClientState.match("PowerOn") == false then
			target += 0.06
		end
		-- STEAM LEAK shift condition: a thick haze cuts the view distance
		if ClientState.match("Weather") == "Steam" then
			target += 0.22
		end
	end
	atmosphere.Density += (target - atmosphere.Density) * math.clamp(dt * 0.8, 0, 1)
	-- colour grading is owned by LightingController
end

----------------------------------------------------------------------
-- carts
----------------------------------------------------------------------
type CartVisual = { model: Model, base: BasePart, wheels: { Motor6D }, roll: Sound?, angle: number }
local carts: { CartVisual } = {}

local function addCart(model: Instance)
	if not model:IsA("Model") then
		return
	end
	task.spawn(function()
		local base = model:WaitForChild("Base", 5) :: BasePart?
		if not base then
			return
		end
		local wheels = {}
		for _, d in model:GetDescendants() do
			if d:IsA("Motor6D") and d.Name == "WheelJoint" then
				table.insert(wheels, d)
			end
		end
		-- rolling wheels: volume and pitch follow the speed (heard by players;
		-- the creature hears it through NoiseConfig.Impulses.CartRolling)
		local roll: Sound? = AudioPlayer.create("CartRoll", base)
		if roll then
			roll.Volume = 0
			roll:Play()
		end
		table.insert(carts, { model = model, base = base, wheels = wheels, roll = roll, angle = 0 })
	end)
end

local function updateCarts(dt: number)
	local camera = workspace.CurrentCamera
	for i = #carts, 1, -1 do
		local cart = carts[i]
		if not cart.model.Parent then
			if cart.roll then
				cart.roll:Destroy()
			end
			table.remove(carts, i)
			continue
		end
		local v = cart.base.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local forward = v:Dot(cart.base.CFrame.LookVector)
		cart.angle += dt * forward / 0.45
		local near = camera and (cart.base.Position - camera.CFrame.Position).Magnitude < 90
		if near then
			for _, wheel in cart.wheels do
				local base = wheel:GetAttribute("BaseC0") :: CFrame?
				if not base then
					wheel:SetAttribute("BaseC0", wheel.C0)
					base = wheel.C0
				end
				wheel.C0 = (base :: CFrame) * CFrame.Angles(-cart.angle, 0, 0)
			end
		end
		if cart.roll then
			-- speed sets the level; a loaded basket rolls heavier (lower) and rattles more
			local items = tonumber(cart.model:GetAttribute("Items")) or 0
			local load = math.clamp(items / 5, 0, 1)
			local target = if speed > 1.5 then math.clamp(speed / 16, 0, 1) * (0.4 + load * 0.15) else 0
			cart.roll.Volume += (target - cart.roll.Volume) * math.clamp(dt * 6, 0, 1)
			cart.roll.PlaybackSpeed = 1.6 - load * 0.35 + math.clamp(speed / 20, 0, 1) * 1.2 + math.sin(os.clock() * (9 + load * 6)) * (0.1 + load * 0.08)
		end
	end
end

----------------------------------------------------------------------
-- local flashlight (aimed with the camera)
----------------------------------------------------------------------
local flashPart: Part? = nil
local flashLight: SpotLight? = nil

local function updateFlashlight()
	local on = player:GetAttribute("Flashlight") == true and ClientState.inMatch() and ClientState.isAlive()
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if head then
		local serverLight = head:FindFirstChild("Flashlight")
		if serverLight and serverLight:IsA("SpotLight") then
			serverLight.Enabled = false -- replaced locally by the camera light
		end
	end
	if not flashPart then
		local p = Instance.new("Part")
		p.Name = "LocalFlashlight"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Transparency = 1
		p.Size = Vector3.new(0.2, 0.2, 0.2)
		p.Parent = workspace.CurrentCamera
		local light = Instance.new("SpotLight")
		light.Face = Enum.NormalId.Front
		light.Range = GameConfig.Flashlight.Range
		light.Angle = GameConfig.Flashlight.Angle
		light.Brightness = GameConfig.Flashlight.Brightness
		light.Color = Color3.fromRGB(255, 244, 220)
		light.Shadows = true
		light.Parent = p
		flashPart = p
		flashLight = light
	end
	local camera = workspace.CurrentCamera
	if flashPart and flashLight and camera then
		flashLight.Enabled = on
		if on then
			local beam = player:GetAttribute("BeamColor")
			if typeof(beam) == "Color3" then
				flashLight.Color = beam
			end
			flashPart.CFrame = camera.CFrame * CFrame.new(0.6, -0.5, 0)
			local battery = player:GetAttribute("Battery") or 100
			-- weak battery: dim + flicker
			flashLight.Brightness = GameConfig.Flashlight.Brightness * (if battery < 15 then (0.4 + math.noise(os.clock() * 9) * 0.5) else 1)
			flashLight.Shadows = S.SettingsController:QualityProfile().shadows
		end
	end
end

function EnvironmentController:Init(services)
	S = services
end

function EnvironmentController:Start()
	CollectionService:GetInstanceAddedSignal("LightFixture"):Connect(addFixture)
	for _, part in CollectionService:GetTagged("LightFixture") do
		addFixture(part)
	end
	CollectionService:GetInstanceAddedSignal("Cart"):Connect(addCart)
	for _, model in CollectionService:GetTagged("Cart") do
		addCart(model)
	end
	Net.listen("MatchEvent", function(name, data)
		if name == "Flicker" and type(data) == "table" then
			flickerCenter = data.center or Vector3.zero
			flickerRadius = data.radius or 120
			flickerUntil = os.clock() + (data.duration or 8)
		elseif name == "LightsSweep" and type(data) == "table" then
			sweepDuration = data.duration or 10
			sweepUntil = os.clock() + sweepDuration
			sweepFrom = data.fromZ or -180
		elseif name == "Anomaly" then
			showAnomaly()
		elseif name == "PowerOutage" then
			flickerCenter = Vector3.zero
			flickerRadius = 2000
			flickerUntil = os.clock() + 1.2
		elseif name == "PowerRestored" then
			-- the tubes stutter back on one after another, sparks at the breaker
			flickerCenter = Vector3.zero
			flickerRadius = 2000
			flickerUntil = os.clock() + 1.6
			local quality = S.SettingsController:QualityProfile()
			local marker = workspace:FindFirstChild("BreakerTaskMarker", true)
			local breaker = marker and marker.Parent
			if quality.particles and breaker and breaker:IsA("BasePart") then
				local sparks = Instance.new("ParticleEmitter")
				sparks.Rate = 0
				sparks.Lifetime = NumberRange.new(0.3, 0.7)
				sparks.Speed = NumberRange.new(8, 16)
				sparks.SpreadAngle = Vector2.new(60, 60)
				sparks.Acceleration = Vector3.new(0, -40, 0)
				sparks.Size = NumberSequence.new(0.15, 0)
				sparks.Color = ColorSequence.new(Color3.fromRGB(255, 220, 120))
				sparks.LightEmission = 1
				sparks.EmissionDirection = Enum.NormalId.Back
				sparks.Parent = breaker
				sparks:Emit(28)
				game:GetService("Debris"):AddItem(sparks, 2)
			end
		end
	end)
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		local now = os.clock()
		accumulator += dt
		-- fixtures are cheap but numerous: 8 updates / second (fast while flickering)
		if accumulator >= (if now < flickerUntil or now < sweepUntil then 0.05 else 0.125) then
			accumulator = 0
			updateFixtures()
			updateNeon(now)
		end
		updateEmergency(now)
		updateFog(dt)
		updateCarts(dt)
	end)
	RunService.RenderStepped:Connect(updateFlashlight)
end

return EnvironmentController
