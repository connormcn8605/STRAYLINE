--!strict
-- Local atmosphere: flickering fluorescent tubes and street lamps, a warmer
-- grade and no fog inside the hideout, ambient sound beds (when audio ids
-- are configured), and a darker, colder grade at night.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local Client = script.Parent.Parent
local State = require(Client.Lib.State)

local Atmosphere = {}
Atmosphere.priority = 85

local HIDEOUT_X = 2000 -- hideout lives far along +X (see HideoutBuilder.ORIGIN)

local OUTDOOR_BEDS: { [string]: number } = { AmbientWind = 0.35, AmbientIndustrial = 0.25 }

local flickers: { [PointLight]: { base: number, nextAt: number } } = {}
local beds: { [string]: Sound } = {}
local rng = Random.new()

local function track(light: Instance)
	if light:IsA("PointLight") then
		flickers[light] = { base = light.Brightness, nextAt = 0 }
	end
end

local function bed(key: string): Sound?
	local id = Config.SOUNDS[key]
	if not id or id == "" then
		return nil
	end
	local s = beds[key]
	if not s then
		local snd = Instance.new("Sound")
		snd.SoundId = id
		snd.Looped = true
		snd.Volume = 0
		snd.Parent = workspace.CurrentCamera
		snd:Play()
		beds[key] = snd
		s = snd
	end
	return s
end

function Atmosphere.init()
	for _, light in CollectionService:GetTagged("FlickerLight") do
		track(light)
	end
	CollectionService:GetInstanceAddedSignal("FlickerLight"):Connect(track)
	CollectionService:GetInstanceRemovedSignal("FlickerLight"):Connect(function(light)
		flickers[light :: PointLight] = nil
	end)
end

function Atmosphere.start()
	local player = Players.LocalPlayer
	local atmosphere = Lighting:WaitForChild("Atmosphere", 10) :: Atmosphere?
	local grade = Lighting:WaitForChild("Grade", 10) :: ColorCorrectionEffect?
	local outsideDensity = if atmosphere then atmosphere.Density else 0.4

	-- flicker at ~12 Hz
	task.spawn(function()
		while true do
			task.wait(1 / 12)
			local now = os.clock()
			for light, f in flickers do
				if now >= f.nextAt then
					local r = rng:NextNumber()
					if r < 0.08 then
						light.Brightness = 0
						f.nextAt = now + rng:NextNumber() * 0.25
					elseif r < 0.12 then
						light.Brightness = f.base * 0.3
						f.nextAt = now + 0.05
					else
						light.Brightness = f.base
						f.nextAt = now + rng:NextNumber() * 2.5
					end
				end
			end
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local inHideout = root ~= nil and root.Position.X > HIDEOUT_X
		local k = math.clamp(dt * 2, 0, 1)
		if atmosphere then
			local target = if inHideout then 0 else outsideDensity
			atmosphere.Density += (target - atmosphere.Density) * k
		end
		if grade then
			local clock = Lighting.ClockTime
			local night = if clock < 5.5 or clock > 19.5
				then 1
				elseif clock < 7 then (7 - clock) / 1.5
				elseif clock > 18 then (clock - 18) / 1.5
				else 0
			local targetSat = if inHideout then -0.2 else -0.38 - night * 0.15
			local targetTint = if inHideout
				then Color3.fromRGB(240, 228, 212)
				else Color3.fromRGB(222, 230, 236):Lerp(Color3.fromRGB(170, 185, 210), night)
			grade.Saturation += (targetSat - grade.Saturation) * k
			grade.TintColor = grade.TintColor:Lerp(targetTint, k)
		end
		local outside = State.flags.entered and not inHideout
		for key, vol in OUTDOOR_BEDS do
			local s = bed(key)
			if s then
				s.Volume += ((if outside then vol else 0) - s.Volume) * k
			end
		end
		local h = bed("AmbientHideout")
		if h then
			h.Volume += ((if inHideout and State.flags.entered then 0.3 else 0) - h.Volume) * k
		end
	end)
end

return Atmosphere
