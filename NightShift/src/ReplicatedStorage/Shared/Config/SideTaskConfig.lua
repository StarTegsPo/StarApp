--!strict
-- SideTaskConfig: OPTIONAL tasks that can appear during a shift.
-- They never block the shift: ignoring them only costs the bonus.
-- SideTaskService (server) places them on reachable points and checks them.

export type TaskType = {
	id: string,
	title: string, -- shown in the HUD (%s = zone name)
	hint: string,
	hold: number?, -- prompt hold seconds (repair / pickup)
	noise: number?, -- loudness made when it is completed
	radius: number?, -- inspect: how close a crew member must get
	dwell: number?, -- inspect: seconds to stay there
}

local SideTaskConfig = {}

SideTaskConfig.MaxPerDay = 2
SideTaskConfig.FirstDelay = { 25, 45 } -- seconds after the shift goes live
SideTaskConfig.Gap = { 40, 70 } -- between the first and the second task

SideTaskConfig.Types = {
	Inspect = { id = "Inspect", title = "CHECK THE %s", hint = "Someone reported a noise there. Walk in and look around.", radius = 14, dwell = 3 },
	Repair = { id = "Repair", title = "FIX THE FAULTY PANEL (%s)", hint = "Hold the prompt on the sparking panel. The repair is noisy.", hold = 3, noise = 0.34 },
	LostKeys = { id = "LostKeys", title = "FIND THE MANAGER'S KEYS (%s)", hint = "A ring of keys was dropped somewhere around there.", hold = 0.6, noise = 0.08 },
} :: { [string]: TaskType }

SideTaskConfig.Order = { "Inspect", "Repair", "LostKeys" }

-- zones tasks can send the crew to (never the checkout / exit area)
SideTaskConfig.Zones = { "SalesFloor", "ColdWing", "StaffWing", "Warehouse", "BackRooms" }

-- pure: picks task types + zones for a day (seeded), all different
function SideTaskConfig.plan(seed: number, count: number, availableZones: { string }): { { type: string, zone: string } }
	local rng = Random.new(seed)
	local types = table.clone(SideTaskConfig.Order)
	local zones = table.clone(availableZones)
	local out = {}
	for _ = 1, math.min(count, #types, #zones) do
		local t = table.remove(types, rng:NextInteger(1, #types)) :: string
		local z = table.remove(zones, rng:NextInteger(1, #zones)) :: string
		table.insert(out, { type = t, zone = z })
	end
	return out
end

return SideTaskConfig
