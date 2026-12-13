--!strict
-- FREEPAW trader: buy from a fixed catalogue into the stash, sell stash items
-- for scrip. Hideout only, within reach of the counter. All prices come from
-- server data; the client sends only an offer id or an item uid.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Guard = require(Shared.Util.Guard)
local Items = require(Shared.Items)
local Net = require(Shared.Net)
local Progression = require(Shared.Util.Progression)
local TraderCatalog = require(Shared.TraderCatalog)

local Server = script.Parent.Parent
local InvOps = require(Server.Lib.InvOps)
local Sessions = require(Server.Lib.Sessions)
local PlayerData = require(script.Parent.PlayerData)
local World = require(script.Parent.World)

local Trader = {}
Trader.priority = 55

local offersById: { [string]: TraderCatalog.Offer } = {}
for _, offer in TraderCatalog.offers do
	offersById[offer.id] = offer
end

local function nearCounter(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	return (root.Position - World.hideout().traderCounter.Position).Magnitude <= Config.INTERACT_RANGE + 4
end

function Trader.sellPrice(itemId: string, n: number, durability: number?): number
	return math.floor(Items.valueOf(itemId, n, durability) * TraderCatalog.sellMultiplier)
end

local function onBuy(player: Player, offerId: unknown)
	if not Guard.str(offerId, 32) then
		return
	end
	local offer = offersById[offerId :: string]
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not offer or not profile or not session or session.mode ~= "hideout" or not nearCounter(player) then
		return
	end
	if Progression.levelFromXp(profile.xp) < offer.minLevel then
		Net.fire("Notify", player, `Ledger won't sell that until you're level {offer.minLevel}.`, "warn")
		return
	end
	if profile.scrip < offer.price then
		Net.fire("Notify", player, "Not enough scrip.", "warn")
		return
	end
	local item = InvOps.newItem(offer.item, offer.n, { a = 0 })
	local left = InvOps.store(profile.stash, Config.STASH_W, Config.STASH_H, item)
	if left > 0 then
		if left < offer.n then
			-- partially merged into stacks: undo is messy, so charge pro-rata and say so
			local delivered = offer.n - left
			local cost = math.ceil(offer.price * delivered / offer.n)
			profile.scrip -= cost
			Net.fire("Notify", player, `Stash full - received {delivered} of {offer.n}.`, "warn")
			PlayerData.markDirty(player)
		else
			Net.fire("Notify", player, "Stash full.", "warn")
		end
		return
	end
	profile.scrip -= offer.price
	profile.traderRep[TraderCatalog.traderId] = (profile.traderRep[TraderCatalog.traderId] or 0)
		+ offer.price / 100000
	PlayerData.markDirty(player)
end

local function onSell(player: Player, uid: unknown)
	if not Guard.str(uid, 64) then
		return
	end
	local profile = PlayerData.get(player)
	local session = Sessions.get(player)
	if not profile or not session or session.mode ~= "hideout" or not nearCounter(player) then
		return
	end
	local index = InvOps.indexOf(profile.stash, uid :: string)
	if not index then
		return
	end
	local item = profile.stash[index]
	local price = Trader.sellPrice(item.id, item.n, item.d)
	table.remove(profile.stash, index)
	profile.scrip += price
	profile.traderRep[TraderCatalog.traderId] = (profile.traderRep[TraderCatalog.traderId] or 0)
		+ price / 200000
	PlayerData.markDirty(player)
end

function Trader.init()
	Net.on("TraderBuy", onBuy)
	Net.on("TraderSell", onSell)
end

return Trader
