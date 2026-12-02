--!strict
-- Net: single place that defines every remote of the game.
-- Server: Net.init() creates ReplicatedStorage.Remotes, Net.on() connects
--         rate-limited, error-isolated handlers.
-- Client: Net.fire()/Net.listen()/Net.invoke() wait for the remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent.Parent.Config.GameConfig)
local RateLimiter = require(script.Parent.RateLimiter)

local Net = {}

-- RemoteEvents (both directions)
Net.Events = {
	-- client -> server
	"Lobby", -- (action: string, payload: any)
	"SetMovement", -- (mode: "Sneak"|"Walk"|"Run")
	"ToggleFlashlight",
	"DropItem",
	"ExitHide",
	"HoldBreath", -- (holding: boolean) while hidden
	"SelectClass", -- (classId) lobby only
	"VoteUpgrade", -- (upgradeId) during the results screen
	"CartAction", -- ("Release")
	"SaveSettings", -- (settings table)
	"LeaveMatch",
	"ClientReady",
	"Rejoin", -- back into the crew's reserved shift server (after a disconnect)
	"UseItem", -- (itemId, aimDirection: Vector3) during a shift: the server validates everything
	"TeamSignal", -- (kind: "Danger"|"Found"|"Help"|"Done") during a shift
	-- server -> client
	"LobbyUpdate", -- (snapshot)
	"Notify", -- (text, kind, duration)
	"ShowNote", -- (noteId, isNew)
	"Damage", -- (livesLeft, maxLives)
	"Died",
	"Results", -- (payload)
	"Transition", -- (title, subtitle, duration)
	"MatchEvent", -- (eventName, data)
	"Countdown", -- (seconds or -1 to cancel)
	"PickupFx", -- (productId)
	"ProfileUpdate", -- (publicProfile)
	"Signal", -- (fromName, kind, position) team signal from a crew member
}

-- RemoteFunctions (client -> server)
Net.Functions = {
	"GetProfile",
	"GetLeaderboard",
	"RedeemCode", -- (code) -> { ok, message }
	"ShopAction", -- ("Buy" | "Equip", itemId) -> { ok, message }
	"AdminAction", -- ("List" | "Give" | "Take", userId?, amount?) -> { ok, message, players? }  (admins only)
	"Diagnostics", -- () -> report  (admins / Studio only: developer diagnostics overlay)
	"ItemShop", -- ("Buy", itemId) -> { ok, message, balance?, owned? }  (shapliki shop)
}

local limiters: { [string]: any } = {}
local FOLDER_NAME = "Remotes"
local folder: Folder? = nil

local function getFolder(): Folder
	if folder then
		return folder
	end
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			folder = existing
		else
			local newFolder = Instance.new("Folder")
			newFolder.Name = FOLDER_NAME
			newFolder.Parent = ReplicatedStorage
			folder = newFolder
		end
	else
		folder = ReplicatedStorage:WaitForChild(FOLDER_NAME) :: Folder
	end
	return folder :: Folder
end

function Net.init()
	assert(RunService:IsServer(), "Net.init is server only")
	-- free rate-limit buckets when players leave (long-lived servers)
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		Net.forget(player)
	end)
	local root = getFolder()
	for _, name in Net.Events do
		if not root:FindFirstChild(name) then
			local remote = Instance.new("RemoteEvent")
			remote.Name = name
			remote.Parent = root
		end
	end
	for _, name in Net.Functions do
		if not root:FindFirstChild(name) then
			local remote = Instance.new("RemoteFunction")
			remote.Name = name
			remote.Parent = root
		end
	end
end

local function getRemote(name: string): Instance
	local root = getFolder()
	local remote = if RunService:IsServer() then root:FindFirstChild(name) else root:WaitForChild(name, 30)
	assert(remote, "Unknown remote " .. name)
	return remote
end

function Net.event(name: string): RemoteEvent
	return getRemote(name) :: RemoteEvent
end

function Net.func(name: string): RemoteFunction
	return getRemote(name) :: RemoteFunction
end

local function limiterFor(name: string)
	local limiter = limiters[name]
	if not limiter then
		local cfg = GameConfig.RateLimits[name] or GameConfig.RateLimits.Default
		limiter = RateLimiter.new(cfg.rate, cfg.burst)
		limiters[name] = limiter
	end
	return limiter
end

function Net.forget(player: Player)
	for _, limiter in limiters do
		limiter:reset(player)
	end
end

-- diagnostics: failed server handlers since start (DiagnosticsService)
Net.Errors = 0
Net.LastError = ""

-- Server: connect a handler for a client->server event.
function Net.on(name: string, handler: (Player, ...any) -> ())
	local limiter = limiterFor(name)
	Net.event(name).OnServerEvent:Connect(function(player: Player, ...)
		if not limiter:check(player) then
			return -- silently drop spam
		end
		local ok, err = pcall(handler, player, ...)
		if not ok then
			Net.Errors += 1
			Net.LastError = name .. ": " .. tostring(err)
			warn(string.format("[Net] %s handler failed for %s: %s", name, player.Name, tostring(err)))
		end
	end)
end

-- Server: handle a RemoteFunction.
function Net.handle(name: string, handler: (Player, ...any) -> any)
	local limiter = limiterFor(name)
	Net.func(name).OnServerInvoke = function(player: Player, ...)
		if not limiter:check(player) then
			return nil
		end
		local ok, result = pcall(handler, player, ...)
		if not ok then
			Net.Errors += 1
			Net.LastError = name .. ": " .. tostring(result)
			warn(string.format("[Net] %s invoke failed for %s: %s", name, player.Name, tostring(result)))
			return nil
		end
		return result
	end
end

function Net.fireClient(name: string, player: Player, ...: any)
	if player.Parent then
		Net.event(name):FireClient(player, ...)
	end
end

function Net.fireClients(name: string, players: { Player }, ...: any)
	local remote = Net.event(name)
	for _, player in players do
		if player.Parent then
			remote:FireClient(player, ...)
		end
	end
end

function Net.fireAll(name: string, ...: any)
	Net.event(name):FireAllClients(...)
end

-- Client helpers
function Net.fire(name: string, ...: any)
	Net.event(name):FireServer(...)
end

function Net.listen(name: string, handler: (...any) -> ())
	return Net.event(name).OnClientEvent:Connect(handler)
end

function Net.invoke(name: string, ...: any): any
	local ok, result = pcall(Net.func(name).InvokeServer, Net.func(name), ...)
	if ok then
		return result
	end
	warn("[Net] invoke " .. name .. " failed: " .. tostring(result))
	return nil
end

-- Common validation helpers
function Net.isString(value: any, maxLength: number?): boolean
	return type(value) == "string" and #value <= (maxLength or 64)
end

function Net.isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

return Net
