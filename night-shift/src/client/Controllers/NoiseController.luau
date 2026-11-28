--!strict
-- NoiseController: client side of the noise system.
-- The real value is computed by the server (player attribute "Noise"); this
-- controller smooths it for display and adds feedback: a muffled heartbeat
-- and breathing when you are loud, and a short "spike" flash on impulses.
-- It never decides anything gameplay-related.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ClientState = require(script.Parent.Parent.ClientState)

local NoiseController = {}

local player = Players.LocalPlayer
local smoothed = 0
local lastRaw = 0
local nextBreath = 0

function NoiseController:Init() end

function NoiseController:GetValue(): number
	return smoothed
end

function NoiseController:Start()
	RunService.RenderStepped:Connect(function(dt)
		local raw = if ClientState.inMatch() then (player:GetAttribute("Noise") or 0) else 0
		-- rise fast, fall slower (feels responsive but readable)
		local speed = if raw > smoothed then 14 else 4
		smoothed += (raw - smoothed) * math.clamp(dt * speed, 0, 1)
		ClientState.setQuiet("noise", smoothed)
		-- impulse feedback
		if raw - lastRaw > 18 then
			ClientState.Changed:Fire("noiseSpike", raw)
		end
		lastRaw = raw
		-- heavy breathing when you've been loud
		local now = os.clock()
		if ClientState.inMatch() and ClientState.isAlive() and smoothed > 55 and now >= nextBreath then
			nextBreath = now + 2.2
			AudioPlayer.play("Breath", nil, math.clamp((smoothed - 50) / 50, 0.2, 1))
		end
	end)
end

return NoiseController
