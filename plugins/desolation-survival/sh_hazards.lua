local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- hazard alerts: burnt.png while you are taking fire damage, toxicity.png
-- while taking radiation/poison/acid damage. the server stamps an expiry
-- on each damage tick; the icons stay up while the ticks keep coming and
-- clear a few seconds after the damage stops.
-- ---------------------------------------------------------------------------
ix.hazards = ix.hazards or {}

-- how long after the last damage tick the icon lingers (seconds)
local HAZARD_LINGER = 3

if (SERVER) then
	hook.Add("EntityTakeDamage", "ixHazardDamage", function(entity, damageInfo)
		if (!IsValid(entity) or !entity:IsPlayer() or !entity:GetCharacter() or !entity:Alive()) then
			return
		end

		if (damageInfo:GetDamage() <= 0) then
			return
		end

		local until_ = CurTime() + HAZARD_LINGER

		if (damageInfo:IsDamageType(DMG_BURN) or damageInfo:IsDamageType(DMG_SLOWBURN)
			or damageInfo:IsDamageType(DMG_PLASMA)) then
			entity:SetNetVar("ixBurnUntil", until_)
		end

		if (damageInfo:IsDamageType(DMG_RADIATION) or damageInfo:IsDamageType(DMG_POISON)
			or damageInfo:IsDamageType(DMG_ACID) or damageInfo:IsDamageType(DMG_NERVEGAS)
			or damageInfo:IsDamageType(DMG_PARALYZE)) then
			entity:SetNetVar("ixToxicUntil", until_)
		end
	end)
else
	ix.survival = ix.survival or {}
	ix.survival.alerts = ix.survival.alerts or {}

	local function HazardValue(netVar)
		local client = LocalPlayer()

		if (!IsValid(client)) then
			return false
		end

		local until_ = client:GetNetVar(netVar, 0)

		if (until_ and CurTime() < until_) then
			return 0
		end

		return false
	end

	local burntDef = {
		material = Material("vectorerror/icons/burnt.png", "smooth"),
		thresholds = {0.5},
		order = 4.6,
		persistent = true,
		GetValue = function()
			return HazardValue("ixBurnUntil")
		end
	}

	local toxicDef = {
		material = Material("vectorerror/icons/toxicity.png", "smooth"),
		thresholds = {0.5},
		order = 4.7,
		persistent = true,
		GetValue = function()
			return HazardValue("ixToxicUntil")
		end
	}

	ix.survival.alerts["burnt"] = burntDef
	ix.survival.alerts["toxicity"] = toxicDef

	if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
		ix.gui.bars:AddAlert("burnt", burntDef.material, burntDef.thresholds, burntDef.GetValue, burntDef.order, burntDef.persistent)
		ix.gui.bars:AddAlert("toxicity", toxicDef.material, toxicDef.thresholds, toxicDef.GetValue, toxicDef.order, toxicDef.persistent)
	end
end
