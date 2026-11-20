-- ---------------------------------------------------------------------------
-- mentality screen/audio effects (client):
--   * contrast/color slowly drains as mentality falls -> full black & white
--     at critically low mentality (DrawColorModify $pp_colour_colour).
--   * below the "very low" threshold the screen blurs and gendered ambient
--     dread sounds play occasionally.
--   * at critically low mentality a crying loop plays in the background
--     (pitched up for female), and recovery is locked server-side.
--   * at zero: a loud squeal, the screen turns red, and a subtle shake
--     builds gradually from critical down to zero.
-- reads the replicated mentality character variable.
-- ---------------------------------------------------------------------------

ix.config.Add("mentalityEffects", true, "Whether or not mentality screen/audio effects are shown.", nil, {
	category = "survival"
})
ix.config.Add("mentalityVeryLow", 40, "Mentality level below which the screen blurs and ambient dread sounds begin.", nil, {
	data = {min = 0, max = 100},
	category = "survival"
})

if (!CLIENT) then
	return
end

ix.survival = ix.survival or {}

-- gendered ambient dread pools (played occasionally when very low)
local ambientMale = {
	"ambient/creatures/town_moan1.wav",
	"ambient/creatures/town_muffled_cry1.wav",
	"ambient/creatures/town_scared_breathing1.wav",
	"ambient/creatures/town_scared_breathing2.wav"
}

local ambientFemale = {
	"ambient/creatures/town_child_scream1.wav",
	"ambient/creatures/town_scared_sob1.wav",
	"ambient/creatures/town_scared_sob2.wav",
	"ambient/voices/playground_memory.wav"
}

local zeroSqueal = "ambient/voices/squeal1.wav"

-- psychosis music: loops for the local player at 50% volume while at zero
local psychosisMusic = "vectorerror/function/mentality/psychosis.mp3"
local psychosisDuration = SoundDuration(psychosisMusic)

if (psychosisDuration <= 0) then
	psychosisDuration = 76
end

-- center-screen kill-urge text at zero mentality (dark red, fades in).
-- variants rotate slowly so the message keeps shifting.
local killUrgeTexts = {
	"I FEEL LIKE KILLING",
	"I NEED TO KILL SOMETHING",
	"MAKE THEM BLEED",
	"I WANT TO TEAR THEM OPEN",
	"THEY ALL HAVE TO DIE",
	"I CAN'T STOP THE URGE",
	"SOMETHING HAS TO BREAK",
	"I HUNGER FOR IT"
}

surface.CreateFont("ixMentalityUrgeFont", {
	font = "Times New Roman",
	size = ScreenScale(26),
	weight = 700,
	antialias = true,
	extended = true
})

hook.Add("ScreenResolutionChanged", "ixMentalityUrgeFontResize", function()
	surface.CreateFont("ixMentalityUrgeFont", {
		font = "Times New Roman",
		size = ScreenScale(26),
		weight = 700,
		antialias = true,
		extended = true
	})
end)

-- eased visual state (smooths transitions as mentality changes)
local desat = 0          -- 0 full color .. 1 black & white
local blurAmount = 0     -- DrawMotionBlur DrawAlpha
local redAmount = 0      -- 0 none .. 1 full red grade
local darkAmount = 0     -- 0 none .. 1 max darkening (critical -> zero)
local shakeSeverity = 0  -- 0 none .. 1 at zero mentality

-- audio state
local ambientTimer = 0
local bWasZero = false

-- psychosis music state (zero mentality)
local psychosisSound = nil
local psychosisRestart = 0

-- center-screen kill-urge text fade (0 hidden .. 1 fully shown)
local urgeAlpha = 0

local function GetMentalityFraction()
	local character = LocalPlayer():GetCharacter()

	if (!character or !character.GetMentality or !ix.config.Get("mentalityEnabled", true)) then
		return nil
	end

	return math.Clamp(character:GetMentality(), 0, 100) / 100
end

local function IsFemale()
	if (ix.survival.IsFemale) then
		return ix.survival.IsFemale(LocalPlayer())
	end

	local model = LocalPlayer():GetModel()

	return isstring(model) and model:find("/female_", 1, true) != nil
