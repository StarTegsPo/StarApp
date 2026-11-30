--!nocheck
-- Builds a fake Rojo tree from tests/_bundle.luau and loads modules with
-- loadstring + setfenv so `script`, `game`, `require(instance)` work.
local R = require("./Roblox")
local T = require("../TestKit")
local bundle = require("../_bundle")

----------------------------------------------------------------------
-- fake Rojo tree + module loader
----------------------------------------------------------------------
local game = R.game
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Shared = R.Instance.new("Folder")
Shared.Name = "Shared"
Shared.Parent = ReplicatedStorage
local Server = R.Instance.new("Folder")
Server.Name = "Server"
Server.Parent = ServerScriptService

local function ensureFolder(parent, name)
	local f = parent:FindFirstChild(name)
	if not f then
		f = R.Instance.new("Folder")
		f.Name = name
		f.Parent = parent
	end
	return f
end

local StarterPlayerScripts = R.Instance.new("Folder")
StarterPlayerScripts.Name = "StarterPlayerScripts"
local Client = R.Instance.new("Folder")
Client.Name = "Client"
Client.Parent = StarterPlayerScripts

local modules = {}
for path, source in bundle do
	local base, rest
	if string.sub(path, 1, 11) == "src/shared/" then
		base, rest = Shared, string.sub(path, 12)
	elseif string.sub(path, 1, 11) == "src/server/" then
		base, rest = Server, string.sub(path, 12)
	elseif string.sub(path, 1, 11) == "src/client/" then
		base, rest = Client, string.sub(path, 12)
	end
	if base then
		local parts = string.split(rest, "/")
		local parent = base
		for i = 1, #parts - 1 do
			parent = ensureFolder(parent, parts[i])
		end
		local file = parts[#parts]
		local name = string.gsub(file, "%.luau$", "")
		if not string.find(name, "%.server$") and not string.find(name, "%.client$") then
			local m = R.Instance.new("ModuleScript")
			m.Name = name
			m.Parent = parent
			modules[m] = { path = path, source = source }
		end
	end
end

local function typeof_(v)
	if type(v) == "table" then
		if rawget(v, "__v3") then return "Vector3" end
		if rawget(v, "__cf") then return "CFrame" end
		if rawget(v, "__props") then return "Instance" end
	end
	return type(v)
end

local cache = {}
local requireModule
local function makeEnv(scriptInstance)
	return setmetatable({
		script = scriptInstance,
		game = R.game,
		workspace = R.workspace,
		Instance = R.Instance,
		Vector3 = R.Vector3,
		Vector2 = R.Vector2,
		CFrame = R.CFrame,
		Color3 = R.Color3,
		UDim = R.UDim,
		UDim2 = R.UDim2,
		Enum = R.Enum,
		PhysicalProperties = R.PhysicalProperties,
		NumberSequence = R.NumberSequence,
		NumberSequenceKeypoint = R.NumberSequenceKeypoint,
		TweenInfo = R.TweenInfo,
		NumberRange = R.NumberRange,
		ColorSequence = R.ColorSequence,
		RaycastParams = R.RaycastParams,
		OverlapParams = R.OverlapParams,
		Random = T.Random,
		task = R.task,
		warn = R.warn,
		typeof = typeof_,
		require = function(m)
			return requireModule(m)
		end,
	}, { __index = getfenv() })
end
function requireModule(m)
	if cache[m] then
		return cache[m]
	end
	local entry = modules[m]
	assert(entry, "unknown module " .. tostring(m))
	local fn, err = loadstring(entry.source, entry.path)
	assert(fn, err)
	setfenv(fn, makeEnv(m))
	local result = fn()
	cache[m] = result
	return result
end


return { requireModule = requireModule, Shared = Shared, Server = Server, Client = Client, modules = modules }
