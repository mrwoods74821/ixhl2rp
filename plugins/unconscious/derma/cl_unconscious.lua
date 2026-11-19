-- Unconscious screen: fade to black, gray UNCONSCIOUS title, white
-- subtext counting down to wake-up. Driven by the server's start/end
-- messages; the fade-in runs over the first second.

local unconscious = false
local wakeTime = 0
local startTime = 0
local fadeAlpha = 0

surface.CreateFont("ixUnconsciousTitle", {
	font = "Roboto", size = ScreenScale(28), weight = 700, antialias = true, extended = true
})

surface.CreateFont("ixUnconsciousTimer", {
	font = "Roboto", size = ScreenScale(12), weight = 500, antialias = true, extended = true
})

net.Receive("ixUnconsciousStart", function()
	local duration = net.ReadFloat()
	local reason = net.ReadString()

	unconscious = true
	startTime = CurTime()
	wakeTime = CurTime() + duration
	fadeAlpha = 0
end)

net.Receive("ixUnconsciousEnd", function()
	unconscious = false
end)

hook.Add("HUDPaint", "ixUnconsciousScreen", function()
	if (!unconscious) then
		return
	end

	-- fade to black over the first second
	fadeAlpha = math.Approach(fadeAlpha, 255, FrameTime() * 255)

	surface.SetDrawColor(0, 0, 0, fadeAlpha)
	surface.DrawRect(0, 0, ScrW(), ScrH())

	-- text fades in with the screen
	local textAlpha = fadeAlpha
	local cx, cy = ScrW() / 2, ScrH() / 2

	draw.SimpleText("UNCONSCIOUS", "ixUnconsciousTitle", cx, cy - ScreenScale(20),
		Color(150, 150, 150, textAlpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)

	local remaining = math.max(0, wakeTime - CurTime())
	local minutes = math.floor(remaining / 60)
	local seconds = math.floor(remaining % 60)
	local timerText = string.format("Waking up in %d:%02d", minutes, seconds)

	draw.SimpleText(timerText, "ixUnconsciousTimer", cx, cy + ScreenScale(16),
		Color(255, 255, 255, textAlpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

-- block the scoreboard/menu while out (the ragdoll already locks movement)
hook.Add("ScoreboardShow", "ixUnconsciousBlockScoreboard", function()
	if (unconscious) then
		return true
	end
end)