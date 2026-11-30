--!nocheck
-- Minimal Roblox API mock for running the world builders under the
-- standalone `luau` CLI. Implements real Vector3 / CFrame math so the
-- generated geometry can be validated (tests/world.spec.luau).

local M = {}

----------------------------------------------------------------------
-- Vector3
----------------------------------------------------------------------
local Vector3 = {}
local V3 = {}
V3.__index = function(v, k)
	if k == "Magnitude" then
		return math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
	elseif k == "Unit" then
		local m = math.sqrt(v.X * v.X + v.Y * v.Y + v.Z * v.Z)
		if m == 0 then
			return Vector3.new(0, 0, 0)
		end
		return Vector3.new(v.X / m, v.Y / m, v.Z / m)
	end
	return V3[k]
end
function Vector3.new(x, y, z)
	return setmetatable({ X = x or 0, Y = y or 0, Z = z or 0, __v3 = true }, V3)
end
V3.__add = function(a, b) return Vector3.new(a.X + b.X, a.Y + b.Y, a.Z + b.Z) end
V3.__sub = function(a, b) return Vector3.new(a.X - b.X, a.Y - b.Y, a.Z - b.Z) end
V3.__unm = function(a) return Vector3.new(-a.X, -a.Y, -a.Z) end
V3.__mul = function(a, b)
	if type(a) == "number" then a, b = b, a end
	if type(b) == "number" then return Vector3.new(a.X * b, a.Y * b, a.Z * b) end
	return Vector3.new(a.X * b.X, a.Y * b.Y, a.Z * b.Z)
end
V3.__div = function(a, b)
	if type(b) == "number" then return Vector3.new(a.X / b, a.Y / b, a.Z / b) end
	return Vector3.new(a.X / b.X, a.Y / b.Y, a.Z / b.Z)
end
V3.__eq = function(a, b) return a.X == b.X and a.Y == b.Y and a.Z == b.Z end
V3.__tostring = function(v) return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z) end
function V3:Dot(o) return self.X * o.X + self.Y * o.Y + self.Z * o.Z end
function V3:Cross(o) return Vector3.new(self.Y * o.Z - self.Z * o.Y, self.Z * o.X - self.X * o.Z, self.X * o.Y - self.Y * o.X) end
function V3:Lerp(o, t) return self + (o - self) * t end
Vector3.zero = Vector3.new(0, 0, 0)
Vector3.one = Vector3.new(1, 1, 1)
Vector3.xAxis = Vector3.new(1, 0, 0)
Vector3.yAxis = Vector3.new(0, 1, 0)
Vector3.zAxis = Vector3.new(0, 0, 1)
M.Vector3 = Vector3

----------------------------------------------------------------------
-- CFrame: position p + rotation columns r (right), u (up), b (back = -look)
----------------------------------------------------------------------
local CFrame = {}
local CF = {}
CF.__index = function(c, k)
	if k == "Position" then return c.p
	elseif k == "X" then return c.p.X
	elseif k == "Y" then return c.p.Y
	elseif k == "Z" then return c.p.Z
	elseif k == "LookVector" then return -c.b
	elseif k == "RightVector" then return c.r
	elseif k == "UpVector" then return c.u
	elseif k == "Rotation" then return CFrame.fromMatrix(Vector3.zero, c.r, c.u, c.b)
	end
	return CF[k]
end
local function mk(p, r, u, b)
	return setmetatable({ p = p, r = r, u = u, b = b, __cf = true }, CF)
end
function CFrame.fromMatrix(p, r, u, b)
	b = b or r:Cross(u)
	return mk(p, r, u, b)
end
function CFrame.new(x, y, z)
	if type(x) == "table" then
		return mk(x, Vector3.xAxis, Vector3.yAxis, Vector3.zAxis)
	end
	return mk(Vector3.new(x or 0, y or 0, z or 0), Vector3.xAxis, Vector3.yAxis, Vector3.zAxis)
