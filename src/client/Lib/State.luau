--!strict
-- Client-side mirror of what the server has told us, plus local-only flags
-- that several controllers share (ADS, sprint, scripted camera...). Keeping
-- these here avoids controllers requiring each other in cycles.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)

local State = {}

State.profile = nil :: Types.ClientView?
State.raid = { mode = "hideout" } :: Types.RaidState
State.vitals = nil :: Types.Vitals?
State.container = nil :: Types.ContainerView?

State.flags = {
	ads = false,
	sprinting = false,
	crouching = false,
	scriptedCamera = false, -- title screen / mirror take over the camera
	busyUntil = 0, -- local estimate of reload/use actions
	entered = false, -- passed the title screen
}

State.ProfileChanged = Signal.new() :: Signal.Signal<Types.ClientView>
State.RaidChanged = Signal.new() :: Signal.Signal<Types.RaidState>
State.VitalsChanged = Signal.new() :: Signal.Signal<Types.Vitals>
State.ContainerChanged = Signal.new() :: Signal.Signal<Types.ContainerView?>
State.RaidEnded = Signal.new() :: Signal.Signal<Types.RaidResult>

local started = false

function State.init()
	if started then
		return
	end
	started = true
	Net.listen("ProfileSync", function(view: Types.ClientView)
		State.profile = view
		State.ProfileChanged:Fire(view)
	end)
	Net.listen("RaidState", function(raid: Types.RaidState)
		State.raid = raid
		State.RaidChanged:Fire(raid)
	end)
	Net.listen("Vitals", function(v: Types.Vitals)
		State.vitals = v
		State.VitalsChanged:Fire(v)
	end)
	Net.listen("ContainerSync", function(c: Types.ContainerView?)
		State.container = c
		State.ContainerChanged:Fire(c)
	end)
	Net.listen("RaidResult", function(r: Types.RaidResult)
		State.RaidEnded:Fire(r)
	end)
	Net.send("RequestSync")
end

function State.inRaid(): boolean
	return State.raid.mode == "raid"
end

return State
