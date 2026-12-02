--!strict
-- DiagnosticsService: one place that checks whether the game is in a sane
-- state - before a shift starts and every few seconds during it.
--
--   critical  the shift must NOT start (or is stopped safely): broken world,
--             missing key objects, no product spots for the quota, profiles
--             not loaded, invalid configuration
--   warning   something is off but recoverable; safe repairs are attempted a
--             LIMITED number of times per shift (never an endless retry loop):
--               * creature stuck        -> MonsterAI:Unstick()
--               * a player has no cart  -> CartManager:ReturnOwnedCart()
--               * duplicate carts       -> extras removed (contents kept)
--   info      numbers for the developer overlay (F8, admins / Studio only)
--
-- Checks never disable themselves; every finding is a readable message.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local ClassConfig = require(Shared.Config.ClassConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local AudioAssetManifest = require(Shared.Config.AudioAssetManifest)
local Net = require(Shared.Util.Net)
local MatchState = require(script.Parent.MatchState)

local DiagnosticsService = {}
local S: any

export type Report = { ok: boolean, critical: { string }, warnings: { string }, info: { [string]: any }, repairs: { string } }

local MAX_REPAIRS_PER_SHIFT = 3
local repairsUsed: { [string]: number } = {}
local lastReport: Report? = nil

local function newReport(): Report
	return { ok = true, critical = {}, warnings = {}, info = {}, repairs = {} }
end

local function critical(r: Report, text: string)
	table.insert(r.critical, text)
	r.ok = false
end

local function warning(r: Report, text: string)
	table.insert(r.warnings, text)
end

local function tryRepair(r: Report, key: string, description: string, action: () -> boolean)
	local used = repairsUsed[key] or 0
	if used >= MAX_REPAIRS_PER_SHIFT then
		warning(r, description .. " - repair limit reached, needs attention")
		return
	end
	repairsUsed[key] = used + 1
	local ok, result = pcall(action)
	table.insert(r.repairs, string.format("%s: %s (attempt %d/%d)", description, if ok and result then "repaired" else "repair failed", used + 1, MAX_REPAIRS_PER_SHIFT))
end

----------------------------------------------------------------------
-- configuration (static, cheap)
----------------------------------------------------------------------
local function checkConfig(r: Report)
	for id, mode in GameConfig.Modes do
		if type(mode.days) ~= "table" or #mode.days == 0 then
			critical(r, "mode " .. id .. " has no days")
		else
			for i, day in mode.days do
				if type(day.quota) ~= "number" or day.quota <= 0 or type(day.time) ~= "number" then
					critical(r, string.format("mode %s day %d: invalid quota / time", id, i))
				end
			end
		end
	end
	for _, classId in ClassConfig.Order do
		if not ShopConfig.ById["class_" .. classId] then
			critical(r, "class " .. classId .. " is not sold in the shop")
		end
	end
	if GameConfig.CartCapacity <= 0 then
		critical(r, "CartCapacity must be > 0")
	end
	for _, issue in AudioAssetManifest.validate() do
		warning(r, "audio: " .. issue)
	end
end

----------------------------------------------------------------------
-- world / key objects
----------------------------------------------------------------------
local function checkWorld(r: Report)
	if S.Healthy == false then
		critical(r, "world generation failed - see the boot log (ServerHealthy = false)")
	end
	local layout = S.Layout
	if not layout then
		critical(r, "no store layout")
		return
	end
	local function need(cond: boolean, text: string)
		if not cond then
			critical(r, text)
		end
	end
	need(layout.breaker ~= nil, "main breaker missing (power task impossible)")
	need(#(layout.playerSpawns or {}) > 0, "no player spawn points")
	need(#(layout.monsterSpawns or {}) > 0, "no creature spawn points")
	need(#(layout.waypoints or {}) >= 30, "too few creature waypoints: " .. #(layout.waypoints or {}))
	need(#(layout.registers or {}) > 0, "no checkout registers")
	local productSpawns = workspace:FindFirstChild("ProductSpawns")
	need(productSpawns ~= nil, "ProductSpawns missing")
	r.info.waypoints = #(layout.waypoints or {})
	r.info.productSpots = layout.spawnCount
end

-- before a shift: can the biggest quota of the mode be placed at all?
local function checkCapacity(r: Report, modeId: string?)
	local mode = GameConfig.mode(modeId)
	local biggest = 0
	for _, day in mode.days do
		biggest = math.max(biggest, day.quota)
	end
	local spots = (S.Layout and S.Layout.spawnCount) or 0
	if spots < biggest * 2 then
		critical(r, string.format("only %d product spots for a quota of %d", spots, biggest))
	end
end

----------------------------------------------------------------------
-- live match
----------------------------------------------------------------------
local function checkMatch(r: Report, repair: boolean)
	local players = S.GameManager:GetMatchPlayers()
	r.info.matchPlayers = #players
	r.info.phase = MatchState.get("Phase")
	r.info.stage = MatchState.get("Stage")
	if not S.GameManager:IsMatchActive() then
		return
	end
	-- profiles
	for _, p in players do
		if not S.DataManager:IsReady(p) then
			warning(r, p.Name .. ": profile not loaded (rewards would not be saved)")
		end
	end
	-- products: every listed product still exists somewhere (shelf, cart, scanned)
	if MatchState.get("Phase") == "Day" then
		local problems = S.ProductManager:VerifyObtainable()
		for _, problem in problems do
			critical(r, "products: " .. problem)
		end
	end
	-- carts: one per active player, no duplicates
	local owners: { [number]: number } = {}
	local carts = workspace:FindFirstChild("Carts")
	if carts then
		for _, cart in carts:GetChildren() do
			local owner = cart:GetAttribute("Owner")
			if typeof(owner) == "number" then
				owners[owner] = (owners[owner] or 0) + 1
			end
		end
	end
	r.info.carts = if carts then #carts:GetChildren() else 0
	if MatchState.get("Phase") == "Day" and GameConfig.StarterCart then
		for _, p in players do
			local count = owners[p.UserId] or 0
			if p:GetAttribute("Alive") and not p:GetAttribute("Hidden") and (count == 0 or p:GetAttribute("Pushing") ~= true) then
				warning(r, p.Name .. " has no cart")
				if repair then
					tryRepair(r, "cart:" .. p.UserId, p.Name .. " has no cart", function()
						return S.CartManager:ReturnOwnedCart(p) ~= nil
					end)
				end
			elseif count > 1 then
				warning(r, string.format("%s owns %d carts", p.Name, count))
				if repair then
					tryRepair(r, "dupcart:" .. p.UserId, p.Name .. " has duplicate carts", function()
						return S.CartManager:RemoveDuplicateCarts(p) > 0
					end)
				end
			end
		end
	end
	-- creature
	if S.MonsterAI:IsActive() then
		local debug = S.MonsterAI:Debug()
		r.info.monsterState = debug.state
		r.info.monsterStuckFor = math.floor(debug.stuckFor or 0)
		r.info.monsterSectors = debug.sectorsVisited
		if (debug.stuckFor or 0) > 25 then
			warning(r, string.format("creature has not moved for %d s (%s)", math.floor(debug.stuckFor), debug.state))
			if repair then
				tryRepair(r, "monster", "creature stuck", function()
					return S.MonsterAI:Unstick()
				end)
			end
		end
	end
	-- match state consistency
	local alive = #S.GameManager:GetAlivePlayers()
	r.info.alive = alive
	if MatchState.get("Phase") == "Day" and #players > 0 and alive == 0 and not MatchState.get("Escape") then
		warning(r, "no living players in an active shift (the round should be ending)")
	end
end

----------------------------------------------------------------------
-- API
----------------------------------------------------------------------
-- Full check. `repair` = attempt the safe repairs (live checks only).
function DiagnosticsService:Run(repair: boolean?): Report
	local r = newReport()
	checkConfig(r)
	checkWorld(r)
	checkMatch(r, repair == true)
	r.info.netErrors = Net.Errors
	r.info.lastNetError = Net.LastError
	r.info.players = #Players:GetPlayers()
	r.info.version = GameConfig.Version
	lastReport = r
	return r
end

-- Gate used by GameManager before a shift: critical problems stop the start.
function DiagnosticsService:PreMatch(modeId: string?): Report
	local r = newReport()
	checkConfig(r)
	checkWorld(r)
	checkCapacity(r, modeId)
	if not r.ok then
		warn("[Diagnostics] shift NOT started:\n  - " .. table.concat(r.critical, "\n  - "))
	end
	return r
end

function DiagnosticsService:ResetShift()
	repairsUsed = {}
end

function DiagnosticsService:LastReport(): Report?
	return lastReport
end

local function canSeeDiagnostics(player: Player): boolean
	return RunService:IsStudio() or (S.AdminService ~= nil and S.AdminService:IsAdmin(player))
end

function DiagnosticsService:Init(services)
	S = services
end

function DiagnosticsService:Start()
	Net.handle("Diagnostics", function(player)
		if not canSeeDiagnostics(player) then
			return nil
		end
		return self:Run(false)
	end)
	-- live checks during a shift (every 10 s, with limited safe repairs)
	task.spawn(function()
		while true do
			task.wait(10)
			if S.GameManager:IsMatchActive() and MatchState.get("Phase") == "Day" then
				local ok, report = pcall(function()
					return self:Run(true)
				end)
				if not ok then
					warn("[Diagnostics] check failed: " .. tostring(report))
				elseif #(report :: Report).critical > 0 or #(report :: Report).repairs > 0 then
					warn("[Diagnostics] " .. table.concat((report :: Report).critical, "; ") .. " " .. table.concat((report :: Report).repairs, "; "))
				end
			end
		end
	end)
	-- configuration is checked once at boot so a broken config shows up early
	local boot = newReport()
	checkConfig(boot)
	for _, text in boot.critical do
		warn("[Diagnostics] CRITICAL config: " .. text)
	end
end

return DiagnosticsService
