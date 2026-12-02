--!strict
-- LocaleController: shows the game in English or Russian.
-- The game is written in English; every TextLabel / TextButton (and TextBox
-- placeholder) in the player's UI and on world signs (SurfaceGui /
-- BillboardGui) is translated on the fly with Shared/Util/Locale. The
-- original English is remembered per label, so switching the language back
-- restores it and labels that change their text are translated again.
-- Language: Settings > Language (Auto / English / Русский); Auto follows the
-- Roblox account language.

local Players = game:GetService("Players")
local LocalizationService = game:GetService("LocalizationService")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Locale = require(Shared.Util.Locale)
local ClientState = require(script.Parent.Parent.ClientState)

local LocaleController = {}
local S: any

local language = "en"
local originals: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local applied: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local placeholders: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local fitted: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local hooked: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local missing: { [string]: boolean } = {}

local function robloxLocale(): string
	local ok, id = pcall(function()
		return LocalizationService.RobloxLocaleId
	end)
	return if ok and type(id) == "string" then id else "en-us"
end

function LocaleController:GetLanguage(): string
	return language
end

function LocaleController:Translate(text: string): string
	return Locale.translate(text, language)
end

-- Russian runs ~25% longer: a label that no longer fits scales its text down
-- (never up) instead of spilling out of its frame
local function fit(label: TextLabel | TextButton)
	if fitted[label] or label.TextScaled then
		return
	end
	task.defer(function()
		if label.Parent and not label.TextFits and not label.TextScaled then
			fitted[label] = true
			local limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = label.TextSize
			limit.MinTextSize = math.max(8, math.floor(label.TextSize * 0.55))
			limit.Parent = label
			label.TextScaled = true
		end
	end)
end

local function apply(object: Instance)
	local original = originals[object]
	if not original then
		return
	end
	local text = Locale.translate(original, language)
	if language == "ru" and text == original and RunService:IsStudio() and not missing[original] and string.find(original, "%a%a") then
		missing[original] = true -- Studio: collect untranslated strings (LocaleController:Missing())
	end
	local label = object :: TextLabel
	applied[object] = text
	if label.Text ~= text then
		label.Text = text
	end
	if language == "ru" and text ~= original then
		fit(label)
	end
end

local function applyPlaceholder(box: TextBox)
	local original = placeholders[box]
	if original then
		box.PlaceholderText = Locale.translate(original, language)
	end
end

local function hook(object: Instance)
	if object:IsA("TextBox") then
		if placeholders[object] == nil and type(object.PlaceholderText) == "string" then
			placeholders[object] = object.PlaceholderText
			applyPlaceholder(object)
		end
		return
	end
	if not (object:IsA("TextLabel") or object:IsA("TextButton")) or hooked[object] then
		return
	end
	hooked[object] = true
	local text = (object :: TextLabel).Text
	if type(text) == "string" then
		originals[object] = text
		apply(object)
	end
	object:GetPropertyChangedSignal("Text"):Connect(function()
		local current = (object :: TextLabel).Text
		if type(current) == "string" and current ~= applied[object] then
			-- the game set a new (English) text: remember it and translate
			originals[object] = current
			apply(object)
		end
	end)
end

local function hookTree(root: Instance, worldOnly: boolean)
	local function consider(d: Instance)
		if worldOnly then
			-- in the world only text that lives inside a SurfaceGui / BillboardGui
			if (d:IsA("TextLabel") or d:IsA("TextButton")) and d:FindFirstAncestorWhichIsA("LayerCollector") then
				hook(d)
			end
		else
			hook(d)
		end
	end
	for _, d in root:GetDescendants() do
		consider(d)
	end
	root.DescendantAdded:Connect(consider)
end

local function refreshAll()
	for object in originals do
		if object.Parent then
			apply(object)
		end
	end
	for box in placeholders do
		if box.Parent then
			applyPlaceholder(box :: TextBox)
		end
	end
end

function LocaleController:SetFromSettings()
	local settings = ClientState.get("settings")
	local wanted = Locale.resolve(if type(settings) == "table" then settings.language else "auto", robloxLocale())
	if wanted ~= language then
		language = wanted
		ClientState.setQuiet("language", language)
		refreshAll()
	end
end

-- Studio helper: untranslated strings seen so far
function LocaleController:Missing(): { string }
	local list = {}
	for text in missing do
		table.insert(list, text)
	end
	table.sort(list)
	return list
end

function LocaleController:Init(services)
	S = services
	language = Locale.resolve("auto", robloxLocale())
	ClientState.setQuiet("language", language)
end

function LocaleController:Start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	hookTree(playerGui, false)
	task.spawn(function()
		hookTree(workspace, true)
	end)
	ClientState.Changed:Connect(function(key)
		if key == "settingsApplied" or key == "settings" then
			self:SetFromSettings()
		end
	end)
	self:SetFromSettings()
end

return LocaleController
