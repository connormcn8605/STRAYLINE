--!strict
-- VYRANSK - KOMBINAT No. 4 (industrial zone). Procedural greybox of the
-- first expedition map: factory hall, warehouses, panel apartment block,
-- admin building, rail yard, container yard, checkpoint, pine forest.
--
-- Deterministic (seeded) so every server builds the same map. Returns the
-- gameplay anchors (spawns, extracts, loot points, NPC spawns, waypoints)
-- that the Raid / Loot / NPC systems consume.

local Builder = require(script.Parent.Builder)

export type ExtractDef = {
	name: string,
	cframe: CFrame,
	size: Vector3,
	always: boolean,
	chance: number,
}

export type LootPoint = { cframe: CFrame, kind: string }

export type MapData = {
	name: string,
	spawns: { CFrame },
	extracts: { ExtractDef },
	loot: { LootPoint },
	npcSpawns: { Vector3 },
	waypoints: { Vector3 },
	center: Vector3,
	half: number,
}

local MapBuilder = {}

local HALF = 380
local C = {
	concrete = "#6b6962",
	concreteDark = "#4e4c47",
	brick = "#5e4034",
	panel = "#77736a",
	metal = "#474c4d",
	rust = "#6a4a36",
	olive = "#4a5040",
	floor = "#4f4d48",
	pine = "#2c3a2b",
	trunk = "#3e3128",
}

local rng = Random.new(1944)

local function rand(a: number, b: number): number
	return a + rng:NextNumber() * (b - a)
end

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function graffiti(parent: Instance, cf: CFrame, text: string, w: number, h: number, color: string?)
	local p = Builder.part({
		name = "Graffiti",
		size = Vector3.new(w, h, 0.05),
		cframe = cf,
		transparency = 1,
		collide = false,
		shadow = false,
		parent = parent,
	})
	p.CanQuery = false
	Builder.label(p, Enum.NormalId.Front, text, {
		font = Enum.Font.PermanentMarker,
		color = color or pick({ "#7a2a24", "#c9c5b9", "#1d1d1d", "#5a6a3a" }),
		transparency = 0.25,
		rotation = rand(-4, 4),
		ppm = 20,
	})
end

local function terrain()
	local t = workspace.Terrain
	t:Clear()
	t:FillBlock(CFrame.new(0, -6, 0), Vector3.new(HALF * 2 + 80, 12, HALF * 2 + 80), Enum.Material.Mud)
	-- roads
	t:FillBlock(CFrame.new(0, -2, 0), Vector3.new(20, 4, HALF * 2), Enum.Material.Asphalt)
	t:FillBlock(CFrame.new(60, -2, 40), Vector3.new(HALF * 2 - 120, 4, 16), Enum.Material.Asphalt)
	t:FillBlock(CFrame.new(-90, -2, -100), Vector3.new(160, 4, 14), Enum.Material.Asphalt)
	-- forest floor, gravel, concrete yards
	t:FillBlock(CFrame.new(318, -2, 170), Vector3.new(124, 4, 420), Enum.Material.LeafyGrass)
	t:FillBlock(CFrame.new(-290, -2, 0), Vector3.new(44, 4, HALF * 2), Enum.Material.Ground)
	t:FillBlock(CFrame.new(265, -2, -265), Vector3.new(150, 4, 150), Enum.Material.Concrete)
	for _ = 1, 40 do
		local p = Vector3.new(rand(-HALF, HALF), -2, rand(-HALF, HALF))
		t:FillBlock(
			CFrame.new(p),
			Vector3.new(rand(12, 40), 4, rand(12, 40)),
			pick({ Enum.Material.Ground, Enum.Material.Grass, Enum.Material.Mud })
		)
	end
	-- muted terrain palette
	t:SetMaterialColor(Enum.Material.Mud, Color3.fromHex("#3f3a31"))
	t:SetMaterialColor(Enum.Material.Ground, Color3.fromHex("#4a4436"))
	t:SetMaterialColor(Enum.Material.Grass, Color3.fromHex("#4c5338"))
	t:SetMaterialColor(Enum.Material.LeafyGrass, Color3.fromHex("#424a33"))
	t:SetMaterialColor(Enum.Material.Asphalt, Color3.fromHex("#38393a"))
	t:SetMaterialColor(Enum.Material.Concrete, Color3.fromHex("#5d5c57"))
end

local function pine(parent: Instance, pos: Vector3)
	local m = Builder.model("Pine", parent)
	local h = rand(20, 34)
	Builder.part({
		name = "Trunk",
		size = Vector3.new(h, 1.4, 1.4),
		cframe = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		shape = Enum.PartType.Cylinder,
		color = C.trunk,
		material = Enum.Material.Wood,
		parent = m,
	})
	local layers = 3 + rng:NextInteger(0, 1)
	for i = 1, layers do
		local s = (layers - i + 1) / layers
		local y = h * 0.35 + (i - 1) * (h * 0.6 / layers)
		local foliage = Builder.part({
			name = "Foliage",
			size = Vector3.new(10 * s + 2, 7, 10 * s + 2),
			cframe = CFrame.new(pos + Vector3.new(0, y + 3, 0)) * CFrame.Angles(0, rand(0, 6), 0),
			color = C.pine,
			material = Enum.Material.LeafyGrass,
			parent = m,
			collide = false,
		})
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = foliage
	end
end

