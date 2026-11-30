--!strict
-- PlayerAnimationController: body animations of the LOCAL character (they
-- replicate to everyone through the Humanoid's Animator, as Roblox intends).
--   locomotion  Idle / Walk / FastWalk / Sprint / CrouchIdle / CrouchWalk /
--               CartPush / Fall (+ Stop, StartRun, TurnLeft/Right one-shots)
--   actions     PickupItem, PlaceItem, OpenDoor, CloseDoor, Interact,
--               UseObject, UseFlashlight, EnterHiding, ExitHiding,
--               CartInteraction, Startled, Landing, Recovery
--   overlays    Fear / Exhausted / Suspicious, weighted (AdjustWeight)
-- Ids live in Shared/Config/PlayerAnimationConfig (empty = default Roblox
-- locomotion + first-person camera feedback from PlayerAnimator). Tracks are
-- loaded once per character, cleaned up on respawn, cross-faded, and
-- walk/run tracks are speed-matched (AdjustSpeed) so feet don't slide.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Config = require(Shared.Config.PlayerAnimationConfig)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)

local PlayerAnimationController = {}

local player = Players.LocalPlayer
local tracks: { [string]: AnimationTrack } = {}
local connections: { RBXScriptConnection } = {}
local currentLoco: string? = nil
local currentOverlay: string? = nil
local lastSpeed = 0
local lastYaw = 0
local lastMode = "Walk"

local PRIORITY = {
	Idle = Enum.AnimationPriority.Idle,
	Movement = Enum.AnimationPriority.Movement,
	Action = Enum.AnimationPriority.Action,
}

local function cleanup()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for _, track in tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(tracks)
	currentLoco, currentOverlay = nil, nil
end

local function play(slot: string, weight: number?, speed: number?)
	local track = tracks[slot]
	local def = Config.Slots[slot]
	if not track or not def then
		return
	end
	if not track.IsPlaying then
		track:Play(def.fade, weight or 1, speed or 1)
	else
		track:AdjustWeight(weight or 1, def.fade)
		if speed then
			track:AdjustSpeed(speed)
		end
	end
end

local function stop(slot: string?)
	if slot and tracks[slot] then
		tracks[slot]:Stop(Config.Slots[slot].fade)
	end
end

-- one-shot action (only if that slot has an animation)
function PlayerAnimationController:Action(slot: string)
	if tracks[slot] then
		play(slot, 1, 1)
	end
end

local function hookCharacter(character: Model)
	cleanup()
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not humanoid then
		return
	end
	-- locomotion ids go into the default Animate script (replicated, blended by Roblox)
	local animate = character:WaitForChild("Animate", 5)
	if animate then
		for slot, path in Config.AnimateOverrides do
			local id = Config.Slots[slot].id
			local folder = animate:FindFirstChild(path[1])
			local anim = folder and folder:FindFirstChild(path[2])
			if id ~= "" and anim and anim:IsA("Animation") then
				anim.AnimationId = id
			end
		end
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid)
	for slot, def in Config.Slots do
		if def.id ~= "" and not Config.AnimateOverrides[slot] then
			local animation = Instance.new("Animation")
			animation.AnimationId = def.id
			local ok, track = pcall(function()
				return (animator :: Animator):LoadAnimation(animation)
			end)
			if ok and track then
				track.Priority = PRIORITY[def.priority] or Enum.AnimationPriority.Action
				track.Looped = def.looped
				tracks[slot] = track
			else
				warn("[PlayerAnimation] could not load " .. slot .. " (" .. def.id .. ")")
			end
		end
	end
	table.insert(connections, humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Landed then
			PlayerAnimationController:Action("Landing")
		end
	end))
	table.insert(connections, character.Destroying:Connect(cleanup))
end

