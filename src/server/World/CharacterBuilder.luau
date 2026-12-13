--!strict
-- Turns a plain R15 rig into an anthropomorphic character: ears, muzzle,
-- nose, eyes, chest ruff, tail, markings, hair and scars, all welded parts
-- coloured from the appearance palettes. Also attaches equipment visuals.
--
-- This is placeholder geometry built from primitives. When authored meshes
-- exist, replace the builders in EAR/TAIL/etc. with clones from
-- ServerStorage.Assets keyed by species; the appearance data stays the same.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Items)
local Species = require(Shared.Species)
local Types = require(Shared.Types)
local WeaponModel = require(Shared.WeaponModel)

local CharacterBuilder = {}

local BLACK = Color3.fromHex("#141312")

local function fur(i: number): Color3
	return Color3.fromHex(Species.FUR_PALETTE[i] or Species.FUR_PALETTE[1])
end

local function weld(part: BasePart, to: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = to
	w.Part1 = part
	w.Parent = part
end

local function prep(p: BasePart, color: Color3, material: Enum.Material?)
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Color = color
	p.Material = material or Enum.Material.Fabric
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
end

local function ellipsoid(
	folder: Instance,
	anchor: BasePart,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): BasePart
	local p = Instance.new("Part")
	prep(p, color, material)
	p.Size = size
	p.CFrame = cf
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.Parent = folder
	weld(p, anchor)
	return p
end

local function box(
	folder: Instance,
	anchor: BasePart,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): BasePart
	local p = Instance.new("Part")
	prep(p, color, material)
	p.Size = size
	p.CFrame = cf
	p.Parent = folder
	weld(p, anchor)
	return p
end

-- Isosceles triangle facing -Z of `cf`, base at the bottom, centred on cf.
local function triangle(
	folder: Instance,
	anchor: BasePart,
	cf: CFrame,
	w: number,
	h: number,
	t: number,
	color: Color3
)
	for _, side in { -1, 1 } do
		local wedge = Instance.new("WedgePart")
		prep(wedge, color)
		wedge.Size = Vector3.new(t, h, w / 2)
		wedge.CFrame = cf * CFrame.new(side * w / 4, 0, 0) * CFrame.Angles(0, -side * math.pi / 2, 0)
		wedge.Parent = folder
		weld(wedge, anchor)
	end
end

local function getPart(character: Model, name: string): BasePart?
	local p = character:FindFirstChild(name)
	return if p and p:IsA("BasePart") then p else nil
end

local LIMBS_OUTFIT =
	{ "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm" }
local LIMBS_LEGS = { "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" }

function CharacterBuilder.apply(character: Model, appearance: Types.Appearance)
	local def = Species.get(appearance.species) or Species.list[1]
	local head = getPart(character, "Head")
	local upper = getPart(character, "UpperTorso")
	local lower = getPart(character, "LowerTorso")
	if not (head and upper and lower) then
		return
	end

	local old = character:FindFirstChild("Fur")
	if old then
		old:Destroy()
	end
	for _, inst in character:GetDescendants() do
		local isClothing = inst:IsA("BodyColors")
			or inst:IsA("Shirt")
			or inst:IsA("Pants")
			or inst:IsA("ShirtGraphic")
			or inst:IsA("Accessory")
		local isFace = inst:IsA("Decal") and inst.Name == "face"
		if isClothing or isFace then
			inst:Destroy()
		end
	end

	local folder = Instance.new("Folder")
	folder.Name = "Fur"

	local c1 = fur(appearance.fur)
	local c2 = fur(appearance.fur2)
	local outfit = Color3.fromHex(Species.OUTFIT_PALETTE[appearance.outfit] or Species.OUTFIT_PALETTE[1])
	local pants = outfit:Lerp(BLACK, 0.35)
	local eye = Color3.fromHex(Species.EYE_PALETTE[appearance.eyes] or Species.EYE_PALETTE[1])
	local inner = if appearance.marking == "tipped" then c2 else c1:Lerp(Color3.fromHex("#5a3e3a"), 0.45)
	local marking = appearance.marking

	-- body colours: head/hands fur, jacket on torso/arms, trousers, boots
	head.Color = c1
	for _, n in LIMBS_OUTFIT do
		local p = getPart(character, n)
		if p then
			p.Color = outfit
		end
	end
	for _, n in LIMBS_LEGS do
		local p = getPart(character, n)
		if p then
			p.Color = pants
		end
	end
	for _, n in { "LeftHand", "RightHand" } do
		local p = getPart(character, n)
		if p then
			p.Color = if marking == "socks" then c2 else c1
		end
	end
	for _, n in { "LeftFoot", "RightFoot" } do
		local p = getPart(character, n)
		if p then
			p.Color = Color3.fromHex("#1f1d1b")
		end
	end

	local hs = head.Size
	local hcf = head.CFrame
	local es = def.earSize * def.headScale

	-- ears
	for _, side in { -1, 1 } do
		local tilt = math.rad(if def.ears == "long" then 6 else 14)
		local base = hcf
			* CFrame.new(side * hs.X * 0.3, hs.Y * 0.38, 0.05)
			* CFrame.Angles(0, 0, -side * tilt)
		if def.ears == "pointed" or def.ears == "tall" or def.ears == "tufted" then
			local w = 0.5 * es
			local h = (if def.ears == "tall" then 1.0 else 0.72) * es
			local cf = base * CFrame.new(0, h / 2, 0)
			triangle(folder, head, cf, w, h, 0.12, c1)
			triangle(folder, head, cf * CFrame.new(0, -h * 0.08, -0.05), w * 0.6, h * 0.65, 0.04, inner)
			if def.ears == "tufted" then
				box(folder, head, cf * CFrame.new(0, h / 2 + 0.14, 0), Vector3.new(0.05, 0.32, 0.05), BLACK)
			end
			if appearance.scar == 3 and side == -1 then
				box(
					folder,
					head,
					cf * CFrame.new(-w * 0.32, h * 0.1, 0),
					Vector3.new(0.12, 0.14, 0.16),
					Color3.fromHex("#2a2321")
				)
			end
		else
			local size = if def.ears == "long"
				then Vector3.new(0.36, 1.3, 0.13) * es
				else Vector3.new(0.52, 0.48, 0.13) * es
			local cf = base * CFrame.new(0, size.Y * 0.42, 0)
			ellipsoid(folder, head, cf, size, c1)
			ellipsoid(
				folder,
				head,
				cf * CFrame.new(0, -size.Y * 0.04, -0.05),
				Vector3.new(size.X * 0.6, size.Y * 0.7, 0.05),
				inner
			)
		end
	end

	-- muzzle + nose
	local muzzleColor = if marking == "mask" then c2 else c1:Lerp(c2, 0.35)
	local mz = def.muzzle
	local muzzleCf = hcf * CFrame.new(0, -hs.Y * 0.14, -hs.Z * 0.5 - mz * 0.5 + 0.18)
	ellipsoid(folder, head, muzzleCf, Vector3.new(def.muzzleWidth, 0.42, mz + 0.36), muzzleColor)
	ellipsoid(
		folder,
		head,
		hcf * CFrame.new(0, -hs.Y * 0.06, -hs.Z * 0.5 - mz + 0.08),
		Vector3.new(0.24, 0.16, 0.16),
		BLACK,
		Enum.Material.SmoothPlastic
	)

	-- raccoon-style eye band
	if marking == "mask" and (def.id == "raccoon") then
		ellipsoid(
			folder,
			head,
			hcf * CFrame.new(0, hs.Y * 0.12, -hs.Z * 0.47),
			Vector3.new(hs.X * 0.95, 0.3, 0.12),
			Color3.fromHex("#1e1c1a")
		)
	end

	-- eyes
	for _, side in { -1, 1 } do
		local cf = hcf * CFrame.new(side * hs.X * 0.21, hs.Y * 0.12, -hs.Z * 0.5 + 0.02)
		ellipsoid(folder, head, cf, Vector3.new(0.2, 0.2, 0.06), eye, Enum.Material.SmoothPlastic)
		ellipsoid(
			folder,
			head,
			cf * CFrame.new(0, 0, -0.025),
			Vector3.new(0.08, 0.15, 0.04),
			BLACK,
			Enum.Material.SmoothPlastic
		)
	end

	-- forehead stripes
	if marking == "stripes" then
		for i = -1, 1 do
			box(
				folder,
				head,
				hcf * CFrame.new(i * 0.13, hs.Y * 0.36, -hs.Z * 0.48) * CFrame.Angles(0, 0, i * 0.2),
				Vector3.new(0.05, 0.25, 0.06),
				c2
			)
		end
	end
	if marking == "saddle" then
		ellipsoid(
			folder,
			head,
			hcf * CFrame.new(0, hs.Y * 0.32, 0.12),
			Vector3.new(hs.X * 0.8, 0.3, hs.Z * 0.8),
			c2
		)
	end

	-- hair
	if appearance.hair == 1 then
		triangle(folder, head, hcf * CFrame.new(0, hs.Y * 0.55, -0.1), 0.38, 0.36, 0.1, c1:Lerp(c2, 0.3))
	elseif appearance.hair == 2 then
		for i = 0, 3 do
			triangle(
				folder,
				head,
				hcf
					* CFrame.new(0, hs.Y * 0.45 - i * 0.32, hs.Z * 0.45 + i * 0.05)
					* CFrame.Angles(0, math.pi / 2, 0),
				0.34,
				0.4,
				0.08,
				c2
			)
		end
	elseif appearance.hair == 3 then
		ellipsoid(
			folder,
			head,
			hcf * CFrame.new(0, hs.Y * 0.38, -hs.Z * 0.38),
			Vector3.new(hs.X * 0.7, 0.22, 0.3),
			c1:Lerp(c2, 0.4)
		)
	end

	-- scars
	local scarColor = Color3.fromHex("#b8aca0")
	if appearance.scar == 1 then
		box(
			folder,
			head,
			hcf * CFrame.new(-hs.X * 0.21, hs.Y * 0.12, -hs.Z * 0.5 - 0.02) * CFrame.Angles(0, 0, 0.5),
			Vector3.new(0.04, 0.5, 0.04),
			scarColor
		)
	elseif appearance.scar == 2 then
		box(
			folder,
			head,
			muzzleCf * CFrame.new(0.05, 0.2, -0.1) * CFrame.Angles(0, 0.3, 0.9),
			Vector3.new(0.04, 0.3, 0.3),
			scarColor
		)
	end

	-- chest ruff poking out of the collar
	local us = upper.Size
	ellipsoid(
		folder,
		upper,
		upper.CFrame * CFrame.new(0, us.Y * 0.32, -us.Z * 0.5 + 0.05),
		Vector3.new(us.X * 0.55, 0.55, 0.32),
		c2
	)

	-- tail
	local ls = lower.Size
	local style = def.tail
	local segments = ({ bushy = 4, long = 5, stub = 1, ringed = 6, thick = 5 } :: { [string]: number })[style]
		or 4
	local widths: { [string]: { number } } = {
		bushy = { 0.45, 0.68, 0.72, 0.5 },
		long = { 0.3, 0.28, 0.26, 0.24, 0.2 },
		stub = { 0.5 },
		ringed = { 0.4, 0.44, 0.46, 0.44, 0.4, 0.34 },
		thick = { 0.5, 0.52, 0.52, 0.5, 0.46 },
	}
	local segLen = def.tailLength / segments
	local back = -lower.CFrame.LookVector
	local up = lower.CFrame.UpVector
	local pos = (lower.CFrame * CFrame.new(0, -ls.Y * 0.15, ls.Z * 0.45)).Position
	local angle = math.rad(if style == "stub" then 10 else 30)
	for i = 1, segments do
		local dir = (back * math.cos(angle) - up * math.sin(angle)).Unit
		local center = pos + dir * segLen * 0.5
		local w = (widths[style] or widths.bushy)[i] or 0.4
		local color = c1
		if style == "ringed" and i % 2 == 0 then
			color = Color3.fromHex("#1e1c1a")
		elseif i == segments and (marking == "tipped" or style == "ringed") then
			color = if style == "ringed" then Color3.fromHex("#1e1c1a") else c2
		elseif marking == "saddle" and i <= 2 then
			color = c2
		elseif marking == "stripes" and i % 2 == 0 and style ~= "stub" then
			color = c1:Lerp(c2, 0.6)
		end
		ellipsoid(folder, lower, CFrame.lookAt(center, center + dir), Vector3.new(w, w, segLen * 1.35), color)
		pos += dir * segLen * 0.85
		angle += math.rad(9)
	end

	folder.Parent = character
	character:SetAttribute("Species", def.id)
end

-- Equipment visuals: backpack, vest, helmet, held weapon.
function CharacterBuilder.applyGear(character: Model, gear: Types.Gear)
	local old = character:FindFirstChild("GearVisual")
	if old then
		old:Destroy()
	end
	local head = getPart(character, "Head")
	local upper = getPart(character, "UpperTorso")
	local hand = getPart(character, "RightHand")
	if not (head and upper and hand) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = "GearVisual"
	local us = upper.Size

	local bp = gear.slots.backpack
	local bpDef = bp and Items.get(bp.id)
	if bpDef and bpDef.grid then
		local scale = 0.7 + bpDef.grid.w * bpDef.grid.h / 60
		local color = Color3.fromHex(bpDef.tint or "#4a4a3a")
		box(
			folder,
			upper,
			upper.CFrame * CFrame.new(0, 0.1, us.Z * 0.5 + 0.45 * scale),
			Vector3.new(1.5, 1.7, 0.8) * scale,
			color,
			Enum.Material.Fabric
		)
		box(
			folder,
			upper,
			upper.CFrame * CFrame.new(0, 0.95 * scale, us.Z * 0.5 + 0.35 * scale),
			Vector3.new(1.3, 0.3, 0.6) * scale,
			color:Lerp(BLACK, 0.3),
			Enum.Material.Fabric
		)
	end

	local armor = gear.slots.armor
	local armorDef = armor and Items.get(armor.id)
	if armorDef then
		local color = Color3.fromHex(armorDef.tint or "#3e4536")
		box(
			folder,
			upper,
			upper.CFrame * CFrame.new(0, -0.05, -us.Z * 0.5 - 0.12),
			Vector3.new(us.X * 0.9, us.Y * 0.8, 0.25),
			color,
			Enum.Material.Fabric
		)
		box(
			folder,
			upper,
			upper.CFrame * CFrame.new(0, -0.05, us.Z * 0.5 + 0.1),
			Vector3.new(us.X * 0.9, us.Y * 0.8, 0.2),
			color,
			Enum.Material.Fabric
		)
	end

	local helmet = gear.slots.helmet
	local helmetDef = helmet and Items.get(helmet.id)
	if helmetDef then
		local hs = head.Size
		ellipsoid(
			folder,
			head,
			head.CFrame * CFrame.new(0, hs.Y * 0.32, 0.05),
			Vector3.new(hs.X * 1.15, hs.Y * 0.75, hs.Z * 1.2),
			Color3.fromHex(helmetDef.tint or "#3f4438"),
			Enum.Material.Metal
		)
	end

	local weapon = gear.slots.weapon
	if weapon then
		local model = WeaponModel.build(weapon.id)
		if model and model.PrimaryPart then
			model:PivotTo(hand.CFrame * CFrame.new(0, -0.25, -0.35))
			local w = Instance.new("WeldConstraint")
			w.Part0 = hand
			w.Part1 = model.PrimaryPart
			w.Parent = model.PrimaryPart
			model.Parent = folder
		end
	end

	folder.Parent = character
end

-- A fresh R15 rig for NPCs, dummies and the trader. Yields while Roblox
-- assembles the default body.
function CharacterBuilder.newRig(name: string): Model
	local desc = Instance.new("HumanoidDescription")
	local rig = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	rig.Name = name
	return rig
end

return CharacterBuilder