end

local function StopPsychosis()
	if (psychosisSound) then
		psychosisSound:Stop()
		psychosisSound = nil
	end
end

-- ---------------------------------------------------------------------------
-- visual effects: desaturation + blur + red grade + darkening
-- (RenderScreenspaceEffects). all color work uses GMod's DrawColorModify
-- shader rather than painting a flat overlay on the screen.
-- ---------------------------------------------------------------------------
hook.Add("RenderScreenspaceEffects", "ixMentalityVisuals", function()
	if (!ix.config.Get("mentalityEffects", true)) then
		desat, blurAmount, redAmount, darkAmount = 0, 0, 0, 0

		return
	end

	local client = LocalPlayer()
	local fraction = GetMentalityFraction()

	if (!IsValid(client) or !client:Alive() or !fraction) then
		desat, blurAmount, redAmount, darkAmount = 0, 0, 0, 0

		return
	end

	local critical = ix.config.Get("mentalityCritical", 15) / 100
	local veryLow = ix.config.Get("mentalityVeryLow", 40) / 100
	local mentality = fraction

	-- color drains from full (100) to black & white at critical, then the
	-- red grade takes over: saturation returns as red builds so the screen
	-- transitions from grayscale INTO red (not stuck black & white).
	local desatTarget = math.Clamp((1 - mentality) / (1 - critical), 0, 1)

	-- blur begins below veryLow, strengthening toward critical
	local blurTarget = 0

	if (mentality < veryLow) then
		blurTarget = math.Clamp((veryLow - mentality) / veryLow, 0, 1) * 0.5
	end

	-- red grade builds from critical down to zero (full red at zero)
	local redTarget = math.Clamp((critical - mentality) / critical, 0, 1)

	-- as red builds, undo the grayscale so the red color shows through.
	-- at critical: full B&W (desat 1, red 0). at zero: full red (desat 0, red 1).
	desatTarget = desatTarget * (1 - redTarget)

	-- the screen also darkens and loses contrast over that same range,
	-- subtly: the world sinks toward a dim, crushed red as the mind breaks
	local darkTarget = redTarget

	local dt = FrameTime()
	desat = math.Approach(desat, desatTarget, dt * 0.15)
	blurAmount = math.Approach(blurAmount, blurTarget, dt * 0.5)
	redAmount = math.Approach(redAmount, redTarget, dt * 0.4)
	darkAmount = math.Approach(darkAmount, darkTarget, dt * 0.4)

	if (blurAmount > 0.005) then
		DrawMotionBlur(0.2, blurAmount, 0.01)
	end

	-- one combined color grade. every field is set explicitly because the
	-- shader retains the last value of any field you omit.
	--   colour   = saturation (1 -> 0 as the mind drains)
	--   contrast = multiplies every channel; <1 darkens/crushes
	--   brightness = added to every channel; negative darkens further
	--   mul/add  = red grade: lift red, suppress green & blue
	if (desat > 0.001 or redAmount > 0.001 or darkAmount > 0.001) then
		DrawColorModify({
			["$pp_colour_colour"] = 1 - desat,
			["$pp_colour_contrast"] = 1 - 0.30 * darkAmount,
			["$pp_colour_brightness"] = -0.10 * darkAmount,
			["$pp_colour_addr"] = 0.18 * redAmount,
			["$pp_colour_addg"] = -0.06 * redAmount,
			["$pp_colour_addb"] = -0.06 * redAmount,
			["$pp_colour_mulr"] = 0,
			["$pp_colour_mulg"] = 0.25 * redAmount,
			["$pp_colour_mulb"] = 0.25 * redAmount
		})
	end
end)

