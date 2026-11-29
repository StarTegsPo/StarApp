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
local RunService = game:GetService("RunService")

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

-- Atomically reserve one use of a limited code. Returns true when a use was
-- reserved (count < maxUses at the moment of the write). DataStore errors
-- => false (we never grant a limited code we could not count).
local function reserveUse(code: string, maxUses: number): boolean
	if not store then
		return false
	end
	local reserved = false
	local ok = pcall(function()
		(store :: DataStore):UpdateAsync("uses_" .. code, function(old)
			local uses = tonumber(old) or 0
			if uses >= maxUses then
				reserved = false
				return nil -- abort the write: limit reached
			end
			reserved = true
			return uses + 1
		end)
	end)
	return ok and reserved
end

local function releaseUse(code: string)
	if store then
		pcall(function()
			(store :: DataStore):UpdateAsync("uses_" .. code, function(old)
				return math.max(0, (tonumber(old) or 1) - 1)
			end)
		end)
	end
end

local function testCodesEnabled(): boolean
	-- test codes only in test mode: the flag OR Studio play-testing
	return GameConfig.EnableTestPromoCodes == true or RunService:IsStudio()
end

function PromoService:IsAdmin(player: Player): boolean
	if table.find(GameConfig.Admins, player.UserId) ~= nil then
		return true
	end
	if game.CreatorType == Enum.CreatorType.Group then
		local ok, rank = pcall(function()
			return player:GetRankInGroup(game.CreatorId)
		end)
		return ok and rank >= 254 -- group owner / top admins
	end
	return player.UserId == game.CreatorId or (RunService:IsStudio() and player.UserId <= 0)
end

-- step 1: validation only (no side effects)
function PromoService:Validate(player: Player, code: string): (any?, string?)
	if not S.DataManager:IsReady(player) then
		return nil, "Your profile is still loading"
	end
	local profile = S.DataManager:Get(player)
	refreshLive(false)
	local record = liveCodes[code] or builtIn(code)
	local ok, reason = PromoLogic.check(record, code, os.time(), profile and profile.redeemed, testCodesEnabled(), 0)
	if not ok then
		return nil, reason
	end
	if record.reward.item and not ShopConfig.ById[record.reward.item] then
		return nil, "This code's reward is no longer available"
	end
	return record, nil
end

-- step 2: grant (the code is already marked as redeemed)
local function grant(player: Player, reward: any): { string }
	local parts = {}
	if type(reward.tokens) == "number" and reward.tokens > 0 then
		S.DataManager:AddTokens(player, reward.tokens)
		table.insert(parts, "+" .. reward.tokens .. " tokens")
	end
	if type(reward.xp) == "number" and reward.xp > 0 then
		S.DataManager:AddXP(player, reward.xp)
		table.insert(parts, "+" .. reward.xp .. " XP")
	end
	if type(reward.item) == "string" and S.DataManager:GrantItem(player, reward.item) then
		table.insert(parts, ShopConfig.ById[reward.item].name)
	end
	return parts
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
	busy[player] = true
	-- the busy flag is ALWAYS released, even if something below throws
	local ok, result = pcall(function()
		local record, reason = self:Validate(player, code)
		if not record then
			return { ok = false, message = reason or "Invalid code" }
		end
		-- global use limit: reserve atomically BEFORE granting
		if record.maxUses and not reserveUse(code, record.maxUses) then
			return { ok = false, message = "This code has reached its limit" }
		end
		if not player.Parent or not S.DataManager:IsReady(player) then
			if record.maxUses then
				releaseUse(code) -- player left during the reservation: give the use back
			end
			return { ok = false, message = "Profile unavailable" }
		end
		-- consume for this player first: a second request can never pass Validate
		S.DataManager:MarkRedeemed(player, code)
		local parts = grant(player, record.reward)
		Net.fireClient("ProfileUpdate", player, S.DataManager:PublicProfile(player))
		-- report honestly: success of the SAVE is only claimed once confirmed
		local message = "Code redeemed: " .. table.concat(parts, ", ")
		if S.DataManager:IsPersistent(player) then
			if S.DataManager:Save(player, true) then
				message ..= " (saved)"
			else
				message ..= " (saving delayed - will retry automatically)"
			end
		else
			message ..= " (this session is not being saved)"
		end
		return { ok = true, message = message }
	end)
	busy[player] = nil
	if not ok then
		warn("[PromoService] redeem failed for " .. player.Name .. ": " .. tostring(result))
		return { ok = false, message = "Something went wrong. Please try again." }
	end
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