local function car(parent: Instance, cf: CFrame, color: string, truck: boolean?)
	local m = Builder.model(if truck then "Truck" else "Car", parent)
	local burned = rng:NextNumber() < 0.3
	local body = if burned then "#2a2724" else color
	local mat = if burned then Enum.Material.CorrodedMetal else Enum.Material.Metal
	if truck then
		Builder.part({
			size = Vector3.new(7, 6, 6),
			cframe = cf * CFrame.new(0, 4.2, -8),
			color = body,
			material = mat,
			parent = m,
		})
		Builder.part({
			size = Vector3.new(7.4, 7, 15),
			cframe = cf * CFrame.new(0, 4.7, 3),
			color = C.olive,
			material = mat,
			parent = m,
		})
	else
		Builder.part({
			size = Vector3.new(6, 2.2, 13),
			cframe = cf * CFrame.new(0, 2, 0),
			color = body,
			material = mat,
			parent = m,
		})
		Builder.part({
			size = Vector3.new(5.4, 1.8, 6),
			cframe = cf * CFrame.new(0, 4, 0.8),
			color = body,
			material = mat,
			parent = m,
		})
		Builder.part({
			size = Vector3.new(5.2, 1.4, 0.2),
			cframe = cf * CFrame.new(0, 4, -2.3),
			color = "#25292b",
			material = Enum.Material.Glass,
			transparency = 0.35,
			parent = m,
		})
	end
	local wz = if truck then 8 else 4.4
	for _, off in
		{
			Vector3.new(-3.2, 1.1, -wz),
			Vector3.new(3.2, 1.1, -wz),
			Vector3.new(-3.2, 1.1, wz),
			Vector3.new(3.2, 1.1, wz),
		}
	do
		Builder.part({
			name = "Wheel",
			size = Vector3.new(1, 2.4, 2.4),
			cframe = cf * CFrame.new(off),
			shape = Enum.PartType.Cylinder,
			color = "#1e1e1e",
			material = Enum.Material.Rubber,
			parent = m,
		})
	end
end

local function lampPost(parent: Instance, pos: Vector3, facing: number)
	local m = Builder.model("LampPost", parent)
	Builder.part({
		size = Vector3.new(0.6, 16, 0.6),
		cframe = CFrame.new(pos + Vector3.new(0, 8, 0)),
		color = C.metal,
		material = Enum.Material.Metal,
		parent = m,
	})
	local arm = CFrame.new(pos + Vector3.new(0, 16, 0)) * CFrame.Angles(0, math.rad(facing), 0)
	Builder.part({
		size = Vector3.new(0.4, 0.4, 4),
		cframe = arm * CFrame.new(0, 0, -2),
		color = C.metal,
		material = Enum.Material.Metal,
		parent = m,
	})
	local broken = rng:NextNumber() < 0.4
	local head = Builder.part({
		size = Vector3.new(1.2, 0.5, 2),
		cframe = arm * CFrame.new(0, -0.3, -4),
		color = if broken then "#2a2a2a" else "#d9d4c0",
		material = if broken then Enum.Material.Metal else Enum.Material.Neon,
		parent = m,
		collide = false,
	})
	if not broken then
		Builder.light(head, "#e6d6b0", 1.1, 28, rng:NextNumber() < 0.5, false)
	end
end

