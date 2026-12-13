--!strict
-- Visual language: dark, utilitarian, desaturated. One accent (rust) used
-- sparingly. Condensed industrial type for headings, mono for numbers.

local Theme = {
	bg = Color3.fromHex("#0c0d0e"),
	panel = Color3.fromHex("#141617"),
	panelLight = Color3.fromHex("#1c1f20"),
	cell = Color3.fromHex("#1a1c1d"),
	cellLine = Color3.fromHex("#2a2e30"),
	stroke = Color3.fromHex("#33383a"),
	text = Color3.fromHex("#c9c5b9"),
	textDim = Color3.fromHex("#7d7a72"),
	accent = Color3.fromHex("#b8742a"),
	danger = Color3.fromHex("#9a3a30"),
	ok = Color3.fromHex("#6f7f4a"),
	info = Color3.fromHex("#5e7c8c"),
	blood = Color3.fromHex("#5a0d0a"),

	fontHead = Enum.Font.Oswald,
	fontBody = Enum.Font.RobotoCondensed,
	fontMono = Enum.Font.RobotoMono,
	fontNote = Enum.Font.SpecialElite,

	cell_px = 42,
}

return Theme
