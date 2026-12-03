--!strict
-- HidingManager: lockers, stalls and box forts.
-- A hidden player is silent (noise 0) and cannot be "bumped into", but the
-- monster may search hiding spots near a sound it remembers. Entering and
-- leaving a spot makes a small noise, so don't do it right next to it.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local NoiseConfig = require(Shared.Config.NoiseConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)

local HidingManager = {}
local S: any

local GameConfig = require(Shared.Config.GameConfig)
local H = GameConfig.Hiding

type HideState = { since: number, breath: number, holding: boolean, lastBreathNoise: number, gasped: boolean }
local hideStates: { [Player]: HideState } = {}
local lastExit: { [Player]: { spot: Model, time: number } } = {}

local occupants: { [Model]: Player } = {}
local hiddenIn: { [Player]: Model } = {}
local prompts: { [Model]: ProximityPrompt } = {}

local function setPrompt(spot: Model)
	local prompt = prompts[spot]
	if prompt then
		local occupied = occupants[spot] ~= nil
		prompt.Enabled = not occupied and spot:GetAttribute("Sealed") ~= true
	end
end

local function doorNudge(spot: Model)
	local door = spot.PrimaryPart
	if not door then
		return
	end
	local original = door.CFrame
	local tween = TweenService:Create(door, TweenInfo.new(0.12, Enum.EasingStyle.Sine, Enum.EasingDirection.Out, 1, true), {
		CFrame = original * CFrame.new(0, 0, -0.25) * CFrame.Angles(0, math.rad(6), 0),
	})
	tween:Play()
end

function HidingManager:Hide(player: Player, spot: Model)
	if occupants[spot] or hiddenIn[player] then
		return
	end
	local previous = lastExit[player]
	if previous and previous.spot == spot and os.clock() - previous.time < H.ReuseCooldown then
		Net.fireClient("Notify", player, "Not yet - the door is still swinging.", "info", 1.5)
		return
	end
	if not S.GameManager:IsPlayerActive(player) then
		return
	end
	local root = S.CharacterService:GetRoot(player)
	local inside = spot:FindFirstChild("Inside") :: BasePart?
	if not root or not inside or (root.Position - inside.Position).Magnitude > 12 then
		return
	end
	S.CartManager:ReleaseByPlayer(player)
	occupants[spot] = player
	hiddenIn[player] = spot
	S.DataManager:AddStat(player, "hides", 1)
	spot:SetAttribute("Occupied", true)
	player:SetAttribute("Hidden", true)
	player:SetAttribute("HideKind", spot:GetAttribute("HideKind"))
	hideStates[player] = { since = os.clock(), breath = H.BreathMax, holding = false, lastBreathNoise = 0, gasped = false }
	player:SetAttribute("Breath", H.BreathMax)
	player:SetAttribute("HoldingBreath", false)
	player:SetAttribute("MonsterNear", false)
	setPrompt(spot)
	S.NoiseManager:Emit(inside.Position, NoiseConfig.Impulses.HideEnter, player, "Hide")
	AudioPlayer.play("HideEnter", inside)
	doorNudge(spot)
	local character = player.Character
	if character then
		S.NoiseManager:IgnoreMovement(player)
		character:PivotTo(inside.CFrame)
		root.Anchored = true
	end
end

-- reason: "player" | "found" | "death" | "reset"
function HidingManager:ForceExit(player: Player, reason: string?)
	local spot = hiddenIn[player]
	if not spot then
		return
	end
	hiddenIn[player] = nil
	occupants[spot] = nil
	hideStates[player] = nil
	lastExit[player] = { spot = spot, time = os.clock() }
	player:SetAttribute("Breath", nil)
	player:SetAttribute("HoldingBreath", nil)
	player:SetAttribute("MonsterNear", nil)
	spot:SetAttribute("Occupied", false)
	player:SetAttribute("Hidden", false)
	player:SetAttribute("HideKind", nil)
	setPrompt(spot)
	local root = S.CharacterService:GetRoot(player)
	local exit = spot:FindFirstChild("Exit") :: BasePart?
	if root then
		root.Anchored = false
		if exit and player.Character then
			S.NoiseManager:IgnoreMovement(player)
			player.Character:PivotTo(exit.CFrame)
		end
	end
	if reason == "player" then
		-- out of the locker: your cart (left right outside) is back in your hands
		task.delay(0.25, function()
			S.CartManager:RegrabIfNear(player, 25)
		end)
	end
	if reason == "player" and exit then
		S.NoiseManager:Emit(exit.Position, NoiseConfig.Impulses.HideExit, player, "Hide")
		AudioPlayer.play("HideEnter", exit, 0.8)
		doorNudge(spot)
	elseif reason == "found" then
		Net.fireClient("Notify", player, "IT FOUND YOU", "danger", 2)
		doorNudge(spot)
	end
end

function HidingManager:ExitAll()
	for player in hiddenIn do
		self:ForceExit(player, "reset")
	end
end