local function barrel(parent: Instance, pos: Vector3)
	Builder.part({
		name = "Barrel",
		size = Vector3.new(3.6, 2.6, 2.6),
		cframe = CFrame.new(pos + Vector3.new(0, 1.8, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		shape = Enum.PartType.Cylinder,
		color = pick({ "#5b3a2a", "#3d4a3a", "#2f4250", "#6a5a2a" }),
		material = Enum.Material.CorrodedMetal,
		parent = parent,
	})
end

local function jersey(parent: Instance, cf: CFrame)
	Builder.part({
		name = "Barrier",
		size = Vector3.new(10, 3, 1.8),
		cframe = cf * CFrame.new(0, 1.5, 0),
		color = "#8a877e",
		material = Enum.Material.Concrete,
		parent = parent,
	})
end

local function suitcase(parent: Instance, pos: Vector3)
	Builder.part({
		name = "Suitcase",
		size = Vector3.new(2.2, 1.6, 0.7),
		cframe = CFrame.new(pos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(math.pi / 2, rand(0, 6), 0),
		color = pick({ "#4a2e24", "#2f3a46", "#3a3a30", "#5a4632" }),
		material = Enum.Material.Leather,
		parent = parent,
	})
end

local function rack(parent: Instance, cf: CFrame, length: number): { CFrame }
	local tops = {}
	for _, shelfY in { 0.5, 4.5, 8.5 } do
		Builder.part({
			size = Vector3.new(3, 0.3, length),
			cframe = cf * CFrame.new(0, shelfY, 0),
			color = "#5a4a32",
			material = Enum.Material.WoodPlanks,
			parent = parent,
		})
	end
	for z = -length / 2, length / 2, 8 do
		for _, x in { -1.4, 1.4 } do
			Builder.part({
				size = Vector3.new(0.3, 9, 0.3),
				cframe = cf * CFrame.new(x, 4.5, z),
				color = "#6a4630",
				material = Enum.Material.Metal,
				parent = parent,
			})
		end
	end
	for z = -length / 2 + 4, length / 2 - 4, 8 do
		table.insert(tops, cf * CFrame.new(0, 4.65, z))
		table.insert(tops, cf * CFrame.new(0, 0.65, z))
	end
	return tops
end

function MapBuilder.build(parent: Instance): MapData
	local root = Builder.model("Kombinat4", parent)
	local data: MapData = {
		name = "Vyransk - Kombinat No. 4",
		spawns = {},
		extracts = {},
		loot = {},
		npcSpawns = {},
		waypoints = {},
		center = Vector3.zero,
		half = HALF,
	}
	local function loot(cf: CFrame, kind: string)
		table.insert(data.loot, { cframe = cf, kind = kind })
	end

	terrain()

	-- Perimeter fence with gaps for the extracts --------------------------
	local fence = Builder.model("Perimeter", root)
	local fh = 10
	Builder.wall(
		fence,
		Vector3.new(-HALF, 0, -HALF),
		Vector3.new(HALF, 0, -HALF),
		0,
		fh,
		1.5,
		C.concrete,
		Enum.Material.Concrete,
		{
			{ at = HALF, width = 26, height = fh, bottom = 0 },
		}
	)
	Builder.wall(
		fence,
		Vector3.new(HALF, 0, HALF),
		Vector3.new(-HALF, 0, HALF),
		0,
		fh,
		1.5,
		C.concrete,
		Enum.Material.Concrete,
		{
			{ at = HALF + 291, width = 28, height = fh, bottom = 0 },
			{ at = 150, width = 14, height = fh, bottom = 0 },
		}
	)
	Builder.wall(
		fence,
		Vector3.new(-HALF, 0, -HALF),
		Vector3.new(-HALF, 0, HALF),
		0,
		fh,
		1.5,
		C.concrete,
		Enum.Material.Concrete,
		{
			{ at = HALF - 210, width = 14, height = fh, bottom = 0 },
		}
	)
	Builder.wall(
		fence,
		Vector3.new(HALF, 0, -HALF),
		Vector3.new(HALF, 0, HALF),
		0,
		fh,
		1.5,
		C.concrete,
		Enum.Material.Concrete,
		{
			{ at = HALF + 260, width = 20, height = fh, bottom = 0 },
			{ at = 120, width = 9, height = fh, bottom = 0 },
		}
	)
	graffiti(
		fence,
		CFrame.new(-120, 5, -HALF + 0.9) * CFrame.Angles(0, math.pi, 0),
		"NO EXIT",
		18,
		5,
		"#7a2a24"
	)
	graffiti(fence, CFrame.new(140, 5, HALF - 0.9), "ВЫХОДА НЕТ", 20, 5)
	graffiti(fence, CFrame.new(HALF - 0.9, 5, -60) * CFrame.Angles(0, math.pi / 2, 0), "STRAYS ONLY", 18, 5)

	-- Factory hall "Shop No. 2" ---------------------------------------------
	do
		local F = Vector3.new(-90, 0, -40)
		local w, d, h = 150, 70, 28
		local m = Builder.model("FactoryHall", root)
		local function at(x: number, y: number, z: number): Vector3
			return F + Vector3.new(x, y, z)
		end
		Builder.part({
			name = "Floor",
			size = Vector3.new(w, 0.6, d),
			cframe = CFrame.new(at(0, 0.3, 0)),
			color = C.floor,
			material = Enum.Material.Concrete,
			parent = m,
		})
		local function hallWall(a: Vector3, b: Vector3, ops)
			Builder.wall(m, a, b, 0, h, 1.6, C.brick, Enum.Material.Brick, ops)
		end
		local hiWin = Builder.windows(w, 12, 6, 6, 17)
		local front = table.clone(hiWin)
		table.insert(front, { at = 30, width = 14, height = 16, bottom = 0 })
		table.insert(front, { at = 112, width = 14, height = 16, bottom = 0 })
		hallWall(at(-w / 2, 0, -d / 2), at(w / 2, 0, -d / 2), front)
		local back = table.clone(hiWin)
		table.insert(back, { at = 75, width = 12, height = 14, bottom = 0 })
		hallWall(at(w / 2, 0, d / 2), at(-w / 2, 0, d / 2), back)
		hallWall(
			at(-w / 2, 0, d / 2),
			at(-w / 2, 0, -d / 2),
			{ { at = 35, width = 10, height = 12, bottom = 0 } }
		)
		hallWall(
			at(w / 2, 0, -d / 2),
			at(w / 2, 0, d / 2),
			{ { at = 35, width = 10, height = 12, bottom = 0 } }
		)
		-- roof with skylight gaps
		for _, strip in { { -d / 2, -12 }, { -6, 6 }, { 12, d / 2 } } do
			local z0, z1 = strip[1], strip[2]
			Builder.part({
				name = "Roof",
				size = Vector3.new(w + 2, 1, z1 - z0),
				cframe = CFrame.new(at(0, h + 0.5, (z0 + z1) / 2)),
				color = "#3e3c38",
				material = Enum.Material.CorrodedMetal,
				parent = m,
			})
		end
		-- columns
		for x = -w / 2 + 15, w / 2 - 15, 25 do
			for _, z in { -18, 18 } do
				Builder.part({
					name = "Column",
					size = Vector3.new(2, h, 2),
					cframe = CFrame.new(at(x, h / 2, z)),
					color = C.metal,
					material = Enum.Material.Metal,
					parent = m,
				})
			end
		end
		-- catwalk along the back wall + access ramp
		local cz = d / 2 - 4.2
		Builder.part({
			name = "Catwalk",
			size = Vector3.new(110, 0.6, 5),
			cframe = CFrame.new(at(15, 14, cz)),
			color = "#3c3f3f",
			material = Enum.Material.DiamondPlate,
			parent = m,
		})
		Builder.part({
			name = "Rail",
			size = Vector3.new(110, 3, 0.3),
			cframe = CFrame.new(at(15, 15.8, cz - 2.5)),
			color = "#5a4a2e",
			material = Enum.Material.Metal,
			parent = m,
			transparency = 0.1,
		})
		Builder.ramp(m, at(-72, 0.6, cz), at(-40, 14.3, cz), 5, "#3c3f3f", Enum.Material.DiamondPlate)
		-- machinery and conveyor
		for i = 1, 9 do
			local x = -w / 2 + 14 + (i - 1) * 15 + rand(-2, 2)
			local z = if i % 2 == 0 then -8 else 6
			local size = Vector3.new(rand(5, 9), rand(3.5, 6), rand(4, 7))
			Builder.block(
				m,
				at(x, 0.6, z),
				size,
				pick({ "#3e4a3e", "#4a4a40", "#3a4448" }),
				Enum.Material.Metal,
				rand(-5, 5)
			)
			if i % 3 == 0 then
				loot(CFrame.new(at(x, 0.6 + size.Y, z)), "Toolbox")
			end
		end
		Builder.block(m, at(0, 0.6, -26), Vector3.new(40, 2.4, 3.5), "#2f3234", Enum.Material.Metal)
		for i = 1, 6 do
			barrel(m, at(-60 + i * 4.2, 0.6, 30))
		end
		-- foreman's office in the front-left corner
		local ox, oz = -w / 2 + 10, -d / 2 + 8
		Builder.wall(
			m,
			at(ox + 8, 0, -d / 2),
			at(ox + 8, 0, oz + 6),
			0.6,
			9,
			0.6,
			"#6d6a62",
			Enum.Material.Plaster,
			{
				{ at = 9, width = 4, height = 7.5, bottom = 0 },
			}
		)
		Builder.wall(
			m,
			at(ox + 8, 0, oz + 6),
			at(-w / 2, 0, oz + 6),
			0.6,
			9,
			0.6,
			"#6d6a62",
			Enum.Material.Plaster,
			{
				{ at = 8, width = 6, height = 3, bottom = 3.5 },
			}
		)
		Builder.part({
			name = "OfficeCeiling",
			size = Vector3.new(18, 0.5, 14),
			cframe = CFrame.new(at(ox - 1, 9.85, oz - 1)),
			color = "#5a5852",
			parent = m,
		})
		Builder.block(m, at(ox - 4, 0.6, oz - 2), Vector3.new(6, 2.8, 3), "#4a3a2a", Enum.Material.WoodPlanks)
		loot(CFrame.new(at(ox - 6, 0.6, oz - 5)), "FilingCabinet")
		loot(CFrame.new(at(ox - 4, 3.4, oz - 2)), "JacketPile")
		Builder.tubeLight(m, at(ox, 9.4, oz - 1), true)
		-- loot around the hall
		loot(CFrame.new(at(60, 0.6, 28)), "WeaponCrate")
		loot(CFrame.new(at(-40, 0.6, -30)), "MedCabinet")
		loot(CFrame.new(at(20, 14.3, cz)), "Toolbox")
		loot(CFrame.new(at(50, 14.3, cz)), "JacketPile")
		loot(CFrame.new(at(-30, 0.6, 28)), "RationCrate")
		loot(CFrame.new(at(30, 0.6, -14)), "Toolbox")
		-- hanging lights
		for x = -w / 2 + 12, w / 2 - 12, 22 do
			for _, z in { -14, 14 } do
				Builder.tubeLight(m, at(x, h - 4, z), rng:NextNumber() < 0.4, 1.4)
			end
		end
		graffiti(m, CFrame.new(at(-20, 6, d / 2 - 0.9)), "WHERE DID EVERYONE GO", 26, 5, "#c9c5b9")
		graffiti(m, CFrame.new(at(40, 5, -d / 2 - 0.9)), "HELIX KNEW", 16, 5)
		table.insert(data.npcSpawns, at(-20, 1, 0))
		table.insert(data.npcSpawns, at(45, 1, 12))
		table.insert(data.waypoints, at(-55, 1, -45))
		table.insert(data.waypoints, at(22, 1, -45))
		table.insert(data.waypoints, at(0, 1, 0))
		table.insert(data.waypoints, at(-50, 1, 10))
		table.insert(data.waypoints, at(50, 1, -5))
	end

	-- Smokestack & water tower landmarks ------------------------------------
	do
		local m = Builder.model("Landmarks", root)
		Builder.part({
			name = "Smokestack",
			size = Vector3.new(140, 14, 14),
			cframe = CFrame.new(-185, 70, 30) * CFrame.Angles(0, 0, math.pi / 2),
			shape = Enum.PartType.Cylinder,
			color = "#6a4436",
			material = Enum.Material.Brick,
			parent = m,
		})
		Builder.part({
			size = Vector3.new(4, 15, 15),
			cframe = CFrame.new(-185, 120, 30) * CFrame.Angles(0, 0, math.pi / 2),
			shape = Enum.PartType.Cylinder,
			color = "#c9c5b9",
			material = Enum.Material.Concrete,
			parent = m,
		})
		Builder.block(m, Vector3.new(-185, 0, 30), Vector3.new(20, 6, 20), C.concreteDark)
		for _, off in
			{ Vector3.new(-5, 0, -5), Vector3.new(5, 0, -5), Vector3.new(-5, 0, 5), Vector3.new(5, 0, 5) }
		do
			Builder.block(
				m,
				Vector3.new(240, 0, 40) + off,
				Vector3.new(1.2, 30, 1.2),
				C.rust,
				Enum.Material.CorrodedMetal
			)
		end
		Builder.part({
			name = "Tank",
			size = Vector3.new(12, 16, 16),
			cframe = CFrame.new(240, 36, 40) * CFrame.Angles(0, 0, math.pi / 2),
			shape = Enum.PartType.Cylinder,
			color = "#55615a",
			material = Enum.Material.CorrodedMetal,
			parent = m,
		})
		table.insert(data.npcSpawns, Vector3.new(232, 1, 52))
	end

	-- Warehouses ---------------------------------------------------------------
	for i, center in { Vector3.new(110, 0, -160), Vector3.new(110, 0, -75) } do
		local m = Builder.model("Warehouse" .. string.char(64 + i), root)
		local w, d, h = 80, 44, 18
		local function at(x: number, y: number, z: number): Vector3
			return center + Vector3.new(x, y, z)
		end
		Builder.part({
			name = "Floor",
			size = Vector3.new(w, 0.6, d),
			cframe = CFrame.new(at(0, 0.3, 0)),
			color = C.floor,
			material = Enum.Material.Concrete,
			parent = m,
		})
		Builder.wall(
			m,
			at(-w / 2, 0, d / 2),
			at(-w / 2, 0, -d / 2),
			0,
			h,
			1.4,
			C.panel,
			Enum.Material.CorrodedMetal,
			{
				{ at = d / 2, width = 16, height = 12, bottom = 0 },
			}
		)
		Builder.wall(
			m,
			at(w / 2, 0, -d / 2),
			at(w / 2, 0, d / 2),
			0,
			h,
			1.4,
			C.panel,
			Enum.Material.CorrodedMetal,
			{
				{ at = 10, width = 5, height = 8, bottom = 0 },
			}
		)
		Builder.wall(
			m,
			at(-w / 2, 0, -d / 2),
			at(w / 2, 0, -d / 2),
			0,
			h,
			1.4,
			C.panel,
			Enum.Material.CorrodedMetal,
			Builder.windows(w, 14, 5, 3, 12)
		)
		Builder.wall(
			m,
			at(w / 2, 0, d / 2),
			at(-w / 2, 0, d / 2),
			0,
			h,
			1.4,
			C.panel,
			Enum.Material.CorrodedMetal,
			Builder.windows(w, 14, 5, 3, 12)
		)
		Builder.part({
			name = "Roof",
			size = Vector3.new(w + 2, 1, d + 2),
			cframe = CFrame.new(at(0, h + 0.5, 0)),
			color = "#3e3c38",
			material = Enum.Material.CorrodedMetal,
			parent = m,
		})
		for _, z in { -12, 0, 12 } do
			local tops = rack(m, CFrame.new(at(6, 0.6, z)) * CFrame.Angles(0, math.pi / 2, 0), 52)
			for k, top in tops do
				if rng:NextNumber() < 0.22 or k == 1 then
					loot(top, pick({ "RationCrate", "Toolbox", "JacketPile", "RationCrate", "MedCabinet" }))
				end
			end
		end
		for x = -w / 2 + 10, w / 2 - 10, 20 do
			Builder.tubeLight(m, at(x, h - 2, 0), rng:NextNumber() < 0.5, 1.2)
		end
		graffiti(
			m,
			CFrame.new(at(-w / 2 - 0.8, 14, -12)) * CFrame.Angles(0, math.pi / 2, 0),
			"SKLAD " .. i,
			10,
			3.5,
			"#c9c5b9"
		)
		table.insert(data.npcSpawns, at(-20, 1, -18))
		table.insert(data.waypoints, at(-w / 2 - 8, 1, 0))
		table.insert(data.waypoints, at(0, 1, -18))
	end

	-- Apartment block 14 --------------------------------------------------------
	do
		local origin = CFrame.new(120, 0, 150)
		local _, rooms = Builder.building(root, {
			name = "ApartmentBlock14",
			origin = origin,
			width = 96,
			depth = 28,
			floors = 3,
			floorHeight = 12,
			wallColor = C.panel,
			wallMaterial = Enum.Material.Concrete,
			doors = { 20, 60 },
			backDoors = { 30 },
			rooms = 7,
			windowSpacing = 9,
		})
		for _, room in rooms do
			loot(
				room.cframe * CFrame.new(rand(-3, 3), 0, rand(4, 8)),
				pick({ "FilingCabinet", "RationCrate", "JacketPile", "JacketPile", "MedCabinet" })
			)
			if rng:NextNumber() < 0.3 then
				loot(room.cframe * CFrame.new(rand(-3, 3), 0, -6), "JacketPile")
			end
			if room.floor == 1 then
				table.insert(data.waypoints, room.cframe.Position + Vector3.new(0, 0.5, 0))
			end
		end
		table.insert(data.npcSpawns, (origin * CFrame.new(-20, 1, 0)).Position)
		table.insert(data.npcSpawns, (origin * CFrame.new(10, 13, 0)).Position)
		table.insert(data.waypoints, (origin * CFrame.new(-28, 1, -20)).Position)
		table.insert(data.waypoints, (origin * CFrame.new(12, 1, -20)).Position)
		graffiti(root, origin * CFrame.new(-35, 4, -14.7), "BLOCK 14", 10, 3, "#c9c5b9")
		graffiti(root, origin * CFrame.new(5, 5, -14.7), "THE CHOIR SINGS AT NIGHT", 22, 4)
		-- belongings left in the courtyard
		for _ = 1, 14 do
			suitcase(root, (origin * CFrame.new(rand(-40, 40), 0, rand(-30, -18))).Position)
		end
		car(root, origin * CFrame.new(-30, 0, -26) * CFrame.Angles(0, math.rad(80), 0), "#4a5a5a")
		car(root, origin * CFrame.new(28, 0, -27) * CFrame.Angles(0, math.rad(95), 0), "#6a5a3a")
	end

	-- Administration building ---------------------------------------------------
	do
		local origin = CFrame.new(-110, 0, 140)
		local _, rooms = Builder.building(root, {
			name = "AdminBuilding",
			origin = origin,
			width = 64,
			depth = 26,
			floors = 2,
			floorHeight = 12,
			wallColor = "#7a6e5e",
			wallMaterial = Enum.Material.Brick,
			doors = { 22 },
			rooms = 4,
			windowSpacing = 8,
		})
		for idx, room in rooms do
			if room.floor == 1 and idx == #rooms - 3 then
				loot(room.cframe * CFrame.new(0, 0, 8), "Safe")
			else
				loot(
					room.cframe * CFrame.new(rand(-3, 3), 0, rand(3, 8)),
					pick({ "FilingCabinet", "FilingCabinet", "JacketPile", "MedCabinet" })
				)
			end
		end
		graffiti(root, origin * CFrame.new(-12, 9, -13.7), "ZAVODOUPRAVLENIYE", 22, 3, "#c9c5b9")
		table.insert(data.npcSpawns, (origin * CFrame.new(0, 1, 0)).Position)
		table.insert(data.waypoints, (origin * CFrame.new(-10, 1, -20)).Position)
	end

	-- Rail yard ------------------------------------------------------------------
	do
		local m = Builder.model("RailYard", root)
		for _, tx in { -300, -282 } do
			Builder.part({
				name = "Ballast",
				size = Vector3.new(9, 0.6, HALF * 2),
				cframe = CFrame.new(tx, 0.3, 0),
				color = "#4a463f",
				material = Enum.Material.Pebble,
				parent = m,
			})
			for _, rx in { -2.5, 2.5 } do
				Builder.part({
					name = "Rail",
					size = Vector3.new(0.4, 0.5, HALF * 2),
					cframe = CFrame.new(tx + rx, 0.85, 0),
					color = "#5a4a3e",
					material = Enum.Material.Metal,
					parent = m,
				})
			end
			for z = -HALF + 3, HALF - 3, 6 do
				Builder.part({
					name = "Sleeper",
					size = Vector3.new(7.5, 0.3, 1),
					cframe = CFrame.new(tx, 0.65, z),
					color = "#3a2e24",
					material = Enum.Material.Wood,
					parent = m,
				})
			end
		end
		local wagonColors = { "#5a3a2c", "#4a4a3a", "#3a4448", "#6a4a32" }
		for _, z in { -220, -185, -150, 40, 75 } do
			local cf = CFrame.new(-300, 6.6, z)
			Builder.shell(
				m,
				cf,
				Vector3.new(10, 11, 34),
				pick(wagonColors),
				Enum.Material.CorrodedMetal,
				rng:NextNumber() < 0.6
			)
			Builder.part({
				size = Vector3.new(8, 1.4, 30),
				cframe = CFrame.new(-300, 0.8, z),
				color = "#222222",
				material = Enum.Material.Metal,
				parent = m,
			})
			if rng:NextNumber() < 0.7 then
				loot(cf * CFrame.new(0, -5.1, -4), pick({ "Toolbox", "RationCrate", "WeaponCrate" }))
			end
		end
		for _, z in { -60, -25, 140 } do
			Builder.part({
				name = "Tanker",
				size = Vector3.new(30, 9, 9),
				cframe = CFrame.new(-282, 6.5, z) * CFrame.Angles(0, math.pi / 2, 0),
				shape = Enum.PartType.Cylinder,
				color = pick({ "#2e2e2c", "#4a3e2e" }),
				material = Enum.Material.CorrodedMetal,
				parent = m,
			})
			Builder.part({
				size = Vector3.new(8, 1.4, 30),
				cframe = CFrame.new(-282, 1.4, z),
				color = "#222222",
				material = Enum.Material.Metal,
				parent = m,
			})
		end
		-- platform + station shed
		Builder.block(m, Vector3.new(-266, 0, 65), Vector3.new(8, 3, 90), "#77746c", Enum.Material.Concrete)
		local _, shedRooms = Builder.building(m, {
			name = "StationShed",
			origin = CFrame.new(-252, 0, 65) * CFrame.Angles(0, -math.pi / 2, 0),
			width = 30,
			depth = 16,
			floors = 1,
			floorHeight = 10,
			wallColor = "#6e6253",
			wallMaterial = Enum.Material.Brick,
			doors = { 8, 22 },
			rooms = 1,
			stairs = false,
		})
		for _, room in shedRooms do
			loot(room.cframe * CFrame.new(0, 0, 4), "JacketPile")
			loot(room.cframe * CFrame.new(-4, 0, -2), "RationCrate")
		end
		local sign = Builder.part({
			size = Vector3.new(20, 3, 0.4),
			cframe = CFrame.new(-266, 9, 65) * CFrame.Angles(0, math.pi / 2, 0),
			color = "#2c3a44",
			material = Enum.Material.Metal,
			parent = m,
		})
		Builder.label(
			sign,
			Enum.NormalId.Front,
			"VYRANSK-TOVARNAYA",
			{ font = Enum.Font.Oswald, color = "#d0d0c8" }
		)
		Builder.label(
			sign,
			Enum.NormalId.Back,
			"VYRANSK-TOVARNAYA",
			{ font = Enum.Font.Oswald, color = "#d0d0c8" }
		)
		table.insert(data.npcSpawns, Vector3.new(-266, 4, 80))
		table.insert(data.waypoints, Vector3.new(-270, 1, -100))
		table.insert(data.waypoints, Vector3.new(-270, 1, 200))
		-- rail tunnel portal (north)
		local portal = Builder.model("RailTunnel", root)
		for _, x in { -306, -276 } do
			Builder.block(portal, Vector3.new(x, 0, HALF + 2), Vector3.new(4, 22, 8), C.concreteDark)
		end
		Builder.block(portal, Vector3.new(-291, 18, HALF + 2), Vector3.new(34, 6, 8), C.concreteDark)
		Builder.part({
			size = Vector3.new(26, 18, 40),
			cframe = CFrame.new(-291, 9, HALF + 26),
			color = "#0c0c0c",
			material = Enum.Material.Slate,
			parent = portal,
		})
		table.insert(data.extracts, {
			name = "Rail Tunnel",
			cframe = CFrame.new(-291, 6, HALF - 8),
			size = Vector3.new(24, 12, 14),
			always = true,
			chance = 1,
		})
	end

	-- Container yard --------------------------------------------------------------
	do
		local m = Builder.model("ContainerYard", root)
		local colors = { "#6a3a2c", "#2f4a5a", "#4a5a3a", "#6a5a2e", "#4a4a4a", "#5a2e2e" }
		for gx = 0, 3 do
			for gz = 0, 4 do
				if rng:NextNumber() < 0.8 then
					local pos = Vector3.new(210 + gx * 30, 0, -340 + gz * 26)
					local rot = if rng:NextNumber() < 0.5 then 0 else math.pi / 2
					local cf = CFrame.new(pos + Vector3.new(0, 4.3, 0))
						* CFrame.Angles(0, rot + rand(-0.06, 0.06), 0)
					local open = rng:NextNumber() < 0.45
					Builder.shell(
						m,
						cf,
						Vector3.new(8, 8.6, 20),
						pick(colors),
						Enum.Material.CorrodedMetal,
						open
					)
					if open then
						loot(
							cf * CFrame.new(0, -3.9, 2),
							pick({ "Toolbox", "RationCrate", "Toolbox", "WeaponCrate" })
						)
					end
					if rng:NextNumber() < 0.35 then
						Builder.shell(
							m,
							cf * CFrame.new(0, 8.6, 0),
							Vector3.new(8, 8.6, 20),
							pick(colors),
							Enum.Material.CorrodedMetal,
							false
						)
					end
				end
			end
		end
		table.insert(data.npcSpawns, Vector3.new(255, 1, -300))
		table.insert(data.waypoints, Vector3.new(260, 1, -200))
		table.insert(data.waypoints, Vector3.new(190, 1, -320))
	end

	-- South checkpoint (extract) --------------------------------------------------
	do
		local m = Builder.model("SouthCheckpoint", root)
		local _, booth = Builder.building(m, {
			name = "GuardBooth",
			origin = CFrame.new(22, 0, -352) * CFrame.Angles(0, math.pi / 2, 0),
			width = 10,
			depth = 8,
			floors = 1,
			floorHeight = 8,
			wallColor = "#7a7a70",
			doors = { 5 },
			rooms = 1,
			stairs = false,
			lights = true,
			windowSpacing = 4,
		})
		loot(booth[1].cframe * CFrame.new(0, 0, -1), "JacketPile")
		Builder.block(m, Vector3.new(-11, 0, -364), Vector3.new(1, 4, 1), "#c9c5b9")
		Builder.part({
			name = "Boom",
			size = Vector3.new(18, 0.5, 0.5),
			cframe = CFrame.new(-2, 3.8, -364) * CFrame.Angles(0, 0, math.rad(12)),
			color = "#8a2e24",
			material = Enum.Material.SmoothPlastic,
			parent = m,
		})
		for i = -2, 2 do
			jersey(m, CFrame.new(i * 14, 0, -330 + (i % 2) * 6) * CFrame.Angles(0, rand(-0.3, 0.3), 0))
		end
		local sign = Builder.part({
			size = Vector3.new(12, 4, 0.4),
			cframe = CFrame.new(0, 11, -HALF + 1),
			color = "#2a2c2c",
			material = Enum.Material.Metal,
			parent = m,
		})
		Builder.label(sign, Enum.NormalId.Back, "VOSTOK CHECKPOINT 3", { color = "#c9c5b9" })
		for _ = 1, 10 do
			suitcase(m, Vector3.new(rand(-20, 20), 0, rand(-345, -320)))
		end
		car(m, CFrame.new(-28, 0, -335) * CFrame.Angles(0, math.rad(20), 0), "#3a4a3a", true)
		table.insert(data.extracts, {
			name = "South Checkpoint",
			cframe = CFrame.new(0, 6, -HALF + 10),
			size = Vector3.new(22, 12, 14),
			always = true,
			chance = 1,
		})
		table.insert(data.npcSpawns, Vector3.new(10, 1, -330))
		table.insert(data.waypoints, Vector3.new(0, 1, -320))
	end

	-- West culvert & forest trail (conditional extracts) ------------------------
	do
		local m = Builder.model("Culvert", root)
		Builder.part({
			name = "Pipe",
			size = Vector3.new(30, 12, 12),
			cframe = CFrame.new(-HALF - 6, 3, -210) * CFrame.Angles(0, 0, 0),
			shape = Enum.PartType.Cylinder,
			color = "#5a5852",
			material = Enum.Material.Concrete,
			transparency = 0.6,
			collide = false,
			parent = m,
		})
		Builder.block(m, Vector3.new(-HALF + 4, 0, -218), Vector3.new(6, 4, 2), C.concreteDark)
		Builder.block(m, Vector3.new(-HALF + 4, 0, -202), Vector3.new(6, 4, 2), C.concreteDark)
		table.insert(data.extracts, {
			name = "Drainage Culvert",
			cframe = CFrame.new(-HALF + 6, 5, -210),
			size = Vector3.new(12, 10, 12),
			always = false,
			chance = 0.6,
		})
		table.insert(data.extracts, {
			name = "Forest Trail",
			cframe = CFrame.new(HALF - 8, 6, 260),
			size = Vector3.new(14, 12, 18),
			always = false,
			chance = 0.45,
		})
		graffiti(
			root,
			CFrame.new(HALF - 1, 5, 245) * CFrame.Angles(0, math.pi / 2, 0),
			"<- OUT",
			8,
			3,
			"#c9c5b9"
		)
	end

	-- Forest -------------------------------------------------------------------------
	do
		local m = Builder.model("Forest", root)
		local placed = 0
		while placed < 130 do
			local pos = Vector3.new(rand(258, HALF - 6), 0, rand(-30, HALF - 6))
			if not (pos.Z > 245 and pos.Z < 275 and pos.X > HALF - 30) then
				pine(m, pos)
				placed += 1
			end
		end
		for _ = 1, 45 do
			pine(m, Vector3.new(rand(-240, 240), 0, rand(HALF - 30, HALF - 6)))
		end
		for _ = 1, 30 do
			pine(m, Vector3.new(rand(-HALF + 6, -330), 0, rand(-HALF + 20, HALF - 20)))
		end
		table.insert(data.waypoints, Vector3.new(320, 1, 200))
		table.insert(data.waypoints, Vector3.new(300, 1, 60))
	end

	-- Street furniture --------------------------------------------------------------
	do
		local m = Builder.model("Street", root)
		for z = -340, 340, 56 do
			lampPost(m, Vector3.new(12, 0, z), 90)
		end
		for x = -220, 340, 70 do
			lampPost(m, Vector3.new(x, 0, 50), 180)
		end
		local carColors = { "#4a5a5a", "#6a5a3a", "#5a3a32", "#3a4a5a", "#5a5a50" }
		for _, z in { -280, -190, -120, 10, 95, 210, 300 } do
			car(
				m,
				CFrame.new(rand(-6, 6), 0, z)
					* CFrame.Angles(0, rand(-0.5, 0.5) + (if rng:NextNumber() < 0.5 then math.pi else 0), 0),
				pick(carColors),
				rng:NextNumber() < 0.25
			)
		end
		for _, x in { -150, -40, 170, 300 } do
			car(
				m,
				CFrame.new(x, 0, 40 + rand(-4, 4)) * CFrame.Angles(0, math.pi / 2 + rand(-0.4, 0.4), 0),
				pick(carColors)
			)
		end
		for _ = 1, 30 do
			barrel(m, Vector3.new(rand(-HALF + 20, HALF - 20), 0, rand(-HALF + 20, HALF - 20)))
		end
		for _ = 1, 14 do
			jersey(m, CFrame.new(rand(-60, 60), 0, rand(-300, 300)) * CFrame.Angles(0, rand(0, 6), 0))
		end
		-- loose loot along the road
		for _ = 1, 8 do
			loot(CFrame.new(rand(-30, 30), 0.2, rand(-300, 300)), "JacketPile")
		end
	end

	-- Player insertion points (face the map centre) ----------------------------------
	for _, p in
		{
			Vector3.new(-200, 3, -350),
			Vector3.new(330, 3, -330),
			Vector3.new(345, 3, 110),
			Vector3.new(-340, 3, 30),
			Vector3.new(-60, 3, 345),
			Vector3.new(200, 3, 345),
		}
	do
		table.insert(data.spawns, CFrame.lookAt(p, Vector3.new(0, p.Y, 0)))
	end

	for _, w in
		{
			Vector3.new(0, 1, 40),
			Vector3.new(0, 1, -150),
			Vector3.new(0, 1, 200),
			Vector3.new(-160, 1, 40),
			Vector3.new(160, 1, 40),
		}
	do
		table.insert(data.waypoints, w)
	end

	return data
end

return MapBuilder