end
local function rotate(c, v) -- rotate vector by c's rotation
	return c.r * v.X + c.u * v.Y + c.b * v.Z
end
CF.__mul = function(a, b)
	if b.__v3 then
		return a.p + rotate(a, b)
	end
	return mk(a.p + rotate(a, b.p), rotate(a, b.r), rotate(a, b.u), rotate(a, b.b))
end
CF.__add = function(a, v) return mk(a.p + v, a.r, a.u, a.b) end
CF.__sub = function(a, v) return mk(a.p - v, a.r, a.u, a.b) end
function CF:Inverse()
	-- transpose rotation
	local r = Vector3.new(self.r.X, self.u.X, self.b.X)
	local u = Vector3.new(self.r.Y, self.u.Y, self.b.Y)
	local b = Vector3.new(self.r.Z, self.u.Z, self.b.Z)
	local inv = mk(Vector3.zero, r, u, b)
	inv.p = -rotate(inv, self.p)
	return inv
end
function CF:ToObjectSpace(o) return self:Inverse() * o end
function CF:PointToWorldSpace(v) return self * v end
function CF:Lerp(o, t) return mk(self.p:Lerp(o.p, t), o.r, o.u, o.b) end
local function rx(a) local c, s = math.cos(a), math.sin(a) return mk(Vector3.zero, Vector3.new(1, 0, 0), Vector3.new(0, c, s), Vector3.new(0, -s, c)) end
local function ry(a) local c, s = math.cos(a), math.sin(a) return mk(Vector3.zero, Vector3.new(c, 0, -s), Vector3.new(0, 1, 0), Vector3.new(s, 0, c)) end
local function rz(a) local c, s = math.cos(a), math.sin(a) return mk(Vector3.zero, Vector3.new(c, s, 0), Vector3.new(-s, c, 0), Vector3.new(0, 0, 1)) end
function CFrame.Angles(x, y, z) return rx(x) * ry(y) * rz(z) end
CFrame.fromEulerAnglesXYZ = CFrame.Angles
function CFrame.lookAt(at, target, up)
	up = up or Vector3.yAxis
	local look = (target - at).Unit
	local right = look:Cross(up).Unit
	if right.Magnitude < 0.001 then right = Vector3.xAxis end
	local realUp = right:Cross(look)
	return mk(at, right, realUp, -look)
end
CFrame.identity = CFrame.new()
M.CFrame = CFrame

----------------------------------------------------------------------
-- small value types
----------------------------------------------------------------------
local function valueType(name, fields)
	local T = {}
	T.new = function(...)
		local args = { ... }
		local o = { __type = name }
		for i, f in fields do o[f] = args[i] or 0 end
		return setmetatable(o, { __add = function(a) return a end, __index = function(_, k) if k == "Lerp" then return function(s) return s end end return nil end })
	end
	return T
end
M.Vector2 = valueType("Vector2", { "X", "Y" })
M.Vector2.zero = M.Vector2.new(0, 0)
M.UDim = valueType("UDim", { "Scale", "Offset" })
M.UDim2 = valueType("UDim2", { "XS", "XO", "YS", "YO" })
M.UDim2.fromScale = function(a, b) return M.UDim2.new(a, 0, b, 0) end
M.UDim2.fromOffset = function(a, b) return M.UDim2.new(0, a, 0, b) end
local Color3 = {}
local C3 = {}
C3.__index = C3
function Color3.new(r, g, b) return setmetatable({ R = r or 0, G = g or 0, B = b or 0 }, C3) end
function Color3.fromRGB(r, g, b) return Color3.new((r or 0) / 255, (g or 0) / 255, (b or 0) / 255) end
function C3:ToHex() return string.format("%02X%02X%02X", math.floor(self.R * 255), math.floor(self.G * 255), math.floor(self.B * 255)) end
function C3:Lerp(o, t) return Color3.new(self.R + (o.R - self.R) * t, self.G + (o.G - self.G) * t, self.B + (o.B - self.B) * t) end
M.Color3 = Color3
M.PhysicalProperties = { new = function(...) return { ... } end }
M.NumberSequence = { new = function(...) return { ... } end }
M.NumberSequenceKeypoint = { new = function(...) return { ... } end }
M.TweenInfo = { new = function(...) return { ... } end }
M.ColorSequence = { new = function(...) return { ... } end }
M.NumberRange = { new = function(a, b) return { Min = a, Max = b or a } end }
M.RaycastParams = { new = function() return {} end }
M.OverlapParams = { new = function() return {} end }

