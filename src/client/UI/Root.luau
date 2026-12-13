--!strict
-- The single ScreenGui every controller draws into, organised in layers,
-- plus the menu stack. While any menu is open the mouse is released (a Modal
-- button is the supported way to free the cursor in first person) and
-- gameplay input such as firing is suppressed.

local Players = game:GetService("Players")

local Create = require(script.Parent.Create)
local Signal = require(game:GetService("ReplicatedStorage").Shared.Util.Signal)

local New = Create.New

local Root = {}

Root.MenuChanged = Signal.new() :: Signal.Signal<boolean>

local gui: ScreenGui = New("ScreenGui", {
	Name = "STRAYLINE",
	ResetOnSpawn = false,
	IgnoreGuiInset = true,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	DisplayOrder = 10,
})

-- UI scale is applied per centred panel (Root.addScale) rather than on the
-- ScreenGui, so full-screen layers keep covering the whole screen.
local uiScale = 1
local scaled: { UIScale } = {}

local layers: { [string]: Frame } = {}
for i, name in { "World", "HUD", "Menus", "Overlay", "Top" } do
	layers[name] = New("Frame", {
		Name = name,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = i,
		Parent = gui,
	})
end

local modal: TextButton = New("TextButton", {
	Name = "MouseRelease",
	BackgroundTransparency = 1,
	Text = "",
	Size = UDim2.fromOffset(0, 0),
	Modal = true,
	Visible = false,
	Parent = gui,
})

local openMenus: { [string]: boolean } = {}

function Root.layer(name: string): Frame
	return layers[name]
end

function Root.gui(): ScreenGui
	return gui
end

function Root.isMenuOpen(): boolean
	return next(openMenus) ~= nil
end

function Root.isOpen(name: string): boolean
	return openMenus[name] == true
end

function Root.pushMenu(name: string)
	local was = Root.isMenuOpen()
	openMenus[name] = true
	modal.Visible = true
	if not was then
		Root.MenuChanged:Fire(true)
	end
end

function Root.popMenu(name: string)
	openMenus[name] = nil
	if not Root.isMenuOpen() then
		modal.Visible = false
		Root.MenuChanged:Fire(false)
	end
end

-- Scale UI with screen height (designed at 1080p), clamped for small screens.
local function rescale()
	local camera = workspace.CurrentCamera
	if camera then
		uiScale = math.clamp(camera.ViewportSize.Y / 1080, 0.55, 1.4)
		for _, s in scaled do
			s.Scale = uiScale
		end
	end
end

function Root.mount()
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	rescale()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
end

function Root.scale(): number
	return uiScale
end

-- Give a centred panel a UIScale that tracks the screen size.
function Root.addScale(frame: GuiObject)
	local s = New("UIScale", { Scale = uiScale, Parent = frame })
	table.insert(scaled, s)
end

return Root
