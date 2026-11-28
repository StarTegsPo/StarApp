--!strict
-- LobbyBuilder: the night-time parking lot in front of a (fake) store facade.
-- Players spawn here, walk to the SHIFT TERMINAL (or press PLAY) to open the
-- matchmaking UI, and see the global "Longest shift" leaderboard.

local Builder = require(script.Parent.Builder)
local Props = require(script.Parent.Props)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local MapLayout = require(Shared.Config.MapLayout)

local LobbyBuilder = {}

export type LobbyLayout = {
	root: Folder,
	spawns: { CFrame },
	terminal: BasePart,
	leaderboard: SurfaceGui,
	statsBoard: SurfaceGui,
	menuCamera: CFrame,
	menuFocus: Vector3,
}

local function boardGui(part: BasePart, title: string): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Brightness = 1.2
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(12, 12, 14)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0.14, 0)
	header.BackgroundColor3 = Color3.fromRGB(120, 22, 26)
	header.BorderSizePixel = 0
	header.Font = Enum.Font.SpecialElite
	header.TextScaled = true
	header.TextColor3 = Color3.fromRGB(240, 235, 230)
	header.Text = title
	header.Parent = bg
	local list = Instance.new("Frame")
	list.Name = "List"
	list.Position = UDim2.fromScale(0.05, 0.18)
	list.Size = UDim2.fromScale(0.9, 0.78)
	list.BackgroundTransparency = 1
	list.Parent = bg
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0.01, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	gui.Parent = part
	return gui
end

