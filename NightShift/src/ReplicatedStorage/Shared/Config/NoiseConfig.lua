--!strict
-- NoiseConfig: how loud every action is.
-- Loudness is normalized 0..1. The monster's hearing radius for a sound is
--   loudness * MonsterConfig.Hearing.MaxRadius * sensitivity
-- so a loudness of 0.25 is heard ~4x closer than a loudness of 1.

local NoiseConfig = {}

-- Movement noise is computed from the server-measured horizontal speed
-- of the character (studs/second). Values between points are interpolated.
NoiseConfig.MovementCurve = {
	{ speed = 0, loudness = 0.02 }, -- standing still: breathing only
	{ speed = 1.5, loudness = 0.03 },
	{ speed = 7.5, loudness = 0.09 }, -- sneaking
	{ speed = 12.5, loudness = 0.24 }, -- walking
	{ speed = 17.5, loudness = 0.46 }, -- running
	{ speed = 22.5, loudness = 0.68 }, -- sprinting
	{ speed = 30, loudness = 0.85 },
}

-- One-off sounds (impulses)
NoiseConfig.Impulses = {
	Jump = 0.18,
	Land = 0.32,
	HardLand = 0.55,
	ItemDrop = 0.6, -- multiplied by product weight (min 0.35)
	ItemPickup = 0.06,
	CartLoad = 0.12,
	-- a crash scales with speed: a nudge at walking pace is clearly audible,
	-- ramming a shelf at a sprint is the loudest sound in the store
	CartBumpMin = 0.5,
	CartBumpMax = 1,
	-- rolling wheels: a quiet continuous sound (scaled by speed and load in
	-- CartManager). Well below walking (0.24): careful pushing stays safe,
	-- racing a loaded cart through the aisles is not
	CartRolling = 0.05,
	DoorOpen = 0.32,
	DoorSlam = 0.55,
	HideEnter = 0.22,
	HideExit = 0.2,
	FlashlightClick = 0.04,
	CanStackCrash = 0.9,
	GlassStep = 0.5,
	PuddleStep = 0.22,
	Damage = 0.7, -- the scream when hit
	ClockOut = 0.15,
	BatteryPickup = 0.08,
}

-- Footstep loudness multiplier per floor material (Humanoid.FloorMaterial)
NoiseConfig.DefaultFloorMultiplier = 1.0
NoiseConfig.FloorMultipliers = {
	DiamondPlate = 1.35, -- cold storage grating
	Metal = 1.3,
	Ice = 1.15,
	CeramicTiles = 1.0,
	Marble = 1.05,
	Concrete = 1.05,
	Slate = 1.05,
	SmoothPlastic = 0.95,
	Carpet = 0.7, -- staff rooms are a safer place to move
	Fabric = 0.7,
	WoodPlanks = 1.1,
	Wood = 1.1,
	Cardboard = 0.9,
} :: { [string]: number }
NoiseConfig.CarryRattlePerItem = 0.02 -- carried items rattle a bit
NoiseConfig.AlarmMasking = 0.5 -- during an alarm player noise is multiplied by this

-- Meter behaviour (values in percent 0..100)
NoiseConfig.Meter = {
	RiseSpeed = 160, -- %/s toward the continuous target
	FallSpeed = 55, -- %/s back down
	ImpulseDecay = 38, -- %/s for spikes
	SendThreshold = 0.75, -- only replicate when the value changed this much
	EmitInterval = 0.35, -- how often continuous movement noise is broadcast to the monster
}

NoiseConfig.Levels = {
	{ max = 20, name = "SILENT", color = Color3.fromRGB(170, 170, 175) },
	{ max = 40, name = "QUIET", color = Color3.fromRGB(205, 205, 205) },
	{ max = 60, name = "NOTICEABLE", color = Color3.fromRGB(220, 170, 90) },
	{ max = 80, name = "LOUD", color = Color3.fromRGB(215, 100, 60) },
	{ max = 100, name = "CRITICAL", color = Color3.fromRGB(200, 30, 35) },
}

function NoiseConfig.levelFor(percent: number)
	for _, level in NoiseConfig.Levels do
		if percent <= level.max then
			return level
		end
	end
	return NoiseConfig.Levels[#NoiseConfig.Levels]
end

function NoiseConfig.movementLoudness(speed: number): number
	local curve = NoiseConfig.MovementCurve
	if speed <= curve[1].speed then
		return curve[1].loudness
	end
	for i = 2, #curve do
		local a, b = curve[i - 1], curve[i]
		if speed <= b.speed then
			local t = (speed - a.speed) / (b.speed - a.speed)
			return a.loudness + (b.loudness - a.loudness) * t
		end
	end
	return curve[#curve].loudness
end

return NoiseConfig
