local PLUGIN = PLUGIN

-- limb damage: Clockwork-style limb damage system with an F1 character
-- info display. part of the Desolation Survival plugin.

ix.config.Add("limbDamageSystem", true, "Whether or not the limb damage system is active.", nil, {
	category = "desolation"
})

ix.config.Add("limbDebug", false, "Log limb damage classification to the server console for debugging.", nil, {
	category = "desolation"
})

ix.limb = ix.limb or {}

-- Clockwork's bone -> hitgroup map (sh_limb.lua)
ix.limb.bones = {
	["ValveBiped.Bip01_R_UpperArm"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_R_Forearm"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_R_Hand"] = HITGROUP_RIGHTARM,
	["ValveBiped.Bip01_L_UpperArm"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_L_Forearm"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_L_Hand"] = HITGROUP_LEFTARM,
	["ValveBiped.Bip01_R_Thigh"] = HITGROUP_RIGHTLEG,
	["ValveBiped.Bip01_R_Calf"] = HITGROUP_RIGHTLEG,
	["ValveBiped.Bip01_R_Foot"] = HITGROUP_RIGHTLEG,
	["ValveBiped.Bip01_L_Thigh"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_L_Calf"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_L_Foot"] = HITGROUP_LEFTLEG,
	["ValveBiped.Bip01_Pelvis"] = HITGROUP_STOMACH,
	["ValveBiped.Bip01_Spine2"] = HITGROUP_CHEST,
	["ValveBiped.Bip01_Spine1"] = HITGROUP_CHEST,
	["ValveBiped.Bip01_Head1"] = HITGROUP_HEAD,
	["ValveBiped.Bip01_Neck1"] = HITGROUP_HEAD
}

ix.limb.names = {
	[HITGROUP_HEAD] = "Head",
	[HITGROUP_CHEST] = "Chest",
	[HITGROUP_STOMACH] = "Stomach",
	[HITGROUP_LEFTARM] = "Left Arm",
	[HITGROUP_RIGHTARM] = "Right Arm",
	[HITGROUP_LEFTLEG] = "Left Leg",
	[HITGROUP_RIGHTLEG] = "Right Leg"
}

-- Clockwork's health -> color ramp (sh_limb.lua GetColor)
function ix.limb.GetColor(health)
	if (health > 75) then
		return Color(166, 243, 76)
	elseif (health > 50) then
		return Color(233, 225, 94)
	elseif (health > 25) then
		return Color(233, 173, 94)
	else
		return Color(222, 57, 57)
	end
end

-- health -> condition word for the status tooltip. fine-grained bands so
-- even light weapon damage registers a visible change (a pistol hit does
-- ~16 limb damage). survival conditions (bleeding, infected, etc.) prepend
-- in the tooltip separately.
function ix.limb.GetStatusWord(health)
	if (health >= 100) then
		return "Healthy"
	elseif (health >= 90) then
		return "Scratched"
	elseif (health >= 75) then
		return "Bruised"
	elseif (health >= 50) then
		return "Wounded"
	elseif (health >= 25) then
		return "Injured"
	elseif (health > 0) then
		return "Mangled"
	else
		return "Destroyed"
	end
end

function ix.limb.BoneToHitGroup(bone)
	return ix.limb.bones[bone] or HITGROUP_CHEST
end

