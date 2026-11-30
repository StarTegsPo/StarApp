--!strict
-- CollectionConfig: things a player collects across shifts. Built from the
-- game's real content (no placeholder entries): story notes, every product of
-- the store, every shift condition / incident survived. New chapters add a
-- category here (a builder function) and the screen shows it automatically.
-- Unlocking is done by the server only (DataManager:Unlock).

local NoteConfig = require(script.Parent.NoteConfig)
local ProductConfig = require(script.Parent.ProductConfig)
local ShiftConditions = require(script.Parent.ShiftConditions)

export type Entry = {
	id: string,
	name: string,
	description: string,
	category: string,
	glyph: string, -- drawn as the picture (text icon, no image asset)
	color: Color3,
	how: string, -- how to get it
}

local CollectionConfig = {}

CollectionConfig.Categories = { "Notes", "Products", "Conditions" }
CollectionConfig.CategoryNames = { Notes = "STORY NOTES", Products = "STOCK CATALOGUE", Conditions = "SURVIVED CONDITIONS" }

local entries: { Entry } = {}
for _, note in NoteConfig.List do
	table.insert(entries, { id = "note_" .. note.id, name = note.title, description = "by " .. note.author, category = "Notes", glyph = note.id, color = Color3.fromRGB(235, 225, 190), how = "Find this note during a shift." })
end
for _, product in ProductConfig.List do
	table.insert(entries, { id = "prod_" .. product.id, name = product.displayName, description = "Department: " .. tostring(product.department), category = "Products", glyph = product.icon or "?", color = product.color, how = "Scan it at the checkout." })
end
for _, c in ShiftConditions.List do
	table.insert(entries, { id = "cond_" .. c.id, name = c.name, description = c.short, category = "Conditions", glyph = string.sub(c.name, 1, 3), color = if c.kind == "voted" then Color3.fromRGB(230, 90, 70) else Color3.fromRGB(240, 180, 70), how = "Complete a shift with this condition." })
end
CollectionConfig.Entries = entries

function CollectionConfig.byCategory(category: string): { Entry }
	local out = {}
	for _, e in entries do
		if e.category == category then
			table.insert(out, e)
		end
	end
	return out
end

-- pure: unlocked count / total of a category
function CollectionConfig.progress(collections: { [string]: boolean }?, category: string): (number, number)
	local have, total = 0, 0
	for _, e in entries do
		if e.category == category then
			total += 1
			if collections and collections[e.id] then
				have += 1
			end
		end
	end
	return have, total
end

return CollectionConfig
