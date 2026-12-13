--!strict
-- The personal hideout: an underground shelter shared by everyone on the
-- server in the slice (each player sees their OWN stash/levels; per-player
-- instanced hideouts are a later milestone). Includes the test range.
--
-- Interactables carry a ProximityPrompt with an "Action" attribute that the
-- client InteractionController routes to the right UI:
--   Stash | Mirror | Trader | Deploy | Station (+ StationId)

local Builder = require(script.Parent.Builder)

export type HideoutData = {
	origin: Vector3,
	spawn: CFrame,
	traderSpot: CFrame,
	traderCounter: BasePart,
	dummySpots: { CFrame },
	interactables: { [string]: BasePart },
}

local HideoutBuilder = {}

HideoutBuilder.ORIGIN = Vector3.new(3000, 0, 0)

HideoutBuilder.STATIONS = {
	{ id = "generator", name = "GENERATOR", color = "#3e4636", size = Vector3.new(6, 4, 4) },
	{ id = "water", name = "WATER PURIFIER", color = "#3a4a52", size = Vector3.new(4, 6, 4) },
	{ id = "workshop", name = "WORKSHOP", color = "#4a3e30", size = Vector3.new(7, 3.2, 3.5) },
	{ id = "medical", name = "MEDICAL STATION", color = "#5a5e5a", size = Vector3.new(5, 3.4, 3) },
	{ id = "kitchen", name = "KITCHEN", color = "#4e4a42", size = Vector3.new(6, 3.4, 3) },
	{ id = "comms", name = "COMMS", color = "#2f3a36", size = Vector3.new(4, 5, 3) },
}

local function prompt(part: BasePart, action: string, actionText: string, objectText: string): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = actionText
	p.ObjectText = objectText
	p.HoldDuration = 0
	p.MaxActivationDistance = 9
	p.RequiresLineOfSight = false
	p:SetAttribute("Action", action)
	p.Parent = part
	return p
end

local function poster(parent: Instance, cf: CFrame, text: string, w: number, h: number)
	local board = Builder.part({
		name = "Poster",
		size = Vector3.new(w, h, 0.1),
		cframe = cf,
		color = "#c8bfa8",
		material = Enum.Material.Fabric,
		parent = parent,
	})
	Builder.label(
		board,
		Enum.NormalId.Front,
		text,
		{ font = Enum.Font.SpecialElite, color = "#2a2622", ppm = 40 }
	)
end

