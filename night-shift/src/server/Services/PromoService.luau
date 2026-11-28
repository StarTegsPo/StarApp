--!strict
-- PromoService: promo code redemption + admin management.
-- * Codes from Config/PromoCodes (server only) + live codes in a DataStore.
-- * Fully server-side: the client only sends the typed text; rewards, expiry,
--   per-player single use and global use limits are decided here.
-- * The code is marked as redeemed BEFORE the reward is granted and the
--   profile is saved right away, so rejoining can't duplicate rewards.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local TextChatService = game:GetService("TextChatService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local Net = require(Shared.Util.Net)
local PromoLogic = require(script.Parent.PromoLogic)
local BuiltInCodes = require(script.Parent.Parent.Config.PromoCodes)

local PromoService = {}
local S: any

local store: DataStore? = nil
local liveCodes: { [string]: any } = {}
local liveFetchedAt = -math.huge
local busy: { [Player]: boolean } = {}

local function builtIn(code: string): any
	for _, record in BuiltInCodes do
		if record.code == code then
			return record
		end
	end
	return nil
end

local function refreshLive(force: boolean?)
	if not store or (not force and os.clock() - liveFetchedAt < 60) then
		return
	end
	liveFetchedAt = os.clock()
	local ok, data = pcall(function()
		return (store :: DataStore):GetAsync("codes")
	end)
	if ok and type(data) == "table" then
		liveCodes = data
	end
end

local function usesOf(code: string): number
	if not store then
		return 0
	end
	local ok, value = pcall(function()
		return (store :: DataStore):GetAsync("uses_" .. code)
	end)
	return if ok then tonumber(value) or 0 else 0
end

function PromoService:IsAdmin(player: Player): boolean
	return player.UserId == game.CreatorId or table.find(GameConfig.Admins, player.UserId) ~= nil or (game:GetService("RunService"):IsStudio() and player.UserId <= 0)
end

-- Returns { ok: boolean, message: string }
function PromoService:Redeem(player: Player, input: any): { ok: boolean, message: string }
	local code = PromoLogic.normalize(input)
	if not code then
		return { ok = false, message = "Enter a valid code" }
	end
	if busy[player] then
		return { ok = false, message = "Please wait..." }
	end
	if not S.DataManager:Get(player) then
		return { ok = false, message = "Your profile is still loading" }
	end
	busy[player] = true
	local result = (function()
		refreshLive(false)
		local record = liveCodes[code] or builtIn(code)
		local uses = if record and record.maxUses then usesOf(code) else 0
		local ok, reason = PromoLogic.check(record, code, os.time(), (S.DataManager:Get(player) or {}).redeemed, GameConfig.EnableTestPromoCodes, uses)
		if not ok then
			return { ok = false, message = reason or "Invalid code" }
		end
		-- 1) consume the code first (atomic per player), 2) grant, 3) save now
		S.DataManager:MarkRedeemed(player, code)
		if record.maxUses and store then
			pcall(function()
				(store :: DataStore):IncrementAsync("uses_" .. code, 1)
			end)
		end
		local parts = {}
		local reward = record.reward
		if reward.tokens and reward.tokens > 0 then
			S.DataManager:AddTokens(player, reward.tokens)
			table.insert(parts, "+" .. reward.tokens .. " tokens")
		end
		if reward.xp and reward.xp > 0 then
			S.DataManager:AddXP(player, reward.xp)
			table.insert(parts, "+" .. reward.xp .. " XP")
		end
		if reward.item and ShopConfig.ById[reward.item] then
			if S.DataManager:GrantItem(player, reward.item) then
				table.insert(parts, ShopConfig.ById[reward.item].name)
			end
		end
		task.spawn(function()
			S.DataManager:Save(player, true)
		end)
		Net.fireClient("ProfileUpdate", player, S.DataManager:PublicProfile(player))
		local saved = if S.DataManager:IsSaving(player) then "" else " (not saved: data service unavailable)"
		return { ok = true, message = "Code redeemed: " .. table.concat(parts, ", ") .. saved }
	end)()
	busy[player] = nil
	return result
end

----------------------------------------------------------------------
-- admin commands: /promo create|disable|enable|list
----------------------------------------------------------------------
function PromoService:Admin(player: Player, text: string): string
	if not self:IsAdmin(player) then
		return "You are not allowed to manage promo codes."
	end
	local args = string.split(text, " ")
	local sub = string.lower(args[1] or "")
	table.remove(args, 1)
	if sub == "list" then
		refreshLive(true)
		local names = {}
		for code, record in liveCodes do
			table.insert(names, code .. (if record.enabled then "" else " (off)"))
		end
		for _, record in BuiltInCodes do
			table.insert(names, record.code .. (if record.test then " [TEST]" else "") .. " (built-in)")
		end
		return table.concat(names, ", ")
	end
	if not store then
		return "DataStores unavailable - only built-in codes work."
	end
	if sub == "create" then
		local record, err = PromoLogic.parseCreate(args, os.time())
		if not record then
			return "create failed: " .. tostring(err)
		end
		if record.reward.item and not ShopConfig.ById[record.reward.item] then
			return "unknown item " .. record.reward.item
		end
		local ok = pcall(function()
			(store :: DataStore):UpdateAsync("codes", function(old)
				local codes = if type(old) == "table" then old else {}
				codes[record.code] = record
				return codes
			end)
		end)
		refreshLive(true)
		return if ok then "created " .. record.code else "save failed"
	elseif sub == "disable" or sub == "enable" then
		local code = PromoLogic.normalize(args[1])
		if not code then
			return "usage: /promo " .. sub .. " CODE"
		end
		local found = false
		pcall(function()
			(store :: DataStore):UpdateAsync("codes", function(old)
				local codes = if type(old) == "table" then old else {}
				if codes[code] then
					codes[code].enabled = sub == "enable"
					found = true
				end
				return codes
			end)
		end)
		refreshLive(true)
		return if found then code .. " " .. sub .. "d" else "no live code " .. code .. " (built-in codes are edited in Config/PromoCodes)"
	end
	return "usage: /promo create CODE tokens=100 xp=50 item=beam_red days=7 uses=500 | disable CODE | enable CODE | list"
end

-- offline mode (tests / Studio without API access): built-in codes only
function PromoService:UseBuiltInOnly()
	store = nil
	liveCodes = {}
end

function PromoService:Init(services)
	S = services
	pcall(function()
		store = DataStoreService:GetDataStore(GameConfig.PromoStoreName)
	end)
end

function PromoService:Start()
	Net.handle("RedeemCode", function(player, input)
		return self:Redeem(player, input)
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
	end)
	-- admin chat command (TextChatService)
	local ok = pcall(function()
		local command = Instance.new("TextChatCommand")
		command.Name = "PromoCommand"
		command.PrimaryAlias = "/promo"
		command.Parent = TextChatService
		command.Triggered:Connect(function(source: TextSource, text: string)
			local player = Players:GetPlayerByUserId(source.UserId)
			if player then
				local rest = string.gsub(text, "^%S+%s*", "")
				Net.fireClient("Notify", player, self:Admin(player, rest), "info", 8)
			end
		end)
	end)
	if not ok then
		warn("[PromoService] admin chat command unavailable")
	end
end

return PromoService
