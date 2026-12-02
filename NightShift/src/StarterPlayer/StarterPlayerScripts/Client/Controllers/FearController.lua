--!strict
-- FearController: the crew member's FEAR level (0..1, ClientState "fear").
-- Built from what the player actually experiences, never from hidden info:
--   proximity  how close / alert the creature is (AudioController "danger")
--   darkness   power out and the flashlight off
--   hiding     it is right next to your hiding spot (MonsterNear)
--   chase      how long the creature has been hunting (threat 3)
--   crew       teammates already out of the shift
--   shock      a recent hit (decays)
-- Fear only changes presentation (EffectsController vignette / colour,
-- heartbeat, the Fear / Suspicious body overlay) - never the controls.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)

local FearController = {}

local player = Players.LocalPlayer
local fear = 0
local shock = 0
local chaseTime = 0

-- pure: target fear for a snapshot of the situation (unit-tested)
function FearController.target(ctx: { danger: number, dark: boolean, flashlight: boolean, hiddenNear: boolean, chaseTime: number, crewOut: number, shock: number }): number
	local value = ctx.danger * 0.6
	if ctx.dark then
		value += if ctx.flashlight then 0.06 else 0.15
	end
	if ctx.hiddenNear then
		value += 0.3
	end
	value += math.clamp(ctx.chaseTime / 20, 0, 1) * 0.2
	value += math.clamp(ctx.crewOut, 0, 1) * 0.15
	value += ctx.shock * 0.35
	return math.clamp(value, 0, 1)
end

function FearController:Init() end

function FearController:Start()
	Net.listen("Damage", function()
		shock = 1
	end)
	RunService.Heartbeat:Connect(function(dt)
		if not ClientState.inMatch() or not ClientState.isAlive() then
			fear += (0 - fear) * math.clamp(dt * 2, 0, 1)
			chaseTime = 0
			ClientState.setQuiet("fear", fear)
			return
		end
		shock = math.max(0, shock - dt * 0.25)
		if (ClientState.match("MonsterThreat") or 0) >= 3 then
			chaseTime += dt
		else
			chaseTime = math.max(0, chaseTime - dt * 2)
		end
		local crew, out = 0, 0
		for _, other in Players:GetPlayers() do
			if other ~= player and other:GetAttribute("InMatch") then
				crew += 1
				if other:GetAttribute("Alive") == false then
					out += 1
				end
			end
		end
		local goal = FearController.target({
			danger = ClientState.get("danger") or 0,
			dark = ClientState.match("PowerOn") == false,
			flashlight = player:GetAttribute("Flashlight") == true,
			hiddenNear = player:GetAttribute("Hidden") == true and player:GetAttribute("MonsterNear") == true,
			chaseTime = chaseTime,
			crewOut = if crew > 0 then out / crew else 0,
			shock = shock,
		})
		-- rises fast, calms down slowly
		local rate = if goal > fear then 1.5 else 0.35
		fear += (goal - fear) * math.clamp(dt * rate, 0, 1)
		ClientState.setQuiet("fear", fear)
	end)
end

return FearController
