--!strict
-- NoteManager: places story notes around the store each day.
-- Prefers notes nobody in the crew has read yet. Reading a note is silent
-- but takes a moment (hold prompt) - read it somewhere safe.

local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local NoteConfig = require(Shared.Config.NoteConfig)
local Net = require(Shared.Util.Net)
local Builder = require(script.Parent.Parent.World.Builder)

local NoteManager = {}
local S: any

local folder: Folder? = nil
local rng = Random.new()

local function spawnPoints(): { CFrame }
	local list = {}
	for _, cf in S.Layout.batterySpawns do
		table.insert(list, cf)
	end
	for _, cf in S.Layout.noteSpawns or {} do
		table.insert(list, cf)
	end
	return list
end

local function makeNote(note: NoteConfig.Note, cf: CFrame)
	local paper = Builder.part({
		Name = "Note_" .. note.id,
		Size = Vector3.new(1.1, 0.05, 1.4),
		CFrame = CFrame.new(cf.Position.X, 0.14, cf.Position.Z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0),
		Color = Color3.fromRGB(236, 230, 210),
		CanCollide = false,
		CastShadow = false,
		Parent = folder,
	})
	paper:SetAttribute("NoteId", note.id)
	local glow = Instance.new("PointLight")
	glow.Range = 5
	glow.Brightness = 0.35
	glow.Color = Color3.fromRGB(255, 240, 200)
	glow.Parent = paper
	CollectionService:AddTag(paper, "Note")
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Read"
	prompt.ObjectText = note.title
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = paper
	prompt.Triggered:Connect(function(player)
		if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
			return
		end
		local root = S.CharacterService:GetRoot(player)
		if not root or (root.Position - paper.Position).Magnitude > 11 then
			return
		end
		local isNew = S.DataManager:AddNote(player, note.id)
		Net.fireClient("ShowNote", player, note.id, isNew)
	end)
end

function NoteManager:SpawnForDay(players: { Player })
	self:Clear()
	-- notes nobody in the crew has found yet come first
	local unread, read = {}, {}
	for _, note in NoteConfig.List do
		local foundByAll = true
		for _, player in players do
			if not S.DataManager:HasNote(player, note.id) then
				foundByAll = false
			end
		end
		table.insert(if foundByAll then read else unread, note)
	end
	local points = spawnPoints()
	for _ = 1, NoteConfig.PerDay do
		local pool = if #unread > 0 then unread else read
		if #pool == 0 or #points == 0 then
			break
		end
		local note = table.remove(pool, rng:NextInteger(1, #pool)) :: NoteConfig.Note
		local cf = table.remove(points, rng:NextInteger(1, #points)) :: CFrame
		makeNote(note, cf * CFrame.new(rng:NextNumber(-3, 3), 0, rng:NextNumber(-3, 3)))
	end
end

function NoteManager:Clear()
	if folder then
		folder:ClearAllChildren()
	end
end

function NoteManager:Init(services)
	S = services
end

function NoteManager:Start()
	local f = Instance.new("Folder")
	f.Name = "Notes"
	f.Parent = workspace
	folder = f
end

return NoteManager
