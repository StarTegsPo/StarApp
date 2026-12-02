--!strict
-- NIGHT SHIFT - server bootstrap.
-- 1. global settings + collision groups + remotes
-- 2. build the world (lobby + supermarket)
-- 3. Init() every service with the shared registry, then Start() them
-- 4. spawn joining players in the lobby

local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Util.Net)

local World = script.Parent.World
local Services = script.Parent.Services

Players.CharacterAutoLoads = false
Net.init()

----------------------------------------------------------------------
-- collision groups
----------------------------------------------------------------------
local GROUPS = { "Player", "Cart", "Monster", "Product" }
for _, group in GROUPS do
	pcall(function()
		PhysicsService:RegisterCollisionGroup(group)
	end)
end
local function collide(a: string, b: string, value: boolean)
	pcall(function()
		PhysicsService:CollisionGroupSetCollidable(a, b, value)
	end)
end
collide("Player", "Cart", false) -- pushing a cart never fights the character
collide("Player", "Monster", false) -- contact is handled by the AI, no body blocking
collide("Player", "Product", false)
collide("Cart", "Product", false)
collide("Monster", "Product", false)
collide("Player", "Player", false) -- crowded aisles: crew members don't block each other

----------------------------------------------------------------------
-- mode
----------------------------------------------------------------------
local mode = "Single"
local studio = game:GetService("RunService"):IsStudio()
-- a reserved server (made by our lobby) has a PrivateServerId but no owner;
-- VIP servers bought by players have an owner and work as normal lobbies
local reservedServer = game.PrivateServerId ~= "" and game.PrivateServerOwnerId == 0
if GameConfig.UseTeleport and GameConfig.GamePlaceId ~= 0 and game.PlaceId == GameConfig.GamePlaceId then
	mode = "GamePlace"
elseif GameConfig.UseTeleport and GameConfig.GamePlaceId ~= 0 then
	mode = "LobbyPlace"
elseif GameConfig.UseTeleport and GameConfig.ReserveSamePlace and not studio and game.PlaceId ~= 0 and reservedServer then
	mode = "GamePlace" -- this server was reserved for one crew
end
ReplicatedStorage:SetAttribute("ServerMode", mode)

----------------------------------------------------------------------
-- world
----------------------------------------------------------------------
-- World generation is protected: a builder error must not take the whole
-- server down. With a broken store the server keeps running (lobby, saves)
-- but WorldValidator marks it unhealthy and no match can start.
local bootProblems: { string } = {}
local okLighting, lightingErr = pcall(function()
	require(World.LightingSetup).apply()
end)
if not okLighting then
	table.insert(bootProblems, "lighting: " .. tostring(lightingErr)) -- cosmetic, not critical
	warn("[NightShift] lighting setup failed: " .. tostring(lightingErr))
end
local buildStarted = os.clock()
local function emptyLayout(): any
	return { root = workspace, doors = {}, shutters = {}, hideSpots = {}, waypoints = {}, cartSpawns = {}, playerSpawns = { CFrame.new(0, 5, 440) }, monsterSpawns = {}, batterySpawns = {}, alarmPositions = {}, storagePositions = {}, canStacks = {}, glassPatches = {}, puddles = {}, lightFixtures = {}, registers = {}, noteSpawns = {}, spawnCount = 0 }
end
local okWorld, layoutOrErr = pcall(function()
	return require(World.SupermarketBuilder).build()
end)
local layout = if okWorld then layoutOrErr else emptyLayout()
local worldBuildError: string? = if okWorld then nil else tostring(layoutOrErr)
if worldBuildError then
	warn("[NightShift] CRITICAL: supermarket generation failed: " .. worldBuildError)
end
local lobbyLayout = nil
if mode ~= "GamePlace" then
	local okLobby, lobbyOrErr = pcall(function()
		return require(World.LobbyBuilder).build()
	end)
	if okLobby then
		lobbyLayout = lobbyOrErr
	else
		warn("[NightShift] lobby generation failed: " .. tostring(lobbyOrErr))
		local fallback = Instance.new("SpawnLocation")
		fallback.Anchored = true
		fallback.Position = Vector3.new(0, 2, 1700)
		fallback.Parent = workspace
		lobbyLayout = { spawns = { CFrame.new(0, 6, 1700) }, terminal = fallback, leaderboard = Instance.new("SurfaceGui"), statsBoard = Instance.new("SurfaceGui") }
	end
