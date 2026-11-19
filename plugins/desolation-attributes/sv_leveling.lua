-- desolation attribute leveling: server mechanics.
-- Stamina levels by running (raises max stamina), Strength by melee swings
-- (raises melee damage), Endurance by taking damage (raises damage resistance).
-- XP/level math lives in sh_leveling.lua; this file wires the activities and
-- takes over the relevant hooks from the base stamina/strength plugins so the
-- effects are not double-counted.

local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- configuration
-- ---------------------------------------------------------------------------
ix.config.Add("attrLevelBaseXP", 100, "XP needed to go from attribute level 0 to 1.", nil, {
	data = {min = 1, max = 10000},
	category = "desolation"
})

ix.config.Add("attrLevelGrowth", 1.15, "How much more XP each successive attribute level needs (1.15 = 15% more per level).", nil, {
	data = {min = 1, max = 2, decimals = 2},
	category = "desolation"
})

ix.config.Add("attrStaminaXPPerSecond", 2, "Stamina XP gained per second of sprinting.", nil, {
	data = {min = 0, max = 100, decimals = 1},
	category = "desolation"
})

ix.config.Add("attrStaminaMaxBonus", 2, "Extra maximum stamina per Stamina level.", nil, {
	data = {min = 0, max = 20, decimals = 1},
	category = "desolation"
})

ix.config.Add("attrStrengthXPPerSwing", 3, "Strength XP gained per melee swing (hits or misses).", nil, {
	data = {min = 0, max = 100, decimals = 1},
	category = "desolation"
})

ix.config.Add("attrStrengthDamageBonus", 0.5, "Extra melee damage per Strength level.", nil, {
	data = {min = 0, max = 10, decimals = 2},
	category = "desolation"
})

ix.config.Add("attrEnduranceXPPerDamage", 0.5, "Endurance XP gained per point of damage taken.", nil, {
	data = {min = 0, max = 100, decimals = 2},
	category = "desolation"
})

ix.config.Add("attrEnduranceResistPerLevel", 0.005, "Damage resistance fraction per Endurance level (0.005 = 0.5% per level).", nil, {
	data = {min = 0, max = 0.05, decimals = 4},
	category = "desolation"
})

-- ---------------------------------------------------------------------------
-- helpers
-- ---------------------------------------------------------------------------
local function GetMaxStamina(character)
	return 100 + character:GetAttribute("stm", 0) * ix.config.Get("attrStaminaMaxBonus", 2)
end

local meleeHoldTypes = {melee = true, fist = true, knife = true}

local function IsMeleeWeapon(weapon)
	if (!IsValid(weapon)) then
		return false
	end

	if (weapon:GetClass() == "ix_hands") then
		return true
	end

	local holdType = weapon.GetHoldType and weapon:GetHoldType() or nil

	if (holdType and meleeHoldTypes[holdType]) then
		return true
	end

	local class = weapon:GetClass()

	for _, itemTable in pairs(ix.item.list) do
		if (itemTable.class == class and itemTable.weaponCategory == "melee") then
			return true
		end
	end

	return false
end

-- ---------------------------------------------------------------------------
-- take over the base plugins' hooks so effects are not double-counted.
-- the stamina plugin's endurance drain reduction and the strength plugin's
-- punch damage/training are replaced by the desolation versions below.
-- ---------------------------------------------------------------------------
function PLUGIN:OnLoaded()
	local staminaPlugin = ix.plugin.Get("stamina")
	local strengthPlugin = ix.plugin.Get("strength")

	if (staminaPlugin) then
		staminaPlugin.AdjustStaminaOffset = nil
	end

	if (strengthPlugin) then
		strengthPlugin.GetPlayerPunchDamage = nil
		strengthPlugin.PlayerThrowPunch = nil
	end
end

-- ---------------------------------------------------------------------------
-- stamina: running raises max stamina.
-- own stamina loop (the base plugin clamps to a hardcoded 100); we clamp to
-- the character's raised cap and grant stamina XP while sprinting.
-- ---------------------------------------------------------------------------
local function CalcStamina(client)
	local character = client:GetCharacter()

	if (!character or client:GetMoveType() == MOVETYPE_NOCLIP) then
		return
	end

	local maxStamina = GetMaxStamina(character)
	local walkSpeed = ix.config.Get("walkSpeed")
	local bSprinting = client:KeyDown(IN_SPEED)
		and client:GetVelocity():LengthSqr() >= (walkSpeed * walkSpeed)
		and client:OnGround()

	local offset

	if (bSprinting) then
		offset = -ix.config.Get("staminaDrain", 1)
	else
		offset = client:Crouching() and ix.config.Get("staminaCrouchRegeneration", 2) or ix.config.Get("staminaRegeneration", 1.75)
	end

	offset = hook.Run("AdjustStaminaOffset", client, offset) or offset

	local current = client:GetLocalVar("stm", 0)
	local value = math.Clamp(current + offset, 0, maxStamina)

	if (current != value) then
		client:SetLocalVar("stm", value)

		if (value == 0 and !client:GetNetVar("brth", false)) then
			client:SetNetVar("brth", true)
			hook.Run("PlayerStaminaLost", client)
		elseif (value >= maxStamina * 0.5 and client:GetNetVar("brth", false)) then
			client:SetNetVar("brth", nil)
			hook.Run("PlayerStaminaGained", client)
		end
	end

	if (bSprinting) then
		ix.attrLevel.AddXP(character, "stm", ix.config.Get("attrStaminaXPPerSecond", 2) * 0.25)
	end
