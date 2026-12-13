--!strict
-- Greybox geometry primitives used by the map and hideout generators.
-- Everything here is anchored, static, and parented under a Model so
-- StreamingEnabled can stream it. Replace generated geometry with authored
-- models over time; the gameplay hooks (tags/attributes) stay the same.

local CollectionService = game:GetService("CollectionService")

local Builder = {}

export type PartProps = {
	name: string?,
	size: Vector3,
	cframe: CFrame,
	color: (string | Color3)?,
	material: Enum.Material?,
	parent: Instance?,
	transparency: number?,
	shape: Enum.PartType?,
	collide: boolean?,
	shadow: boolean?,
	class: string?, -- "Part" | "WedgePart" | "CornerWedgePart"
	reflectance: number?,
}

local function toColor(c: (string | Color3)?): Color3
	if typeof(c) == "Color3" then
		return c
	elseif typeof(c) == "string" then
		return Color3.fromHex(c)
	end
	return Color3.fromRGB(120, 120, 118)
end
Builder.color = toColor

function Builder.part(p: PartProps): BasePart
	local part = Instance.new((p.class or "Part") :: any) :: BasePart
	part.Name = p.name or "Part"
	part.Anchored = true
	part.Size = p.size
	part.CFrame = p.cframe
	part.Color = toColor(p.color)
	part.Material = p.material or Enum.Material.Concrete
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if p.transparency then
		part.Transparency = p.transparency
	end
	if p.reflectance then
		part.Reflectance = p.reflectance
	end
	if p.shape and part:IsA("Part") then
		part.Shape = p.shape
	end
	if p.collide == false then
		part.CanCollide = false
		part.CanTouch = false
	end
	if p.shadow == false then
		part.CastShadow = false
	end
	part.Parent = p.parent
	return part
end

