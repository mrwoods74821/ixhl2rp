-- ---------------------------------------------------------------------------
-- survival need sounds: warning pings (hunger growls, thirst coughs, fatigue
-- yawns) and consumption sounds (eating/drinking). gender is derived from the
-- character model path (/female_ vs /male_), the same convention character
-- creation uses.
--
-- the bodily sounds (growls/coughs/yawns) are emitted from the player entity
-- on the SERVER with a proximity soundlevel, so nearby players hear them too
-- (not globally). the client detects the threshold crossing and asks the
-- server to emit via the ixSurvivalSound net message.
-- ---------------------------------------------------------------------------
ix.survival = ix.survival or {}
ix.survival.sounds = ix.survival.sounds or {}

-- is this player using a female model?
function ix.survival.IsFemale(client)
	local model = client:GetModel()

	return isstring(model) and model:find("/female_", 1, true) != nil
end

-- warning ping pools, keyed by need identifier. each threshold crossing
-- picks one at random.
ix.survival.sounds.warnings = {
	hunger = {
		"needs/hunger_warning_01.mp3",
		"needs/hunger_warning_02.mp3",
		"needs/hunger_warning_03.mp3",
		"needs/hunger_warning_04.mp3"
	},
	thirst = {
		"ambient/voices/cough1.wav",
		"ambient/voices/cough2.wav",
		"ambient/voices/cough3.wav",
		"ambient/voices/cough4.wav"
	},
	fatigue = {
		male = {
			"needs/energy_male_yawn_01.wav",
			"needs/energy_male_yawn_02.wav",
			"needs/energy_male_yawn_03.wav",
			"needs/energy_male_yawn_04.wav",
			"needs/energy_male_yawn_05.wav"
		},
		female = {
			"needs/energy_female_yawn_01.wav",
			-- male_yawn_05 doubles as a second female yawn
			"needs/energy_male_yawn_05.wav"
		}
	}
}

-- consumption pools: eating (food) and drinking. picked at random per use.
ix.survival.sounds.eat = {
	"needs/hunger_eat_01.wav",
	"needs/hunger_eat_02.wav",
	"needs/hunger_eat_03.wav",
	"needs/hunger_eat_04.wav",
	"needs/hunger_eat_05.wav"
}

-- dehydration moans: pained citizen groans played occasionally while
-- critically or fully dehydrated. females use a raised pitch.
ix.survival.sounds.dehydrate = {
	"ambient/voices/citizen_beaten3.wav",
	"ambient/voices/citizen_beaten4.wav"
}

ix.survival.sounds.drink = {
	"needs/thrist_drink_01.wav",
	"needs/thrist_drink_02.wav",
	"needs/thrist_drink_03.wav",
	"needs/thrist_drink_04.wav",
	"needs/thrist_drink_05.wav"
}

-- proximity soundlevels (dB). 60 = normal conversation range, 75 = louder
-- (carries a bit further). these attenuate with distance so only players
-- near you hear the sound.
ix.survival.sounds.levelNeed = 60
ix.survival.sounds.levelCrying = 75

-- pick a random sound from a pool (nil-safe)
local function RandomFrom(pool)
	if (!pool or #pool == 0) then
		return nil
	end

	return pool[math.random(#pool)]
end

-- choose a warning sound + pitch for a player and need identifier. shared so
-- the server emits exactly what the client would have played.
function ix.survival.GetWarningSound(client, identifier)
	local pool = ix.survival.sounds.warnings[identifier]

	if (!pool) then
		return nil, 100
	end

	local bFemale = ix.survival.IsFemale(client)
	local soundPath
	local pitch = 100

	if (identifier == "fatigue") then
		soundPath = RandomFrom(bFemale and pool.female or pool.male)
	elseif (identifier == "thirst") then
		soundPath = RandomFrom(pool)

		-- raise the pitch of coughs for female characters
		if (bFemale) then
			pitch = math.random(120, 135)
		end
	else
		soundPath = RandomFrom(pool)
	end

	return soundPath, pitch
end

-- choose a dehydration moan + pitch for a player. females get a raised
-- pitch, same convention as the thirst coughs.
function ix.survival.GetDehydrateSound(client)
	local soundPath = RandomFrom(ix.survival.sounds.dehydrate)
	local pitch = 100

	if (soundPath and ix.survival.IsFemale(client)) then
		pitch = math.random(120, 135)
	end

	return soundPath, pitch
end

if (SERVER) then
	util.AddNetworkString("ixSurvivalSound")

	-- a client reports a need threshold crossing; emit the bodily sound from
	-- their entity at a proximity soundlevel so nearby players hear it.
	net.Receive("ixSurvivalSound", function(length, client)
		if (!IsValid(client) or !client:Alive() or !client:GetCharacter()) then
			return
		end

		local identifier = net.ReadString()
		local soundPath, pitch = ix.survival.GetWarningSound(client, identifier)

		if (soundPath) then
			client:EmitSound(soundPath, ix.survival.sounds.levelNeed, pitch, 0.7)
		end
	end)
else
	-- play a need's warning ping. the trigger is detected client-side (alert
	-- crossing); ask the server to emit it from the player so it's heard in
	-- realistic proximity by everyone nearby, including yourself.
	function ix.survival.PlayWarning(identifier)
		if (!ix.survival.sounds.warnings[identifier]) then
			return
		end

		net.Start("ixSurvivalSound")
			net.WriteString(identifier)
		net.SendToServer()
	end
end
