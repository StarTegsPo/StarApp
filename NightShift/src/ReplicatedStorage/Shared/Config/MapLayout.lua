--!strict
-- MapLayout: world-space layout constants shared by the server builders and
-- the client (fog zones, ambience, minimap-ish zone names).
--
-- Coordinate system: X = east, Z = south, Y = up. The supermarket occupies
-- X[-500,500] Z[-500,500] (1000 x 1000 studs). The lobby is a separate
-- outdoor area far to the south.

export type Zone = {
	id: string,
	displayName: string,
	min: Vector2, -- (x, z)
	max: Vector2,
	fog: number, -- 0..1 fog density for the client atmosphere
	ambience: string, -- ambience profile name
	reverb: Enum.ReverbType,
}

local MapLayout = {}

MapLayout.StoreHalfSize = 500
MapLayout.WallHeight = 26
MapLayout.CeilingY = 26
MapLayout.LobbyOrigin = Vector3.new(0, 0, 1700)

MapLayout.Zones = {
	{ id = "FrontEnd", displayName = "CHECKOUTS", min = Vector2.new(-440, 330), max = Vector2.new(260, 500), fog = 0.05, ambience = "Hall", reverb = Enum.ReverbType.Hangar },
	{ id = "SalesFloor", displayName = "SALES FLOOR", min = Vector2.new(-440, -200), max = Vector2.new(260, 330), fog = 0.12, ambience = "Hall", reverb = Enum.ReverbType.Hangar },
	{ id = "ColdWing", displayName = "COLD STORAGE", min = Vector2.new(-500, -200), max = Vector2.new(-440, 400), fog = 0.35, ambience = "Cold", reverb = Enum.ReverbType.StoneCorridor },
	{ id = "Restrooms", displayName = "RESTROOMS", min = Vector2.new(-500, 400), max = Vector2.new(-440, 500), fog = 0.1, ambience = "Small", reverb = Enum.ReverbType.Bathroom },
	{ id = "StaffWing", displayName = "STAFF ONLY", min = Vector2.new(260, -200), max = Vector2.new(500, 500), fog = 0.18, ambience = "Corridor", reverb = Enum.ReverbType.Hallway },
	{ id = "Warehouse", displayName = "WAREHOUSE", min = Vector2.new(-500, -500), max = Vector2.new(200, -200), fog = 0.55, ambience = "Warehouse", reverb = Enum.ReverbType.Hangar },
	{ id = "BackRooms", displayName = "BACK ROOMS", min = Vector2.new(200, -500), max = Vector2.new(500, -200), fog = 0.3, ambience = "Corridor", reverb = Enum.ReverbType.StoneRoom },
} :: { Zone }

-- Checkout lanes: a cart standing here gets its products scanned (beep beep...)
MapLayout.CheckoutZone = { min = Vector2.new(-410, 350), max = Vector2.new(245, 396) }

function MapLayout.inCheckout(position: Vector3): boolean
	local z = MapLayout.CheckoutZone
	return position.X >= z.min.X and position.X <= z.max.X and position.Z >= z.min.Y and position.Z <= z.max.Y and position.Y < 20
end

-- Exit / evacuation zone by the entrance: the crew gathers here to end the shift
MapLayout.ExitZone = { min = Vector2.new(-75, 425), max = Vector2.new(75, 498) }

MapLayout.ExitCenter = Vector3.new((MapLayout.ExitZone.min.X + MapLayout.ExitZone.max.X) / 2, 3, (MapLayout.ExitZone.min.Y + MapLayout.ExitZone.max.Y) / 2)

function MapLayout.inExit(position: Vector3): boolean
	local z = MapLayout.ExitZone
	return position.X >= z.min.X and position.X <= z.max.X and position.Z >= z.min.Y and position.Z <= z.max.Y and position.Y < 20
end

function MapLayout.zoneAt(position: Vector3): Zone?
	if math.abs(position.X) > 520 or math.abs(position.Z) > 520 or position.Y > 60 then
		return nil
	end
	for _, zone in MapLayout.Zones do
		if position.X >= zone.min.X and position.X <= zone.max.X and position.Z >= zone.min.Y and position.Z <= zone.max.Y then
			return zone
		end
	end
	return nil
end

function MapLayout.isInStore(position: Vector3): boolean
	return math.abs(position.X) <= 505 and math.abs(position.Z) <= 505 and position.Y < 40
end

return MapLayout
