-- junk item base (desolation-survival). empty containers and wrappers
-- left behind when a consumable is fully eaten/drunk. junk has no use
-- function: it can be carried, dropped, stored or sold, nothing else.
--
--   ITEM.name = "Metal Can"
--   ITEM.model = Model("models/props_junk/garbage_metalcan002a.mdl")
--   ITEM.base = "base_junk"
--
-- consumables point at their leftover with ITEM.junk = "uniqueID" (and
-- optionally ITEM.junkSkin). the consumable base swaps the item for its
-- junk when the last portion is consumed, if the junk fits in inventory.

ITEM.name = "Junk"
ITEM.description = "A piece of worthless junk."
ITEM.category = "Junk"
ITEM.model = Model("models/props_junk/garbage_metalcan002a.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.price = 0

-- optional model variants: list of models this junk can appear as. each
-- instance picks one at random and keeps it forever (stored in item data).
-- items linked to consumables should NOT use variants -- their leftover
-- model must match what was consumed.
ITEM.modelVariants = nil

-- assign a variant if this instance doesn't have one yet. called from
-- OnInstanced AND lazily from GetModel: the framework's Instance() runs
-- the inventory callback (which networks the item to clients) BEFORE
-- OnInstanced, so a variant assigned only in OnInstanced can miss the
-- initial sync. the lazy path guarantees every instance resolves a
-- variant on both realms regardless of hook timing.
function ITEM:EnsureVariant()
	-- only the server assigns variants; clients read the synced value.
	-- assigning on the client too would roll a different random index
	-- before the server's data arrives and cause a model flicker/mismatch.
	if (!SERVER) then
		return
	end

	local variants = self.modelVariants

	if (!variants or #variants <= 1 or self:GetData("variant") != nil) then
		return
	end

	local index = math.random(#variants)

	-- persist + sync (noCheckEntity: the world entity may not exist yet)
	self:SetData("variant", index, nil, nil, true)
end

if (SERVER) then
	function ITEM:OnInstanced(invID, x, y)
		self:EnsureVariant()
	end
end

function ITEM:GetModel()
	local variants = self.modelVariants

	if (variants and #variants > 0) then
		self:EnsureVariant()

		local index = math.Clamp(self:GetData("variant", 1), 1, #variants)

		return variants[index]
	end

	return self.model
end