function Builder.model(name: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

function Builder.folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Axis-aligned box from its ground-centre position.
function Builder.block(
	parent: Instance,
	pos: Vector3,
	size: Vector3,
	color: (string | Color3)?,
	material: Enum.Material?,
	rotY: number?
): BasePart
	local cf = CFrame.new(pos + Vector3.new(0, size.Y / 2, 0)) * CFrame.Angles(0, math.rad(rotY or 0), 0)
	return Builder.part({ size = size, cframe = cf, color = color, material = material, parent = parent })
end

export type Opening = {
	at: number, -- distance from wall start to opening centre
	width: number,
	height: number,
	bottom: number?, -- sill height; 0 = door
}

-- A straight wall from a to b (ground points), with door/window holes.
-- `base` is the y of the wall's bottom.
function Builder.wall(
	parent: Instance,
	a: Vector3,
	b: Vector3,
	base: number,
	height: number,
	thickness: number,
	color: (string | Color3)?,
	material: Enum.Material?,
	openings: { Opening }?
)
	local flatA = Vector3.new(a.X, 0, a.Z)
	local flatB = Vector3.new(b.X, 0, b.Z)
	local length = (flatB - flatA).Magnitude
	if length < 0.05 then
		return
	end
	local dir = (flatB - flatA).Unit

	local function piece(from: number, to: number, y0: number, y1: number)
		local len = to - from
		local h = y1 - y0
		if len <= 0.05 or h <= 0.05 then
			return
		end
		local mid = flatA + dir * (from + len / 2)
		local center = Vector3.new(mid.X, base + y0 + h / 2, mid.Z)
		Builder.part({
			name = "Wall",
			size = Vector3.new(thickness, h, len),
			cframe = CFrame.lookAt(center, center + dir),
			color = color,
			material = material,
			parent = parent,
		})
	end

	local ops: { Opening } = table.clone(openings or {})
	table.sort(ops, function(x: Opening, y: Opening)
		return x.at < y.at
	end)
	local cursor = 0
	for _, o in ops do
		local from = math.max(o.at - o.width / 2, 0)
		local to = math.min(o.at + o.width / 2, length)
		if from > cursor then
			piece(cursor, from, 0, height)
		end
		local bottom = o.bottom or 0
		if bottom > 0 then
			piece(from, to, 0, bottom)
		end
		if bottom + o.height < height then
			piece(from, to, bottom + o.height, height)
		end
		cursor = math.max(cursor, to)
	end
	if cursor < length then
		piece(cursor, length, 0, height)
	end
end

-- Regularly spaced window openings along a wall of `length`, skipping any
-- that would collide with the given door centres.
function Builder.windows(
	length: number,
	spacing: number,
	width: number,
	height: number,
	sill: number,
	avoid: { number }?
): { Opening }
	local list: { Opening } = {}
	local count = math.floor((length - spacing / 2) / spacing)
	for i = 1, count do
		local at = (length - (count - 1) * spacing) / 2 + (i - 1) * spacing
		local blocked = false
		local avoidList: { number } = avoid or {}
		for _, d in avoidList do
			if math.abs(d - at) < width / 2 + 4 then
				blocked = true
			end
		end
		if not blocked and at - width / 2 > 1.5 and at + width / 2 < length - 1.5 then
			table.insert(list, { at = at, width = width, height = height, bottom = sill })
		end
	end
	return list
end

-- A sloped plank between two points (stairs, ramps, catwalk access).
function Builder.ramp(
	parent: Instance,
	from: Vector3,
	to: Vector3,
	width: number,
	color: (string | Color3)?,
	material: Enum.Material?
): BasePart
	local len = (to - from).Magnitude
	local mid = (from + to) / 2
	return Builder.part({
		name = "Ramp",
		size = Vector3.new(width, 0.8, len),
		cframe = CFrame.lookAt(mid, to) * CFrame.new(0, -0.4, 0),
		color = color,
		material = material or Enum.Material.Concrete,
		parent = parent,
	})
end

-- Text decal on a part face (signs, graffiti, station labels).
function Builder.label(
	part: BasePart,
	face: Enum.NormalId,
	text: string,
	opts: {
		font: Enum.Font?,
		color: (string | Color3)?,
		transparency: number?,
		rotation: number?,
		ppm: number?,
	}?
): SurfaceGui
	local o: { [string]: any } = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = o.ppm or 30
	gui.LightInfluence = 1
	gui.Parent = part
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Text = text
	label.TextScaled = true
	label.Font = o.font or Enum.Font.Oswald
	label.TextColor3 = toColor(o.color or "#c9c5b9")
	label.TextTransparency = o.transparency or 0
	label.Rotation = o.rotation or 0
	label.Parent = gui
	return gui
end

function Builder.light(
	part: BasePart,
	color: (string | Color3)?,
	brightness: number,
	range: number,
	flicker: boolean?,
	shadows: boolean?
): PointLight
	local light = Instance.new("PointLight")
	light.Color = toColor(color or "#d8e0dc")
	light.Brightness = brightness
	light.Range = range
	light.Shadows = shadows == true
	light.Parent = part
	if flicker then
		CollectionService:AddTag(light, "FlickerLight")
	end
	return light
end

-- Fluorescent tube fixture hanging from a ceiling at `pos`.
function Builder.tubeLight(parent: Instance, pos: Vector3, flicker: boolean?, brightness: number?): BasePart
	local tube = Builder.part({
		name = "TubeLight",
		size = Vector3.new(4, 0.3, 0.6),
		cframe = CFrame.new(pos),
		color = "#dfe6e0",
		material = Enum.Material.Neon,
		parent = parent,
		collide = false,
		shadow = false,
	})
	Builder.light(tube, "#cfe0da", brightness or 1.2, 22, flicker, false)
	return tube
end

function Builder.tag(inst: Instance, tag: string)
	CollectionService:AddTag(inst, tag)
end

-- Hollow box shell (shipping container, freight wagon) with one open end.
function Builder.shell(
	parent: Instance,
	cf: CFrame,
	size: Vector3,
	color: (string | Color3)?,
	material: Enum.Material?,
	openEnd: boolean?
): Model
	local m = Builder.model("Shell", parent)
	local t = 0.4
	local x, y, z = size.X, size.Y, size.Z
	local mat = material or Enum.Material.CorrodedMetal
	local function p(offset: Vector3, s: Vector3)
		Builder.part({ size = s, cframe = cf * CFrame.new(offset), color = color, material = mat, parent = m })
	end
	p(Vector3.new(0, -y / 2 + t / 2, 0), Vector3.new(x, t, z)) -- floor
	p(Vector3.new(0, y / 2 - t / 2, 0), Vector3.new(x, t, z)) -- roof
	p(Vector3.new(-x / 2 + t / 2, 0, 0), Vector3.new(t, y, z)) -- side
	p(Vector3.new(x / 2 - t / 2, 0, 0), Vector3.new(t, y, z)) -- side
	p(Vector3.new(0, 0, z / 2 - t / 2), Vector3.new(x, y, t)) -- closed end
	if not openEnd then
		p(Vector3.new(0, 0, -z / 2 + t / 2), Vector3.new(x, y, t))
	end
	return m
end

export type BuildingOpts = {
	name: string,
	origin: CFrame, -- ground centre; building front faces origin.LookVector
	width: number, -- along local X
	depth: number, -- along local Z
	floors: number,
	floorHeight: number,
	wallColor: string,
	wallMaterial: Enum.Material?,
	floorColor: string?,
	doors: { number }?, -- door centres along the front wall (local X from left edge)
	backDoors: { number }?,
	rooms: number?, -- partitions along X on each floor
	windowSpacing: number?,
	stairs: boolean?,
	lights: boolean?,
}

export type RoomInfo = { cframe: CFrame, floor: number, size: Vector3 }

-- Multi-storey shell: exterior walls with windows, slabs, stair ramps,
-- partition walls with doorways and ceiling lights. Returns room centres for
-- loot/NPC placement.
function Builder.building(parent: Instance, o: BuildingOpts): (Model, { RoomInfo })
	local m = Builder.model(o.name, parent)
	local w, d, fh = o.width, o.depth, o.floorHeight
	local wallT = 1.2
	local mat = o.wallMaterial or Enum.Material.Concrete
	local floorColor = o.floorColor or "#55524c"
	local origin = o.origin
	local rooms: { RoomInfo } = {}

	local function lp(x: number, y: number, z: number): Vector3
		return (origin * CFrame.new(x, y, z)).Position
	end

	-- Stairwell occupies the +X end: a partition at w/2-10 with doors at the
	-- front (ramp bottom) and back (ramp top). Ramps stack 1 floor apart in
	-- the same lane, so each floor's slab has a hole over the lane.
	local laneX = w / 2 - 4.5
	local laneZ0 = -d / 2 + 2
	local laneLen = math.min(d - 8, 20)
	local laneZ1 = laneZ0 + laneLen
	local hasStairs = o.stairs ~= false and o.floors > 1
	local partitionLimit = if hasStairs then w / 2 - 10 else w / 2

	for f = 0, o.floors - 1 do
		local base = f * fh
		-- slab
		if f == 0 or not hasStairs then
			Builder.part({
				name = "Floor",
				size = Vector3.new(w, 0.6, d),
				cframe = origin * CFrame.new(0, if f == 0 then 0.3 else base, 0),
				color = floorColor,
				material = Enum.Material.Slate,
				parent = m,
			})
		else
			-- slab with a hole over the stair lane
			local holeW = 7
			local holeX = laneX
			local leftW = (holeX - holeW / 2) + w / 2
			Builder.part({
				name = "Floor",
				size = Vector3.new(leftW, 0.8, d),
				cframe = origin * CFrame.new(-w / 2 + leftW / 2, base, 0),
				color = floorColor,
				material = Enum.Material.Slate,
				parent = m,
			})
			local rightW = w / 2 - (holeX + holeW / 2)
			if rightW > 0.1 then
				Builder.part({
					name = "Floor",
					size = Vector3.new(rightW, 0.8, d),
					cframe = origin * CFrame.new(w / 2 - rightW / 2, base, 0),
					color = floorColor,
					material = Enum.Material.Slate,
					parent = m,
				})
			end
			-- strips before/after the hole inside the lane
			local beforeLen = laneZ0 + d / 2
			Builder.part({
				name = "Floor",
				size = Vector3.new(holeW, 0.8, beforeLen),
				cframe = origin * CFrame.new(holeX, base, -d / 2 + beforeLen / 2),
				color = floorColor,
				material = Enum.Material.Slate,
				parent = m,
			})
			local afterLen = d / 2 - laneZ1
			Builder.part({
				name = "Floor",
				size = Vector3.new(holeW, 0.8, afterLen),
				cframe = origin * CFrame.new(holeX, base, laneZ1 + afterLen / 2),
				color = floorColor,
				material = Enum.Material.Slate,
				parent = m,
			})
		end

		-- exterior walls (local corners)
		local spacing = o.windowSpacing or 10
		local doors: { number } = if f == 0 then (o.doors or {}) else {}
		local backDoors: { number } = if f == 0 then (o.backDoors or {}) else {}
		local frontOps = Builder.windows(w, spacing, 4, 4.5, 3.2, doors)
		for _, dx in doors do
			table.insert(frontOps, { at = dx, width = 6, height = 8, bottom = 0 })
		end
		local backOps = Builder.windows(w, spacing, 4, 4.5, 3.2, backDoors)
		for _, dx in backDoors do
			table.insert(backOps, { at = dx, width = 6, height = 8, bottom = 0 })
		end
		local sideOps = Builder.windows(d, spacing, 4, 4.5, 3.2)
		local y0 = (origin * CFrame.new(0, base, 0)).Position.Y
		Builder.wall(
			m,
			lp(-w / 2, 0, -d / 2),
			lp(w / 2, 0, -d / 2),
			y0,
			fh,
			wallT,
			o.wallColor,
			mat,
			frontOps
		)
		Builder.wall(m, lp(w / 2, 0, d / 2), lp(-w / 2, 0, d / 2), y0, fh, wallT, o.wallColor, mat, backOps)
		Builder.wall(m, lp(-w / 2, 0, d / 2), lp(-w / 2, 0, -d / 2), y0, fh, wallT, o.wallColor, mat, sideOps)
		Builder.wall(m, lp(w / 2, 0, -d / 2), lp(w / 2, 0, d / 2), y0, fh, wallT, o.wallColor, mat, sideOps)

		-- partitions with doorways near the front
		local roomCount = o.rooms or 1
		local usable = partitionLimit + w / 2
		local roomW = usable / roomCount
		for r = 1, roomCount do
			local x0 = -w / 2 + (r - 1) * roomW
			local x1 = x0 + roomW
			-- partition at x1; with stairs, the last one separates rooms from the stairwell
			if r < roomCount or hasStairs then
				local doorways: { Opening } = { { at = 5, width = 4.5, height = 7.5, bottom = 0 } }
				if r == roomCount then
					doorways = {
						{ at = 3.2, width = 4.2, height = 7.5, bottom = 0 },
						{ at = d - 3.2, width = 4.2, height = 7.5, bottom = 0 },
					}
				end
				Builder.wall(
					m,
					lp(x1, 0, -d / 2),
					lp(x1, 0, d / 2),
					y0,
					fh,
					0.6,
					"#6d6a62",
					Enum.Material.Plaster,
					doorways
				)
			end
			local cx = (x0 + x1) / 2
			table.insert(rooms, {
				cframe = origin * CFrame.new(cx, base + 0.6, 2),
				floor = f,
				size = Vector3.new(roomW, fh, d),
			})
			if o.lights ~= false then
				Builder.tubeLight(m, lp(cx, base + fh - 0.6, 0), math.random() < 0.35, 0.9)
			end
		end

		-- stair ramp from this floor to the next
		if hasStairs and f < o.floors - 1 then
			Builder.ramp(
				m,
				lp(laneX, base + 0.6, laneZ0),
				lp(laneX, base + fh + 0.4, laneZ1),
				5.5,
				"#5e5b55",
				Enum.Material.Concrete
			)
		end
	end

	-- roof
	Builder.part({
		name = "Roof",
		size = Vector3.new(w + 1, 1, d + 1),
		cframe = origin * CFrame.new(0, o.floors * fh + 0.5, 0),
		color = "#4a4843",
		material = Enum.Material.Slate,
		parent = m,
	})
	return m, rooms
end

return Builder