local function update(dt: number)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not humanoid or not root or next(tracks) == nil then
		return
	end
	local v = root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local mode = player:GetAttribute("MoveMode") or "Walk"
	local falling = humanoid:GetState() == Enum.HumanoidStateType.Freefall
	local loco = Config.locomotion({ speed = speed, mode = mode, pushing = player:GetAttribute("Pushing") == true, falling = falling })
	-- custom locomotion tracks only for slots not handled by Animate
	if Config.AnimateOverrides[loco] then
		if currentLoco and not Config.AnimateOverrides[currentLoco] then
			stop(currentLoco)
		end
		currentLoco = loco
	elseif tracks[loco] then
		if currentLoco ~= loco then
			stop(currentLoco)
			currentLoco = loco
		end
		local ref = Config.Slots[loco].speedRef
		play(loco, 1, if ref then math.clamp(speed / ref, 0.5, 1.6) else 1)
	end
	-- transitions: start run, stop, turns on the spot
	if mode == "Sprint" and lastMode ~= "Sprint" then
		PlayerAnimationController:Action("StartRun")
	end
	if lastSpeed > 12 and speed < 2 then
		PlayerAnimationController:Action("Stop")
	end
	local _, yaw, _ = root.CFrame:ToOrientation()
	local turn = math.atan2(math.sin(yaw - lastYaw), math.cos(yaw - lastYaw)) / math.max(dt, 1 / 240)
	if speed < 1 and math.abs(turn) > 4 then
		PlayerAnimationController:Action(if turn > 0 then "TurnLeft" else "TurnRight")
	end
	lastYaw, lastSpeed, lastMode = yaw, speed, mode
	-- overlays: fear / exhausted / suspicious
	local overlay, weight = Config.overlay({
		fear = ClientState.get("fear") or 0,
		stamina = player:GetAttribute("Stamina") or 100,
		exhausted = mode == "Exhausted" or ((player:GetAttribute("Fatigue") :: number?) or 0) >= 0.75,
		hidden = player:GetAttribute("Hidden") == true,
	})
	if overlay ~= currentOverlay then
		stop(currentOverlay)
		currentOverlay = overlay
	end
	if overlay then
		play(overlay, weight)
	end
end

function PlayerAnimationController:Init() end

function PlayerAnimationController:Start()
	player.CharacterAdded:Connect(hookCharacter)
	if player.Character then
		task.spawn(hookCharacter, player.Character)
	end
	-- actions from real game events
	Net.listen("PickupFx", function()
		PlayerAnimationController:Action("PickupItem")
	end)
	Net.listen("Damage", function()
		PlayerAnimationController:Action("Startled")
	end)
	player:GetAttributeChangedSignal("Hidden"):Connect(function()
		PlayerAnimationController:Action(if player:GetAttribute("Hidden") then "EnterHiding" else "ExitHiding")
	end)
	player:GetAttributeChangedSignal("Flashlight"):Connect(function()
		PlayerAnimationController:Action("UseFlashlight")
	end)
	player:GetAttributeChangedSignal("CartCount"):Connect(function()
		PlayerAnimationController:Action("PlaceItem")
	end)
	player:GetAttributeChangedSignal("Pushing"):Connect(function()
		PlayerAnimationController:Action("CartInteraction")
	end)
	player:GetAttributeChangedSignal("Alive"):Connect(function()
		if player:GetAttribute("Alive") then
			PlayerAnimationController:Action("Recovery")
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local name = prompt.Name
		local action = string.lower(prompt.ActionText)
		if name == "DoorPrompt" or string.find(action, "open", 1, true) then
			PlayerAnimationController:Action("OpenDoor")
		elseif string.find(action, "close", 1, true) then
			PlayerAnimationController:Action("CloseDoor")
		elseif name == "BreakerPrompt" or string.find(action, "restore", 1, true) or string.find(action, "fix", 1, true) then
			PlayerAnimationController:Action("UseObject")
		else
			PlayerAnimationController:Action("Interact")
		end
	end)
	RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok then
			warn("[PlayerAnimation] " .. tostring(err))
		end
	end)
end

return PlayerAnimationController