-- Enum proxy: Enum.Material.Neon -> { Name = "Neon", EnumType = "Material" }
local enumCache = {}
M.Enum = setmetatable({}, { __index = function(_, typeName)
	enumCache[typeName] = enumCache[typeName] or setmetatable({}, { __index = function(t, itemName)
		local item = { Name = itemName, EnumType = typeName, Value = 0 }
		rawset(t, itemName, item)
		return item
	end })
	return enumCache[typeName]
end })

----------------------------------------------------------------------
-- Signals + Instances
----------------------------------------------------------------------
local function signal()
	return { Connect = function() return { Disconnect = function() end } end, Once = function() return { Disconnect = function() end } end, Wait = function() end }
end

-- a working signal (used where tests need real events: DescendantAdded,
-- GetPropertyChangedSignal); handlers run synchronously
local function realSignal()
	local handlers = {}
	local sig = {}
	function sig:Connect(fn)
		table.insert(handlers, fn)
		return { Disconnect = function()
			local i = table.find(handlers, fn)
			if i then table.remove(handlers, i) end
		end }
	end
	sig.Once = sig.Connect
	function sig:Wait() end
	function sig:Fire(...)
		for _, fn in table.clone(handlers) do fn(...) end
	end
	return sig
end

local BASE_PARTS = { Part = true, WedgePart = true, MeshPart = true }
local LIGHTS = { PointLight = true, SpotLight = true, SurfaceLight = true }
local Instance = {}
M.allParts = {}
M.tags = {}

local InstanceMT = {}
local methods = {}
InstanceMT.__index = function(self, k)
	local m = methods[k]
	if m then return m end
	local child = rawget(self, "__children")
	-- property lookup
	local props = rawget(self, "__props")
	if props[k] ~= nil then return props[k] end
	if k == "Parent" then return nil end
	if k == "Position" and props.CFrame then return props.CFrame.p end
	if k == "WorldCFrame" and props.ClassName == "Attachment" then
		local parentCF = props.Parent and rawget(props.Parent, "__props").CFrame or CFrame.new()
		return parentCF * (props.CFrame or CFrame.new())
	end
	if k == "WorldPosition" and props.ClassName == "Attachment" then
		local parentCF = props.Parent and rawget(props.Parent, "__props").CFrame or CFrame.new()
		return (parentCF * (props.CFrame or CFrame.new())).p
	end
	if k == "CFrame" then return CFrame.new() end
	for _, c in child do
		if rawget(c, "__props").Name == k then return c end
	end
	if string.sub(k, -7) == "Changed" then return signal() end
	if k == "DescendantAdded" then
		local sig = rawget(self, "__descAdded")
		if not sig then
			sig = realSignal()
			rawset(self, "__descAdded", sig)
		end
		return sig
	end
	if k == "Triggered" or k == "Touched" or k == "Died" or k == "StateChanged" or k == "Destroying" or k == "AttributeChanged" or k == "Completed" then return signal() end
	if string.sub(k, 1, 2) == "On" and string.sub(k, -5) == "Event" then return signal() end
	if string.sub(k, 1, 12) == "PromptButton" then return signal() end
	if rawget(self, "__service") then return M.stub end
	-- GUI / misc instances: unknown capitalized members behave like events
	if not BASE_PARTS[props.ClassName] and string.match(k, "^%u") and M.lenientEvents then return signal() end
	return nil
