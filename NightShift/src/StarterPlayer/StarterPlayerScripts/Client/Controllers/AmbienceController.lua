--!strict
-- AmbienceController: spatial room ambience.
-- The world marks sound sources with the "AmbientEmitter" tag (fridges,
-- vents, the electrical room, server fans, machines, warehouse air - see
-- World/RoomDressing). This controller keeps a SMALL POOL of looped 3D
-- Sounds and gives them to the nearest sources in range, fading them in and
-- out, so the same hum is never stacked dozens of times and far rooms cost
-- nothing. Random distant clanks play now and then while in a shift.
-- Volume: the Ambient SoundGroup (Settings > Audio > Ambience).

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ClientState = require(script.Parent.Parent.ClientState)

local AmbienceController = {}
local S: any

local POOL_SIZE = 8
local UPDATE_EVERY = 0.5

type Slot = { sound: Sound?, key: string?, emitter: BasePart?, target: number, base: number }
local slots: { Slot } = {}
local emitters: { BasePart } = {}
local nextClank = 0
local rng = Random.new()

local function addEmitter(part: Instance)
	if part:IsA("BasePart") then
		table.insert(emitters, part)
	end
end

local function removeEmitter(part: Instance)
	local i = table.find(emitters, part :: BasePart)
	if i then
		table.remove(emitters, i)
	end
end

-- give pool slots to the nearest emitters (pure ranking, unit-tested)
function AmbienceController.rank(list: { { position: Vector3, range: number } }, listener: Vector3, size: number): { number }
	local scored = {}
	for i, e in list do
		local d = (e.position - listener).Magnitude
		if d <= e.range then
			table.insert(scored, { index = i, d = d / e.range })
		end
	end
	table.sort(scored, function(a, b)
		return a.d < b.d
	end)
	local out = {}
	for i = 1, math.min(size, #scored) do
		out[i] = scored[i].index
	end
	return out
end

local function assign()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local inMatch = ClientState.inMatch()
	local list = {}
	for _, e in emitters do
		table.insert(list, { position = e.Position, range = (e:GetAttribute("Range") :: number?) or 60 })
	end
	-- graphics quality decides how many ambience sources play at once
	local quality = if S and S.SettingsController then S.SettingsController:Get().quality else "High"
	local size = if quality == "Low" then 4 elseif quality == "Medium" then 6 elseif quality == "Ultra" then POOL_SIZE + 2 else POOL_SIZE
	local wanted = if inMatch then AmbienceController.rank(list, camera.CFrame.Position, size) else {}
	local wantedSet: { [BasePart]: boolean } = {}
	for _, index in wanted do
		wantedSet[emitters[index]] = true
	end
	-- release slots whose emitter is no longer wanted (fade out)
	for _, slot in slots do
		if slot.emitter and not wantedSet[slot.emitter] then
			slot.target = 0
		end
	end
	-- give free / faded slots to new emitters
	for _, index in wanted do
		local emitter = emitters[index]
		local already = false
		for _, slot in slots do
			if slot.emitter == emitter then
				already = true
				slot.target = 1
			end
		end
		if not already then
			for _, slot in slots do
				if slot.target == 0 and (not slot.sound or slot.sound.Volume < 0.02) then
					local key = emitter:GetAttribute("Sound") :: string?
					if slot.sound then
						slot.sound:Destroy()
					end
					slot.sound = if key then AudioPlayer.create(key, emitter) else nil
					slot.key, slot.emitter, slot.target = key, emitter, 1
					if slot.sound then
						slot.base = slot.sound.Volume
						slot.sound.Volume = 0
						slot.sound:Play()
					end
					break
				end
			end
		end
	end
end

function AmbienceController:Init(services)
	S = services
	for i = 1, POOL_SIZE + 2 do
		slots[i] = { sound = nil, key = nil, emitter = nil, target = 0, base = 0 }
	end
end

function AmbienceController:Start()
	CollectionService:GetInstanceAddedSignal("AmbientEmitter"):Connect(addEmitter)
	CollectionService:GetInstanceRemovedSignal("AmbientEmitter"):Connect(removeEmitter)
	for _, part in CollectionService:GetTagged("AmbientEmitter") do
		addEmitter(part)
	end
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= UPDATE_EVERY then
			acc = 0
			assign()
			-- random far-away mechanical noise (atmosphere only, never heard by the AI)
			if ClientState.inMatch() and os.clock() >= nextClank then
				nextClank = os.clock() + rng:NextNumber(35, 80)
				local camera = workspace.CurrentCamera
				if camera then
					local angle = rng:NextNumber(0, math.pi * 2)
					AudioPlayer.playAt("DistantClank", camera.CFrame.Position + Vector3.new(math.cos(angle) * 90, 8, math.sin(angle) * 90), 0.8)
				end
			end
		end
		-- smooth fades (cheap: 8 slots)
		local k = math.clamp(dt * 1.2, 0, 1)
		for _, slot in slots do
			local sound = slot.sound
			if sound then
				local goal = slot.base * slot.target
				sound.Volume += (goal - sound.Volume) * k
				if slot.target == 0 and sound.Volume < 0.005 and sound.IsPlaying then
					sound:Stop()
					slot.emitter = nil
				end
			end
		end
	end)
end

return AmbienceController
