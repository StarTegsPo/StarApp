--!strict
-- MonsterAnimator: procedural animation for The Stocker V12 (the tall
-- pterosaur-like machine, see MonsterBuilder). Client-side, visual only: it
-- reads the replicated "State", "FocusPoint", "StateStarted" attributes and
-- the root velocity, and poses the Motor6D joints every frame. The server
-- moves the body; nothing here changes where the creature really is.
--
--   gait        quadruped, diagonal pairs (left hind + right fore), stride
--               from MonsterConfig.Gait (the server plays footsteps on the
--               same distance), body drops on every footfall, uneven limp
--   CALM / AGGRESSIVE PATROL  heavy walk with the head carried high /
--               a faster walk with the neck pushed forward
--   LISTENING   neck raised, crest flared, head cocked; the head snaps to
--               the sound like an owl BEFORE the body turns
--   SUSPICIOUS  neck stretched toward a faint sound, crest up
--   INVESTIGATE neck forward and low, long strides (a run when it rushes)
--   SEARCHING   head sweeps the neighbouring aisles, short pauses
--   DETECTION   first ~0.7 s of a chase: rears up, wings flare, beak wide
--               (the scream), then drops into the chase
--   CHASE       neck low and long, lunging gallop
--   ATTACK      neck cocks back, then a spear strike with the beak
--   RECOVER     shakes the head, breathing hard
--   DUCKING     under signs and door lintels the neck folds forward and
--               the body dips (an upward box cast measures the clearance)
-- With ids in MonsterConfig.Animations the real AnimationTracks play instead.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local MonsterConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.MonsterConfig)

local MonsterAnimator = {}

type Pose = { lean: number, neck: number, jaw: number, crest: number, flare: number, breath: number }
type Rig = {
	model: Model,
	root: BasePart,
	joints: { [string]: Motor6D },
	base: { [string]: CFrame },
	phase: number,
	state: string,
	stateTime: number,
	pose: Pose,
	headYaw: number,
	glow: PointLight?,
	yaw: number,
	turnLean: number,
	prevSpeed: number,
	stopLurch: number,
	duck: number,
	duckTarget: number,
	nextDuckCheck: number,
	tracks: { [string]: AnimationTrack }?,
	playing: string?,
}

local rigs: { Rig } = {}
local rad = math.rad

-- target blend values per state. neck: + raises the neck, - pushes it
-- forward / down. crest / flare / jaw / breath: 0..1
local TARGETS: { [string]: Pose } = {
	IDLE = { lean = 0, neck = 0.15, jaw = 0.05, crest = 0.2, flare = 0, breath = 1 },
	PATROL = { lean = 0.1, neck = 0.05, jaw = 0.05, crest = 0.25, flare = 0, breath = 0.4 },
	RETURN = { lean = 0.1, neck = 0, jaw = 0.05, crest = 0.15, flare = 0, breath = 0.5 },
	LISTENING = { lean = -0.15, neck = 0.45, jaw = 0.25, crest = 1, flare = 0.1, breath = 0.1 },
	SUSPICIOUS = { lean = 0.15, neck = 0.25, jaw = 0.15, crest = 0.85, flare = 0, breath = 0.2 },
	INVESTIGATE = { lean = 0.45, neck = -0.35, jaw = 0.2, crest = 0.6, flare = 0, breath = 0.3 },
	SEARCHING = { lean = 0.3, neck = -0.15, jaw = 0.25, crest = 0.9, flare = 0.05, breath = 0.3 },
	LOSING_TARGET = { lean = 0.3, neck = 0.1, jaw = 0.3, crest = 1, flare = 0.1, breath = 0.6 },
	CHASE = { lean = 1, neck = -0.65, jaw = 0.55, crest = 0.3, flare = 0.15, breath = 0.2 },
	ATTACK = { lean = 0.7, neck = -0.2, jaw = 0.8, crest = 0.5, flare = 0.6, breath = 0 },
	GRAB = { lean = 0.8, neck = -0.9, jaw = 1, crest = 0.6, flare = 0.4, breath = 0 },
	RECOVER = { lean = 0.4, neck = -0.25, jaw = 0.4, crest = 0.3, flare = 0, breath = 1 },
}

