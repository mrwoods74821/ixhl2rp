ITEM.name = "Clothing"
ITEM.description = "A piece of clothing."
ITEM.category = "Clothing"
ITEM.model = "models/props_c17/suitcase001a.mdl"
ITEM.width = 1
ITEM.height = 1

-- marks items built on this base so the plugin can find them in inventories
ITEM.isClothing = true

-- one item per slot can be worn at a time (e.g. "head", "torso", "legs").
-- items sharing a slot replace each other; different slots layer together.
ITEM.slot = "clothing"

-- appearance changes applied while worn. all optional; combine freely.
--   bodyGroups: map of bodygroup name (or index) -> value
--   replacement: full model swap (a model path string)
--   skin: skin index to apply
--   subMaterials: map of material index (1-based) -> material path
ITEM.bodyGroups = nil
ITEM.replacement = nil
ITEM.skin = nil
ITEM.subMaterials = nil

-- inventory icon: green square while equipped; corner marks for hygiene
-- state (blue = soaking wet, orange = fresh from the dryer, brown = dirty)
if (CLIENT) then
	function ITEM:PaintOver(item, w, h)
		if (item:GetData("equip")) then
			surface.SetDrawColor(110, 255, 110, 100)
			surface.DrawRect(w - 14, h - 14, 8, 8)
		end

		if (ix.hygiene) then
			local wetness = ix.hygiene.GetWetness(item)

			if (wetness > 0) then
				-- blue mark, stronger the wetter it is
				surface.SetDrawColor(90, 160, 255, 80 + wetness * 1.5)
				surface.DrawRect(6, h - 14, 8, 8)
			elseif (ix.hygiene.IsFresh(item)) then
				surface.SetDrawColor(255, 190, 90, 160)
				surface.DrawRect(6, h - 14, 8, 8)
			else
				local dirt = ix.hygiene.GetDirt(item)

				if (dirt >= 10) then
					-- brown mark, stronger the dirtier it is
					surface.SetDrawColor(140, 100, 60, 60 + dirt * 1.6)
					surface.DrawRect(6, h - 14, 8, 8)
				end
			end
		end
	end
end

-- hygiene state shows in the name with graded levels: wetness first
-- (Soaking/Wet/Damp), then freshness, then dirt (Filthy/Dirty/Grimy/Worn).
function ITEM:GetName()
	local name = self.name

	if (ix.hygiene) then
		local wetness = ix.hygiene.GetWetness(self)

		if (wetness >= 75) then
			return name .. " (Soaking)"
		elseif (wetness >= 40) then
			return name .. " (Wet)"
		elseif (wetness >= 10) then
			return name .. " (Damp)"
		elseif (ix.hygiene.IsFresh(self)) then
			return name .. " (Fresh)"
		end

		local dirt = ix.hygiene.GetDirt(self)

		if (dirt >= 80) then
			return name .. " (Filthy)"
		elseif (dirt >= 50) then
			return name .. " (Dirty)"
		elseif (dirt >= 25) then
			return name .. " (Grimy)"
		elseif (dirt >= 10) then
			return name .. " (Worn)"
		end
	end

	return name
end

-- is another item already worn in this item's slot? returns that item or nil.
function ITEM:GetSlotConflict(client)
	local character = client:GetCharacter()

	if (!character or !character:GetInventory()) then
		return nil
	end

	for other, _ in character:GetInventory():Iter() do
		if (other.id != self.id and other.isClothing and other:GetData("equip") == true
			and (other.slot or "clothing") == (self.slot or "clothing")) then
			return other
		end
	end

	return nil
end

