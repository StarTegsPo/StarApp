--!strict
-- ItemConfig: shift tools bought with SHAPLIKI (ItemService on the server).
-- One definition per item; the shop, the HUD and the server all read it, so
-- a new item = a new entry here + its `use` handler in ItemService.
-- Icons are drawn by the UI (glyph + colour): no image asset ids.

export type Item = {
	id: string,
	name: string,
	description: string,
	category: string, -- "Tool"
	cost: number, -- shapliki
	maxOwned: number, -- stack limit in the profile
	perShift: number, -- uses per player per shift
	cooldown: number, -- seconds between uses
	glyph: string, -- short text drawn as the icon
	color: Color3,
	model: string, -- ItemService model builder
	-- tool specific values
	throwDistance: number?,
	fuse: number?,
	pulses: number?,
	pulseGap: number?,
	loudness: number?,
}

local ItemConfig = {}

ItemConfig.Items = {
	NoiseBomb = {
		id = "NoiseBomb",
		name = "NOISE BOMB",
		description = "A wind-up alarm in a tin can. Throw it: after a short fuse it rattles three times. The creature hears it like any other sound - far away it may only get curious, and it gets used to the same trick.",
		category = "Tool",
		cost = 40,
		maxOwned = 5,
		perShift = 2,
		cooldown = 20,
		glyph = "((•))",
		color = Color3.fromRGB(255, 190, 70),
		model = "NoiseBomb",
		throwDistance = 32,
		fuse = 1.5,
		pulses = 3,
		pulseGap = 1.4,
		loudness = 0.62,
	},
} :: { [string]: Item }

ItemConfig.Order = { "NoiseBomb" }

function ItemConfig.get(id: any): Item?
	if type(id) ~= "string" then
		return nil
	end
	return ItemConfig.Items[id]
end

-- pure purchase rule (ItemService enforces it on the server)
function ItemConfig.canBuy(item: Item?, balance: number, owned: number): (boolean, string?)
	if not item then
		return false, "Unknown item"
	end
	if owned >= item.maxOwned then
		return false, "You can't carry more"
	end
	if balance < item.cost then
		return false, "Not enough shapliki"
	end
	return true, nil
end

-- pure use rule
function ItemConfig.canUse(item: Item?, owned: number, usedThisShift: number, now: number, lastUse: number): (boolean, string?)
	if not item then
		return false, "Unknown item"
	end
	if owned <= 0 then
		return false, "You have none left"
	end
	if usedThisShift >= item.perShift then
		return false, "Limit for this shift reached"
	end
	if now - lastUse < item.cooldown then
		return false, "Not ready yet"
	end
	return true, nil
end

return ItemConfig