function LobbyBuilder.build(): LobbyLayout
	local existing = workspace:FindFirstChild("Lobby")
	if existing then
		existing:Destroy()
	end
	local root = Builder.folder("Lobby", workspace)
	local o = MapLayout.LobbyOrigin
	local function at(x: number, y: number, z: number): Vector3
		return o + Vector3.new(x, y, z)
	end
	local rng = Builder.random()

	-- ground
	Builder.part({ Name = "Asphalt", Size = Vector3.new(420, 1, 320), Position = at(0, -0.5, 0), Color = Color3.fromRGB(32, 32, 35), Material = Enum.Material.Asphalt, Parent = root, CastShadow = false })
	Builder.part({ Name = "Sidewalk", Size = Vector3.new(420, 1.4, 30), Position = at(0, -0.3, -135), Color = Color3.fromRGB(110, 110, 108), Material = Enum.Material.Concrete, Parent = root })
	Builder.part({ Name = "Grass", Size = Vector3.new(900, 1, 900), Position = at(0, -0.8, 0), Color = Color3.fromRGB(22, 30, 22), Material = Enum.Material.Grass, Parent = root, CastShadow = false })
	-- parking lines
	for row = -1, 1, 2 do
		for i = -8, 8 do
			Builder.decor({ Name = "Line", Size = Vector3.new(0.4, 0.05, 16), Position = at(i * 12, 0.02, row * 45), Color = Color3.fromRGB(200, 200, 190), Parent = root })
		end
	end
	-- parked cars (the night crew's)
	for _ = 1, 9 do
		local slot = rng:NextInteger(-8, 7)
		local row = if rng:NextNumber() < 0.5 then -1 else 1
		Props.car(root, CFrame.new(at(slot * 12 + 6, 0, row * 45)) * CFrame.Angles(0, if row > 0 then 0 else math.pi, 0), Builder.pick({ Color3.fromRGB(80, 20, 20), Color3.fromRGB(30, 40, 60), Color3.fromRGB(70, 70, 75), Color3.fromRGB(20, 20, 22), Color3.fromRGB(110, 100, 80) }))
	end

	-- store facade
	local facadeZ = -150
	Builder.part({ Name = "Facade", Size = Vector3.new(300, 40, 4), Position = at(0, 20, facadeZ - 2), Color = Color3.fromRGB(70, 66, 62), Material = Enum.Material.Brick, Parent = root })
	Builder.part({ Name = "Canopy", Size = Vector3.new(160, 1.5, 22), Position = at(0, 16, facadeZ + 9), Color = Color3.fromRGB(40, 40, 44), Material = Enum.Material.Metal, Parent = root })
	for x = -70, 70, 35 do
		Builder.part({ Name = "Column", Size = Vector3.new(1.5, 16, 1.5), Position = at(x, 8, facadeZ + 19), Color = Color3.fromRGB(50, 50, 55), Material = Enum.Material.Metal, Parent = root })
	end
	local glass = Builder.part({ Name = "StoreGlass", Size = Vector3.new(120, 13, 0.5), Position = at(0, 6.5, facadeZ + 0.3), Color = Color3.fromRGB(20, 40, 50), Material = Enum.Material.Glass, Transparency = 0.25, Reflectance = 0.3, Parent = root })
	-- dim interior glow behind the glass
	local glow = Builder.decor({ Name = "InteriorGlow", Size = Vector3.new(118, 12, 0.2), Position = at(0, 6.5, facadeZ - 0.4), Color = Color3.fromRGB(60, 90, 100), Material = Enum.Material.Neon, Transparency = 0.82, Parent = root })
	Builder.tag(glow, "FlickerNeon")
	local signBack = Builder.decor({ Name = "SignBack", Size = Vector3.new(90, 12, 1), Position = at(0, 29, facadeZ + 0.6), Color = Color3.fromRGB(15, 15, 17), Parent = root })
	local signText = Builder.decor({ Name = "NeonSign", Size = Vector3.new(86, 10, 0.2), Position = at(0, 29, facadeZ + 1.2), Color = Color3.new(0, 0, 0), Transparency = 1, Parent = root })
	Builder.surfaceText(signText, Enum.NormalId.Back, "NIGHT SHIFT", { color = Color3.fromRGB(255, 60, 60), font = Enum.Font.SpecialElite, strokeTransparency = 0.4, strokeColor = Color3.fromRGB(120, 0, 0), pixelsPerStud = 12 })
	Builder.pointLight(signBack, 60, 2.5, Color3.fromRGB(255, 50, 50), false)
	Builder.tag(signBack, "LobbySign")
	local sub = Builder.decor({ Name = "SubSign", Size = Vector3.new(40, 3, 0.2), Position = at(0, 21.5, facadeZ + 1.2), Color = Color3.new(0, 0, 0), Transparency = 1, Parent = root })
	Builder.surfaceText(sub, Enum.NormalId.Back, "SUPERMARKET · OPEN 24/7", { color = Color3.fromRGB(220, 220, 220), font = Enum.Font.GothamBold, pixelsPerStud = 14 })
	glass.CastShadow = false

	-- lamp posts
	for _, x in { -150, -75, 0, 75, 150 } do
		for _, z in { -90, 20, 110 } do
			if not (x == 0 and z == 20) then
				local post = Props.lampPost(root, at(x, 0, z), if rng:NextNumber() < 0.2 then Color3.fromRGB(255, 120, 80) else nil)
				if x == 150 and z == 20 then
					-- one dying lamp flickers (client EnvironmentController handles FlickerNeon)
					local lampHead = post:FindFirstChild("Head")
					if lampHead then
						Builder.tag(lampHead, "FlickerNeon")
					end
				end
			end
		end
	end
	-- trees + fence
	for i = -10, 10 do
		Props.tree(root, at(i * 20 + rng:NextNumber(-4, 4), 0, 160 + rng:NextNumber(-6, 6)))
	end
	for _, side in { -1, 1 } do
		for i = 0, 6 do
			Props.tree(root, at(side * 205, 0, -110 + i * 40))
		end
	end

	-- cart corral prop + bus stop
	for i = 0, 4 do
		Props.cart(root, CFrame.new(at(-120 + i * 4.2, 0, -100)), 900 + i).PrimaryPart.Anchored = true
	end
	local shelter = Builder.model("BusStop", root)
	Builder.part({ Name = "Roof", Size = Vector3.new(16, 0.6, 7), Position = at(140, 9, -128), Color = Color3.fromRGB(40, 40, 44), Material = Enum.Material.Metal, Parent = shelter })
	Builder.part({ Name = "Back", Size = Vector3.new(16, 8.5, 0.3), Position = at(140, 4.5, -131.3), Color = Color3.fromRGB(120, 150, 160), Material = Enum.Material.Glass, Transparency = 0.5, Parent = shelter })
	Builder.part({ Name = "Bench", Size = Vector3.new(12, 1, 2.5), Position = at(140, 2, -130), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood, Parent = shelter })

	-- story / atmosphere details ------------------------------------------
	local hiring = Builder.decor({ Name = "HiringBanner", Size = Vector3.new(26, 4, 0.2), Position = at(-55, 13, facadeZ + 0.7), Color = Color3.fromRGB(235, 232, 220), Parent = root })
	Builder.surfaceText(hiring, Enum.NormalId.Back, "NOW HIRING · NIGHT CREW · ASK INSIDE", { color = Color3.fromRGB(150, 20, 20), font = Enum.Font.GothamBlack, pixelsPerStud = 14 })
	local missing = Builder.decor({ Name = "MissingPoster", Size = Vector3.new(3, 4, 0.05), Position = at(38, 7, facadeZ + 0.6), Color = Color3.fromRGB(240, 238, 228), Parent = root })
	Builder.surfaceText(missing, Enum.NormalId.Back, "MISSING\nDALE R.\nnight stocker\nlast seen\nat work", { color = Color3.fromRGB(20, 20, 20), font = Enum.Font.SpecialElite, light = 1, pixelsPerStud = 30 })
	-- dumpsters + trash bags at the side of the building
	for i, x in { 128, 141 } do
		Builder.part({ Name = "Dumpster", Size = Vector3.new(11, 6, 6), Position = at(x, 3, -138), Color = if i == 1 then Color3.fromRGB(40, 80, 50) else Color3.fromRGB(40, 60, 90), Material = Enum.Material.CorrodedMetal, Parent = root })
		Builder.decor({ Name = "Lid", Size = Vector3.new(11.2, 0.4, 6.2), CFrame = CFrame.new(at(x, 6.2, -137)) * CFrame.Angles(math.rad(-18), 0, 0), Color = Color3.fromRGB(25, 25, 28), Parent = root })
	end
	for _ = 1, 6 do
		Builder.decor({ Name = "TrashBag", Shape = Enum.PartType.Ball, Size = Vector3.one * rng:NextNumber(2, 3), Position = at(rng:NextNumber(104, 122), 1, rng:NextNumber(-138, -130)), Color = Color3.fromRGB(15, 15, 17), Material = Enum.Material.Plastic, Parent = root })
	end
	-- a delivery truck with its back door open (the night delivery never got unloaded)
	local truck = Builder.model("DeliveryTruck", root)
	Builder.part({ Name = "Box", Size = Vector3.new(10, 11, 26), CFrame = CFrame.new(at(-165, 6.5, -95)) * CFrame.Angles(0, math.rad(8), 0), Color = Color3.fromRGB(210, 210, 205), Material = Enum.Material.Metal, Parent = truck })
	Builder.part({ Name = "Cab", Size = Vector3.new(9.5, 8, 8), CFrame = CFrame.new(at(-167.5, 5, -78.5)) * CFrame.Angles(0, math.rad(8), 0), Color = Color3.fromRGB(150, 30, 30), Parent = truck })
	local logo = Builder.decor({ Name = "Logo", Size = Vector3.new(0.1, 4, 14), CFrame = CFrame.new(at(-159.8, 8, -94)) * CFrame.Angles(0, math.rad(8), 0), Color = Color3.new(0, 0, 0), Transparency = 1, Parent = truck })
	Builder.surfaceText(logo, Enum.NormalId.Right, "NIGHT SHIFT MARKET · FRESH 24/7", { color = Color3.fromRGB(150, 25, 25), font = Enum.Font.GothamBlack })
	for i = 1, 3 do
		Builder.decor({ Name = "FallenBox", Size = Vector3.new(2.6, 2, 2.6), CFrame = CFrame.new(at(-163 + i * 2.5, 1, -112 - i * 1.5)) * CFrame.Angles(0, i, 0), Color = Color3.fromRGB(165, 125, 80), Material = Enum.Material.Cardboard, Parent = truck })
	end
	-- rain puddles reflect the neon
	for _ = 1, 8 do
		Builder.decor({ Name = "Puddle", Size = Vector3.new(rng:NextNumber(6, 14), 0.05, rng:NextNumber(4, 9)), CFrame = CFrame.new(at(rng:NextNumber(-150, 150), 0.03, rng:NextNumber(-110, 120))) * CFrame.Angles(0, rng:NextNumber(0, 3), 0), Color = Color3.fromRGB(20, 25, 30), Material = Enum.Material.Glass, Reflectance = 0.45, Transparency = 0.2, Parent = root })
	end
	-- low ground fog hugging the parking lot
	local fogEmitter = Builder.decor({ Name = "GroundFog", Size = Vector3.new(380, 1, 280), Position = at(0, 0.5, 0), Transparency = 1, Parent = root })
	local particles = Instance.new("ParticleEmitter")
	particles.Rate = 6
	particles.Lifetime = NumberRange.new(10, 16)
	particles.Speed = NumberRange.new(0.3, 0.8)
	particles.Size = NumberSequence.new(14, 22)
	particles.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.88), NumberSequenceKeypoint.new(1, 1) })
	particles.Color = ColorSequence.new(Color3.fromRGB(150, 160, 175))
	particles.LightInfluence = 0.6
	particles.Parent = fogEmitter
	Builder.tag(particles, "QualityParticles")

	-- SHIFT TERMINAL (matchmaking kiosk)
	local kiosk = Builder.model("ShiftTerminal", root)
	Builder.part({ Name = "Base", Size = Vector3.new(10, 1, 6), Position = at(0, 0.5, -70), Color = Color3.fromRGB(25, 25, 28), Material = Enum.Material.Metal, Parent = kiosk })
	local terminal = Builder.part({ Name = "Terminal", Size = Vector3.new(6, 8, 2.5), Position = at(0, 5, -70), Color = Color3.fromRGB(35, 35, 40), Material = Enum.Material.Metal, Parent = kiosk })
	local screen = Builder.decor({ Name = "Screen", Size = Vector3.new(5, 3.6, 0.1), Position = at(0, 6.4, -68.7), Color = Color3.fromRGB(80, 15, 15), Material = Enum.Material.Neon, Parent = kiosk })
	Builder.surfaceText(screen, Enum.NormalId.Back, "FIND A SHIFT", { color = Color3.fromRGB(255, 220, 220), font = Enum.Font.SpecialElite })
	Builder.pointLight(screen, 18, 1.6, Color3.fromRGB(255, 60, 60), false)
	local topSign = Builder.decor({ Name = "TopSign", Size = Vector3.new(10, 2, 0.4), Position = at(0, 11, -70), Color = Color3.fromRGB(140, 20, 24), Material = Enum.Material.Neon, Parent = kiosk })
	Builder.surfaceText(topSign, Enum.NormalId.Back, "SHIFT TERMINAL", { color = Color3.new(1, 1, 1) })
	Builder.surfaceText(topSign, Enum.NormalId.Front, "SHIFT TERMINAL", { color = Color3.new(1, 1, 1) })
	Builder.tag(terminal, "ShiftTerminal")

	-- leaderboards
	local lbPart = Builder.part({ Name = "LeaderboardBoard", Size = Vector3.new(18, 12, 0.6), CFrame = CFrame.lookAt(at(-45, 8, -80), at(-30, 8, 0)), Color = Color3.fromRGB(20, 20, 22), Parent = root })
	Builder.part({ Name = "LeaderboardStand", Size = Vector3.new(1, 8, 1), Position = at(-45, 1, -80.5), Color = Color3.fromRGB(30, 30, 33), Material = Enum.Material.Metal, Parent = root })
	local statsPart = Builder.part({ Name = "StatsBoard", Size = Vector3.new(18, 12, 0.6), CFrame = CFrame.lookAt(at(45, 8, -80), at(30, 8, 0)), Color = Color3.fromRGB(20, 20, 22), Parent = root })
	Builder.part({ Name = "StatsStand", Size = Vector3.new(1, 8, 1), Position = at(45, 1, -80.5), Color = Color3.fromRGB(30, 30, 33), Material = Enum.Material.Metal, Parent = root })
	local leaderboard = boardGui(lbPart, "LONGEST SHIFTS")
	local statsBoard = boardGui(statsPart, "HOW TO SURVIVE")

	-- spawns
	local spawns = {}
	for i = 1, 8 do
		local x = -28 + (i - 1) * 8
		table.insert(spawns, CFrame.lookAt(at(x, 3.5, 40), at(x, 3.5, -150)))
	end

	-- invisible boundaries
	for _, data in { { 0, 0, 160, 420, 4 }, { 0, 0, -160, 420, 4 }, { 210, 0, 0, 4, 320 }, { -210, 0, 0, 4, 320 } } do
		local wall = Builder.part({ Name = "Boundary", Size = Vector3.new(data[4], 60, data[5]), Position = at(data[1], 30, data[3]), Transparency = 1, Parent = root })
		wall.CastShadow = false
	end

	return {
		root = root,
		spawns = spawns,
		terminal = terminal,
		leaderboard = leaderboard,
		statsBoard = statsBoard,
		menuCamera = CFrame.lookAt(at(-38, 9, 30), at(0, 18, -150)),
		menuFocus = at(0, 18, -150),
	}
end

return LobbyBuilder