end
InstanceMT.__newindex = function(self, k, v)
	local props = rawget(self, "__props")
	if k == "Parent" then
		local old = props.Parent
		if old then
			local list = rawget(old, "__children")
			for i, c in list do if c == self then table.remove(list, i) break end end
		end
		props.Parent = v
		if v then
			table.insert(rawget(v, "__children"), self)
			-- fire DescendantAdded on listening ancestors (only those that listen)
			local ancestor = v
			while ancestor do
				local sig = rawget(ancestor, "__descAdded")
				if sig then
					sig:Fire(self)
					for _, d in self:GetDescendants() do sig:Fire(d) end
				end
				ancestor = rawget(ancestor, "__props").Parent
			end
		end
		return
	end
	if k == "Position" then
		local cf = props.CFrame or CFrame.new()
		props.CFrame = mk(v, cf.r, cf.u, cf.b)
		return
	end
	local old = props[k]
	props[k] = v
	local signals = rawget(self, "__propSignals")
	if signals and signals[k] and old ~= v then
		signals[k]:Fire()
	end
end
InstanceMT.__tostring = function(self) return rawget(self, "__props").Name or self.ClassName end

function Instance.new(className, parent)
	local self = setmetatable({ __props = { ClassName = className, Name = className }, __children = {}, __attrs = {} }, InstanceMT)
	if BASE_PARTS[className] then
		self.__props.CanCollide = true
		self.__props.Size = Vector3.new(4, 1, 2)
		self.__props.CFrame = CFrame.new()
		table.insert(M.allParts, self)
	end
	if className == "ScreenGui" then
		self.__props.AbsoluteSize = M.Vector2.new(1366, 768)
	end
	if className == "Sound" then
		self.__props.TimeLength = 0
		self.__props.Volume = 0.5
		self.__props.PlaybackSpeed = 1
	end
	if parent then self.Parent = parent end
	return self
end
M.Instance = Instance

function methods:IsA(name)
	local c = self.ClassName
	if c == name then return true end
	if name == "Instance" then return true end
	if name == "BasePart" then return BASE_PARTS[c] == true end
	if name == "Light" then return LIGHTS[c] == true end
	if name == "GuiObject" then return c == "Frame" or c == "TextLabel" or c == "TextButton" end
	if name == "LuaSourceContainer" then return c == "ModuleScript" end
	return false
end
function methods:GetChildren() return table.clone(rawget(self, "__children")) end
function methods:GetDescendants()
	local out = {}
	local function walk(n) for _, c in rawget(n, "__children") do table.insert(out, c) walk(c) end end
	walk(self)
	return out
end
function methods:FindFirstChild(name, recursive)
	for _, c in rawget(self, "__children") do if c.Name == name then return c end end
	if recursive then for _, d in self:GetDescendants() do if d.Name == name then return d end end end
	return nil
end
function methods:WaitForChild(name) return self:FindFirstChild(name) end
function methods:FindFirstChildOfClass(cls) for _, c in rawget(self, "__children") do if c.ClassName == cls then return c end end return nil end
function methods:FindFirstChildWhichIsA(cls) for _, c in rawget(self, "__children") do if c:IsA(cls) then return c end end return nil end
function methods:FindFirstAncestor(name) local p = self.Parent while p do if p.Name == name then return p end p = p.Parent end return nil end
function methods:FindFirstAncestorWhichIsA(cls) local p = self.Parent while p do if p:IsA(cls) or p.ClassName == cls then return p end p = p.Parent end return nil end
function methods:FindFirstAncestorOfClass(cls) local p = self.Parent while p do if p.ClassName == cls then return p end p = p.Parent end return nil end
function methods:SetAttribute(k, v) rawget(self, "__attrs")[k] = v end
function methods:GetAttribute(k) return rawget(self, "__attrs")[k] end
function methods:GetAttributeChangedSignal() return signal() end
function methods:GetPropertyChangedSignal(prop)
	local signals = rawget(self, "__propSignals")
	if not signals then
		signals = {}
		rawset(self, "__propSignals", signals)
	end
	signals[prop] = signals[prop] or realSignal()
	return signals[prop]