-- clothing sounds by slot: jacket foley for torso/legs, a small click for
-- glasses, inventory rustles for headwear and gloves. anything else falls
-- back to the jacket foley.
local clothingSounds = {
	torso = {
		"foley/inventory/choreo_foley_jacket1.wav",
		"foley/inventory/choreo_foley_jacket2.wav",
		"foley/inventory/choreo_foley_jacket3.wav"
	},
	legs = {
		"foley/inventory/choreo_foley_jacket1.wav",
		"foley/inventory/choreo_foley_jacket2.wav",
		"foley/inventory/choreo_foley_jacket3.wav"
	},
	eyes = {
		"foley/inventory/inv_move5.mp3"
	},
	head = {
		"foley/inventory/inv_move4.mp3",
		"foley/inventory/inv_move2.wav",
		"foley/inventory/inv_move3.wav"
	},
	hands = {
		"foley/inventory/inv_move4.mp3",
		"foley/inventory/inv_move2.wav",
		"foley/inventory/inv_move3.wav"
	}
}

local defaultSounds = clothingSounds.torso

local function PlayClothingSound(client, slot)
	if (IsValid(client)) then
		local sounds = clothingSounds[slot] or defaultSounds

		client:EmitSound(sounds[math.random(#sounds)], 75, 100, 0.5)
	end
end

function ITEM:Equip(client)
	-- one item per slot: unequip whatever currently occupies this slot
	local conflict = self:GetSlotConflict(client)

	if (conflict) then
		conflict:SetData("equip", false)
	end

	self:SetData("equip", true)
	ix.clothing.Reapply(client)
	PlayClothingSound(client, self.slot)

	if (isfunction(self.OnEquipped)) then
		self:OnEquipped(client)
	end
end

-- torso and legs must stay worn at all times: you can swap them for other
-- clothing, but never take them off entirely.
local alwaysWorn = {
	torso = true,
	legs = true
}

function ITEM:Unequip(client)
	if (alwaysWorn[self.slot]) then
		if (IsValid(client)) then
			client:Notify("You cannot be naked.")
		end

		return
	end

	self:SetData("equip", false)
	ix.clothing.Reapply(client)
	PlayClothingSound(client, self.slot)

	if (isfunction(self.OnUnequipped)) then
		self:OnUnequipped(client)
	end
end

-- optional per-item overrides
function ITEM:OnEquipped(client)
end

function ITEM:OnUnequipped(client)
end

function ITEM:CanEquipClothing(client)
	return true
end

ITEM.functions.Equip = {
	name = "equip",
	tip = "equipTip",
	icon = "icon16/tick.png",
	OnRun = function(item)
		local client = item.player

		item:Equip(client)

		return false
	end,
	OnCanRun = function(item)
		local client = item.player

		return !IsValid(item.entity) and IsValid(client) and item:GetData("equip") != true
			and item:CanEquipClothing(client)
			and hook.Run("CanPlayerEquipItem", client, item) != false
	end
}

ITEM.functions.Unequip = {
	name = "unequip",
	tip = "unequipTip",
	icon = "icon16/cross.png",
	OnRun = function(item)
		item:Unequip(item.player)

		return false
	end,
	OnCanRun = function(item)
		local client = item.player

		return !IsValid(item.entity) and IsValid(client) and item:GetData("equip") == true
			and hook.Run("CanPlayerUnequipItem", client, item) != false
	end
}

-- worn clothing can't be moved to another inventory until unequipped
function ITEM:CanTransfer(oldInventory, newInventory)
	if (newInventory and self:GetData("equip")) then
		return false
	end

	return true
end

-- dropping a worn item unequips it first
ITEM:Hook("drop", function(item)
	if (item:GetData("equip")) then
		-- torso/legs stay worn: refuse the drop outright
		if (alwaysWorn[item.slot]) then
			local character = ix.char.loaded[item.owner]
			local client = character and character:GetPlayer() or item:GetOwner()

			if (IsValid(client)) then
				client:Notify("You cannot be naked.")
			end

			return false
		end

		local character = ix.char.loaded[item.owner]
		local client = character and character:GetPlayer() or item:GetOwner()

		if (IsValid(client)) then
			item:Unequip(client)
		else
			item:SetData("equip", false)
		end
	end
end)

-- removed from the inventory entirely (deleted/traded): make sure it's off
function ITEM:OnRemoved()
	if (self.invID != 0 and self:GetData("equip")) then
		local client = self:GetOwner()

		if (IsValid(client)) then
			self:Unequip(client)
		else
			self:SetData("equip", false)
		end
	end
end
