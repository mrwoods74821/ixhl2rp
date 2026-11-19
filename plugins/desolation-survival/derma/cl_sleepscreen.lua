-- sleep screen: fades to black with gray Times New Roman "SLEEPING" text
-- while the player is resting (ixSleeping net var set by sh_furniture).
-- fades back out when they wake up or exit the furniture.

local function CreateSleepFont()
	surface.CreateFont("ixSleepFont", {
		font = "Times New Roman",
		size = ScreenScale(28),
		weight = 700,
		antialias = true,
		extended = true
	})

	surface.CreateFont("ixSleepHintFont", {
		font = "Times New Roman",
		size = ScreenScale(11),
		weight = 500,
		antialias = true,
		extended = true
	})
end

CreateSleepFont()

hook.Add("ScreenResolutionChanged", "ixSleepFontResize", function()
	CreateSleepFont()
end)

local fraction = 0

hook.Add("HUDPaint", "ixSleepScreen", function()
	local client = LocalPlayer()
	local bSleeping = client:GetNetVar("ixSleeping") and true or false

	-- ease toward black while asleep, back to clear when awake
	local target = bSleeping and 1 or 0
	local speed = bSleeping and 0.5 or 0.8 -- ~2s in, ~1.25s out
	fraction = math.Approach(fraction, target, FrameTime() * speed)

	if (fraction <= 0) then
		return
	end

	local w, h = ScrW(), ScrH()

	surface.SetDrawColor(0, 0, 0, fraction * 255)
	surface.DrawRect(0, 0, w, h)

	-- text fades in during the second half of the black fade
	local textAlpha = math.Clamp((fraction - 0.5) * 2, 0, 1) * 255

	if (textAlpha > 0) then
		draw.SimpleText(
			"SLEEPING", "ixSleepFont",
			w * 0.5, h * 0.5,
			Color(170, 170, 170, textAlpha),
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER
		)

		-- wake-up hint: the player's actual +use bind, or SPACEBAR
		local useKey = input.LookupBinding("+use") or "E"
		local hint = "PRESS " .. string.upper(useKey) .. " OR SPACEBAR TO WAKE UP"

		draw.SimpleText(
			hint, "ixSleepHintFont",
			w * 0.5, h * 0.5 + ScreenScale(26),
			Color(255, 255, 255, textAlpha),
			TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER
		)
	end
end)