end
function methods:ClearAllChildren() for _, c in self:GetChildren() do c:Destroy() end end
function methods:Destroy()
	self.Parent = nil
	rawget(self, "__props").Destroyed = true
	for _, c in self:GetChildren() do c:Destroy() end
end
function methods:GetFullName() return tostring(self.Name) end
for _, name in { "Play", "Stop", "Pause", "Resume", "FireClient", "FireAllClients", "FireServer", "Fire", "Cancel", "SetTeleportData", "MoveTo", "ChangeState", "LoadCharacter" } do
	methods[name] = function() end
end
function methods:SetStateEnabled() end
function methods:SetNetworkOwner() end
function methods:PivotTo(cf)
	local primary = self.PrimaryPart
	if self:IsA("BasePart") then self.CFrame = cf return end
	if not primary then return end
	local delta = cf * primary.CFrame:Inverse()
	for _, d in self:GetDescendants() do
		if d:IsA("BasePart") then d.CFrame = delta * d.CFrame end
	end
end
function methods:GetPivot() return self.PrimaryPart and self.PrimaryPart.CFrame or CFrame.new() end

----------------------------------------------------------------------
-- services / globals
----------------------------------------------------------------------
-- universal stub for unimplemented service APIs: indexable, callable, iterable (empty)
local stub
stub = setmetatable({}, { __index = function() return stub end, __call = function() return stub end })
M.stub = stub

local function service(name)
	local s = Instance.new(name)
	rawset(s, "__service", true)
	return s
end
local services = {}
local game = Instance.new("DataModel")
function methods:GetService(name)
	if not services[name] then
		services[name] = service(name)
		services[name].Parent = game
	end
	return services[name]
end
local workspace = game:GetService("Workspace")
M.game = game
M.workspace = workspace
rawset(game, "BindToClose", function() end)
rawset(workspace, "Raycast", function() return nil end)
rawset(workspace, "GetServerTimeNow", function() return os.clock() end)
-- axis-aligned approximation of GetPartBoundsInBox (enough for tests):
-- parts whose bounding box overlaps the query box, honouring the exclude
-- list and RespectCanCollide
rawset(workspace, "GetPartBoundsInBox", function(_, cf, size, params)
	local center = cf.p
	local half = size / 2
	local out = {}
	local ignore = (params and params.FilterDescendantsInstances) or {}
	local function excluded(part)
		local node = part
		while node do
			for _, root in ignore do
				if node == root then return true end
			end
			node = rawget(node, "__props").Parent
		end
		return false
	end
	for _, part in M.allParts do
		local props = rawget(part, "__props")
		if not props.Destroyed and props.Parent and (not (params and params.RespectCanCollide) or props.CanCollide) then
			local p = props.CFrame and props.CFrame.p
			local ps = props.Size
			if p and ps and math.abs(p.X - center.X) < half.X + ps.X / 2 and math.abs(p.Y - center.Y) < half.Y + ps.Y / 2 and math.abs(p.Z - center.Z) < half.Z + ps.Z / 2 then
				if not excluded(part) then
					table.insert(out, part)
				end
			end
		end
	end
	return out
end)
rawset(game:GetService("Players"), "GetPlayers", function() return {} end)
rawset(game:GetService("Players"), "LocalPlayer", nil)
-- a small real JSON codec (systems publish state as JSON in MatchState)
local function jsonEncode(v)
	local t = type(v)
	if t == "nil" then
		return "null"
	elseif t == "boolean" or t == "number" then
		return tostring(v)
	elseif t == "string" then
		return '"' .. v:gsub('[%c"\\]', function(c)
			return string.format("\\u%04x", string.byte(c))
		end) .. '"'
	elseif t == "table" then
		if #v > 0 or next(v) == nil then
			local parts = {}
			for _, x in ipairs(v) do
				table.insert(parts, jsonEncode(x))
			end
			return "[" .. table.concat(parts, ",") .. "]"
		end
		local parts = {}
		for k, x in pairs(v) do
			table.insert(parts, jsonEncode(tostring(k)) .. ":" .. jsonEncode(x))
		end
		return "{" .. table.concat(parts, ",") .. "}"
	end
	return "null"
