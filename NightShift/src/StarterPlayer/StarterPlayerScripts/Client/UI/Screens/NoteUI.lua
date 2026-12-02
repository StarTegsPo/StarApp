--!strict
-- NoteUI: reading a story note (paper card) and the ARCHIVE of found notes.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local NoteConfig = require(Shared.Config.NoteConfig)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local NoteUI = {}

local root: Frame
local paper: Frame
local titleLabel: TextLabel
local authorLabel: TextLabel
local bodyLabel: TextLabel
local stamp: TextLabel
local archive: Frame
local archiveList: ScrollingFrame
local token = 0

local PAPER = Color3.fromRGB(232, 226, 208)
local INK = Color3.fromRGB(35, 32, 30)

function NoteUI.build(parent: Frame)
	root = create("Frame", { Name = "NoteUI", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 7, Parent = parent })
	local backdrop = Components.backdrop(root, 0.45)
	local close = create("TextButton", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", Parent = backdrop })
	close.Activated:Connect(function()
		NoteUI.hide()
	end)
	create("TextButton", { Name = "ModalUnlock", Modal = true, BackgroundTransparency = 1, Text = "", Size = UDim2.fromOffset(1, 1), Parent = root })

	paper = create("Frame", { Size = UDim2.fromOffset(500, 560), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = -1.5, BackgroundColor3 = PAPER, BorderSizePixel = 0, Parent = root })
	Components.corner(2).Parent = paper
	create("UIStroke", { Color = Color3.fromRGB(150, 140, 120), Thickness = 1, Parent = paper })
	-- coffee ring + fold line for texture without image assets
	create("Frame", { Size = UDim2.new(1, 0, 0, 1), Position = UDim2.fromScale(0, 0.48), BackgroundColor3 = Color3.fromRGB(200, 192, 170), BorderSizePixel = 0, Parent = paper })
	local ring = create("Frame", { Size = UDim2.fromOffset(90, 90), Position = UDim2.new(1, -110, 1, -120), BackgroundTransparency = 1, Parent = paper })
	Components.corner(45).Parent = ring
	create("UIStroke", { Color = Color3.fromRGB(160, 120, 80), Thickness = 4, Transparency = 0.75, Parent = ring })
	titleLabel = Components.label({ Text = "", Font = F.Title, TextSize = 30, TextColor3 = INK, Size = UDim2.new(1, -60, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.fromOffset(30, 34), Parent = paper })
	authorLabel = Components.label({ Text = "", Font = F.Title, TextSize = 16, TextColor3 = Color3.fromRGB(110, 40, 40), Size = UDim2.new(1, -60, 0, 20), Position = UDim2.fromOffset(30, 120), Parent = paper })
	bodyLabel = Components.label({ Text = "", Font = F.Title, TextSize = 19, TextColor3 = INK, LineHeight = 1.2, Size = UDim2.new(1, -60, 1, -220), Position = UDim2.fromOffset(30, 156), TextYAlignment = Enum.TextYAlignment.Top, Parent = paper })
	stamp = Components.label({ Text = "NEW NOTE", Font = F.Heading, TextSize = 22, TextColor3 = C.Red, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(160, 40), Position = UDim2.new(1, -40, 0, 20), AnchorPoint = Vector2.new(1, 0), Rotation = 12, Parent = paper })
	create("UIStroke", { Color = C.Red, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = stamp })
	Components.label({ Text = "click anywhere to close", Font = F.Body, TextSize = 12, TextColor3 = Color3.fromRGB(120, 115, 105), TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.new(0, 0, 1, -28), Parent = paper })

	-- archive (main menu)
	archive = Components.panel({ Name = "Archive", Size = UDim2.fromOffset(560, 560), Position = UDim2.new(0.5, 120, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Visible = false, Parent = parent })
	Components.label({ Text = "ARCHIVE", Font = F.Title, TextSize = 34, Size = UDim2.new(1, -40, 0, 50), Position = UDim2.fromOffset(24, 16), Parent = archive })
	archiveList = create("ScrollingFrame", { Size = UDim2.new(1, -48, 1, -140), Position = UDim2.fromOffset(24, 74), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Red, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = archive })
	Components.list(8).Parent = archiveList
	Components.button({ text = "BACK", size = UDim2.fromOffset(160, 42), position = UDim2.new(1, -24, 1, -18), anchor = Vector2.new(1, 1), style = "ghost", parent = archive, onClick = function()
		Components.hide(archive)
	end })
end

function NoteUI.show(noteId: string, isNew: boolean?)
	local note = NoteConfig.ById[noteId]
	if not note then
		return
	end
	token += 1
	titleLabel.Text = note.title
	authorLabel.Text = "- " .. note.author
	bodyLabel.Text = note.text
	stamp.Visible = isNew == true
	root.Visible = true
	paper.Rotation = -6
	Components.tween(paper, UIConfig.Tween.Slow, { Rotation = -1.5 })
	Components.show(paper, 40)
	AudioPlayer.play("UIOpen", nil, 1.2, AudioPlayer.Groups.UI)
	-- in a match the note closes by itself so nobody is stuck reading
	local myToken = token
	task.delay(14, function()
		if token == myToken then
			NoteUI.hide()
		end
	end)
end

function NoteUI.hide()
	token += 1
	if root.Visible then
		Components.hide(paper)
		task.delay(0.15, function()
			root.Visible = false
		end)
	end
end

function NoteUI.isVisible(): boolean
	return root ~= nil and root.Visible
end

function NoteUI.showArchive(found: { [string]: boolean }?)
	for _, child in archiveList:GetChildren() do
		if child:IsA("TextButton") or child:IsA("Frame") then
			child:Destroy()
		end
	end
	local count = 0
	for i, note in NoteConfig.List do
		local has = found ~= nil and found[note.id] == true
		if has then
			count += 1
		end
		local b = Components.button({ text = if has then note.title else "? ? ?", size = UDim2.new(1, -8, 0, 40), layoutOrder = i, style = if has then "secondary" else "ghost", parent = archiveList, onClick = function()
			if has then
				NoteUI.show(note.id, false)
			end
		end })
		Components.setDisabled(b, not has)
	end
	Components.label({ Text = string.format("%d / %d notes found. Notes appear in staff rooms, back rooms and the warehouse.", count, #NoteConfig.List), Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -8, 0, 36), LayoutOrder = 0, Parent = archiveList })
	Components.show(archive)
end

function NoteUI.hideArchive()
	Components.hide(archive, true)
end

return NoteUI