local duckParams = RaycastParams.new()
duckParams.FilterType = Enum.RaycastFilterType.Exclude
duckParams.RespectCanCollide = false -- signs are non-colliding but must count as "overhead"

local function register(model: Model)
	local root = model:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not root then
		return
	end
	task.wait(0.2) -- let all joints replicate
	local joints: { [string]: Motor6D } = {}
	local base: { [string]: CFrame } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and not joints[d.Name] then
			joints[d.Name] = d
			base[d.Name] = d.C0
		end
	end
	table.insert(rigs, {
		model = model,
		root = root,
		joints = joints,
		base = base,
		phase = 0,
		state = model:GetAttribute("State") or "PATROL",
		stateTime = os.clock(),
		pose = table.clone(TARGETS.PATROL),
		headYaw = 0,
		glow = model:FindFirstChild("MouthGlow", true) :: PointLight?,
		yaw = 0,
		turnLean = 0,
		prevSpeed = 0,
		stopLurch = 0,
		duck = 0,
		duckTarget = 0,
		nextDuckCheck = 0,
		tracks = nil,
		playing = nil,
	})
	-- real animations (MonsterConfig.Animations) take over from the
	-- procedural poses as soon as at least one id is configured
	local configured = false
	for _, id in MonsterConfig.Animations do
		if id ~= "" then
			configured = true
		end
	end
	if configured then
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and (humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid))
		if animator then
			local tracks = {}
			for slot, id in MonsterConfig.Animations do
				if id ~= "" then
					local animation = Instance.new("Animation")
					animation.AnimationId = id
					local ok, track = pcall(function()
						return (animator :: Animator):LoadAnimation(animation)
					end)
					if ok and track then
						track.Looped = slot ~= "Attack" and slot ~= "Detect" and slot ~= "Stop" and slot ~= "Turn"
						tracks[slot] = track
					else
						warn("[MonsterAnimator] could not load animation " .. slot .. " (" .. id .. ")")
					end
				end
			end
			rigs[#rigs].tracks = tracks
		end
	end
end

local function pose(rig: Rig, name: string, cf: CFrame)
	local joint = rig.joints[name]
	local base = rig.base[name]
	if joint and base then
		joint.C0 = base * cf
	end
end

-- real AnimationTracks: cross-fade to the slot of the current state
local function animateTracks(rig: Rig, state: string)
	local tracks = rig.tracks :: { [string]: AnimationTrack }
	local slot = MonsterConfig.AnimationForState[state] or "Walk"
	if not tracks[slot] then
		slot = "Walk"
	end
	if rig.playing ~= slot then
		if rig.playing and tracks[rig.playing] then
			tracks[rig.playing]:Stop(0.3)
		end
		if tracks[slot] then
			tracks[slot]:Play(0.3)
		end
		rig.playing = slot
	end
	local v = rig.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local track = tracks[slot]
	if track and (slot == "Walk" or slot == "FastWalk" or slot == "Run") then
		track:AdjustSpeed(math.clamp(speed / (if slot == "Run" then 20 else 12), 0.4, 1.6))
	end
end

-- Overhead clearance (signs, door lintels, low ceilings): box casts upward at
-- the head and a few studs ahead; returns how much the neck must fold (0..1)
local function measureDuck(rig: Rig): number
	local floorOffset = rig.model:GetAttribute("FloorOffset")
	local standing = rig.model:GetAttribute("StandingHeadTop")
	if typeof(floorOffset) ~= "number" or typeof(standing) ~= "number" then
		return 0
	end
	local ignore: { Instance } = { rig.model }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	duckParams.FilterDescendantsInstances = ignore
	local floorY = rig.root.Position.Y + floorOffset
	local look = rig.root.CFrame.LookVector * Vector3.new(1, 0, 1)
	local headPart = rig.model:FindFirstChild("Head")
	local probes = { rig.root.Position + look * 7 }
	if headPart and headPart:IsA("BasePart") then
		table.insert(probes, headPart.Position)
		table.insert(probes, headPart.Position + look * 5) -- anticipate
	end
	local clearance = 99
	for _, p in probes do
		local from = Vector3.new(p.X, floorY + 7.5, p.Z)
		local ok, hit = pcall(function()
			return workspace:Blockcast(CFrame.new(from), Vector3.new(3, 0.4, 3), Vector3.new(0, 16, 0), duckParams)
		end)
		if ok and hit then
			clearance = math.min(clearance, hit.Position.Y - floorY)
		end
	end
	local ducked = 8.8
	return math.clamp((standing + 0.4 - clearance) / (standing - ducked), 0, 1)
end

local function animate(rig: Rig, dt: number)
	local state = rig.model:GetAttribute("State") or "PATROL"
	if rig.tracks and next(rig.tracks) ~= nil then
		if state ~= rig.state then
			rig.state = state
			rig.stateTime = os.clock()
		end
		animateTracks(rig, state)
		local signal = MonsterConfig.Signals[state]
		if signal and rig.glow then
			rig.glow.Brightness += (signal.glow - rig.glow.Brightness) * math.clamp(dt * 4, 0, 1)
		end
		return
	end
	if state ~= rig.state then
		rig.state = state
		rig.stateTime = os.clock()
	end
	local t = os.clock()
	local serverStart = rig.model:GetAttribute("StateStarted")
	local since = if typeof(serverStart) == "number" then math.max(0, workspace:GetServerTimeNow() - serverStart) else t - rig.stateTime
	local v = rig.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local moving = math.clamp(speed / 10, 0, 1.6)
	local G = MonsterConfig.Gait
	local stride = if state == "CHASE" then G.chaseStride else G.walkStride
	rig.phase += dt * speed * stride
	local p = rig.phase
	local swing = math.sin(p) -- left hind / right fore
	local swing2 = math.sin(p + math.pi) -- right hind / left fore

	-- warning signal: the throat glow brightens / reddens with the threat level
	local signal = MonsterConfig.Signals[state]
	local glow = rig.glow
	if signal and glow then
		local a = math.clamp(dt * 4, 0, 1)
		glow.Brightness += (signal.glow * 0.8 - glow.Brightness) * a
		glow.Color = glow.Color:Lerp(signal.color, a)
	end

	-- blend toward the state's target pose
	local target = TARGETS[state] or TARGETS.PATROL
	local k = math.clamp(dt * 5, 0, 1)
	local pz = rig.pose
	for key, value in target do
		(pz :: any)[key] += (value - (pz :: any)[key]) * k
	end
	-- aggressive patrol: the neck goes forward, the pace quickens
	if state == "PATROL" and rig.model:GetAttribute("PatrolMode") == "Aggressive" then
		pz.neck += (-0.2 - pz.neck) * k
		pz.lean += (0.35 - pz.lean) * k
	end

	-- ducking under signs / lintels (measured a few times per second)
	if t >= rig.nextDuckCheck then
		rig.nextDuckCheck = t + 0.15
		rig.duckTarget = measureDuck(rig)
	end
	rig.duck += (rig.duckTarget - rig.duck) * math.clamp(dt * (if rig.duckTarget > rig.duck then 7 else 3), 0, 1)
	local duck = rig.duck

	-- turning: lean into the turn; stopping hard: a lurch forward
	local _, yaw, _ = rig.root.CFrame:ToOrientation()
	local yawRate = math.atan2(math.sin(yaw - rig.yaw), math.cos(yaw - rig.yaw)) / math.max(dt, 1 / 240)
	rig.yaw = yaw
	rig.turnLean += (math.clamp(yawRate * 0.05, -0.3, 0.3) - rig.turnLean) * math.clamp(dt * 6, 0, 1)
	if rig.prevSpeed - speed > 6 then
		rig.stopLurch = 1
	end
	rig.prevSpeed = speed
	rig.stopLurch = math.max(0, rig.stopLurch - dt * 2.2)
	-- DETECTION: the first moment of a chase - rears up, wings out, the scream
	local detectDuration = MonsterConfig.Detection.Duration
	local detect = if state == "CHASE" and since < detectDuration then math.sin(math.clamp(since / detectDuration, 0, 1) * math.pi) else 0
	local breath = math.sin(t * (if state == "RECOVER" then 3.4 else 1.2)) * 0.05 * pz.breath

	-- whole body: drops onto every footfall (two per cycle for a quadruped),
	-- the limp makes every second one heavier, hips roll
	local limp = G.limp * (if state == "CHASE" then 0.4 else 1)
	local heavy = if math.sin(p) > 0 then 1 else 1 - limp
	local bob = (math.abs(math.sin(p)) * 0.4 - 0.2) * math.clamp(moving, 0, 1.2) * heavy
	local roll = math.sin(p) * rad(4) * math.clamp(moving, 0, 1)
	pose(rig, "Root", CFrame.new(0, bob - duck * 0.4, 0) * CFrame.Angles(math.sin(p * 2) * rad(1.5) * moving, roll * 0.4, roll - rig.turnLean * 0.5))

	-- torso: leans into the run, rears up on detection, dips when ducking
	local rear = if state == "ATTACK" and since < 0.45 then rad(10) * (since / 0.45) else 0
	pose(rig, "Waist", CFrame.Angles(-rad(9) * pz.lean + rad(18) * detect + rear - rad(8) * duck - rad(6) * rig.stopLurch + breath, 0, -rig.turnLean * 0.4))

	-- head: OWL-LIKE - the head snaps toward the sound first, the body follows
	local focus = rig.model:GetAttribute("FocusPoint")
	local desiredYaw = 0
	local focusing = state == "LISTENING" or state == "SUSPICIOUS" or state == "INVESTIGATE" or state == "SEARCHING" or state == "LOSING_TARGET" or state == "CHASE" or state == "IDLE"
	if typeof(focus) == "Vector3" and focusing then
		local localDir = rig.root.CFrame:PointToObjectSpace(focus)
		desiredYaw = math.clamp(math.atan2(-localDir.X, -localDir.Z), -1.9, 1.9)
	end
	desiredYaw = math.clamp(desiredYaw + math.clamp(yawRate * 0.25, -0.6, 0.6), -1.9, 1.9) -- look into turns
	local snapRate = if detect > 0 then 16 elseif state == "LISTENING" or state == "SUSPICIOUS" then 11 else 4
	rig.headYaw += (desiredYaw - rig.headYaw) * math.clamp(dt * snapRate, 0, 1)
	local headYaw = rig.headYaw
	local headRoll, headPitch = 0, 0
	if state == "LISTENING" or state == "SUSPICIOUS" then
		headRoll = rad(24) + math.noise(t * 2.5, 0.5) * 0.25 -- cocked head
		headPitch = math.noise(t * 7, 2.5) * 0.06
	elseif state == "SEARCHING" or state == "LOSING_TARGET" then
		headYaw += math.sin(t * 1.5) * 0.9 -- looks down the side aisles
		headRoll = math.sin(t * 0.8) * 0.25
	elseif state == "RECOVER" then
		headYaw += math.sin(t * 15) * 0.4 * math.max(0, 1 - since) -- violent shake
	elseif state == "IDLE" then
		headYaw += math.noise(t * 0.4, 7) * 0.8
		headRoll = math.noise(t * 0.6, 4) * 0.2
	else
		local twitch = math.noise(t * 2.1, 9.1)
		headRoll = if math.abs(twitch) > 0.4 then twitch * 0.7 else twitch * 0.12
	end

	-- neck chain: raise / lower (state), fold under obstacles (duck), strike
	local strike = 0
	if state == "ATTACK" then
		if since < 0.45 then
			strike = -0.6 * (since / 0.45) -- cocks back
		elseif since < 0.62 then
			strike = -0.6 + 2.0 * ((since - 0.45) / 0.17) -- spears forward
		else
			strike = 1.4 - math.min(1.4, (since - 0.62) * 3)
		end
	end
	local raise = pz.neck + 0.45 * detect - strike * 0.7
	local n1 = rad(42) * raise - rad(86) * duck
	local n2 = rad(14) * raise - rad(10) * duck + math.sin(t * 1.1) * 0.02
	local n3 = rad(8) * raise
	pose(rig, "Neck1", CFrame.Angles(n1, headYaw * 0.22, 0))
	pose(rig, "Neck2", CFrame.Angles(n2, headYaw * 0.22, 0))
	pose(rig, "Neck3", CFrame.Angles(n3, headYaw * 0.2, headRoll * 0.3))
	-- keep the beak roughly level whatever the neck does (a hunter's head)
	local level = -(n1 + n2 + n3) * 0.7
	pose(rig, "Skull", CFrame.Angles(level + headPitch - rad(25) * detect, headYaw * 0.36, headRoll * 0.7))
	pose(rig, "JawJoint", CFrame.Angles(-rad(38) * math.max(pz.jaw, detect) - math.abs(math.sin(t * 18)) * 0.05 * pz.jaw, 0, 0))
	pose(rig, "CrestJoint", CFrame.Angles(rad(22) * pz.crest + rad(15) * detect + math.sin(t * 9) * 0.03 * pz.crest, 0, 0))

	-- forelimbs (knuckle-walking wing-arms), diagonal with the hind legs
	local foreAmp = rad(26) * math.clamp(moving, 0, 1.2) * (if state == "CHASE" then 1.3 else 1)
	local hindAmp = rad(24) * math.clamp(moving, 0, 1.2) * (if state == "CHASE" then 1.3 else 1)
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		-- fore: right fore moves with left hind (swing), left fore with right hind (swing2)
		local fs = if side < 0 then swing2 else swing
		local foreLift = math.max(0, math.cos(p + (if side < 0 then math.pi else 0))) * math.clamp(moving, 0, 1)
		local attackArm = if state == "ATTACK" and since < 0.62 then rad(20) else 0
		pose(rig, prefix .. "Shoulder", CFrame.Angles(fs * foreAmp + attackArm - rad(6) * duck, 0, side * (rad(4) + rad(10) * detect)))
		pose(rig, prefix .. "Elbow", CFrame.Angles(foreLift * rad(30) + rad(10) * duck, 0, 0))
		pose(rig, prefix .. "Wrist", CFrame.Angles(-foreLift * rad(18) - fs * foreAmp * 0.5, 0, 0))
		-- folded wing finger: spreads wide on detection / attack (threat display)
		local flare = math.max(pz.flare, detect)
		pose(rig, prefix .. "Finger", CFrame.Angles(-rad(10) * flare, 0, -side * rad(62) * flare + math.sin(t * 2 + side) * 0.02))
		-- hind: left hind moves with swing, right hind with swing2
		local hs = if side < 0 then swing else swing2
		local hindLift = math.max(0, math.cos(p + (if side < 0 then 0 else math.pi))) * math.clamp(moving, 0, 1)
		local legAmp = if side > 0 then 1 - limp * 0.45 else 1 -- the dragging leg
		pose(rig, prefix .. "Hip", CFrame.Angles(hs * hindAmp * legAmp - rad(8) * pz.lean, 0, if side > 0 then rad(3) * limp else 0))
		pose(rig, prefix .. "Knee", CFrame.Angles(-hindLift * rad(34) * legAmp, 0, 0))
		pose(rig, prefix .. "Ankle", CFrame.Angles(hindLift * rad(20) - hs * hindAmp * 0.4 + rad(8) * pz.lean, 0, 0))
	end
end

function MonsterAnimator:Init() end

function MonsterAnimator:Start()
	task.spawn(function()
		local folder = workspace:WaitForChild("Monster", 60)
		if not folder then
			return
		end
		local function onChild(child: Instance)
			if child:IsA("Model") then
				task.spawn(register, child)
			end
		end
		folder.ChildAdded:Connect(onChild)
		for _, child in folder:GetChildren() do
			onChild(child)
		end
	end)
	RunService.PreSimulation:Connect(function(dt)
		local camera = workspace.CurrentCamera
		for i = #rigs, 1, -1 do
			local rig = rigs[i]
			if not rig.model.Parent or not rig.root.Parent then
				table.remove(rigs, i)
			elseif camera and (rig.root.Position - camera.CFrame.Position).Magnitude < 260 then
				animate(rig, dt)
			end
		end
	end)
end

return MonsterAnimator
