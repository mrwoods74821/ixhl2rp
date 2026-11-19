-- ---------------------------------------------------------------------------
-- survival screen effects (client):
--   * motion blur when hunger/thirst are low, pulsing in waves that grow
--     stronger and more frequent as HEALTH drops. only critically low thirst
--     produces a permanent (non-pulsing) blur.
--   * fatigue "blinks": the screen fades to full black and back to simulate
--     heavy eyelids. as fatigue falls the eyes stay shut longer and the
--     blinking comes more often. at fatigue 0 the eyes barely open (the
--     unconscious/pass-out system will hook in here later).
-- needs are read from the replicated character variables (GetHunger etc).
-- ---------------------------------------------------------------------------

ix.config.Add("survivalEffects", true, "Whether or not survival screen effects (motion blur, fatigue blinks) are shown.", nil, {
	category = "survival"
})

-- need levels (0-100) at which each effect begins / becomes critical
ix.config.Add("survivalBlurNeedStart", 40, "Hunger/thirst level below which motion blur pulses begin.", nil, {
	data = {min = 0, max = 100},
	category = "survival"
})
ix.config.Add("survivalBlurThirstCritical", 10, "Thirst level below which motion blur becomes permanent.", nil, {
	data = {min = 0, max = 100},
	category = "survival"
})
ix.config.Add("survivalBlinkStart", 40, "Fatigue level below which the eyes start blinking (screen fades to black).", nil, {
	data = {min = 0, max = 100},
	category = "survival"
})

if (!CLIENT) then
	return
end

ix.survival = ix.survival or {}
ix.survival.effects = ix.survival.effects or {}

local effects = ix.survival.effects

-- read a need as a 0-1 fraction, or nil when unavailable/disabled
local function NeedFraction(getter)
	local character = LocalPlayer():GetCharacter()

	if (!character or !character[getter] or !ix.config.Get("survivalEnabled", true)) then
		return nil
	end

	local value = character[getter](character)

	if (value == nil) then
		return nil
	end

	return math.Clamp(value, 0, 100) / 100
end

-- ---------------------------------------------------------------------------
-- motion blur: hunger/thirst low -> pulsing waves; health low -> stronger and
-- more frequent; critically low thirst -> permanent.
-- ---------------------------------------------------------------------------
local blurStrength = 0 -- eased current DrawAlpha (smooths wave edges)

hook.Add("RenderScreenspaceEffects", "ixSurvivalMotionBlur", function()
	if (!ix.config.Get("survivalEffects", true)) then
		return
	end

	local client = LocalPlayer()

	if (!IsValid(client) or !client:Alive()) then
		blurStrength = 0

		return
	end

	local hunger = NeedFraction("GetHunger")
	local thirst = NeedFraction("GetThirst")

	if (!hunger or !thirst) then
		blurStrength = 0

		return
	end

	local start = ix.config.Get("survivalBlurNeedStart", 40) / 100
	local critical = ix.config.Get("survivalBlurThirstCritical", 10) / 100

	-- how low the worse of the two needs is (0 at start threshold, 1 at empty)
	local needSeverity = math.Clamp((start - math.min(hunger, thirst)) / start, 0, 1)

	-- health amplifier: blur intensifies as health falls toward 10
	local healthFraction = math.Clamp(client:Health() / client:GetMaxHealth(), 0, 1)
	local healthSeverity = math.Clamp((0.5 - healthFraction) / 0.4, 0, 1)

	local target = 0

	if (thirst <= critical) then
		-- critically dehydrated: permanent blur, scaled by how bad it is
		local critSeverity = math.Clamp((critical - thirst) / critical, 0, 1)
		target = 0.35 + 0.4 * math.max(critSeverity, healthSeverity)
	elseif (needSeverity > 0) then
		-- pulsing waves: frequency and peak both rise as health drops
		local period = math.max(1.2, 5 - 3.5 * healthSeverity)
		local wave = 0.5 + 0.5 * math.sin(RealTime() * (2 * math.pi / period))
		local peak = (0.2 + 0.5 * healthSeverity) * needSeverity
		target = peak * wave
	end

	-- ease toward the target so waves swell and fade smoothly
	blurStrength = math.Approach(blurStrength, target, FrameTime() * 1.5)

	if (blurStrength > 0.005) then
		DrawMotionBlur(0.2, blurStrength, 0.01)
	end
end)

