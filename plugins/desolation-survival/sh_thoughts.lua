-- ---------------------------------------------------------------------------
-- inner thoughts: a running log of everything affecting your character.
-- thoughts are EVENT-DRIVEN: a new message is appended only when something
-- actually happens (a need crosses a threshold, you get hurt, you witness
-- hurt/death, loneliness sets in, your mental band changes). nothing rotates
-- or refreshes on a timer. every thought is colored by SEVERITY on the shared
-- green -> yellow -> orange -> red ramp (ix.limb.GetColor).
--
-- mentality phrases live here too. living as a citizen under the Combine
-- sucks, so even the "good" bands are muted and resigned -- as good as it
-- gets, never bright. as the mind breaks the words turn cruel, then violent.
-- ---------------------------------------------------------------------------
ix.thoughts = ix.thoughts or {}

-- severity -> color, the same ramp limbs and mentality use:
--   >75 green, >50 yellow, >25 orange, else red. severity is 0-100 where
--   100 is perfectly fine and 0 is critical.
function ix.thoughts.SeverityColor(severity)
	if (ix.limb and ix.limb.GetColor) then
		return ix.limb.GetColor(severity)
	end

	if (severity > 75) then
		return Color(166, 243, 76)
	elseif (severity > 50) then
		return Color(233, 225, 94)
	elseif (severity > 25) then
		return Color(233, 173, 94)
	else
		return Color(222, 57, 57)
	end
end