if (SERVER) then
	-- damage stored per hitgroup on the character (0-100). helix's
	-- character:SetData persists it and replicates it to the owning
	-- client, so no custom net messages are needed.
	function ix.limb.TakeDamage(client, hitGroup, damage)
		if (!ix.config.Get("limbDamageSystem", true)) then
			return
		end

		local character = client:GetCharacter()

		if (!character or !ix.limb.names[hitGroup]) then
			return
		end

		local stored = character:GetData("limbDamage", {})
		stored[hitGroup] = math.min((stored[hitGroup] or 0) + math.ceil(damage), 100)
		character:SetData("limbDamage", stored)

		hook.Run("PlayerLimbTakeDamage", client, hitGroup, damage)
	end

	function ix.limb.HealDamage(client, hitGroup, amount)
		local character = client:GetCharacter()

		if (!character) then
			return
		end

		local stored = character:GetData("limbDamage", {})

		if (stored[hitGroup]) then
			stored[hitGroup] = math.max(stored[hitGroup] - math.ceil(amount), 0)

			if (stored[hitGroup] == 0) then
				stored[hitGroup] = nil
			end

			character:SetData("limbDamage", stored)

			hook.Run("PlayerLimbDamageHealed", client, hitGroup, amount)
		end
	end

	-- Clockwork HealBody: heal every damaged limb by the same amount
	function ix.limb.HealBody(client, amount)
		local character = client:GetCharacter()

		if (!character) then
			return
		end

		for hitGroup in pairs(character:GetData("limbDamage", {})) do
			ix.limb.HealDamage(client, hitGroup, amount)
		end
	end

	function ix.limb.ResetDamage(client)
		local character = client:GetCharacter()

		if (character) then
			character:SetData("limbDamage", {})

			hook.Run("PlayerLimbDamageReset", client)
		end
	end

	-- nearest bone to a world position, resolved through Clockwork's
	-- bone map (replaces Clockwork's GetRagdollHitBone for live players)
	local function NearestHitGroup(client, position)
		local bestBone, bestDistance

		for i = 0, client:GetBoneCount() - 1 do
			local name = client:GetBoneName(i)

			if (ix.limb.bones[name]) then
				local bonePosition = client:GetBonePosition(i)

				if (bonePosition) then
					local distance = bonePosition:DistToSqr(position)

					if (!bestDistance or distance < bestDistance) then
						bestBone, bestDistance = name, distance
					end
				end
			end
		end

		return bestBone and ix.limb.BoneToHitGroup(bestBone) or HITGROUP_CHEST
	end

	-- Clockwork CalculatePlayerDamage: bullet/club/slash damage feeds the
	-- hit limb at 2x; fall damage hits both legs; armor absorbs the hit
	-- until it breaks (limb damage only on the overflow, like Clockwork)
	hook.Add("EntityTakeDamage", "ixLimbDamage", function(entity, damageInfo)
		if (!IsValid(entity) or !entity:IsPlayer() or !ix.config.Get("limbDamageSystem", true)) then
			return
		end

		if (!entity:GetCharacter() or !entity:Alive()) then
			return
		end

		local damage = damageInfo:GetDamage()

		if (damage <= 0) then
			return
		end

		-- diagnostics: ix_limb_debug 1 logs each damage event's classification
		local bDebug = ix.config.Get("limbDebug", false)

		if (bDebug) then
			print(string.format("[limb] damage=%.1f bullet=%s club=%s slash=%s fall=%s lastHit=%s",
				damage,
				tostring(damageInfo:IsBulletDamage()),
				tostring(damageInfo:IsDamageType(DMG_CLUB)),
				tostring(damageInfo:IsDamageType(DMG_SLASH)),
				tostring(damageInfo:IsFallDamage()),
				tostring(entity:LastHitGroup())))
		end

		if (damageInfo:IsFallDamage()) then
			ix.limb.TakeDamage(entity, HITGROUP_RIGHTLEG, damage)
			ix.limb.TakeDamage(entity, HITGROUP_LEFTLEG, damage)

			return
		end

		local bLimbDamage = damageInfo:IsBulletDamage() or damageInfo:IsDamageType(DMG_CLUB) or damageInfo:IsDamageType(DMG_SLASH)

		if (!bLimbDamage) then
			if (bDebug) then
				print("[limb] skipped: damage type not bullet/club/slash")
			end

			return
		end

		local hitGroup = entity:LastHitGroup()

		if (!hitGroup or hitGroup == HITGROUP_GENERIC or !ix.limb.names[hitGroup]) then
			hitGroup = NearestHitGroup(entity, damageInfo:GetDamagePosition())
		end

		-- armor protects the limb until it breaks; overflow wounds at 2x
		local armor = entity:Armor()

		if (armor > 0) then
			local overflow = damage - armor

			if (overflow > 0) then
				ix.limb.TakeDamage(entity, hitGroup, overflow * 2)
			elseif (bDebug) then
				print("[limb] fully absorbed by armor " .. armor)
			end
		else
			ix.limb.TakeDamage(entity, hitGroup, damage * 2)
		end
	end)

	-- death clears limb damage (fresh body on respawn)
	hook.Add("PlayerDeath", "ixLimbDeathReset", function(client)
		ix.limb.ResetDamage(client)
	end)
else
	ix.limb.textures = {
		["body"] = Material("vectorerror/limbs/body.png", "smooth"),
		[HITGROUP_HEAD] = Material("vectorerror/limbs/head.png", "smooth"),
		[HITGROUP_CHEST] = Material("vectorerror/limbs/chest.png", "smooth"),
		[HITGROUP_STOMACH] = Material("vectorerror/limbs/stomach.png", "smooth"),
		[HITGROUP_LEFTARM] = Material("vectorerror/limbs/larm.png", "smooth"),
		[HITGROUP_RIGHTARM] = Material("vectorerror/limbs/rarm.png", "smooth"),
		[HITGROUP_LEFTLEG] = Material("vectorerror/limbs/lleg.png", "smooth"),
		[HITGROUP_RIGHTLEG] = Material("vectorerror/limbs/rleg.png", "smooth")
	}

	-- read straight from the replicated character data (helix's
	-- ixCharacterData handler keeps it in sync on the owning client)
	function ix.limb.GetDamage(hitGroup)
		if (!ix.config.Get("limbDamageSystem", true)) then
			return 0
		end

		local character = LocalPlayer():GetCharacter()
		local stored = character and character:GetData("limbDamage", {}) or {}

		return stored[hitGroup] or 0
	end

	function ix.limb.GetHealth(hitGroup)
		return 100 - ix.limb.GetDamage(hitGroup)
	end

	-- is any limb below full health (i.e. no longer "Healthy")?
	function ix.limb.IsAnyWounded()
		if (!ix.config.Get("limbDamageSystem", true)) then
			return false
		end

		for hitGroup in pairs(ix.limb.names) do
			if (ix.limb.GetHealth(hitGroup) < 100) then
				return true
			end
		end

		return false
	end

	-- wounded alert icon: shows (with the appear-wiggle) whenever any limb
	-- drops below Healthy and stays up until every limb is healthy again.
	-- registered into the survival alert registry so the bar manager picks
	-- it up; sits just below the bleeding icon (order 4.5).
	ix.survival = ix.survival or {}
	ix.survival.alerts = ix.survival.alerts or {}

	local woundedDef = {
		material = Material("vectorerror/icons/wounded.png", "smooth"),
		thresholds = {0.5},
		order = 4.5,
		persistent = true,
		GetValue = function()
			return ix.limb.IsAnyWounded() and 0 or false
		end
	}

	ix.survival.alerts["wounded"] = woundedDef

	if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
		ix.gui.bars:AddAlert("wounded", woundedDef.material, woundedDef.thresholds, woundedDef.GetValue, woundedDef.order, woundedDef.persistent)
	end
end

-- bleeding wounds (shared logic + client alert icon)
ix.util.Include("sh_bleeding.lua")