end
local function jsonDecode(str)
	local i = 1
	local function ws()
		i = (str:find("[^%s]", i) or #str + 1)
	end
	local value
	local function stringValue()
		local out = {}
		i += 1
		while true do
			local c = str:sub(i, i)
			if c == '"' then
				i += 1
				return table.concat(out)
			elseif c == "\\" then
				local n = str:sub(i + 1, i + 1)
				if n == "u" then
					table.insert(out, utf8.char(tonumber(str:sub(i + 2, i + 5), 16)))
					i += 6
				else
					table.insert(out, ({ n = "\n", t = "\t" })[n] or n)
					i += 2
				end
			else
				table.insert(out, c)
				i += 1
			end
		end
	end
	function value()
		ws()
		local c = str:sub(i, i)
		if c == "{" then
			local obj = {}
			i += 1
			ws()
			if str:sub(i, i) == "}" then
				i += 1
				return obj
			end
			while true do
				ws()
				local k = stringValue()
				ws()
				i += 1 -- :
				obj[k] = value()
				ws()
				local d = str:sub(i, i)
				i += 1
				if d == "}" then
					return obj
				end
			end
		elseif c == "[" then
			local arr = {}
			i += 1
			ws()
			if str:sub(i, i) == "]" then
				i += 1
				return arr
			end
			while true do
				table.insert(arr, value())
				ws()
				local d = str:sub(i, i)
				i += 1
				if d == "]" then
					return arr
				end
			end
		elseif c == '"' then
			return stringValue()
		elseif str:sub(i, i + 3) == "true" then
			i += 4
			return true
		elseif str:sub(i, i + 4) == "false" then
			i += 5
			return false
		elseif str:sub(i, i + 3) == "null" then
			i += 4
			return nil
		end
		local num = str:match("^-?[%d.eE+-]+", i)
		i += #num
		return tonumber(num)
	end
	return value()
end
rawset(game:GetService("HttpService"), "JSONEncode", function(_, v) return jsonEncode(v) end)
rawset(game:GetService("HttpService"), "JSONDecode", function(_, v) return jsonDecode(v) end)

local CollectionService = game:GetService("CollectionService")
rawset(CollectionService, "AddTag", function(_, inst, tag)
	M.tags[tag] = M.tags[tag] or {}
	table.insert(M.tags[tag], inst)
end)
rawset(CollectionService, "GetTagged", function(_, tag) return M.tags[tag] or {} end)
rawset(CollectionService, "HasTag", function(_, inst, tag) return M.tags[tag] ~= nil and table.find(M.tags[tag], inst) ~= nil end)
rawset(CollectionService, "GetInstanceAddedSignal", function() return signal() end)
rawset(CollectionService, "GetInstanceRemovedSignal", function() return signal() end)
local RunService = game:GetService("RunService")
rawset(RunService, "IsServer", function() return true end)
rawset(RunService, "IsClient", function() return false end)
rawset(RunService, "IsStudio", function() return true end)
rawset(game:GetService("Debris"), "AddItem", function() end)

-- spawned threads are NOT run (services start endless background loops)
M.task = { wait = function() return 0 end, spawn = function() end, defer = function() end, delay = function() end }
M.warn = function(...) print("WARN", ...) end

return M
