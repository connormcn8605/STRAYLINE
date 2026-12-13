--!strict
-- Builds the world at boot (map + hideout), owns lighting/atmosphere and the
-- day cycle, and exposes the gameplay anchors other systems need.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Species = require(ReplicatedStorage.Shared.Species)

local WorldDir = script.Parent.Parent.World
local CharacterBuilder = require(WorldDir.CharacterBuilder)
local HideoutBuilder = require(WorldDir.HideoutBuilder)
local MapBuilder = require(WorldDir.MapBuilder)

local World = {}
World.priority = 0

local mapData: MapBuilder.MapData
local hideoutData: HideoutBuilder.HideoutData
local folders: { [string]: Folder } = {}

local function folder(name: string): Folder
	local f = workspace:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = workspace
	end
	folders[name] = f :: Folder
	return f :: Folder
end

local function setupLighting()
	Lighting.ClockTime = Config.START_CLOCK
	Lighting.Brightness = 1.6
	Lighting.Ambient = Color3.fromRGB(38, 40, 44)
	Lighting.OutdoorAmbient = Color3.fromRGB(92, 98, 104)
	Lighting.ColorShift_Top = Color3.fromRGB(0, 0, 0)
	Lighting.ExposureCompensation = -0.15
	Lighting.FogStart = 0
	Lighting.FogEnd = 100000
	Lighting.GeographicLatitude = 52

	for _, child in Lighting:GetChildren() do
		if child:IsA("PostEffect") or child:IsA("Atmosphere") or child:IsA("Sky") then
			child:Destroy()
		end
	end

	local atmosphere = Instance.new("Atmosphere")
	atmosphere.Density = 0.42
	atmosphere.Offset = 0.12
	atmosphere.Color = Color3.fromRGB(176, 184, 190)
	atmosphere.Decay = Color3.fromRGB(86, 94, 100)
	atmosphere.Glare = 0
	atmosphere.Haze = 2.4
	atmosphere.Parent = Lighting

	local cc = Instance.new("ColorCorrectionEffect")
	cc.Name = "Grade"
	cc.Saturation = -0.38
	cc.Contrast = 0.1
	cc.Brightness = -0.02
	cc.TintColor = Color3.fromRGB(222, 230, 236)
	cc.Parent = Lighting

	local bloom = Instance.new("BloomEffect")
	bloom.Intensity = 0.35
	bloom.Size = 30
	bloom.Threshold = 1.6
	bloom.Parent = Lighting

	local rays = Instance.new("SunRaysEffect")
	rays.Intensity = 0.02
	rays.Spread = 0.6
	rays.Parent = Lighting

	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds") or Instance.new("Clouds")
	clouds.Cover = 0.88
	clouds.Density = 0.65
	clouds.Color = Color3.fromRGB(150, 155, 160)
	clouds.Parent = workspace.Terrain
end

function World.init()
	local mapFolder = folder("Map")
	local hideoutFolder = folder("Hideout")
	folder("LootContainers")
	folder("NPCs")
	folder("Corpses")
	mapData = MapBuilder.build(mapFolder)
	hideoutData = HideoutBuilder.build(hideoutFolder)
	setupLighting()
end

function World.map(): MapBuilder.MapData
	return mapData
end

function World.hideout(): HideoutBuilder.HideoutData
	return hideoutData
end

function World.folder(name: string): Folder
	return folders[name] or folder(name)
end

function World.isInHideout(position: Vector3): boolean
	return (position - hideoutData.origin).Magnitude < 260
end

-- Training dummies for the test range: anchored rigs that reset health.
local function spawnDummy(cf: CFrame, index: number)
	local rig = CharacterBuilder.newRig("TrainingDummy" .. index)
	local appearance = Species.defaultAppearance(Species.ids[(index % #Species.ids) + 1]) :: any
	appearance.outfit = 8
	rig:PivotTo(cf)
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = true
	end
	rig:SetAttribute("TrainingDummy", true)
	rig.Parent = World.folder("Hideout")
	CharacterBuilder.apply(rig, appearance)
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.BreakJointsOnDeath = false
	end
end

local function spawnTrader()
	local rig = CharacterBuilder.newRig("Ledger")
	rig:PivotTo(hideoutData.traderSpot)
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root then
		root.Anchored = true
	end
	rig.Parent = World.folder("Hideout")
	CharacterBuilder.apply(rig, {
		species = "raccoon",
		fur = 14,
		fur2 = 7,
		marking = "mask",
		eyes = 5,
		scar = 3,
		hair = 3,
		outfit = 6,
	})
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayName = "Ledger (FREEPAW)"
		humanoid.NameDisplayDistance = 25
		humanoid.MaxHealth = math.huge
		humanoid.Health = math.huge
	end
end

function World.start()
	task.spawn(spawnTrader)
	for i, cf in hideoutData.dummySpots do
		task.spawn(spawnDummy, cf, i)
	end
	-- day cycle
	local hoursPerSecond = 24 / (Config.DAY_CYCLE_MINUTES * 60)
	while true do
		local dt = task.wait(1)
		Lighting.ClockTime = (Lighting.ClockTime + dt * hoursPerSecond) % 24
	end
end

return World
