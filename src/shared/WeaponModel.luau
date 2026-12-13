--!strict
-- Builds a simple placeholder gun model for any weapon item, sized from its
-- grid footprint. Used by the server (third-person, welded to the hand) and
-- the client (first-person viewmodel). Swap for authored meshes later by
-- returning a clone from ReplicatedStorage.Assets.Weapons[itemId] here.
--
-- Orientation: the barrel points along the model's -Z (LookVector).
-- The model contains attachments "Muzzle" and "Grip" on its PrimaryPart.

local Items = require(script.Parent.Items)

local WeaponModel = {}

local function piece(
	parent: Model,
	root: BasePart?,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): BasePart
	local p = Instance.new("Part")
	p.Size = size
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	if root then
		p.CFrame = root.CFrame * offset
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = p
		weld.Parent = p
	end
	p.Parent = parent
	return p
end

function WeaponModel.build(itemId: string): Model?
	local def = Items.get(itemId)
	if not def or not def.weapon then
		return nil
	end
	local model = Instance.new("Model")
	model.Name = "Weapon_" .. itemId
	local tint = Color3.fromHex(def.tint or "#2f3133")
	local dark = tint:Lerp(Color3.new(0, 0, 0), 0.45)
	local wood = Color3.fromHex("#4a3424")
	local length = 0.9 + def.w * 0.42
	local isLong = def.w >= 3
	local isShotgun = def.weapon.pellets ~= nil

	local body =
		piece(model, nil, Vector3.new(0.22, 0.3, length * 0.55), CFrame.identity, tint, Enum.Material.Metal)
	body.Name = "Body"
	model.PrimaryPart = body

	local barrelLen = length * 0.5
	local barrel = piece(
		model,
		body,
		Vector3.new(barrelLen, if isShotgun then 0.16 else 0.1, if isShotgun then 0.16 else 0.1),
		CFrame.new(0, 0.05, -length * 0.275 - barrelLen / 2) * CFrame.Angles(0, math.pi / 2, 0),
		dark,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	barrel.Name = "Barrel"
	piece(
		model,
		body,
		Vector3.new(0.14, 0.34, 0.2),
		CFrame.new(0, -0.28, 0.12) * CFrame.Angles(math.rad(-15), 0, 0),
		dark,
		Enum.Material.Metal
	).Name =
		"Grip"
	if def.weapon.mag > 8 and not isShotgun then
		piece(
			model,
			body,
			Vector3.new(0.12, 0.45, 0.2),
			CFrame.new(0, -0.35, -0.22) * CFrame.Angles(math.rad(12), 0, 0),
			dark,
			Enum.Material.Metal
		).Name =
			"Mag"
	end
	if isLong then
		piece(
			model,
			body,
			Vector3.new(0.18, 0.28, length * 0.35),
			CFrame.new(0, -0.06, length * 0.275 + length * 0.17),
			if def.id == "rifle_m91" or isShotgun then wood else dark,
			Enum.Material.Wood
		).Name =
			"Stock"
		piece(
			model,
			body,
			Vector3.new(0.2, 0.18, length * 0.3),
			CFrame.new(0, -0.08, -length * 0.3),
			if def.id == "rifle_m91" or isShotgun then wood else tint,
			Enum.Material.Wood
		).Name =
			"Handguard"
	end
	piece(
		model,
		body,
		Vector3.new(0.05, 0.08, 0.05),
		CFrame.new(0, 0.2, -length * 0.25),
		dark,
		Enum.Material.Metal
	).Name =
		"Sight"

	local muzzle = Instance.new("Attachment")
	muzzle.Name = "Muzzle"
	muzzle.Position = Vector3.new(0, 0.05, -length * 0.275 - barrelLen)
	muzzle.Parent = body
	local grip = Instance.new("Attachment")
	grip.Name = "Grip"
	grip.Position = Vector3.new(0, -0.3, 0.12)
	grip.Parent = body
	return model
end

return WeaponModel