-- Difficulty: only a fraction of hiding spots is usable each day; the rest
-- are taped shut (visible yellow tape, prompt disabled). Different every day.
local sealedTape: { [Model]: BasePart } = {}
function HidingManager:SetAvailableFraction(fraction: number)
	local rng = Random.new()
	for spot, tape in sealedTape do
		tape:Destroy()
		sealedTape[spot] = nil
	end
	for _, spot in S.Layout.hideSpots do
		local sealed = rng:NextNumber() > fraction
		spot:SetAttribute("Sealed", sealed)
		local prompt = prompts[spot]
		if prompt then
			prompt.Enabled = not sealed and occupants[spot] == nil
		end
		local door = spot.PrimaryPart
		if sealed and door then
			local tape = Instance.new("Part")
			tape.Name = "SealTape"
			tape.Anchored = true
			tape.CanCollide = false
			tape.CanQuery = false
			tape.CastShadow = false
			tape.Size = Vector3.new(door.Size.X + 0.2, 0.35, 0.05)
			tape.CFrame = door.CFrame * CFrame.new(0, 0.6, -door.Size.Z / 2 - 0.05) * CFrame.Angles(0, 0, math.rad(20))
			tape.Color = Color3.fromRGB(235, 200, 40)
			tape.Material = Enum.Material.Fabric
			tape.Parent = spot
			sealedTape[spot] = tape
		end
	end
end

function HidingManager:SpotsNear(position: Vector3, radius: number): { Model }
	local list = {}
	for _, spot in S.Layout.hideSpots do
		local inside = spot:FindFirstChild("Inside") :: BasePart?
		if inside and (inside.Position - position).Magnitude <= radius then
			table.insert(list, spot)
		end
	end
	return list
end

function HidingManager:OccupantOf(spot: Model): Player?
	return occupants[spot]
end

-- monster rattles the door while checking (scary feedback for the hidden player)
function HidingManager:Rattle(spot: Model)
	doorNudge(spot)
	task.delay(0.5, doorNudge, spot)
	local occupant = occupants[spot]
	if occupant then
		Net.fireClient("MatchEvent", occupant, "HideCheck", {})
	end
end

function HidingManager:Init(services)
	S = services
end

function HidingManager:Start()
	-- V12: the hiding mechanic is removed (GameConfig.HidingEnabled = false).
	-- The service stays so ForceExit / ExitAll calls elsewhere remain safe
	-- no-ops; it never creates prompts or listens to hide remotes.
	if not GameConfig.HidingEnabled then
		return
	end
	for _, spot in S.Layout.hideSpots do
		local anchorPart = spot.PrimaryPart or spot:FindFirstChild("Inside")
		if anchorPart then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "HidePrompt"
			prompt.ActionText = "Hide"
			prompt.ObjectText = tostring(spot:GetAttribute("HideKind") or "Hiding spot")
			prompt.HoldDuration = 0.35
			prompt.MaxActivationDistance = 7
			prompt.RequiresLineOfSight = false
			prompt.KeyboardKeyCode = Enum.KeyCode.E
			prompt.Style = Enum.ProximityPromptStyle.Custom
			prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
			prompt.Parent = anchorPart
			prompts[spot] = prompt
			prompt.Triggered:Connect(function(player)
				self:Hide(player, spot)
			end)
		end
	end
	Net.on("ExitHide", function(player)
		self:ForceExit(player, "player")
	end)
	Net.on("HoldBreath", function(player, holding)
		local st = hideStates[player]
		if st and type(holding) == "boolean" then
			st.holding = holding and st.breath > 0
		end
	end)
	-- breath simulation: hidden players are only silent if they manage their breath
	task.spawn(function()
		while true do
			local dt = task.wait(0.25)
			local monsterPos = S.MonsterAI:GetPosition()
			for player, st in hideStates do
				local spot = hiddenIn[player]
				local inside = spot and spot:FindFirstChild("Inside") :: BasePart?
				if not inside then
					continue
				end
				local now = os.clock()
				local near = monsterPos ~= nil and (monsterPos - inside.Position).Magnitude < H.MonsterNearRadius
				if st.holding then
					st.breath = math.max(0, st.breath - H.HoldDrain * dt)
					if st.breath <= 0 then
						-- out of air: a loud gasp gives the spot away
						st.holding = false
						if not st.gasped then
							st.gasped = true
							S.NoiseManager:Emit(inside.Position, H.GaspNoise, player, "Hide")
							Net.fireClient("Notify", player, "You gasp for air!", "danger", 2)
						end
					end
				else
					st.breath = math.min(H.BreathMax, st.breath + H.Regen * dt)
					if st.breath > 40 then
						st.gasped = false
					end
					local stale = now - st.since > H.StaleAfter
					if (near or stale) and now - st.lastBreathNoise > 1 then
						st.lastBreathNoise = now
						S.NoiseManager:Emit(inside.Position, if near then H.BreathNoise else H.StaleNoise, player, "Hide")
					end
				end
				player:SetAttribute("Breath", math.floor(st.breath))
				player:SetAttribute("HoldingBreath", st.holding)
				player:SetAttribute("MonsterNear", near)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self:ForceExit(player, "reset")
	end)
end

return HidingManager
