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

local occupants: { [Model]: Player } = {}
local hiddenIn: { [Player]: Model } = {}
local prompts: { [Model]: ProximityPrompt } = {}

local function setPrompt(spot: Model)
	local prompt = prompts[spot]
	if prompt then
		local occupied = occupants[spot] ~= nil
		prompt.Enabled = not occupied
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
	spot:SetAttribute("Occupied", true)
	player:SetAttribute("Hidden", true)
	player:SetAttribute("HideKind", spot:GetAttribute("HideKind"))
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
	Players.PlayerRemoving:Connect(function(player)
		self:ForceExit(player, "reset")
	end)
end

return HidingManager
