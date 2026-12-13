--!strict
-- First-person weapon handling: viewmodel with sway/recoil, semi/auto fire,
-- aim-down-sights, reload, mag check, local tracers, and effects for other
-- shooters. The server re-validates every shot; ammo shown here is a local
-- prediction that is corrected by the next profile sync.
--
--   LMB fire | RMB aim | R reload | T check magazine

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Species = require(Shared.Species)
local WeaponModel = require(Shared.WeaponModel)

local Client = script.Parent.Parent
local Fx = require(Client.Lib.Fx)
local Root = require(Client.UI.Root)
local State = require(Client.Lib.State)
local HUD = require(script.Parent.HUD)

local Weapon = {}
Weapon.priority = 40

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local rng = Random.new()

local equippedUid: string? = nil
local equippedDef: Items.ItemDef? = nil
local predictedAmmo = 0
local viewmodel: Model? = nil
local triggerHeld = false
local nextShotAt = 0
local pendingRecoil = Vector2.zero
local kick = 0
local swayLast = CFrame.identity
local adsBlend = 0
local lastShotAt = 0

local HIP = CFrame.new(0.55, -0.55, -1.35)
local ADS = CFrame.new(0, -0.3, -1.05)

local function alive(): boolean
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function canAct(): boolean
	return State.flags.entered
		and not State.flags.scriptedCamera
		and not Root.isMenuOpen()
		and alive()
		and equippedDef ~= nil
end

local function buildViewmodel(itemId: string)
	if viewmodel then
		viewmodel:Destroy()
		viewmodel = nil
	end
	local model = WeaponModel.build(itemId)
	if not model or not model.PrimaryPart then
		return
	end
	local body = model.PrimaryPart :: BasePart
	local profile = State.profile
	local furHex = Species.FUR_PALETTE[if profile then profile.appearance.fur else 1]
		or Species.FUR_PALETTE[1]
	local outfitHex = Species.OUTFIT_PALETTE[if profile then profile.appearance.outfit else 1]
		or Species.OUTFIT_PALETTE[1]
	local function limb(offset: CFrame, size: Vector3, hex: string, round: boolean)
		local p = Instance.new("Part")
		p.Size = size
		p.Color = Color3.fromHex(hex)
		p.Material = Enum.Material.Fabric
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.Massless = true
		p.CastShadow = false
		p.CFrame = body.CFrame * offset
		if round then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		local w = Instance.new("WeldConstraint")
		w.Part0 = body
		w.Part1 = p
		w.Parent = p
		p.Parent = model
	end
	local len = body.Size.Z
	limb(CFrame.new(0.02, -0.32, 0.15), Vector3.new(0.3, 0.34, 0.36), furHex, true) -- trigger paw
	limb(
		CFrame.new(0.12, -0.42, 0.65) * CFrame.Angles(math.rad(-30), 0, 0),
		Vector3.new(0.32, 0.32, 0.9),
		outfitHex,
		false
	) -- right sleeve
	limb(CFrame.new(-0.05, -0.22, -len * 0.55), Vector3.new(0.3, 0.3, 0.36), furHex, true) -- support paw
	limb(
		CFrame.new(-0.35, -0.4, -len * 0.2) * CFrame.Angles(math.rad(-20), math.rad(-35), 0),
		Vector3.new(0.32, 0.32, 1.1),
		outfitHex,
		false
	) -- left sleeve
	model.Parent = camera
	viewmodel = model
end

local function refreshEquipped()
	local profile = State.profile
	local item = profile and profile.gear.slots.weapon
	if not item then
		equippedUid, equippedDef = nil, nil
		if viewmodel then
			viewmodel:Destroy()
			viewmodel = nil
		end
		return
	end
	predictedAmmo = item.a or 0
	if item.uid ~= equippedUid then
		equippedUid = item.uid
		equippedDef = Items.get(item.id)
		buildViewmodel(item.id)
	end
end

local function spreadDir(dir: Vector3, degrees: number): Vector3
	if degrees <= 0 then
		return dir
	end
	local cf = CFrame.lookAt(Vector3.zero, dir)
	local a = rng:NextNumber() * math.pi * 2
	local r = math.rad(degrees) * math.sqrt(rng:NextNumber())
	return (cf * CFrame.Angles(math.cos(a) * r, math.sin(a) * r, 0)).LookVector
end

local function muzzlePosition(): Vector3
	local body = viewmodel and viewmodel.PrimaryPart
	local muzzle = body and body:FindFirstChild("Muzzle") :: Attachment?
	return if muzzle then muzzle.WorldPosition else camera.CFrame.Position + camera.CFrame.LookVector * 2
end

