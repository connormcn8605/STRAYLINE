--!strict
-- Routes ProximityPrompt triggers to the right screen using the prompt's
-- "Action" attribute (set by the world builders). Loot prompts are handled
-- by the server, which opens the container and syncs it to us.

local ProximityPromptService = game:GetService("ProximityPromptService")

local Client = script.Parent.Parent
local State = require(Client.Lib.State)
local Customization = require(script.Parent.Customization)
local Deploy = require(script.Parent.Deploy)
local HUD = require(script.Parent.HUD)
local Inventory = require(script.Parent.Inventory)
local Trader = require(script.Parent.Trader)

local Interaction = {}
Interaction.priority = 60

local STATION_TEXT: { [string]: string } = {
	generator = "Diesel generator. Powers everything else down here.",
	water = "Water purifier. Clean water without the trip topside.",
	workshop = "Workshop bench. Crafting and repairs.",
	medical = "Medical station. Faster healing between expeditions.",
	kitchen = "Kitchen. Turns rations into something better.",
	comms = "Comms set. Faction contracts come in over this.",
	trophies = "Trophy display. Things you carried home.",
	recreation = "Rec corner. The radio still plays the old station.",
}

function Interaction.init()
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if not State.flags.entered then
			return
		end
		local action = prompt:GetAttribute("Action")
		if action == "Stash" then
			Inventory.open()
		elseif action == "Mirror" then
			local mirror = prompt.Parent
			Customization.open(if mirror and mirror:IsA("BasePart") then mirror else nil)
		elseif action == "Trader" then
			Trader.open()
		elseif action == "Deploy" then
			Deploy.open()
		elseif action == "Station" then
			local id = prompt:GetAttribute("StationId") :: string?
			local level = if id and State.profile then State.profile.hideout[id] or 0 else 0
			HUD.notify(
				string.format(
					"%s  [LVL %d]  Upgrades arrive in a later build.",
					STATION_TEXT[id or ""] or "Station",
					level
				),
				"info"
			)
		end
	end)
end

return Interaction