end

function PLUGIN:PostPlayerLoadout(client)
	local uniqueID = "ixAttrStam" .. client:SteamID()

	timer.Create(uniqueID, 0.25, 0, function()
		if (!IsValid(client)) then
			timer.Remove(uniqueID)
			return
		end

		CalcStamina(client)
	end)
end

-- restore stamina against the raised cap on character load
function PLUGIN:PlayerLoadedCharacter(client, character)
	timer.Simple(0.5, function()
		if (IsValid(client) and client:GetCharacter() == character) then
			local maxStamina = GetMaxStamina(character)
			local stored = character:GetData("stamina", maxStamina)
			client:SetLocalVar("stm", math.Clamp(stored, 0, maxStamina))
		end
	end)
end

-- ---------------------------------------------------------------------------
-- strength: melee swings raise melee damage.
-- wrap melee weapons' PrimaryAttack so every swing grants XP, even into a wall.
-- ---------------------------------------------------------------------------
local function WrapWeapon(weapon)
	if (!IsValid(weapon) or weapon.ixAttrWrapped or !IsMeleeWeapon(weapon)) then
		return
	end

	local original = weapon.PrimaryAttack

	if (!isfunction(original)) then
		return
	end

	weapon.ixAttrWrapped = true

	weapon.PrimaryAttack = function(self, ...)
		local owner = self:GetOwner()

		if (SERVER and IsValid(owner) and owner:IsPlayer() and owner:GetCharacter()) then
			ix.attrLevel.AddXP(owner:GetCharacter(), "str", ix.config.Get("attrStrengthXPPerSwing", 3))
		end

		return original(self, ...)
	end
end

hook.Add("PlayerSwitchWeapon", "ixAttrStrengthWrap", function(client, oldWeapon, newWeapon)
	WrapWeapon(newWeapon)
end)

hook.Add("PlayerSpawn", "ixAttrStrengthWrapSpawn", function(client)
	timer.Simple(0.5, function()
		if (IsValid(client)) then
			WrapWeapon(client:GetActiveWeapon())
		end
	end)
end)

-- fists: strength bonus to punch damage (replaces the base strength plugin)
function PLUGIN:GetPlayerPunchDamage(client, damage, context)
	local character = client:GetCharacter()

	if (character) then
		context.damage = context.damage + character:GetAttribute("str", 0) * ix.config.Get("attrStrengthDamageBonus", 0.5)
	end
end

-- ---------------------------------------------------------------------------
-- endurance: taking damage raises damage resistance; strength adds melee dmg.
-- ---------------------------------------------------------------------------
hook.Add("EntityTakeDamage", "ixAttrEndurance", function(entity, damageInfo)
	if (!IsValid(entity) or !entity:IsPlayer() or !entity:Alive()) then
		return
	end

	local character = entity:GetCharacter()

	if (!character) then
		return
	end

	local damage = damageInfo:GetDamage()

	if (damage <= 0) then
		return
	end

	-- endurance XP from the damage taken (pre-resistance amount)
	ix.attrLevel.AddXP(character, "end", damage * ix.config.Get("attrEnduranceXPPerDamage", 0.5))

	-- damage resistance from endurance level
	local resistance = math.Clamp(character:GetAttribute("end", 0) * ix.config.Get("attrEnduranceResistPerLevel", 0.005), 0, 0.9)

	if (resistance > 0) then
		damageInfo:ScaleDamage(1 - resistance)
	end

	-- strength bonus to melee damage dealt by a player (fists already get it
	-- via GetPlayerPunchDamage, so skip the hands inflictor to avoid doubling)
	local attacker = damageInfo:GetAttacker()

	if (IsValid(attacker) and attacker:IsPlayer() and attacker:GetCharacter()) then
		local inflictor = damageInfo:GetInflictor()
		local bMelee = damageInfo:IsDamageType(DMG_CLUB) or damageInfo:IsDamageType(DMG_SLASH)
			or (IsValid(inflictor) and IsMeleeWeapon(inflictor))
		local bFists = IsValid(inflictor) and inflictor:GetClass() == "ix_hands"

		if (bMelee and !bFists) then
			local bonus = attacker:GetCharacter():GetAttribute("str", 0) * ix.config.Get("attrStrengthDamageBonus", 0.5)
			damageInfo:SetDamage(damageInfo:GetDamage() + bonus)
		end
	end
end)