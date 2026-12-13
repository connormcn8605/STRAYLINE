--!strict
-- Local-only visual/audio effects: tracers, muzzle flashes, impacts, sounds.
-- Everything is parented to the camera so it never replicates.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)

local Fx = {}

local function effectPart(size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Neon
	p.Parent = workspace.CurrentCamera
	return p
end

function Fx.tracer(from: Vector3, to: Vector3)
	local len = (to - from).Magnitude
	if len < 1 then
		return
	end
	local mid = from:Lerp(to, 0.5)
	local p = effectPart(Vector3.new(0.05, 0.05, len), CFrame.lookAt(mid, to), Color3.fromRGB(255, 214, 150))
	p.Transparency = 0.35
	TweenService:Create(p, TweenInfo.new(0.07), { Transparency = 1 }):Play()
	Debris:AddItem(p, 0.1)
end

function Fx.flash(position: Vector3)
	local p = effectPart(Vector3.new(0.35, 0.35, 0.35), CFrame.new(position), Color3.fromRGB(255, 200, 120))
	p.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 190, 120)
	light.Brightness = 3
	light.Range = 12
	light.Parent = p
	Debris:AddItem(p, 0.045)
end

function Fx.impact(position: Vector3)
	local p = effectPart(
		Vector3.new(0.25, 0.25, 0.25),
		CFrame.new(position),
		Color3.fromRGB(70, 66, 60),
		Enum.Material.SmoothPlastic
	)
	TweenService:Create(p, TweenInfo.new(0.6), { Transparency = 1, Size = Vector3.new(0.8, 0.8, 0.8) }):Play()
	Debris:AddItem(p, 0.7)
end

-- Plays a configured sound at a world position (skipped if no id is set).
function Fx.sound(key: string, position: Vector3?, volume: number?)
	local id = Config.SOUNDS[key]
	if not id or id == "" then
		return
	end
	local holder: Instance = workspace.CurrentCamera
	if position then
		local att = Instance.new("Attachment")
		att.WorldPosition = position
		att.Parent = workspace.Terrain
		Debris:AddItem(att, 4)
		holder = att
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.8
	s.RollOffMaxDistance = 600
	s.Parent = holder
	s:Play()
	Debris:AddItem(s, 4)
end

return Fx