function HideoutBuilder.build(parent: Instance): HideoutData
	local O = HideoutBuilder.ORIGIN
	local m = Builder.model("Hideout", parent)
	local function at(x: number, y: number, z: number): Vector3
		return O + Vector3.new(x, y, z)
	end
	local W, D, H = 110, 56, 14
	local interact: { [string]: BasePart } = {}

	-- shell
	Builder.part({
		name = "Floor",
		size = Vector3.new(W + 10, 2, D + 10),
		cframe = CFrame.new(at(0, -1, 0)),
		color = "#4a4843",
		material = Enum.Material.Concrete,
		parent = m,
	})
	Builder.part({
		name = "Ceiling",
		size = Vector3.new(W + 10, 2, D + 10),
		cframe = CFrame.new(at(0, H + 1, 0)),
		color = "#3a3936",
		material = Enum.Material.Concrete,
		parent = m,
	})
	local wallC = "#5a5852"
	Builder.wall(m, at(-W / 2, 0, -D / 2), at(W / 2, 0, -D / 2), O.Y, H, 2, wallC, Enum.Material.Concrete)
	Builder.wall(m, at(W / 2, 0, D / 2), at(-W / 2, 0, D / 2), O.Y, H, 2, wallC, Enum.Material.Concrete, {
		{ at = W / 2 - 25, width = 8, height = 10, bottom = 0 }, -- to the range
	})
	Builder.wall(m, at(-W / 2, 0, D / 2), at(-W / 2, 0, -D / 2), O.Y, H, 2, wallC, Enum.Material.Concrete)
	Builder.wall(m, at(W / 2, 0, -D / 2), at(W / 2, 0, D / 2), O.Y, H, 2, wallC, Enum.Material.Concrete)
	-- pipes along the ceiling
	for _, z in { -24, -20, 24 } do
		Builder.part({
			name = "Pipe",
			size = Vector3.new(W, 0.8, 0.8),
			cframe = CFrame.new(at(0, H - 1.2, z)),
			shape = Enum.PartType.Cylinder,
			color = "#4a3a2e",
			material = Enum.Material.CorrodedMetal,
			parent = m,
		})
	end
	for x = -45, 45, 15 do
		for _, z in { -12, 12 } do
			Builder.tubeLight(m, at(x, H - 0.4, z), math.random() < 0.2, 1.1)
		end
	end

	-- spawn (sleeping quarters, west end)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HideoutSpawn"
	spawn.Size = Vector3.new(6, 1, 6)
	spawn.CFrame = CFrame.new(at(-44, 0.5, 4)) * CFrame.Angles(0, -math.pi / 2, 0)
	spawn.Anchored = true
	spawn.CanCollide = false
	spawn.Transparency = 1
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = m
	for i, z in { -20, -10 } do
		local bed = Builder.block(m, at(-50, 0, z), Vector3.new(7, 1.6, 3.4), "#3e3a32", Enum.Material.Metal)
		Builder.block(
			m,
			at(-50, 1.6, z),
			Vector3.new(6.6, 0.6, 3),
			if i == 1 then "#5a5040" else "#4a5040",
			Enum.Material.Fabric
		)
		bed:SetAttribute("Decor", "Bed")
	end

	-- mirror (character customization)
	local mirrorFrame = Builder.part({
		name = "MirrorFrame",
		size = Vector3.new(5, 8, 0.4),
		cframe = CFrame.new(at(-36, 5, -D / 2 + 1.2)),
		color = "#2e2a26",
		material = Enum.Material.Wood,
		parent = m,
	})
	local mirror = Builder.part({
		name = "Mirror",
		size = Vector3.new(4.2, 7.2, 0.1),
		cframe = CFrame.new(at(-36, 5, -D / 2 + 1.45)),
		color = "#9aa4a8",
		material = Enum.Material.Glass,
		reflectance = 0.5,
		parent = m,
	})
	mirrorFrame:SetAttribute("Decor", "Mirror")
	prompt(mirror, "Mirror", "Customize", "Mirror")
	interact.Mirror = mirror

	-- stash lockers
	for i = 0, 4 do
		local locker = Builder.block(
			m,
			at(-24 + i * 2.6, 0, -D / 2 + 2),
			Vector3.new(2.4, 7, 2.2),
			"#3c4640",
			Enum.Material.Metal
		)
		if i == 2 then
			prompt(locker, "Stash", "Open", "Stash")
			interact.Stash = locker
			Builder.label(locker, Enum.NormalId.Back, "STASH", { color = "#c9c5b9", ppm = 20 })
		end
	end

	-- stations along the north wall
	for i, st in HideoutBuilder.STATIONS do
		local x = -6 + (i - 1) * 9
		local block =
			Builder.block(m, at(x, 0, -D / 2 + 1 + st.size.Z / 2), st.size, st.color, Enum.Material.Metal)
		local plate = Builder.part({
			name = "Plate",
			size = Vector3.new(6, 1.2, 0.1),
			cframe = CFrame.new(at(x, 8, -D / 2 + 1.1)),
			color = "#1d1e1e",
			material = Enum.Material.Metal,
			parent = m,
		})
		Builder.label(plate, Enum.NormalId.Back, st.name, { color = "#b8742a", ppm = 40 })
		local p = prompt(block, "Station", "Inspect", st.name)
		p:SetAttribute("StationId", st.id)
		interact["Station_" .. st.id] = block
	end

	-- trophy shelf & rec area (south-west)
	local trophy = Builder.block(
		m,
		at(-40, 0, D / 2 - 1.5),
		Vector3.new(10, 6, 1.5),
		"#3e3226",
		Enum.Material.WoodPlanks
	)
	local tp = prompt(trophy, "Station", "Inspect", "TROPHY DISPLAY")
	tp:SetAttribute("StationId", "trophies")
	interact.Station_trophies = trophy
	Builder.block(m, at(-24, 0, 18), Vector3.new(8, 1.6, 3), "#4a3a30", Enum.Material.Fabric)
	Builder.block(m, at(-24, 1.6, 19.2), Vector3.new(8, 1.6, 0.6), "#4a3a30", Enum.Material.Fabric)
	local table_ =
		Builder.block(m, at(-24, 0, 13), Vector3.new(4, 1.8, 2.4), "#3e3226", Enum.Material.WoodPlanks)
	local rp = prompt(table_, "Station", "Inspect", "RECREATION")
	rp:SetAttribute("StationId", "recreation")
	interact.Station_recreation = table_

	-- trader counter (FREEPAW)
	local counter =
		Builder.block(m, at(6, 0, D / 2 - 7), Vector3.new(12, 3.4, 2), "#3a2e24", Enum.Material.WoodPlanks)
	prompt(counter, "Trader", "Trade", "LEDGER - FREEPAW")
	interact.Trader = counter
	local sign = Builder.part({
		name = "TraderSign",
		size = Vector3.new(10, 2, 0.1),
		cframe = CFrame.new(at(6, 9, D / 2 - 1.1)),
		color = "#1d1e1e",
		parent = m,
	})
	Builder.label(sign, Enum.NormalId.Front, "FREEPAW EXCHANGE", { color = "#b8742a", ppm = 40 })

	-- deploy hatch (east)
	local door = Builder.part({
		name = "BlastDoor",
		size = Vector3.new(1, 11, 10),
		cframe = CFrame.new(at(W / 2 - 1.6, 5.5, 0)),
		color = "#33342f",
		material = Enum.Material.DiamondPlate,
		parent = m,
	})
	Builder.label(door, Enum.NormalId.Left, "EXPEDITION", { color = "#b8742a", ppm = 30 })
	prompt(door, "Deploy", "Begin Expedition", "Blast Door")
	interact.Deploy = door
	Builder.light(door, "#b8742a", 0.8, 12, false)

	-- posters
	poster(
		m,
		CFrame.new(at(-10, 6, D / 2 - 1.05)),
		"THE SECURE POUCH\nCOMES HOME.\nEVERYTHING ELSE\nIS A LOAN.",
		4,
		5
	)
	poster(
		m,
		CFrame.new(at(30, 6, -D / 2 + 1.05)) * CFrame.Angles(0, math.pi, 0),
		"DO NOT TRUST\nHELIX",
		3.5,
		4
	)
	poster(
		m,
		CFrame.new(at(W / 2 - 1.05, 6, 12)) * CFrame.Angles(0, math.pi / 2, 0),
		"EXTRACT OR\nDON'T COME BACK",
		4,
		4
	)

	-- test range (south annex) ---------------------------------------------
	local rx0, rx1 = W / 2 - 34, W / 2 - 16
	local rz0, rz1 = D / 2, D / 2 + 95
	local range = Builder.model("TestRange", m)
	local rcx = (rx0 + rx1) / 2
	Builder.part({
		name = "Floor",
		size = Vector3.new(rx1 - rx0 + 4, 2, rz1 - rz0),
		cframe = CFrame.new(at(rcx, -1, (rz0 + rz1) / 2)),
		color = "#46443f",
		parent = range,
	})
	Builder.part({
		name = "Ceiling",
		size = Vector3.new(rx1 - rx0 + 4, 2, rz1 - rz0),
		cframe = CFrame.new(at(rcx, H + 1, (rz0 + rz1) / 2)),
		color = "#3a3936",
		parent = range,
	})
	Builder.wall(range, at(rx0, 0, rz0), at(rx0, 0, rz1), O.Y, H, 2, wallC, Enum.Material.Concrete)
	Builder.wall(range, at(rx1, 0, rz1), at(rx1, 0, rz0), O.Y, H, 2, wallC, Enum.Material.Concrete)
	Builder.wall(range, at(rx0, 0, rz1), at(rx1, 0, rz1), O.Y, H, 4, "#3a3530", Enum.Material.WoodPlanks)
	Builder.block(
		range,
		at(rcx, 0, rz0 + 8),
		Vector3.new(rx1 - rx0 - 2, 3.2, 1.4),
		"#4a3e30",
		Enum.Material.WoodPlanks
	)
	for z = rz0 + 10, rz1 - 8, 18 do
		Builder.tubeLight(range, at(rcx, H - 0.4, z), false, 1.2)
	end
	local rsign = Builder.part({
		name = "RangeSign",
		size = Vector3.new(14, 2, 0.1),
		cframe = CFrame.new(at(rcx, 11, rz0 + 0.2)),
		color = "#1d1e1e",
		parent = range,
	})
	Builder.label(
		rsign,
		Enum.NormalId.Back,
		"TEST RANGE - DUMMIES REPORT DAMAGE",
		{ color = "#c9c5b9", ppm = 40 }
	)
	local dummySpots: { CFrame } = {}
	for i, z in { rz0 + 30, rz0 + 50, rz0 + 75 } do
		local x = rcx + ({ -4, 3, -1 })[i]
		table.insert(dummySpots, CFrame.lookAt(at(x, 3, z), at(x, 3, rz0)))
	end
	for x = rx0 + 3, rx1 - 3, 4 do
		Builder.block(range, at(x, 0, rz1 - 4), Vector3.new(2.4, 3.4, 0.4), "#2a2c2c", Enum.Material.Metal)
	end

	return {
		origin = O,
		spawn = spawn.CFrame * CFrame.new(0, 3, 0),
		traderSpot = CFrame.lookAt(at(6, 3, D / 2 - 4), at(6, 3, 0)),
		traderCounter = counter,
		dummySpots = dummySpots,
		interactables = interact,
	}
end

return HideoutBuilder
