ITEM.name = "Lockpick"
ITEM.description = "A thin steel pick for working pin locks. Fragile: it snaps if you force the cylinder at the wrong angle."
ITEM.category = "Tools"
ITEM.model = Model("models/hello neighbor/alpha props/lockpick.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.weight = 0.05
ITEM.price = 25

-- right-click -> Use while looking at a locked door starts the minigame.
ITEM.functions.Use = {
	name = "Pick Lock",
	tip = "Use on a locked door to start picking.",
	icon = "icon16/lock_open.png",
	OnRun = function(item)
		local client = item.player

		if (IsValid(client) and ix.lockpick and ix.lockpick.Start) then
			ix.lockpick.Start(client, item)
		end

		-- the pick is only consumed when it breaks, not on use
		return false
	end,
	OnCanRun = function(item)
		local client = item.player

		return IsValid(client) and client:GetCharacter() != nil
	end
}