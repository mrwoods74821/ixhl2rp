local PLUGIN = PLUGIN

PLUGIN.name = "Desolation Survival"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Hunger, thirst and fatigue survival needs with a configurable consumable item base."

-- ---------------------------------------------------------------------------
-- configuration
-- ---------------------------------------------------------------------------
ix.config.Add("survivalEnabled", true, "Whether or not survival needs (hunger, thirst, fatigue) drain over time.", nil, {
	category = "survival"
})

-- drain rates are points lost per minute (needs are 0-100). tuned so a
-- full need lasts a realistic-but-playable stretch: thirst ~4h, hunger
-- ~10h (thirst drains 2.5x faster, as in real physiology), fatigue ~8h awake.
ix.config.Add("survivalHungerRate", 0.16, "Hunger points lost per minute (~10 hours from full to empty).", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
ix.config.Add("survivalThirstRate", 0.4, "Thirst points lost per minute (~4 hours from full to empty).", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
ix.config.Add("survivalFatigueRate", 0.2, "Fatigue points lost per minute while awake (~8 hours from full to empty).", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

-- sleep regeneration: fatigue points restored per minute while sleeping.
-- bed restores the most, sofa the middle, ground the least (emergency rest).
ix.config.Add("survivalSleepBedRate", 2.0, "Fatigue points restored per minute sleeping on a bed.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
ix.config.Add("survivalSleepSofaRate", 1.2, "Fatigue points restored per minute sleeping on a sofa.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
ix.config.Add("survivalSleepGroundRate", 0.6, "Fatigue points restored per minute sleeping on the ground.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

-- damage per second applied when a need is fully depleted
ix.config.Add("survivalStarveDamage", 1, "Health lost per second while starving (hunger at 0).", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
ix.config.Add("survivalDehydrateDamage", 1.5, "Health lost per second while dehydrated (thirst at 0).", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

-- ---------------------------------------------------------------------------
-- character variables (persisted to the DB, networked to the owning client)
-- ---------------------------------------------------------------------------
ix.char.RegisterVar("hunger", {
	field = "hunger",
	fieldType = ix.type.number,
	default = 100,
	isLocal = true,
	bNoDisplay = true
})

ix.char.RegisterVar("thirst", {
	field = "thirst",
	fieldType = ix.type.number,
	default = 100,
	isLocal = true,
	bNoDisplay = true
})

ix.char.RegisterVar("fatigue", {
	field = "fatigue",
	fieldType = ix.type.number,
	default = 100,
	isLocal = true,
	bNoDisplay = true
})

-- ---------------------------------------------------------------------------
-- shared helpers
-- ---------------------------------------------------------------------------
ix.survival = ix.survival or {}

-- clamp a need value into the valid 0-100 range
function ix.survival.Clamp(value)
	return math.Clamp(value or 0, 0, 100)
end

-- mental state shown in the F1 status menu as a first-person phrase.
-- reads the mentality character variable (0-100). phrases are randomized
-- within a band and rotate over time so the tooltip feels alive; as the
-- mind breaks the words turn cruel, then violent, then glitch at zero.
ix.survival.mentalPhrases = {
	-- content / happy
	great = {
		"Life's good. Really good.",
		"I feel like myself again.",
		"Things are looking up.",
		"I could take on the world today.",
		"It's a good day to be alive.",
		"I feel steady. Whole.",
		"Everything feels right for once.",
		"I'm in a good place."
	},
	-- doing okay
	good = {
		"I'm doing alright.",
		"Can't complain, I suppose.",
		"I'm holding together.",
		"Life's manageable right now.",
		"I feel okay. Mostly.",
		"Taking it one day at a time.",
		"I'm getting by.",
		"Nothing I can't handle."
	},
	-- slipping
	off = {
		"Life's just not great.",
		"Life's just a downer.",
		"Something feels off.",
		"I'm not quite myself lately.",
		"The days feel heavy.",
		"I'm tired of pretending I'm fine.",
		"Everything feels a little grey.",
		"I just feel... worn down."
	},
	-- low
	low = {
		"I can't remember the last time I felt okay.",
		"It's getting harder to care.",
		"I feel hollowed out.",
		"Nothing feels worth it anymore.",
		"I'm running on empty.",
		"The dark thoughts are getting louder.",
		"I don't like who I'm becoming.",
		"I just want it all to stop."
	},
	-- critical: cruel, turned inward then outward
	critical = {
		"I hate myself. I really do.",
		"I'm worthless. Everyone knows it.",
		"I deserve every bit of this.",
		"There's something rotten inside me.",
		"I want to hurt something. Anything.",
		"People are parasites. All of them.",
		"I'm so tired of being afraid of them.",
		"They'd be better off without me. Or I'd be better off without them.",
		"I keep imagining my hands around something fragile.",
		"The anger feels better than the sadness."
	},
	-- zero: violent, glitching rapidly
	zero = {
		"TEAR THEM APART.",
		"I WANT TO WATCH THEM BREAK.",
		"RIP. TEAR. UNTIL IT'S QUIET.",
		"THEY ALL NEED TO STOP BREATHING.",
		"I'LL PAINT THE WALLS WITH THEM.",
		"SKIN THEM. ALL OF THEM.",
		"I CAN HEAR THEIR BONES ALREADY.",
		"MAKE THEM SCREAM. MAKE IT STOP.",
		"NOTHING LEFT. NOTHING LEFT. NOTHING LEFT.",
		"I AM THE THING IN THE DARK NOW.",
		"BLOOD FOR THE QUIET. BLOOD FOR THE QUIET.",
		"THEY LOOK SO SOFT. SO EASY TO OPEN."
	}
}

-- pick the phrase band for a mentality value
function ix.survival.GetMentalBand(mentality)
	if (mentality <= 0) then
		return "zero"
	elseif (mentality <= ix.config.Get("mentalityCritical", 15)) then
		return "critical"
	elseif (mentality < 20) then
		return "low"
	elseif (mentality < 40) then
		return "off"
	elseif (mentality < 60) then
		return "good"
	else
		return "great"
	end
end

function ix.survival.GetMentalState(client)
	local character = client:GetCharacter()
	local mentality = character and character.GetMentality and character:GetMentality()

	if (mentality == nil) then
		mentality = 100
	end

	mentality = ix.survival.Clamp(mentality)

	local band = ix.survival.GetMentalBand(mentality)
	local pool = ix.survival.mentalPhrases[band]

	if (!pool or #pool == 0) then
		return "I'm feeling good."
	end

	-- rotate through the pool over time. at zero the text glitches between
	-- phrases many times a second; otherwise it drifts slowly.
	local interval = (band == "zero") and 0.09 or 3.5
	local index = math.floor(RealTime() / interval) % #pool + 1

	return pool[index]
end

-- mental state color: same green/yellow/orange/red ramp as limb health.
function ix.survival.GetMentalColor(client)
	local character = client:GetCharacter()
	local mentality = character and character.GetMentality and character:GetMentality()

	if (mentality == nil) then
		mentality = 100
	end

	return ix.limb.GetColor(ix.survival.Clamp(mentality))
end

if (SERVER) then
	-- replenish a need by amount (negative amounts drain). returns the new value.
	function ix.survival.Replenish(client, need, amount)
		local character = client:GetCharacter()

		if (!character) then
			return 0
		end

		local setter = "Set" .. need:sub(1, 1):upper() .. need:sub(2)
		local getter = "Get" .. need:sub(1, 1):upper() .. need:sub(2)

		if (!character[setter] or !character[getter]) then
			return 0
		end

		local value = ix.survival.Clamp(character[getter](character) + amount)
		character[setter](character, value)

		return value
	end

	-- -----------------------------------------------------------------------
	-- death reset: dying clears all survival statuses back to a fresh start.
	-- hunger 70, thirst 60, fatigue 80, mentality 100. (limb damage and
	-- bleeding are reset separately by the limbs plugin on death.)
	-- -----------------------------------------------------------------------
	hook.Add("PlayerDeath", "ixSurvivalDeathReset", function(client)
		local character = client:GetCharacter()

		if (!character) then
			return
		end

		if (character.SetHunger) then
			character:SetHunger(70)
		end

		if (character.SetThirst) then
			character:SetThirst(60)
		end

		if (character.SetFatigue) then
			character:SetFatigue(80)
		end

		if (character.SetMentality) then
			character:SetMentality(100)
		end

		-- clear loneliness tracking so the grace period starts fresh
		client.ixAloneSince = nil
	end)

	-- -----------------------------------------------------------------------
	-- drain loop: needs fall over time; fully depleted needs damage health
	-- -----------------------------------------------------------------------
	timer.Create("ixSurvivalDrain", 1, 0, function()
		if (!ix.config.Get("survivalEnabled", true)) then
			return
		end

		local hungerRate = ix.config.Get("survivalHungerRate", 0.16) / 60
		local thirstRate = ix.config.Get("survivalThirstRate", 0.4) / 60
		local fatigueRate = ix.config.Get("survivalFatigueRate", 0.2) / 60
		local starveDamage = ix.config.Get("survivalStarveDamage", 1)
		local dehydrateDamage = ix.config.Get("survivalDehydrateDamage", 1.5)

		-- sleep regen per second, keyed by surface (bed > sofa > ground)
		local sleepRates = {
			bed = ix.config.Get("survivalSleepBedRate", 2.0) / 60,
			sofa = ix.config.Get("survivalSleepSofaRate", 1.2) / 60,
			ground = ix.config.Get("survivalSleepGroundRate", 0.6) / 60
		}

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			ix.survival.Replenish(client, "hunger", -hungerRate)
			ix.survival.Replenish(client, "thirst", -thirstRate)

			-- fatigue drains while awake; sleeping restores it by surface quality
			local sleepSurface = client:GetNetVar("ixSleeping")

			if (sleepSurface) then
				local value = ix.survival.Replenish(client, "fatigue", sleepRates[sleepSurface] or sleepRates.ground)

				-- fully rested: no reason to keep sleeping, wake up automatically
				if (value >= 100 and ix.furniture and ix.furniture.Exit) then
					ix.furniture.Exit(client)
				end
			else
				ix.survival.Replenish(client, "fatigue", -fatigueRate)
			end

			-- depleted needs hurt; combine factions are exempt (sustained by implants)
			if (!client:IsCombine()) then
				local damage = 0

				if (character:GetHunger() <= 0) then
					damage = damage + starveDamage
				end

				if (character:GetThirst() <= 0) then
					damage = damage + dehydrateDamage
				end

				if (damage > 0) then
					client:TakeDamage(damage, client, client)
				end
			end
		end
	end)

	-- fresh characters start fully sated/hydrated/rested
	function PLUGIN:PlayerLoadedCharacter(client, character)
		if (character:GetHunger() == nil) then
			character:SetHunger(100)
		end

		if (character:GetThirst() == nil) then
			character:SetThirst(100)
		end

		if (character:GetFatigue() == nil) then
			character:SetFatigue(100)
		end
	end
else
	-- -----------------------------------------------------------------------
	-- HUD alerts: small icons that pop in (with a side-to-side wiggle) each
	-- time a need crosses a warning threshold. no progress bar is drawn.
	--   hunger: appears at 60%, 30%, 10%  (3 warnings)
	--   thirst: appears at 70%, 50%, 30%, 10%  (4 warnings)
	--   fatigue: appears at 50%, 10%  (2 warnings)
	-- the global registry survives bar-manager recreation (resolution change).
	-- -----------------------------------------------------------------------
	ix.survival.alerts = ix.survival.alerts or {}

	local function GetNeedFraction(need)
		local character = LocalPlayer():GetCharacter()

		if (!character or !ix.config.Get("survivalEnabled", true)) then
			return false
		end

		local getter = "Get" .. need:sub(1, 1):upper() .. need:sub(2)

		if (!character[getter]) then
			return false
		end

		return ix.survival.Clamp(character[getter](character)) / 100
	end

	local function RegisterAlert(identifier, materialPath, thresholds, order)
		local def = {
			material = Material(materialPath, "smooth"),
			thresholds = thresholds,
			order = order,
			GetValue = function()
				return GetNeedFraction(identifier)
			end
		}

		ix.survival.alerts[identifier] = def

		if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
			ix.gui.bars:AddAlert(identifier, def.material, def.thresholds, def.GetValue, def.order)
		end
	end

	-- display order top-to-bottom: Hunger, Thirst, Sleep
	RegisterAlert("hunger", "desolation/icons/hunger.png", {0.6, 0.3, 0.1}, 1)
	RegisterAlert("thirst", "desolation/icons/thirst.png", {0.7, 0.5, 0.3, 0.1}, 2)
	RegisterAlert("fatigue", "desolation/icons/fatigue.png", {0.5, 0.1}, 3)

	-- dev command: preview every survival alert icon and replay its wiggle.
	--   ix_survival_preview 1  -> force all icons shown + wiggle
	--   ix_survival_preview 0  -> back to normal threshold behavior
	-- running it again with 1 re-triggers the wiggle. client-only.
	concommand.Add("ix_survival_preview", function(client, _, arguments)
		if (!IsValid(ix.gui.bars) or !ix.gui.bars.ForceAlerts) then
			print("[survival] bar manager not ready yet")

			return
		end

		local bEnable = (arguments[1] or "1") != "0"
		ix.gui.bars:ForceAlerts(bEnable)

		print("[survival] alert preview " .. (bEnable and "ON (all icons shown)" or "OFF"))
	end)
end

-- furniture resting (beds/sofas): shared enter/exit logic
ix.util.Include("sh_furniture.lua")

-- mentality: mental state erosion from isolation, stress and violence
ix.util.Include("sh_mentality.lua")

-- need warning pings + eating/drinking sounds (gendered yawns/coughs)
ix.util.Include("sh_sounds.lua")

-- screen effects: hunger/thirst motion blur + fatigue eye-blinks (client)
ix.util.Include("cl_effects.lua")

-- mentality effects: desaturation, blur, dread sounds, crying loop, shake
ix.util.Include("cl_mentality_effects.lua")
