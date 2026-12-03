--!strict
-- Components: the NIGHT SHIFT UI kit. Everything on screen is built from
-- these helpers so the look (black / graphite / muted red / white) and the
-- animations (hover, press, fade/slide in) stay consistent.

local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local AudioPlayer = require(Shared.Util.AudioPlayer)

local C = UIConfig.Colors
local F = UIConfig.Fonts

local Components = {}
Components.Colors = C
Components.Fonts = F

-- Generic instance factory: create("Frame", {Size = ...}, {children})
function Components.create(className: string, props: { [string]: any }?, children: { Instance }?): any
	local instance = Instance.new(className)
	if props then
		for key, value in props do
			if key ~= "Parent" then
				(instance :: any)[key] = value
			end
		end
	end
	if children then
		for _, child in children do
			child.Parent = instance
		end
	end
	if props and props.Parent then
		instance.Parent = props.Parent
	end
	return instance
end
local create = Components.create

function Components.tween(instance: Instance, info: TweenInfo, goal: { [string]: any }): Tween
	local t = TweenService:Create(instance, info, goal)
	t:Play()
	return t
end

function Components.corner(radius: number?): UICorner
	return create("UICorner", { CornerRadius = UDim.new(0, radius or 6) })
end

function Components.stroke(color: Color3?, thickness: number?, transparency: number?): UIStroke
	return create("UIStroke", {
		Color = color or C.Stroke,
		Thickness = thickness or 1,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Components.padding(all: number, horizontal: number?): UIPadding
	return create("UIPadding", {
		PaddingTop = UDim.new(0, all),
		PaddingBottom = UDim.new(0, all),
		PaddingLeft = UDim.new(0, horizontal or all),
		PaddingRight = UDim.new(0, horizontal or all),
	})
end

function Components.list(padding: number, direction: Enum.FillDirection?, align: Enum.HorizontalAlignment?): UIListLayout
	return create("UIListLayout", {
		Padding = UDim.new(0, padding),
		FillDirection = direction or Enum.FillDirection.Vertical,
		HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

function Components.screen(name: string, displayOrder: number, parent: Instance): ScreenGui
	return create("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = displayOrder,
		Enabled = true,
		Parent = parent,
	})
end

function Components.label(props: { [string]: any }): TextLabel
	local defaults = {
		BackgroundTransparency = 1,
		Font = F.Body,
		TextColor3 = C.White,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		RichText = true,
	}
	for k, v in props do
		defaults[k] = v
	end
	return create("TextLabel", defaults)
end

function Components.title(text: string, size: number, props: { [string]: any }?): TextLabel
	local p = {
		Text = text,
		Font = F.Title,
		TextSize = size,
		TextColor3 = C.White,
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.new(0, 0, 0, 0),
		TextWrapped = false,
	}
	if props then
		for k, v in props do
			p[k] = v
		end
	end
	return Components.label(p)
end

function Components.panel(props: { [string]: any }): Frame
	local defaults = {
		BackgroundColor3 = C.Panel,
		BackgroundTransparency = 0.04,
		BorderSizePixel = 0,
	}
	for k, v in props do
		defaults[k] = v
	end
	local frame = create("Frame", defaults)
	Components.corner(8).Parent = frame
	Components.stroke(C.Stroke, 1, 0.2).Parent = frame
	-- thin red accent line on top
	create("Frame", {
		Name = "Accent",
		Size = UDim2.new(1, -16, 0, 2),
		Position = UDim2.fromOffset(8, 0),
		BackgroundColor3 = C.Red,
		BorderSizePixel = 0,
		Parent = frame,
	})
	return frame
end

----------------------------------------------------------------------
-- Button with hover / press feedback
----------------------------------------------------------------------
export type ButtonOptions = {
	text: string,
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	style: string?, -- "primary" | "secondary" | "ghost" | "danger"
	textSize: number?,
	layoutOrder: number?,
	parent: Instance?,
	onClick: (() -> ())?,
	icon: string?,
}

local STYLES = {
	primary = { bg = C.Red, bgHover = C.RedBright, text = C.White, stroke = C.RedBright },
	secondary = { bg = C.PanelLight, bgHover = Color3.fromRGB(48, 48, 54), text = C.White, stroke = C.Stroke },
	ghost = { bg = C.Background, bgHover = C.PanelLight, text = C.White, stroke = C.Stroke },
	danger = { bg = C.RedDark, bgHover = C.Red, text = C.White, stroke = C.Red },
}

function Components.button(opts: ButtonOptions): TextButton
	local style = STYLES[opts.style or "secondary"] or STYLES.secondary
	local button = create("TextButton", {
		Name = opts.text,
		Size = opts.size or UDim2.fromOffset(220, 46),
		Position = opts.position or UDim2.new(),
		AnchorPoint = opts.anchor or Vector2.zero,
		BackgroundColor3 = style.bg,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = opts.layoutOrder or 0,
		BorderSizePixel = 0,
		Parent = opts.parent,
	})
	Components.corner(6).Parent = button
	local stroke = Components.stroke(style.stroke, 1, 0.3)
	stroke.Parent = button
	local scale = create("UIScale", { Scale = 1, Parent = button })
	local label = Components.label({
		Name = "Label",
		Size = UDim2.fromScale(1, 1),
		Text = (if opts.icon then opts.icon .. "  " else "") .. opts.text,
		Font = F.Bold,
		TextSize = opts.textSize or 17,
		TextColor3 = style.text,
		TextXAlignment = Enum.TextXAlignment.Center,
		Parent = button,
	})
	-- left glow bar that slides in on hover
	local bar = create("Frame", {
		Name = "HoverBar",
		Size = UDim2.new(0, 3, 0, 0),
		Position = UDim2.new(0, 0, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundColor3 = C.White,
		BorderSizePixel = 0,
		Parent = button,
	})
	local disabled = false
	button.MouseEnter:Connect(function()
		if disabled then
			return
		end
		Components.tween(button, UIConfig.Tween.Fast, { BackgroundColor3 = style.bgHover })
		Components.tween(stroke, UIConfig.Tween.Fast, { Transparency = 0 })
		Components.tween(bar, UIConfig.Tween.Normal, { Size = UDim2.new(0, 3, 0.6, 0) })
		Components.tween(scale, UIConfig.Tween.Fast, { Scale = 1.03 })
		AudioPlayer.play("UIHover", nil, nil, AudioPlayer.Groups.UI)
	end)
	button.MouseLeave:Connect(function()
		Components.tween(button, UIConfig.Tween.Fast, { BackgroundColor3 = style.bg })
		Components.tween(stroke, UIConfig.Tween.Fast, { Transparency = 0.3 })
		Components.tween(bar, UIConfig.Tween.Normal, { Size = UDim2.new(0, 3, 0, 0) })
		Components.tween(scale, UIConfig.Tween.Fast, { Scale = 1 })
	end)
	button.MouseButton1Down:Connect(function()
		if not disabled then
			Components.tween(scale, UIConfig.Tween.Fast, { Scale = 0.96 })
		end
	end)
	button.MouseButton1Up:Connect(function()
		Components.tween(scale, UIConfig.Tween.Fast, { Scale = 1 })
	end)
	button.Activated:Connect(function()
		if disabled then
			AudioPlayer.play("UIError", nil, nil, AudioPlayer.Groups.UI)
			return
		end
		AudioPlayer.play("UIClick", nil, nil, AudioPlayer.Groups.UI)
		if opts.onClick then
			task.spawn(opts.onClick)
		end
	end)
	button:SetAttribute("Disabled", false)
	button:GetAttributeChangedSignal("Disabled"):Connect(function()
		disabled = button:GetAttribute("Disabled") == true
		label.TextTransparency = if disabled then 0.55 else 0
		button.BackgroundTransparency = if disabled then 0.45 else 0
	end)
	return button
end

function Components.setButtonText(button: TextButton, text: string)
	local label = button:FindFirstChild("Label") :: TextLabel?
	if label then
		label.Text = text
	end
end

function Components.setDisabled(button: GuiObject, disabled: boolean)
	button:SetAttribute("Disabled", disabled)
end

----------------------------------------------------------------------
-- Slider (0..1 internally, mapped to [min,max])
----------------------------------------------------------------------
function Components.slider(parent: Instance, text: string, min: number, max: number, value: number, step: number, format: (number) -> string, onChange: (number) -> (), layoutOrder: number?): Frame
	local row = create("Frame", { Name = text, Size = UDim2.new(1, 0, 0, 48), BackgroundTransparency = 1, LayoutOrder = layoutOrder or 0, Parent = parent })
	Components.label({ Text = text, Size = UDim2.new(0.45, 0, 1, 0), Font = F.Body, TextSize = 16, TextColor3 = C.White, Parent = row })
	local valueLabel = Components.label({ Text = format(value), Size = UDim2.new(0.13, 0, 1, 0), Position = UDim2.fromScale(0.87, 0), TextXAlignment = Enum.TextXAlignment.Right, Font = F.Mono, TextSize = 15, TextColor3 = C.TextDim, Parent = row })
	local track = create("Frame", { Name = "Track", Size = UDim2.new(0.38, 0, 0, 6), Position = UDim2.new(0.47, 0, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Parent = row })
	Components.corner(3).Parent = track
	local fill = create("Frame", { Name = "Fill", Size = UDim2.fromScale((value - min) / (max - min), 1), BackgroundColor3 = C.Red, BorderSizePixel = 0, Parent = track })
	Components.corner(3).Parent = fill
	local knob = create("Frame", { Name = "Knob", Size = UDim2.fromOffset(16, 16), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale((value - min) / (max - min), 0.5), BackgroundColor3 = C.White, BorderSizePixel = 0, Parent = track })
	Components.corner(8).Parent = knob
	local hit = create("TextButton", { Size = UDim2.new(1, 20, 0, 32), Position = UDim2.new(0, -10, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundTransparency = 1, Text = "", Parent = track })
	local dragging = false
	local function setFromX(x: number)
		local alpha = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
		local raw = min + (max - min) * alpha
		local snapped = math.clamp(math.floor(raw / step + 0.5) * step, min, max)
		local a = (snapped - min) / (max - min)
		fill.Size = UDim2.fromScale(a, 1)
		knob.Position = UDim2.fromScale(a, 0.5)
		valueLabel.Text = format(snapped)
		onChange(snapped)
	end
	hit.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			setFromX(input.Position.X)
			Components.tween(knob, UIConfig.Tween.Fast, { Size = UDim2.fromOffset(20, 20) })
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			setFromX(input.Position.X)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
			dragging = false
			Components.tween(knob, UIConfig.Tween.Fast, { Size = UDim2.fromOffset(16, 16) })
		end
	end)
	return row
end

----------------------------------------------------------------------
-- Toggle switch
----------------------------------------------------------------------
function Components.toggle(parent: Instance, text: string, value: boolean, onChange: (boolean) -> (), layoutOrder: number?): Frame
	local row = create("Frame", { Name = text, Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, LayoutOrder = layoutOrder or 0, Parent = parent })
	Components.label({ Text = text, Size = UDim2.new(0.7, 0, 1, 0), Font = F.Body, TextSize = 16, Parent = row })
	local switch = create("TextButton", { Size = UDim2.fromOffset(52, 26), Position = UDim2.new(1, 0, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = if value then C.Red else C.PanelLight, Text = "", AutoButtonColor = false, Parent = row })
	Components.corner(13).Parent = switch
	local dot = create("Frame", { Size = UDim2.fromOffset(20, 20), Position = if value then UDim2.new(1, -23, 0.5, 0) else UDim2.new(0, 3, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), BackgroundColor3 = C.White, BorderSizePixel = 0, Parent = switch })
	Components.corner(10).Parent = dot
	local state = value
	switch.Activated:Connect(function()
		state = not state
		AudioPlayer.play("UIClick", nil, 0.7, AudioPlayer.Groups.UI)
		Components.tween(switch, UIConfig.Tween.Fast, { BackgroundColor3 = if state then C.Red else C.PanelLight })
		Components.tween(dot, UIConfig.Tween.Normal, { Position = if state then UDim2.new(1, -23, 0.5, 0) else UDim2.new(0, 3, 0.5, 0) })
		onChange(state)
	end)
	return row
end

----------------------------------------------------------------------
-- Option selector  <  value  >
----------------------------------------------------------------------
function Components.selector(parent: Instance, text: string, options: { string }, value: string, onChange: (string) -> (), layoutOrder: number?): Frame
	local row = create("Frame", { Name = text, Size = UDim2.new(1, 0, 0, 44), BackgroundTransparency = 1, LayoutOrder = layoutOrder or 0, Parent = parent })
	Components.label({ Text = text, Size = UDim2.new(0.45, 0, 1, 0), Font = F.Body, TextSize = 16, Parent = row })
	local index = table.find(options, value) or 1
	local holder = create("Frame", { Size = UDim2.new(0.5, 0, 0, 32), Position = UDim2.new(1, 0, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = C.Background, BorderSizePixel = 0, Parent = row })
	Components.corner(6).Parent = holder
	Components.stroke(C.Stroke, 1, 0.3).Parent = holder
	local valueLabel = Components.label({ Text = options[index], Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Font = F.Bold, TextSize = 15, Parent = holder })
	local function arrow(dir: number)
		local b = create("TextButton", { Size = UDim2.fromOffset(32, 32), Position = if dir < 0 then UDim2.fromScale(0, 0) else UDim2.new(1, -32, 0, 0), BackgroundTransparency = 1, Text = if dir < 0 then "‹" else "›", Font = F.Bold, TextSize = 24, TextColor3 = C.TextDim, Parent = holder })
		b.MouseEnter:Connect(function()
			b.TextColor3 = C.RedBright
		end)
		b.MouseLeave:Connect(function()
			b.TextColor3 = C.TextDim
		end)
		b.Activated:Connect(function()
			index = ((index - 1 + dir) % #options) + 1
			valueLabel.Text = options[index]
			AudioPlayer.play("UIClick", nil, 0.6, AudioPlayer.Groups.UI)
			valueLabel.TextTransparency = 1
			Components.tween(valueLabel, UIConfig.Tween.Normal, { TextTransparency = 0 })
			onChange(options[index])
		end)
	end
	arrow(-1)
	arrow(1)
	return row
end

----------------------------------------------------------------------
-- Show / hide with fade + slide
----------------------------------------------------------------------
local function fadeDescendants(root: Instance, visible: boolean, info: TweenInfo)
	for _, d in root:GetDescendants() do
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			local base = d:GetAttribute("BaseTextTransparency")
			if base == nil then
				base = d.TextTransparency
				d:SetAttribute("BaseTextTransparency", base)
			end
			if not visible then
				Components.tween(d, info, { TextTransparency = 1 })
			else
				d.TextTransparency = 1
				Components.tween(d, info, { TextTransparency = base })
			end
		end
	end
end

-- Animates a window open: fade the backdrop, slide the panel up.
function Components.show(frame: GuiObject, offsetY: number?)
	if frame.Visible and frame:GetAttribute("Showing") then
		return
	end
	frame:SetAttribute("Showing", true)
	local target = frame:GetAttribute("HomePosition") :: UDim2?
	if not target then
		target = frame.Position
		frame:SetAttribute("HomePosition", target)
	end
	local home = target :: UDim2
	frame.Position = home + UDim2.fromOffset(0, offsetY or 24)
	frame.Visible = true
	local scale = frame:FindFirstChild("ShowScale") :: UIScale?
	if not scale then
		scale = create("UIScale", { Name = "ShowScale", Parent = frame })
	end
	local fit = Components.fitScale(frame)
	;(scale :: UIScale).Scale = 0.97 * fit
	Components.tween(scale :: UIScale, UIConfig.Tween.Normal, { Scale = fit })
	Components.tween(frame, UIConfig.Tween.Normal, { Position = home })
	fadeDescendants(frame, true, UIConfig.Tween.Normal)
	AudioPlayer.play("UIOpen", nil, nil, AudioPlayer.Groups.UI)
end

function Components.hide(frame: GuiObject, instant: boolean?)
	if not frame.Visible then
		return
	end
	frame:SetAttribute("Showing", false)
	if instant then
		frame.Visible = false
		return
	end
	local home = (frame:GetAttribute("HomePosition") :: UDim2?) or frame.Position
	Components.tween(frame, UIConfig.Tween.Fast, { Position = home + UDim2.fromOffset(0, 16) })
	fadeDescendants(frame, false, UIConfig.Tween.Fast)
	task.delay(0.14, function()
		if not frame:GetAttribute("Showing") then
			frame.Visible = false
			frame.Position = home
		end
	end)
end

-- Fullscreen dim backdrop
function Components.backdrop(parent: Instance, transparency: number?): Frame
	return create("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = C.Black,
		BackgroundTransparency = transparency or 0.35,
		BorderSizePixel = 0,
		Parent = parent,
	})
end

-- Vignette made of 4 gradient edges (no image assets needed)
function Components.vignette(parent: Instance, color: Color3, name: string?): Frame
	local holder = create("Frame", { Name = name or "Vignette", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = parent })
	local edges = {
		{ UDim2.new(1, 0, 0.35, 0), UDim2.fromScale(0, 0), 90 },
		{ UDim2.new(1, 0, 0.35, 0), UDim2.fromScale(0, 0.65), 270 },
		{ UDim2.new(0.3, 0, 1, 0), UDim2.fromScale(0, 0), 0 },
		{ UDim2.new(0.3, 0, 1, 0), UDim2.fromScale(0.7, 0), 180 },
	}
	for _, e in edges do
		local f = create("Frame", { Size = e[1], Position = e[2], BackgroundColor3 = color, BorderSizePixel = 0, Parent = holder })
		create("UIGradient", {
			Rotation = e[3],
			Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }),
			Parent = f,
		})
	end
	return holder
end

-- Scale for a viewport: the whole UI is designed for 1366x768, so the scale
-- is the smaller of the two ratios -> every window always fits on screen
-- (phones, tablets, ultrawide). The player's UI-scale setting can shrink the
-- UI or grow it, but never beyond what fits. Pure: unit-tested.
-- Phones (touch, short side < 600): the 1366x768 layout would be shrunk to
-- ~0.5 and become unreadable, so phones use a 560 px tall design instead;
-- windows taller than that fit themselves (Components.fitScale).
function Components.scaleFor(viewportX: number, viewportY: number, userScale: number?, touch: boolean?): number
	local ref = UIConfig.ReferenceResolution
	local short = math.min(viewportX, viewportY)
	if touch and short < 600 then
		local phone = math.clamp(math.min(viewportY / UIConfig.PhoneDesignHeight, viewportX / UIConfig.PhoneDesignWidth), 0.5, 1)
		return math.clamp(phone * (userScale or 1), 0.45, 1.1)
	end
	local fit = math.min(viewportX / ref.X, viewportY / ref.Y)
	local minScale = if touch then UIConfig.MinScale else math.max(UIConfig.MinScale, (UIConfig :: any).KeyboardMinScale or UIConfig.MinScale)
	local base = math.clamp(fit, minScale, UIConfig.MaxScale)
	return math.max(0.3, math.min(base * (userScale or 1), fit))
end

-- extra shrink for one window so it fits the root's design area
function Components.fitScale(frame: GuiObject): number
	local root = frame:FindFirstAncestor("Root")
	local design = root and root:GetAttribute("DesignSize")
	if typeof(design) ~= "Vector2" then
		return 1
	end
	local size = frame.Size
	local w = size.X.Offset + size.X.Scale * design.X
	local h = size.Y.Offset + size.Y.Scale * design.Y
	if w <= 0 or h <= 0 then
		return 1
	end
	return math.clamp(math.min((design.X - 16) / w, (design.Y - 16) / h, 1), 0.4, 1)
end

-- Responsive root for a ScreenGui (PC / laptop / tablet / phone).
-- Returns a full-screen "Root" frame: its UIScale shrinks/grows the UI while
-- the frame is resized by 1/scale so it always covers exactly the screen.
-- The ScreenGui respects device safe areas (notches, rounded corners).
function Components.responsiveRoot(gui: ScreenGui, extraScale: () -> number): Frame
	pcall(function()
		(gui :: any).ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	end)
	local root = create("Frame", { Name = "Root", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Parent = gui })
	local scale = create("UIScale", { Name = "ResponsiveScale", Parent = root })
	local function update()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local viewport = gui.AbsoluteSize
		if viewport.X < 10 or viewport.Y < 10 then
			viewport = camera.ViewportSize
		end
		local UserInputService = game:GetService("UserInputService")
		local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
		local s = Components.scaleFor(viewport.X, viewport.Y, extraScale(), touch)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
		root:SetAttribute("DesignSize", Vector2.new(viewport.X / s, viewport.Y / s))
		-- re-fit open windows (rotation, resize)
		for _, d in root:GetDescendants() do
			if d:IsA("UIScale") and d.Name == "ShowScale" and d.Parent and d.Parent:IsA("GuiObject") then
				d.Scale = Components.fitScale(d.Parent :: GuiObject)
			end
		end
	end
	update()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(update)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	gui:SetAttribute("RefreshScale", false)
	gui:GetAttributeChangedSignal("RefreshScale"):Connect(update)
	return root
end

return Components