-- ---------------------------------------------------------------------------
-- audio + shake (Think): ambient dread, crying loop, zero squeal, shake
-- ---------------------------------------------------------------------------
hook.Add("Think", "ixMentalityAudioShake", function()
	local client = LocalPlayer()

	if (!ix.config.Get("mentalityEffects", true) or !IsValid(client) or !client:Alive()) then
		StopPsychosis()
		bWasZero = false
		shakeSeverity = 0

		return
	end

	local fraction = GetMentalityFraction()

	if (!fraction) then
		StopPsychosis()
		bWasZero = false
		shakeSeverity = 0

		return
	end

	local critical = ix.config.Get("mentalityCritical", 15) / 100
	local veryLow = ix.config.Get("mentalityVeryLow", 40) / 100
	local mentality = fraction
	local bFemale = IsFemale()
	local now = CurTime()

	-- occasional ambient dread sounds when very low (more often as it drops)
	if (mentality < veryLow) then
		ambientTimer = ambientTimer - FrameTime()

		if (ambientTimer <= 0) then
			local pool = bFemale and ambientFemale or ambientMale
			local soundPath = pool[math.random(#pool)]

			surface.PlaySound(soundPath)

			-- interval shrinks from ~20s toward ~7s as mentality falls
			local severity = math.Clamp((veryLow - mentality) / veryLow, 0, 1)
			ambientTimer = math.Rand(7, 20) * (1 - 0.6 * severity)
		end
	else
		ambientTimer = 0
	end

	-- crying loop is now emitted server-side from the player entity at a
	-- proximity soundlevel (sh_mentality.lua), so nearby players hear it.

	-- zero mentality: loud squeal once on reaching zero
	local bZero = mentality <= 0

	if (bZero and !bWasZero) then
		client:EmitSound(zeroSqueal, 90, 100, 0.9)
	end

	bWasZero = bZero

	-- psychosis music: loops at 50% volume while at zero mentality
	if (bZero) then
		if (!psychosisSound or !psychosisSound:IsPlaying()) then
			if (!psychosisSound) then
				psychosisSound = CreateSound(client, psychosisMusic)
				psychosisSound:SetSoundLevel(0) -- audible only to the local player
			end

			psychosisSound:PlayEx(0.5, 100)
			psychosisRestart = now + psychosisDuration
		elseif (now >= psychosisRestart) then
			psychosisSound:PlayEx(0.5, 100)
			psychosisRestart = now + psychosisDuration
		end
	else
		StopPsychosis()
	end

	-- subtle shake building gradually from critical down to zero
	local shakeTarget = 0

	if (mentality <= critical) then
		shakeTarget = math.Clamp((critical - mentality) / critical, 0, 1)
	end

	shakeSeverity = math.Approach(shakeSeverity, shakeTarget, FrameTime() * 0.3)

	if (shakeSeverity > 0.01) then
		-- gentle: amplitude up to ~1.6 units, re-applied in short bursts
		util.ScreenShake(client:GetPos(), 1.6 * shakeSeverity, 25, 0.3, 0)
	end
end)

-- ---------------------------------------------------------------------------
-- center-screen kill-urge text: fades in (dark red) at zero mentality, with
-- slowly rotating variants. fades back out if the mind somehow recovers.
-- ---------------------------------------------------------------------------
hook.Add("HUDPaint", "ixMentalityKillUrge", function()
	local client = LocalPlayer()
	local fraction = GetMentalityFraction()
	local bZero = ix.config.Get("mentalityEffects", true)
		and IsValid(client) and client:Alive() and fraction != nil and fraction <= 0

	-- ease in over ~2s at zero, ease out otherwise
	urgeAlpha = math.Approach(urgeAlpha, bZero and 1 or 0, FrameTime() * (bZero and 0.5 or 0.8))

	if (urgeAlpha <= 0.01) then
		return
	end

	-- rotate the message slowly so it keeps shifting
	local index = math.floor(RealTime() / 4) % #killUrgeTexts + 1
	local text = killUrgeTexts[index]

	-- dark red, with a faint pulse so it feels like it's breathing
	local pulse = 0.85 + 0.15 * math.sin(RealTime() * 2)
	local alpha = urgeAlpha * 255 * pulse

	draw.SimpleText(
		text, "ixMentalityUrgeFont",
		ScrW() * 0.5, ScrH() * 0.5,
		Color(120, 12, 12, alpha),
		TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER
	)
end)
