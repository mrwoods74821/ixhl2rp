-- Unconscious system, server authority. A knockout ragdolls the body
-- (helix's timed SetRagdolled), networks the wake-up time to the client
-- for the black screen + timer, and restores a little fatigue on waking.
--
-- first trigger: fatigue reaching zero (checked once per second, same
-- cadence as the survival drain loop). other systems can call
-- ix.unconscious.KnockOut(client, duration, reason) directly.

util.AddNetworkString("ixUnconsciousStart")
util.AddNetworkString("ixUnconsciousEnd")

local knockouts = {}

local function WakeUp(client)
	local data = knockouts[client]

	if (!data) then
		return
	end

	knockouts[client] = nil

	if (!IsValid(client)) then
		return
	end

	-- restore a little fatigue: enough to stand, not enough to feel rested
	local character = client:GetCharacter()

	if (character and character.SetFatigue) then
		local current = character:GetFatigue() or 0
		local wake = ix.config.Get("unconsciousWakeFatigue", 25)

		character:SetFatigue(math.max(current, wake))
	end

	if (client:Alive()) then
		client:SetRagdolled(false)
	end

	net.Start("ixUnconsciousEnd")
	net.Send(client)

	client:Notify("You stir awake, groggy and aching.")

	-- inner thought on coming to, colored by current mentality
	if (ix.thoughts and ix.thoughts.SendEvent and character and character.GetMentality) then
		ix.thoughts.SendEvent(client, "regainConsciousness", character:GetMentality() or 50)
	end

	hook.Run("UnconsciousWoke", client, data.reason)
end

-- knock a player out for duration seconds (default: config). reason is a
-- free-form tag for hooks/logging ("fatigue", "blunt trauma", ...).
function ix.unconscious.KnockOut(client, duration, reason)
	if (!IsValid(client) or !client:Alive()) then
		return false
	end

	if (knockouts[client]) then
		return false
	end

	-- getting knocked out while resting in furniture: get up first so the
	-- ragdoll doesn't fight the lying sequence
	if (client.ixFurnitureEntity or client.ixFurnitureGround) then
		if (ix.furniture and ix.furniture.Exit) then
			ix.furniture.Exit(client)
		end
	end

	duration = duration or ix.config.Get("unconsciousDuration", 60)
	reason = reason or "unknown"

	knockouts[client] = {
		wakeTime = CurTime() + duration,
		reason = reason
	}

	-- timed ragdoll: no manual get-up (grace == duration), strips weapons,
	-- observer movetype; helix restores position/control when it ends
	client:SetRagdolled(true, duration, duration)

	-- blackout sting, heard by the player and anyone nearby
	client:EmitSound("combine_tech/stunstick/player_stunned_blackout.mp3", 75, 100, 0.8)

	net.Start("ixUnconsciousStart")
	net.WriteFloat(duration)
	net.WriteString(reason)
	net.Send(client)

	hook.Run("UnconsciousKnockedOut", client, duration, reason)

	return true
end

function ix.unconscious.IsUnconscious(client)
	return knockouts[client] != nil
end

-- wake timer: check once per second
timer.Create("ixUnconsciousWake", 1, 0, function()
	local now = CurTime()

	for client, data in pairs(knockouts) do
		if (!IsValid(client)) then
			knockouts[client] = nil
			continue
		end

		if (!client:Alive()) then
			-- died while out: drop the state, death handles the body
			knockouts[client] = nil

			net.Start("ixUnconsciousEnd")
			net.Send(client)

			continue
		end

		if (now >= data.wakeTime) then
			WakeUp(client)
		end
	end
end)

-- fatigue knockout: poll once per second (same cadence as the survival
-- drain loop). combine are exempt (implants sustain them, matching the
-- hunger/thirst exemption).
timer.Create("ixUnconsciousFatigueCheck", 1, 0, function()
	if (!ix.config.Get("survivalEnabled", true)) then
		return
	end

	for _, client in ipairs(player.GetAll()) do
		local character = client:GetCharacter()

		if (!character or !client:Alive() or client:IsCombine()) then
			continue
		end

		if (knockouts[client]) then
			continue
		end

		-- don't knock out someone actively sleeping in furniture; the
		-- sleep regen is already recovering them
		if (client:GetNetVar("ixSleeping")) then
			continue
		end

		if (character.GetFatigue and (character:GetFatigue() or 100) <= 0) then
			ix.unconscious.KnockOut(client, nil, "fatigue")
		end
	end
end)

hook.Add("PlayerDeath", "ixUnconsciousClearDeath", function(client)
	if (knockouts[client]) then
		knockouts[client] = nil

		if (IsValid(client)) then
			net.Start("ixUnconsciousEnd")
			net.Send(client)
		end
	end
end)

hook.Add("PlayerDisconnected", "ixUnconsciousClearDisconnect", function(client)
	knockouts[client] = nil
end)