end
print(string.format("[NightShift] world built in %.2fs (%d parts, %d product spawn points, %d waypoints, mode=%s)", os.clock() - buildStarted, require(World.Builder).count(), layout.spawnCount, #layout.waypoints, mode))

----------------------------------------------------------------------
-- services
----------------------------------------------------------------------
local registry: { [string]: any } = {
	Layout = layout,
	LobbyLayout = lobbyLayout,
	Mode = mode,
	MatchState = require(Services.MatchState),
}

local ORDER = {
	"CharacterService",
	"DataManager",
	"PromoService",
	"ShopService",
	"ClassService",
	"NoiseManager",
	"HealthManager",
	"MovementManager",
	"FlashlightManager",
	"PickupService",
	"AdminService",
	"DiagnosticsService",
	"AchievementService",
	"HidingManager",
	"CartManager",
	"ProductManager",
	"HazardManager",
	"MonsterAI",
	"EventManager",
	"NoteManager",
	"UpgradeService",
	"ShiftDirector",
	"SideTaskService",
	"ItemService",
	"SignalService",
	"RoundManager",
	"GameManager",
	"LobbyManager",
}
for _, name in ORDER do
	registry[name] = require(Services:FindFirstChild(name) :: ModuleScript)
end
local initFailures: { [string]: string } = {}
for _, name in ORDER do
	local ok, err = pcall(function()
		registry[name]:Init(registry)
	end)
	if not ok then
		initFailures[name] = tostring(err)
		warn("[NightShift] Init failed: " .. name .. " - " .. tostring(err))
	end
end
-- Critical services: without them no round can be played. If one fails, the
-- server stays up (lobby, saving) but refuses to start matches and says why.
-- Optional services may fail without blocking the game (logged loudly).
local CRITICAL = {
	CharacterService = true,
	DataManager = true,
	NoiseManager = true,
	HealthManager = true,
	ProductManager = true,
	CartManager = true,
	MonsterAI = true,
	RoundManager = true,
	GameManager = true,
}
local failures: { string } = {}
if worldBuildError then
	table.insert(failures, "world generation: " .. worldBuildError)
end
for name, err in initFailures do
	if CRITICAL[name] then
		table.insert(failures, name .. " Init: " .. err)
	end
end
local worldOk, worldProblems = require(World.WorldValidator).validate(layout)
if not worldOk then
	for _, problem in worldProblems do
		table.insert(failures, "world: " .. problem)
	end
end
for _, name in ORDER do
	if name == "LobbyManager" and mode == "GamePlace" then
		continue
	end
	if initFailures[name] then
		continue -- never Start a service whose Init failed
	end
	local ok, err = pcall(function()
		registry[name]:Start()
	end)
	if not ok then
		local message = string.format("%s failed to start: %s", name, tostring(err))
		if CRITICAL[name] then
			table.insert(failures, message)
			warn("[NightShift] CRITICAL " .. message)
		else
			warn("[NightShift] optional service " .. message .. " (game continues without it)")
		end
	end
end
local healthy = #failures == 0
ReplicatedStorage:SetAttribute("ServerHealthy", healthy)
ReplicatedStorage:SetAttribute("ServerProblems", table.concat(failures, "\n"))
registry.Healthy = healthy
if not healthy then
	warn("[NightShift] server is NOT healthy - matches are disabled:\n  " .. table.concat(failures, "\n  "))
end

----------------------------------------------------------------------
-- players
----------------------------------------------------------------------
local function onPlayerAdded(player: Player)
	task.spawn(function()
		registry.DataManager:Load(player)
		if player.Parent then
			Net.fireClient("ProfileUpdate", player, registry.DataManager:PublicProfile(player))
		end
	end)
	if mode ~= "GamePlace" then
		registry.GameManager:SendToLobby(player)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end

-- the client tells us when its UI is ready; resend state it may have missed
Net.on("ClientReady", function(player)
	Net.fireClient("ProfileUpdate", player, registry.DataManager:PublicProfile(player))
end)

print("[NightShift] server ready - v" .. GameConfig.Version)
