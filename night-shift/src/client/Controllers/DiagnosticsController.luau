--!strict
-- DiagnosticsController: developer overlay (F8). Available in Studio and to
-- admins only (the server checks again). Shows the live DiagnosticsService
-- report: critical problems, warnings, safe repairs done, the creature's
-- state / stuck time, carts, network handler errors, plus client FPS + ping.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Stats = game:GetService("Stats")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)

local DiagnosticsController = {}
local S: any

local gui: ScreenGui? = nil
local label: TextLabel? = nil
local open = false
local fps = 60

local function allowed(): boolean
	return RunService:IsStudio() or Players.LocalPlayer:GetAttribute("IsAdmin") == true
end

local function format(report: any): string
	local lines = { string.format("<b>NIGHT SHIFT diagnostics</b>  v%s   FPS %d   ping %d ms", tostring(report.info.version), math.floor(fps), (function()
		local ok, ping = pcall(function()
			return Stats.Network.ServerStatsItem["Data Ping"]:GetValue()
		end)
		return if ok then math.floor(ping) else -1
	end)()) }
	table.insert(lines, if report.ok then '<font color="#6EE58A">no critical problems</font>' else '<font color="#FF5A50">CRITICAL</font>')
	for _, text in report.critical do
		table.insert(lines, '<font color="#FF5A50">  ! ' .. text .. "</font>")
	end
	for _, text in report.warnings do
		table.insert(lines, '<font color="#FFC24A">  ~ ' .. text .. "</font>")
	end
	for _, text in report.repairs do
		table.insert(lines, '<font color="#8FC8FF">  + ' .. text .. "</font>")
	end
	local keys = {}
	for k in report.info do
		table.insert(keys, k)
	end
	table.sort(keys)
	for _, k in keys do
		table.insert(lines, string.format("  %s = %s", k, tostring(report.info[k])))
	end
	return table.concat(lines, "\n")
end

local function refresh()
	if not open or not label then
		return
	end
	local report = Net.invoke("Diagnostics")
	if type(report) == "table" then
		label.Text = format(report)
	else
		label.Text = "diagnostics unavailable"
	end
end

local function toggle()
	if not allowed() then
		return
	end
	open = not open
	if gui then
		gui.Enabled = open
	end
	refresh()
end

function DiagnosticsController:Init(services)
	S = services
end

function DiagnosticsController:Start()
	local g = Instance.new("ScreenGui")
	g.Name = "Diagnostics"
	g.DisplayOrder = 300
	g.ResetOnSpawn = false
	g.Enabled = false
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromOffset(560, 420)
	l.Position = UDim2.fromOffset(12, 60)
	l.BackgroundColor3 = Color3.fromRGB(10, 10, 12)
	l.BackgroundTransparency = 0.2
	l.TextColor3 = Color3.fromRGB(220, 220, 225)
	l.Font = Enum.Font.Code
	l.TextSize = 13
	l.RichText = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Top
	l.TextWrapped = true
	l.Text = ""
	l.Parent = g
	g.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui, label = g, l
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and input.KeyCode == Enum.KeyCode.F8 then
			toggle()
		end
	end)
	local frames, acc = 0, 0
	RunService.Heartbeat:Connect(function(dt)
		frames += 1
		acc += dt
		if acc >= 2 then
			fps = frames / acc
			frames, acc = 0, 0
			refresh()
		end
	end)
end

return DiagnosticsController
