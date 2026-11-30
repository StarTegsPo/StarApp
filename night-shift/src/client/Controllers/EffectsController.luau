--!strict
-- EffectsController: screen-space horror effects (no image assets).
--   * red damage flash + lingering vignette, desaturation when low on lives
--   * dark "danger" vignette and slight blur as the monster gets close
--   * noise spike flash on the edges
--   * hidden-in-locker letterbox

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)
local Components = require(script.Parent.Parent.UI.Components)

local C = UIConfig.Colors
local create = Components.create
local player = Players.LocalPlayer

local EffectsController = {}

local gui: ScreenGui
local damageVignette: Frame
local dangerVignette: Frame
local spikeVignette: Frame
local flash: Frame
local letterTop: Frame
local letterBottom: Frame
local blur: BlurEffect
local grade: ColorCorrectionEffect

local damage = 0
local spike = 0

local function setVignetteAlpha(vignette: Frame, alpha: number)
	for _, edge in vignette:GetChildren() do
		if edge:IsA("Frame") then
			edge.BackgroundTransparency = 1 - math.clamp(alpha, 0, 1)
		end
	end
end

function EffectsController:Init() end

function EffectsController:Start()
	local playerGui = player:WaitForChild("PlayerGui") :: PlayerGui
	gui = Components.screen("Effects", 3, playerGui)
	dangerVignette = Components.vignette(gui, C.Black, "Danger")
	damageVignette = Components.vignette(gui, C.Red, "Damage")
	spikeVignette = Components.vignette(gui, Color3.fromRGB(230, 220, 210), "Spike")
	flash = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.RedBright, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = gui })
	letterTop = create("Frame", { Size = UDim2.new(1, 0, 0.14, 0), Position = UDim2.fromScale(0, -0.14), BackgroundColor3 = C.Black, BorderSizePixel = 0, Parent = gui })
	letterBottom = create("Frame", { Size = UDim2.new(1, 0, 0.14, 0), Position = UDim2.fromScale(0, 1), BackgroundColor3 = C.Black, BorderSizePixel = 0, Parent = gui })
	setVignetteAlpha(dangerVignette, 0)
	setVignetteAlpha(damageVignette, 0)
	setVignetteAlpha(spikeVignette, 0)

	blur = Instance.new("BlurEffect")
	blur.Name = "DangerBlur"
	blur.Size = 0
	blur.Parent = Lighting
	grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "DamageGrade"
	grade.Parent = Lighting

	Net.listen("Damage", function()
		damage = 1
		flash.BackgroundTransparency = 0.45
		Components.tween(flash, TweenInfo.new(0.6), { BackgroundTransparency = 1 })
	end)
	Net.listen("Died", function()
		damage = 1
		Components.tween(grade, TweenInfo.new(2), { Saturation = -1, Contrast = 0.2 })
	end)
	ClientState.Changed:Connect(function(key, value)
		if key == "noiseSpike" and type(value) == "number" then
			spike = math.max(spike, math.clamp(value / 100, 0.2, 0.7))
		end
	end)
	player:GetAttributeChangedSignal("Hidden"):Connect(function()
		local hidden = player:GetAttribute("Hidden") == true
		Components.tween(letterTop, UIConfig.Tween.Slow, { Position = if hidden then UDim2.fromScale(0, 0) else UDim2.fromScale(0, -0.14) })
		Components.tween(letterBottom, UIConfig.Tween.Slow, { Position = if hidden then UDim2.fromScale(0, 0.86) else UDim2.fromScale(0, 1) })
	end)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		if not ClientState.inMatch() then
			grade.Saturation = 0
			grade.Contrast = 0
		end
	end)

	RunService.RenderStepped:Connect(function(dt)
		local settings = ClientState.get("settings")
		local inMatch = ClientState.inMatch()
		local danger = if inMatch then ClientState.get("danger") or 0 else 0
		local fear = if inMatch then ClientState.get("fear") or 0 else 0
		damage = math.max(0, damage - dt * 0.6)
		spike = math.max(0, spike - dt * 1.8)
		local lives = player:GetAttribute("Lives") or 5
		local lowLives = inMatch and ClientState.isAlive() and lives <= 1
		local pulse = if lowLives then 0.25 + math.sin(os.clock() * 4) * 0.15 else 0
		setVignetteAlpha(damageVignette, damage * 0.85 + pulse)
		-- fear: gentle edge darkening + colour drain (never a full blackout)
		setVignetteAlpha(dangerVignette, 0.2 * (if inMatch then 1 else 0) + math.max(danger * 0.5, fear * 0.55))
		setVignetteAlpha(spikeVignette, spike * 0.5)
		-- blur only as a short hit reaction (and very lightly at high fear)
		blur.Size = if settings.cameraEffects then damage * 6 + math.max(0, fear - 0.7) * 4 else 0
		if ClientState.isAlive() or not inMatch then
			grade.Saturation = -(math.max(danger, fear) * 0.3) - (if lowLives then 0.3 else 0)
			grade.TintColor = Color3.new(1, 1 - damage * 0.35, 1 - damage * 0.35)
		end
	end)
end

return EffectsController
