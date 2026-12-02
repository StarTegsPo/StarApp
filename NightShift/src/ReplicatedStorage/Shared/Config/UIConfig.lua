--!strict
-- UIConfig: palette, fonts and animation timings for the whole interface.

local UIConfig = {}

UIConfig.Colors = {
	Black = Color3.fromRGB(8, 8, 9),
	Background = Color3.fromRGB(14, 14, 16),
	Panel = Color3.fromRGB(22, 22, 25),
	PanelLight = Color3.fromRGB(32, 32, 36),
	Stroke = Color3.fromRGB(55, 55, 60),
	Red = Color3.fromRGB(150, 32, 36),
	RedBright = Color3.fromRGB(205, 45, 48),
	RedDark = Color3.fromRGB(70, 14, 16),
	White = Color3.fromRGB(236, 234, 230),
	TextDim = Color3.fromRGB(150, 148, 145),
	TextFaint = Color3.fromRGB(95, 94, 92),
	Green = Color3.fromRGB(110, 170, 110),
	Amber = Color3.fromRGB(215, 165, 70),
}

UIConfig.Fonts = {
	Title = Enum.Font.SpecialElite,
	Heading = Enum.Font.GothamBlack,
	Body = Enum.Font.GothamMedium,
	Bold = Enum.Font.GothamBold,
	Mono = Enum.Font.Code,
}

UIConfig.Tween = {
	Fast = TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
	Normal = TweenInfo.new(0.25, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Slow = TweenInfo.new(0.6, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
	Fade = TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
}

UIConfig.CornerRadius = UDim.new(0, 6)
UIConfig.ReferenceResolution = Vector2.new(1366, 768)
UIConfig.MinScale = 0.4 -- phones in landscape need ~0.5
UIConfig.MaxScale = 1.3
UIConfig.PhoneDesignHeight = 560 -- phones: design area height in UI pixels
UIConfig.PhoneDesignWidth = 900

return UIConfig