-- ---------------------------------------------------------------------------
-- fatigue blinks: fade to full black and back, occasionally. lower fatigue
-- -> eyes shut longer and blinks come somewhat more often, but there is
-- always a long open gap between blinks (no rapid-fire fluttering).
-- ---------------------------------------------------------------------------
local blinkTimer = 0      -- counts down to the next blink
local blinkPhase = -1     -- -1 idle, 0 closing, 1 shut, 2 opening
local phaseTimer = 0
local blinkAlpha = 0      -- 0 open .. 1 fully shut

-- durations (seconds) for a blink at the current fatigue severity
local function BlinkDurations(severity)
	-- eyes shut longer as fatigue drops
	local closed = 0.15 + 1.6 * severity
	local transition = 0.18 + 0.5 * severity
	-- open gap stays long: ~12-20s when just tired, ~5-9s when exhausted,
	-- randomized so blinks feel occasional rather than metronomic
	local open = math.Rand(12, 20) - 7 * severity

	return transition, closed, open
end

hook.Add("HUDPaint", "ixSurvivalFatigueBlink", function()
	if (!ix.config.Get("survivalEffects", true)) then
		blinkAlpha = 0

		return
	end

	local client = LocalPlayer()

	if (!IsValid(client) or !client:Alive()) then
		blinkAlpha = 0
		blinkPhase = -1

		return
	end

	-- don't blink while resting (the sleep screen owns the screen then)
	if (client:GetNetVar("ixSleeping")) then
		blinkAlpha = 0
		blinkPhase = -1
		blinkTimer = 0

		return
	end

	local fatigue = NeedFraction("GetFatigue")

	if (!fatigue) then
		blinkAlpha = 0
		blinkPhase = -1

		return
	end

	local start = ix.config.Get("survivalBlinkStart", 40) / 100
	local severity = math.Clamp((start - fatigue) / start, 0, 1)

	if (severity <= 0) then
		-- rested: finish any in-progress blink, then stop
		blinkAlpha = math.Approach(blinkAlpha, 0, FrameTime() * 3)

		if (blinkAlpha <= 0) then
			blinkPhase = -1
		end

		return
	end

	local transition, closed, open = BlinkDurations(severity)
	local dt = FrameTime()

	if (blinkPhase == -1) then
		-- eyes open: count down to the next blink
		blinkTimer = blinkTimer - dt

		if (blinkTimer <= 0) then
			blinkPhase = 0
			phaseTimer = 0
		end
	elseif (blinkPhase == 0) then
		-- closing
		phaseTimer = phaseTimer + dt
		blinkAlpha = math.Clamp(phaseTimer / transition, 0, 1)

		if (phaseTimer >= transition) then
			blinkAlpha = 1
			blinkPhase = 1
			phaseTimer = 0
		end
	elseif (blinkPhase == 1) then
		-- shut (full black)
		phaseTimer = phaseTimer + dt
		blinkAlpha = 1

		if (phaseTimer >= closed) then
			blinkPhase = 2
			phaseTimer = 0
		end
	elseif (blinkPhase == 2) then
		-- opening
		phaseTimer = phaseTimer + dt
		blinkAlpha = math.Clamp(1 - phaseTimer / transition, 0, 1)

		if (phaseTimer >= transition) then
			blinkAlpha = 0
			blinkPhase = -1
			blinkTimer = open
		end
	end

	if (blinkAlpha > 0) then
		surface.SetDrawColor(0, 0, 0, blinkAlpha * 255)
		surface.DrawRect(0, 0, ScrW(), ScrH())
	end
end)