-- pick a random variant from a pool, avoiding an immediate repeat
local function RandomFrom(pool, last)
	if (!pool or #pool == 0) then
		return nil
	end

	if (#pool == 1) then
		return pool[1]
	end

	local pick = pool[math.random(#pool)]

	if (pick == last) then
		pick = pool[math.random(#pool)]
	end

	return pick
end

-- ---------------------------------------------------------------------------
-- mentality phrase bands. shared so the server can pick a phrase when the
-- mental band changes. "great"/"good" are deliberately muted: a citizen's
-- best day is just a day without incident.
-- ---------------------------------------------------------------------------
ix.thoughts.mentalPhrases = {
	-- as good as it gets for a citizen. resigned, not joyful.
	great = {
		"Quiet day. That's about all I can ask for.",
		"Nobody bothered me today. I'll take it.",
		"Still breathing. Still here. That's something.",
		"A full ration and no patrols. Can't ask for more.",
		"Today didn't hurt. That's a good day, around here.",
		"I made it through another one. That's the win.",
		"Nothing went wrong today. I'll hold onto that.",
		"Left alone for once. Feels almost like living.",
		"The water was clean today. Small mercies.",
		"No sirens last night. I almost slept.",
		"I'm still standing. That's more than some got.",
		"A day without a checkpoint. I'll remember this one."
	},
	-- getting by, numb
	good = {
		"Another day. Same as the last.",
		"I'm getting by. That's the most I can say.",
		"Keep your head down, keep moving.",
		"It is what it is.",
		"I don't feel much. That's probably fine.",
		"One foot in front of the other.",
		"Nothing changes. I stopped expecting it to.",
		"I'm fine. Fine is what we've got.",
		"Just another shift in the same grey.",
		"I stopped counting the days. Easier that way.",
		"Same walls, same sky. I'm used to it.",
		"Don't think about it too hard. Just get through."
	},
	-- slipping
	off = {
		"Something's off. I can't name it.",
		"The days feel heavier than they used to.",
		"I'm tired of pretending I'm fine.",
		"Everything feels a little grey.",
		"I just feel... worn down.",
		"I can't remember what calm feels like.",
		"There's a weight on me I can't put down.",
		"I keep waiting for something to break.",
		"The quiet doesn't feel safe anymore.",
		"I'm not quite myself lately.",
		"Life's just a downer. That's the truth of it.",
		"I smile when I have to. It doesn't reach anything."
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
		"I just want it all to stop.",
		"I'm so tired. Not the kind sleep fixes.",
		"Every face looks like a threat now.",
		"I catch myself staring at nothing for hours.",
		"There's a hole in me and it's getting wider."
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
		"I keep imagining my hands around something fragile.",
		"The anger feels better than the sadness.",
		"They'd be better off without me. Or I'd be better off without them.",
		"I look at them and all I see is meat.",
		"Something in me wants to break things. Wants to break them.",
		"I stopped flinching. That should scare me.",
		"The fear's gone. What's left is worse."
	},
	-- zero: violent urges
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
		"THEY LOOK SO SOFT. SO EASY TO OPEN.",
		"I WANT TO FEEL THEM COME APART.",
		"EVERY ONE OF THEM. EVERY LAST ONE.",
		"THE QUIET COMES AFTER. THE QUIET COMES AFTER."
	}
}

-- pick the phrase band for a mentality value
function ix.thoughts.GetMentalBand(mentality)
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

if (SERVER) then
	util.AddNetworkString("ixThought")

	-- push a thought to one player with an explicit severity (0-100).
	-- the message is the inner thought itself (no "X says" prefix).
	function ix.thoughts.Send(client, severity, message)
		if (!IsValid(client) or !client:GetCharacter()) then
			return
		end

		net.Start("ixThought")
			net.WriteFloat(math.Clamp(severity, 0, 100))
			net.WriteString(message)
		net.Send(client)
	end

	-- event thought pools: hurt (generic + per damage type), hurting others,
	-- witnessing hurt/death. the hurt pools are routed by damage type so a
	-- thought never claims something that isn't happening (no "I'm bleeding"
	-- unless the hit actually opens a wound). every pool here fires from a
	-- real event; there are no random idle thoughts.
	local eventPools = {
		hurt = {
			"Pain shoots through me. I'm hurt.",
			"Something's wrong. I'm hurt bad.",
			"Every breath hurts. I'm hurt.",
			"That one tore into me. I'm not okay.",
			"Pain's all I can think about right now.",
			"I'm hit. I need a moment.",
			"That landed hard. I feel it.",
			"I'm hurt. I need to be careful."
		},
		-- bullets and slashes always open a wound (sh_bleeding.lua)
		hurtBleed = {
			"That hit deep. I can feel it bleeding.",
			"I'm hit. I need to stop the bleeding.",
			"I can feel the warm wetness. I'm bleeding.",
			"It's open. I'm losing blood.",
			"Blood's running. I need to bind it.",
			"That tore me open. I have to stop the blood."
		},
		-- blunt trauma: only sometimes bleeds, so no bleeding claims here
		hurtBlunt = {
			"That blow landed deep. Everything aches.",
			"I feel that in my bones. Bruised, at least.",
			"Something cracked. I hope it's not mine.",
			"The impact rattles me. I'm hurting.",
			"Blunt pain, everywhere it touched.",
			"I'm battered. That one's going to swell."
		},
		hurtBurn = {
			"Fire. It's burning me.",
			"The heat sears my skin. I need out of it.",
			"I'm burning. I have to put it out.",
			"Flames on me. The pain is blinding.",
			"My skin's on fire. Get it off, get it off.",
			"The burn goes deep. I can smell it."
		},
		hurtToxic = {
			"Something toxic. I can feel it in my blood.",
			"The air's poison. My lungs burn with it.",
			"I've been exposed. My stomach turns.",
			"Radiation. I can taste metal in my mouth.",
			"Something's wrong inside me. Poison.",
			"It's in me now. Whatever that was, it's in me."
		},
		hurtShock = {
			"Electricity arcs through me. My muscles lock.",
			"A shock jolts my whole body. I can't move right.",
			"The current bites deep. Everything's spasming.",
			"Shocked. My heart's racing wrong.",
			"That voltage tore through me. I'm shaking."
		},
		hurtFall = {
			"The impact jars my legs. That was a bad landing.",
			"I hit the ground hard. My legs took it.",
			"That fall hurt. I need a second.",
			"Gravity won that one. My legs are screaming.",
			"Bad landing. I feel it from my feet up."
		},
		hurtOther = {
			"I hurt them. The violence sits heavy in my chest.",
			"I did that. I hurt someone.",
			"Their blood's on my hands now.",
			"I didn't have to hit that hard. But I did.",
			"Something in me liked it. That scares me.",
			"I hurt them and I don't feel sorry. What's wrong with me?",
			"Another one I broke. I'm losing count.",
			"The anger used me again."
		},
		witnessHurt = {
			"I watched someone get hurt. It turns my stomach.",
			"They're hurting and I just stood there.",
			"I can't unsee that. The sound of it.",
			"Someone's suffering right in front of me.",
			"I should help. I should. Why can't I move?",
			"That could've been me. It almost was.",
			"Their pain is mine now. I feel it too.",
			"I watched it happen and did nothing."
		},
		witnessDeath = {
			"I watched them die. I can't get the image out of my head.",
			"They're gone. Just like that.",
			"I saw the light go out of them.",
			"Someone died in front of me. I'll never forget it.",
			"That's what happens here. That's what we are.",
			"I'm going to see their face every time I close my eyes.",
			"One more gone. How many is that now?",
			"They didn't deserve that. None of us do."
		},
		-- eating / drinking. {name} is replaced with the item name.
		consumeFood = {
			"Food. Real food. I needed this.",
			"I eat slow. Make it last. There's no telling when the next one comes.",
			"It's not much, but it's something in my stomach.",
			"I don't even taste it anymore. I just need it to work.",
			"Better than nothing. That's the bar now.",
			"I force it down. Fuel, nothing more.",
			"For a minute, I'm not hungry. That's the closest to peace I get.",
			"I savor it. Small mercies.",
			"Ration's ration. I'm grateful, I think.",
			"My hands shake less after a few bites."
		},
		consumeDrink = {
			"A drink. I'll take it.",
			"I drink too fast. I don't care.",
			"That helps. The dryness backs off a little.",
			"I didn't realize how thirsty I was until now.",
			"Something to drink. Feels like something normal for once.",
			"I ration it in my head even while I drink. Habit.",
			"One more thing keeping me going.",
			"The headache fades a little. Good enough."
		},
		consumeAlcohol = {
			"The burn takes the edge off. That's all I want.",
			"I drink to forget. It almost works.",
			"Warmth spreads through me. The thoughts go quiet for a bit.",
			"I know it's not fixing anything. I drink anyway.",
			"Just enough to blur the day. Not enough to pass out.",
			"The world softens a little. I'll take the trade.",
			"I shouldn't. But I do.",
			"For a little while, I don't feel like myself. That's the point."
		},
		-- going to sleep
		sleepStart = {
			"I lie down. Maybe I'll actually rest this time.",
			"Sleep. I need it. I let myself have it.",
			"I close my eyes. The world can wait.",
			"Just a little rest. That's all I'm asking.",
			"I sink down. My body's been begging for this.",
			"Hopefully I don't dream. The dreams are worse.",
			"I let go for a while. It's the only escape I get.",
			"Rest now. There's more suffering later, I'm sure."
		},
		-- waking up. {duration} replaced with a human-readable sleep length.
		wakeShort = {
			"Barely slept. I'm still tired.",
			"That wasn't enough. I can feel it.",
			"I wake up already exhausted. Typical.",
			"A few minutes. It's not going to carry me.",
			"I didn't really rest. I just stopped moving."
		},
		wakeGood = {
			"I slept. Actually slept. That's rare.",
			"I feel a little more human. A little.",
			"That helped. I'll take what I can get.",
			"I wake up and for a second, things feel okay.",
			"Rest. Real rest. I'd forgotten what it felt like."
		},
		wakeLong = {
			"I slept a long time. Too long, maybe. But I needed it.",
			"I lost hours to sleep. The day's half gone.",
			"That was deep. I feel wrung out, but lighter.",
			"I slept like the dead. Fitting, around here.",
			"Hours gone. I don't regret it. I needed every minute."
		},
		regainConsciousness = {
			"I'm awake. My head is pounding.",
			"Where... what happened? Everything hurts.",
			"I come to on the ground. How long was I out?",
			"My body feels like lead. I force myself up.",
			"The world swims back into focus. I'm still here.",
			"I wake up aching. That wasn't sleep. That was nothing.",
			"Consciousness crawls back. I wish it hadn't.",
			"I'm up. Barely. Everything spins for a moment."
		},
		-- a need replenished enough to feel relief. muted citizen gratitude.
		replenishHunger = {
			"The hunger backs off. I can think again.",
			"Food in me. The edge is gone, for now.",
			"I'm not starving anymore. That's a relief.",
			"My stomach settles. I'll take that.",
			"The gnawing stops. Small mercy.",
			"I feel a little steadier. Fed, at least."
		},
		replenishThirst = {
			"The dryness fades. I can breathe easier.",
			"Water. The headache lets up a little.",
			"I'm not parched anymore. That helps.",
			"My throat stops burning. Good enough.",
			"The thirst backs off. I'll take it.",
			"I feel a little more alive. Hydrated, at least."
		},
		replenishFatigue = {
			"The exhaustion lifts a little. I can keep going.",
			"Rest. I feel a bit more like myself.",
			"My eyes aren't so heavy now. That helps.",
			"I'm not about to collapse anymore. Good.",
			"The tiredness backs off. I'll take what I can get.",
			"I feel a little steadier. Rested, at least."
		},
		replenishMentality = {
			"My head's a little clearer. The dark backs off.",
			"I feel a bit more like myself. A bit.",
			"The weight lifts a little. I'll take it.",
			"The thoughts quiet down some. That's something.",
			"I'm not so far gone right now. Good.",
			"A little peace. It won't last, but I'll take it."
		},
		-- hygiene crossing down through 70%: starting to feel grimy
		hygieneDirty = {
			"I'm starting to feel grimy. Could use a wash.",
			"There's a film on me. I notice it now.",
			"I don't feel clean anymore. That's new.",
			"The grime's building up. I should do something.",
			"I feel a bit dirty. Not great.",
			"Time to think about a wash, maybe."
		},
		-- hygiene crossing down through 40%: properly dirty
		hygieneFilthy = {
			"I'm filthy. I can feel it on me.",
			"This is bad. I need to wash, soon.",
			"I'm covered in grime. People will notice.",
			"I feel disgusting. I've let this go too far.",
			"The dirt's caked on now. I need a wash.",
			"I can't keep going like this. I'm dirty."
		},
		-- hygiene crossing down through 10%: utterly foul
		hygieneVile = {
			"I'm foul. I can barely stand myself.",
			"This is beyond dirty. I feel sick from it.",
			"I'm caked in filth. I need to wash, now.",
			"I've never been this bad. It's unbearable.",
			"I reek. I know I reek. I have to fix this.",
			"I feel rotten. The filth is everywhere."
		},
		-- a wash cycle finished: clean but soaking wet
		washDone = {
			"Clean clothes. Wet, but clean. That's a start.",
			"The wash is done. Now to dry them.",
			"Spotless, at least. Now they're soaked.",
			"Clean again. I'll take it, even dripping.",
			"The dirt's gone. Now for the drying.",
			"Washed clean. Feels good, even wet."
		},
		-- a dry cycle finished: warm, dry, fresh
		dryDone = {
			"Warm and dry. Fresh from the dryer. That's a comfort.",
			"Dry clothes, warm too. I feel a bit better.",
			"Fresh and warm. Small luxury, around here.",
			"The dryer's done. Warm clothes. I'll take it.",
			"Dry and fresh. Feels almost like before.",
			"Warm laundry. A little piece of normal."
		}
	}

	local lastEvent = {}
	-- per-player, per-event-type cooldown so the same kind of thought can't
	-- repeat in a short window. keyed [client][event] = next allowed time.
	local eventCooldown = {}

	-- default cooldown (seconds) before the same event type can fire again
	-- for a player. specific events can override via eventCooldowns below.
	local DEFAULT_COOLDOWN = 20

	local eventCooldowns = {
		hurt = 8,            -- damage can come fast; let it register
		hurtBleed = 8,
		hurtBlunt = 8,
		hurtBurn = 8,
		hurtToxic = 8,
		hurtShock = 8,
		hurtFall = 8,
		witnessHurt = 12,
		witnessDeath = 15,
		hurtOther = 12,
		consumeFood = 15,
		consumeDrink = 15,
		consumeAlcohol = 15,
		sleepStart = 30,
		wakeShort = 30,
		wakeGood = 30,
		wakeLong = 30,
		regainConsciousness = 30,
		replenishHunger = 30,
		replenishThirst = 30,
		replenishFatigue = 30,
		replenishMentality = 45,
		hygieneDirty = 120,
		hygieneFilthy = 120,
		hygieneVile = 120,
		washDone = 10,
		dryDone = 10
	}

	-- send a randomized event thought, colored by the given severity.
	-- subs is an optional table of {placeholder = value} replacements, e.g.
	-- {name = "Melon"} turns "{name}" into "Melon" in the chosen phrase.
	-- a per-type cooldown suppresses repeats of the same event in a short
	-- window so thoughts don't spam.
	function ix.thoughts.SendEvent(client, event, severity, subs)
		local pool = eventPools[event]

		if (!pool) then
			return
		end

		-- cooldown gate: skip if this event type fired recently for this player
		local now = CurTime()
		local cooldowns = eventCooldown[client]

		if (!cooldowns) then
			cooldowns = {}
			eventCooldown[client] = cooldowns
		end

		if (cooldowns[event] and now < cooldowns[event]) then
			return
		end

		cooldowns[event] = now + (eventCooldowns[event] or DEFAULT_COOLDOWN)

		local message = RandomFrom(pool, lastEvent[client])
		lastEvent[client] = message

		if (message and subs) then
			for key, value in pairs(subs) do
				message = message:gsub("{" .. key .. "}", tostring(value))
			end
		end

		ix.thoughts.Send(client, severity, message)
	end

	hook.Add("PlayerDisconnected", "ixThoughtsCleanup", function(client)
		lastEvent[client] = nil
		eventCooldown[client] = nil
	end)

	-- route a damage event to the right thought pool so the words match
	-- what actually happened. bullets/slashes always bleed; blunt only
	-- sometimes does, so it gets a no-bleeding-claims pool of its own.
	function ix.thoughts.OnHurt(client, damageInfo)
		if (!IsValid(client) or !client:GetCharacter()) then
			return
		end

		local event = "hurt"

		if (damageInfo:IsFallDamage()) then
			event = "hurtFall"
		elseif (damageInfo:IsDamageType(DMG_BURN) or damageInfo:IsDamageType(DMG_SLOWBURN)
			or damageInfo:IsDamageType(DMG_PLASMA)) then
			event = "hurtBurn"
		elseif (damageInfo:IsDamageType(DMG_RADIATION) or damageInfo:IsDamageType(DMG_POISON)
			or damageInfo:IsDamageType(DMG_ACID) or damageInfo:IsDamageType(DMG_NERVEGAS)
			or damageInfo:IsDamageType(DMG_PARALYZE)) then
			event = "hurtToxic"
		elseif (damageInfo:IsDamageType(DMG_SHOCK)) then
			event = "hurtShock"
		elseif (damageInfo:IsBulletDamage() or damageInfo:IsDamageType(DMG_SLASH)) then
			-- bullets/slashes always open a wound, but only while the
			-- bleeding system is actually running
			if (ix.config.Get("bleedingSystem", true)) then
				event = "hurtBleed"
			end
		elseif (damageInfo:IsDamageType(DMG_CLUB) or damageInfo:IsDamageType(DMG_GENERIC)) then
			event = "hurtBlunt"
		end

		-- bleeding thoughts are always red (severity 0), regardless of current
		-- health: blood loss is urgent. other hurts color by current health.
		local severity = client:Health()

		if (event == "hurtBleed") then
			severity = 0
		end

		ix.thoughts.SendEvent(client, event, severity)
	end

	-- mental band change: send one phrase when the band actually shifts.
	-- checked each tick but only fires on a real transition (no spam).
	local lastBand = {}

	timer.Create("ixThoughtsMentalBand", 1, 0, function()
		if (!ix.config.Get("mentalityEnabled", true)) then
			return
		end

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			local mentality = character:GetMentality()
			local band = ix.thoughts.GetMentalBand(mentality)

			if (lastBand[client] != band) then
				lastBand[client] = band

				local pool = ix.thoughts.mentalPhrases[band]
				local message = RandomFrom(pool)

				if (message) then
					ix.thoughts.Send(client, mentality, message)
				end
			end
		end
	end)

	hook.Add("PlayerDisconnected", "ixThoughtsBandCleanup", function(client)
		lastBand[client] = nil
	end)

	-- format a sleep duration in seconds into a human-readable string
	local function FormatDuration(seconds)
		seconds = math.max(0, math.floor(seconds))

		if (seconds < 60) then
			return seconds .. " seconds"
		end

		local minutes = math.floor(seconds / 60)

		if (minutes < 60) then
			return minutes .. (minutes == 1 and " minute" or " minutes")
		end

		local hours = math.floor(minutes / 60)
		local rem = minutes % 60

		if (rem == 0) then
			return hours .. (hours == 1 and " hour" or " hours")
		end

		return hours .. (hours == 1 and " hour " or " hours ") .. rem .. " min"
	end

	-- sleep start / wake thoughts, keyed by how long the player slept.
	-- ix.furniture sets ixSleepStart when resting begins (sh_furniture.lua).
	function ix.thoughts.OnSleepStart(client)
		if (!IsValid(client) or !client:GetCharacter()) then
			return
		end

		ix.thoughts.SendEvent(client, "sleepStart", client:GetCharacter():GetMentality())
	end

	function ix.thoughts.OnWake(client, duration)
		if (!IsValid(client) or !client:GetCharacter()) then
			return
		end

		local mentality = client:GetCharacter():GetMentality()
		local event

		if (duration < 120) then
			event = "wakeShort"
		elseif (duration < 600) then
			event = "wakeGood"
		else
			event = "wakeLong"
		end

		ix.thoughts.SendEvent(client, event, mentality, {duration = FormatDuration(duration)})
	end

else
	-- client-side log (newest last). capped so it never grows unbounded.
	ix.thoughts.log = ix.thoughts.log or {}
	ix.thoughts.max = 60

	-- append a thought colored by its severity on the shared ramp.
	function ix.thoughts.Add(severity, message)
		if (!message or message == "") then
			return
		end

		local log = ix.thoughts.log
		log[#log + 1] = {
			text = message,
			color = ix.thoughts.SeverityColor(severity),
			time = CurTime()
		}

		while (#log > ix.thoughts.max) do
			table.remove(log, 1)
		end

		-- live-refresh the panel if the quick menu is open
		if (IsValid(ix.gui.characterInfo) and ix.gui.characterInfo.RefreshThoughts) then
			ix.gui.characterInfo:RefreshThoughts()
		end
	end

	net.Receive("ixThought", function()
		local severity = net.ReadFloat()
		local message = net.ReadString()

		ix.thoughts.Add(severity, message)
	end)

	-- threshold-crossing thoughts for the needs, fired from the alert system
	-- (cl_bar.lua) the same moment the icon pings. colored by the current
	-- value of that need on the severity ramp. mentality is handled server-
	-- side on band change, so it is intentionally absent here.
	local warningThoughts = {
		hunger = {
			"My stomach's starting to turn on me.",
			"I'm getting hungry. I need to find food.",
			"I'm starving. I can barely think straight.",
			"Nothing left in me. I need to eat, now.",
			"My stomach's cramping. I need food.",
			"I can't focus. I'm too hungry.",
			"Food. I need food. Anything.",
			"I'm running on fumes. I have to eat."
		},
		thirst = {
			"My mouth's getting dry.",
			"I'm thirsty. I need a drink.",
			"My throat's burning. I need water.",
			"I'm so dry I can barely swallow.",
			"I need water. My head's pounding.",
			"My lips are cracked. I need a drink.",
			"Every swallow hurts. I need water.",
			"I'm parched. I can't keep going like this."
		},
		fatigue = {
			"I'm getting tired. My eyes feel heavy.",
			"I'm exhausted. I need to rest soon.",
			"I can barely keep my eyes open.",
			"I'm about to collapse. I have to sleep.",
			"My legs feel like lead. I need rest.",
			"I keep nodding off. I can't fight it much longer.",
			"Everything's slow. I'm so tired.",
			"I need to lie down. Just for a minute."
		},
		temperature = {
			"I'm getting cold. I should find something warmer.",
			"The cold's settling into me. I need a jacket or shelter.",
			"I'm freezing. My hands won't stop shaking.",
			"I can't feel my fingers. I need to get warm, now.",
			"The cold's in my bones. I have to get out of it.",
			"I'm shivering hard. This is bad.",
			"So cold. I can't think straight.",
			"I need warmth. Anything. Before it's too late."
		},
		warmth = {
			"I'm getting warm. Too warm in all these layers.",
			"I'm sweating under this coat. I should take a layer off.",
			"It's stifling in here. I need to cool down.",
			"I'm overheating. My head's pounding.",
			"Too hot. I can't breathe right in all this.",
			"The heat's making me dizzy. I need out of these layers.",
			"I'm burning up. I need to shed a layer.",
			"So hot I can't think. I have to cool off."
		}
	}

	local lastWarning = {}

	-- read the current value (0-100) of a need for coloring
	local function CurrentValue(identifier)
		local character = LocalPlayer():GetCharacter()

		if (!character) then
			return 100
		end

		local getter = "Get" .. identifier:sub(1, 1):upper() .. identifier:sub(2)

		if (character[getter]) then
			return character[getter](character)
		end

		return 100
	end

	-- stage is 1-based (how many thresholds have been crossed). pick a random
	-- variant from the need's pool, colored by the current need value.
	function ix.thoughts.OnWarning(identifier, stage)
		local pool = warningThoughts[identifier]

		if (!pool) then
			return
		end

		local message = RandomFrom(pool, lastWarning[identifier])
		lastWarning[identifier] = message

		ix.thoughts.Add(CurrentValue(identifier), message)
	end

	-- indoor/outdoor transition thoughts + warming/cooling thoughts. sky
	-- visibility is client-only, so this lives here. checked on a slow
	-- timer; only fires when the state actually flips (walking through a
	-- doorway), never on a steady state.
	local lastOutside = nil
	local nextSkyCheck = 0
	local lastTransition = 0
	local lastWarmthBand = nil
	local lastWarmthChange = 0

	-- local pools for the transition (kept client-side with the detector)
	local transitionPools = {
		outside = {
			"Open sky. It's something, even if it's grey.",
			"Outside. More room to breathe, more places to be seen.",
			"The air's different out here. Colder. Freer, maybe.",
			"I step out. The city stretches on, indifferent.",
			"Sky above. It reminds me there's a world past these walls.",
			"Out in the open. I keep my head down anyway."
		},
		inside = {
			"Walls. A roof. It feels safer, somehow.",
			"Inside. Out of sight, out of the wind.",
			"I step in. The quiet closes around me.",
			"Four walls. It's not home, but it's shelter.",
			"Indoors. The city's noise drops away a little.",
			"A ceiling over me. Small comfort, but I'll take it."
		},
		warming = {
			"Warmth creeps back into me. That's better.",
			"I'm warming up. The chill's letting go.",
			"Heat. I can feel my hands again.",
			"The cold's backing off. I'll take it.",
			"Warmer now. My shoulders drop a little.",
			"I stop shivering. Small mercy."
		},
		cooling = {
			"The heat lets up. I can breathe again.",
			"Cooler now. My head clears a little.",
			"I'm cooling off. That's a relief.",
			"The sweat's drying. Better.",
			"Less heat on me. I can think again.",
			"The stifling air lifts. I'll take it."
		}
	}

	local lastTransitionMsg = {}

	timer.Create("ixThoughtsSky", 1.5, 0, function()
		local client = LocalPlayer()

		if (!IsValid(client) or !client:Alive() or !client:GetCharacter()) then
			lastOutside = nil
			lastWarmthBand = nil

			return
		end

		if (CurTime() < nextSkyCheck) then
			return
		end

		nextSkyCheck = CurTime() + 1.5

		-- warmth band change: recovering from cold or heat deserves a word.
		-- bands: cold (<=25), comfortable, warm (>=75). fires only when you
		-- leave an extreme back toward comfort, never on steady drift.
		if (ix.temperature and ix.config.Get("temperatureEnabled", true)) then
			local warmth = client:GetCharacter():GetTemperature() or 50
			local band = (warmth <= 25) and "cold" or ((warmth >= 75) and "warm" or "comfortable")

			if (lastWarmthBand == nil) then
				lastWarmthBand = band
			elseif (band != lastWarmthBand) then
				local previous = lastWarmthBand
				lastWarmthBand = band

				-- debounce so band-edge jitter doesn't spam
				if (CurTime() - lastWarmthChange >= 20) then
					local key

					if (previous == "cold" and band != "cold") then
						key = "warming"
					elseif (previous == "warm" and band != "warm") then
						key = "cooling"
					end

					if (key) then
						lastWarmthChange = CurTime()

						local pool = transitionPools[key]
						local message = RandomFrom(pool, lastTransitionMsg[key])
						lastTransitionMsg[key] = message

						ix.thoughts.Add(warmth, message)
					end
				end
			end
		end

		-- sample sky visibility from the player's eye position
		local bOutside = util.IsSkyboxVisibleFromPoint(client:GetShootPos())

		-- first sample just establishes the baseline (no thought on load)
		if (lastOutside == nil) then
			lastOutside = bOutside

			return
		end

		if (bOutside == lastOutside) then
			return
		end

		lastOutside = bOutside

		-- debounce: don't fire again within a few seconds (doorway jitter)
		if (CurTime() - lastTransition < 4) then
			return
		end

		lastTransition = CurTime()

		local key = bOutside and "outside" or "inside"
		local pool = transitionPools[key]
		local message = RandomFrom(pool, lastTransitionMsg[key])
		lastTransitionMsg[key] = message

		local mentality = client:GetCharacter():GetMentality() or 100
		ix.thoughts.Add(mentality, message)
	end)
end
