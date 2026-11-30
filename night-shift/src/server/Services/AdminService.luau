--!strict
-- AdminService: the admin panel (give / take Night Tokens).
-- Access: GameConfig.Admins (UserIds) or GameConfig.AdminUsernames, which are
-- resolved to UserIds when the server starts (a username that is renamed and
-- later taken by someone else does not inherit access). Everything is checked
-- here on the server; the client panel only sends requests.
-- Works on players that are online in this server (their profile is loaded).

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Util.Net)

local AdminService = {}
local S: any

local adminIds: { [number]: boolean } = {}
local unresolved: { [string]: boolean } = {} -- usernames whose lookup has not succeeded (yet)
for _, name in GameConfig.AdminUsernames do
	unresolved[string.lower(name)] = true
end

local function resolveUsernames()
	table.clear(adminIds)
	for _, id in GameConfig.Admins do
		adminIds[id] = true
	end
	for _, name in GameConfig.AdminUsernames do
		local ok, id = pcall(function()
			return Players:GetUserIdFromNameAsync(name)
		end)
		if ok and type(id) == "number" then
			adminIds[id] = true
			unresolved[string.lower(name)] = nil
		else
			warn("[AdminService] could not resolve admin username " .. name .. ": " .. tostring(id))
		end
	end
end

function AdminService:IsAdmin(player: Player): boolean
	if adminIds[player.UserId] then
		return true
	end
	-- verified UserIds ONLY: a name is never trusted (a username can be
	-- renamed and reused); an unresolved admin username is retried
	return false
end

local function onlinePlayers(): { any }
	local list = {}
	for _, p in Players:GetPlayers() do
		local profile = S.DataManager:Get(p)
		table.insert(list, { userId = p.UserId, name = p.Name, displayName = p.DisplayName, tokens = if profile then profile.tokens else nil })
	end
	table.sort(list, function(a, b)
		return a.name:lower() < b.name:lower()
	end)
	return list
end

-- pure-ish core, also used by tests
function AdminService:Action(admin: Player, action: any, userId: any, amount: any): { ok: boolean, message: string, players: { any }? }
	if not self:IsAdmin(admin) then
		return { ok = false, message = "You are not an admin." }
	end
	if action == "List" then
		return { ok = true, message = "", players = onlinePlayers() }
	end
	if action ~= "Give" and action ~= "Take" then
		return { ok = false, message = "Bad request" }
	end
	if type(userId) ~= "number" or type(amount) ~= "number" or amount ~= amount then
		return { ok = false, message = "Bad request" }
	end
	amount = math.floor(amount)
	if amount <= 0 or amount > GameConfig.AdminMaxAmount then
		return { ok = false, message = string.format("Amount must be 1 - %d", GameConfig.AdminMaxAmount) }
	end
	local target = Players:GetPlayerByUserId(userId)
	if not target then
		return { ok = false, message = "That player is not in this server." }
	end
	if not S.DataManager:IsReady(target) then
		return { ok = false, message = "That player's profile is not loaded." }
	end
	local done
	if action == "Give" then
		S.DataManager:AddTokens(target, amount)
		done = amount
	else
		done = S.DataManager:RemoveTokens(target, amount)
	end
	S.DataManager:Save(target, false)
	print(string.format("[AdminService] %s (%d) %s %d tokens %s %s (%d)", admin.Name, admin.UserId, if action == "Give" then "gave" else "took", done, if action == "Give" then "to" else "from", target.Name, target.UserId))
	if target ~= admin then
		Net.fireClient("Notify", target, string.format(if action == "Give" then "An admin gave you %d Night Tokens" else "An admin took %d Night Tokens", done), "info", 4)
	end
	return { ok = true, message = string.format(if action == "Give" then "Gave %d tokens to %s" else "Took %d tokens from %s", done, target.Name), players = onlinePlayers() }
end

-- re-resolve the admin list (tests / after changing GameConfig.Admins)
function AdminService:Reload()
	resolveUsernames()
end

function AdminService:Init(services)
	S = services
end

function AdminService:Start()
	task.spawn(function()
		-- the lookup is a web call: retry a few times for names that failed
		for attempt = 1, 4 do
			resolveUsernames()
			for _, p in Players:GetPlayers() do
				p:SetAttribute("IsAdmin", self:IsAdmin(p) or nil)
			end
			if next(unresolved) == nil then
				break
			end
			task.wait(15 * attempt)
		end
	end)
	Players.PlayerAdded:Connect(function(p)
		p:SetAttribute("IsAdmin", self:IsAdmin(p) or nil)
	end)
	for _, p in Players:GetPlayers() do
		p:SetAttribute("IsAdmin", self:IsAdmin(p) or nil)
	end
	Net.handle("AdminAction", function(player, action, userId, amount)
		return self:Action(player, action, userId, amount)
	end)
end

return AdminService