local function tryFire()
	local def = equippedDef
	local w = def and def.weapon
	if not def or not w or not canAct() then
		return
	end
	local now = os.clock()
	if now < nextShotAt or now < State.flags.busyUntil or State.flags.sprinting then
		return
	end
	local inRaid = State.inRaid()
	if inRaid and predictedAmmo <= 0 then
		HUD.notify("Click.", "warn")
		nextShotAt = now + 0.3
		triggerHeld = false
		return
	end
	nextShotAt = now + 60 / w.rpm
	lastShotAt = now
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	local moving = hum and hum.MoveDirection.Magnitude > 0.1
	local spread = w.spread
		* (if State.flags.ads then 0.25 else 1)
		* (if moving then 1.6 else 1)
		* (if State.flags.crouching then 0.8 else 1)
	local origin = camera.CFrame.Position
	local dir = if w.pellets then camera.CFrame.LookVector else spreadDir(camera.CFrame.LookVector, spread)
	Net.send("Fire", origin, dir)
	if inRaid then
		predictedAmmo -= 1
	end

	-- local effects (server result arrives as hit markers)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character :: Instance, camera }
	local muzzle = muzzlePosition()
	for i = 1, (w.pellets or 1) do
		local d = if w.pellets then spreadDir(dir, w.spread) else dir
		local result = workspace:Raycast(origin, d * w.range, params)
		local hitPos = if result then result.Position else origin + d * w.range
		if i <= 3 then
			Fx.tracer(muzzle, hitPos)
		end
		if result then
			Fx.impact(hitPos)
		end
	end
	Fx.flash(muzzle)
	Fx.sound(
		if w.pellets then "Gunshot_Shotgun" elseif def.w >= 3 then "Gunshot_Rifle" else "Gunshot_Pistol",
		nil,
		0.9
	)

	local mult = if State.flags.ads then 0.65 else 1
	pendingRecoil += Vector2.new(w.recoil * mult, (rng:NextNumber() - 0.5) * w.recoil * 0.6 * mult)
	kick = math.min(kick + 0.08 + w.recoil * 0.02, 0.4)
	if not w.auto then
		triggerHeld = false
	end
end

local function magCheck()
	local def = equippedDef
	local w = def and def.weapon
	if not def or not w then
		return
	end
	if not State.inRaid() then
		HUD.notify(def.name .. " - range ammo", "info")
		return
	end
	local frac = predictedAmmo / w.mag
	local text = if frac >= 1
		then "Full"
		elseif frac >= 0.8 then "Nearly full"
		elseif frac >= 0.45 then "About half"
		elseif frac >= 0.2 then "Less than half"
		elseif frac > 0 then "Almost empty"
		else "Empty"
	HUD.notify(def.name .. " - " .. text, "info")
end

function Weapon.init()
	State.ProfileChanged:Connect(refreshEquipped)
	Root.MenuChanged:Connect(function(open)
		if open then
			triggerHeld = false
			State.flags.ads = false
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = true
			tryFire()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			if canAct() then
				State.flags.ads = true
			end
		elseif input.KeyCode == Enum.KeyCode.R then
			if canAct() and equippedDef and equippedDef.weapon and predictedAmmo < equippedDef.weapon.mag then
				Net.send("Reload")
			end
		elseif input.KeyCode == Enum.KeyCode.T then
			magCheck()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			triggerHeld = false
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 then
			State.flags.ads = false
		end
	end)

	Net.listen("WeaponFx", function(shooter: Player?, origin: Vector3, hits: { Vector3 }, weaponId: string)
		if shooter == player then
			return
		end
		for i, hit in hits do
			if i <= 3 then
				Fx.tracer(origin, hit)
			end
			Fx.impact(hit)
		end
		Fx.flash(origin)
		local def = Items.get(weaponId)
		local key = if def
				and def.weapon
				and def.weapon.pellets
			then "Gunshot_Shotgun"
			elseif def and def.w >= 3 then "Gunshot_Rifle"
			else "Gunshot_Pistol"
		Fx.sound(key, origin, 1)
	end)
end

function Weapon.start()
	RunService:BindToRenderStep("STRAYLINE_Weapon", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		if triggerHeld and equippedDef and equippedDef.weapon and equippedDef.weapon.auto then
			tryFire()
		end
		if State.flags.sprinting then
			State.flags.ads = false
		end

		-- recoil: apply pending kick to the real camera over a few frames
		if pendingRecoil.Magnitude > 0.001 then
			local step = pendingRecoil * math.clamp(dt * 22, 0, 1)
			pendingRecoil -= step
			camera.CFrame *= CFrame.Angles(math.rad(step.X), math.rad(step.Y), 0)
		end
		kick = math.max(0, kick - dt * 1.6)

		-- FOV for aiming
		adsBlend += ((if State.flags.ads then 1 else 0) - adsBlend) * math.clamp(dt * 14, 0, 1)
		local zoomFov = if equippedDef and equippedDef.id == "rifle_m91" then 42 else 56
		if not State.flags.scriptedCamera then
			camera.FieldOfView = 72 + (zoomFov - 72) * adsBlend
		end

		local vm = viewmodel
		if not vm then
			return
		end
		local show = canAct() and player.CameraMode == Enum.CameraMode.LockFirstPerson
		if not show then
			vm.Parent = nil
			return
		end
		vm.Parent = camera
		-- sway from mouse movement
		local delta = UserInputService:GetMouseDelta()
		local swayTarget = CFrame.Angles(
			math.rad(math.clamp(-delta.Y * 0.06, -4, 4)),
			math.rad(math.clamp(-delta.X * 0.06, -4, 4)),
			0
		)
		swayLast = swayLast:Lerp(swayTarget, math.clamp(dt * 8, 0, 1))
		local base = HIP:Lerp(ADS, adsBlend)
		local busy = os.clock() < State.flags.busyUntil
		local dip = if busy
			then CFrame.new(0, -0.35, 0.2) * CFrame.Angles(math.rad(-25), 0, math.rad(15))
			else CFrame.identity
		local sprint = if State.flags.sprinting
			then CFrame.new(0.1, -0.2, 0.1) * CFrame.Angles(math.rad(-15), math.rad(35), 0)
			else CFrame.identity
		local recoilCf = CFrame.new(0, 0, kick) * CFrame.Angles(math.rad(kick * 12), 0, 0)
		vm:PivotTo(camera.CFrame * base * swayLast * dip * sprint * recoilCf)
		if os.clock() - lastShotAt > 0.5 and predictedAmmo < 0 then
			predictedAmmo = 0
		end
	end)
end

return Weapon
