-- Unconscious screen: fade to black with gray Times New Roman
-- "UNCONSCIOUS" text. Helix's ragdoll wake-up action bar provides the
-- progress indicator, so no custom timer text is drawn here.

local function CreateUnconsciousFont()
	surface.CreateFont("ixUnconsciousTitle", {
		font = "Times New Roman",
		size = ScreenScale(28),
		weight = 700,
		antialias = true,
		extended = true
	})
end

CreateUnconsciousFont()

hook.Add("ScreenResolutionChanged", "ixUnconsciousFontResize", function()
	CreateUnconsciousFont()
end)

local unconscious = false
local fadeAlpha = 0

net.Receive("ixUnconsciousStart", function()
	net.ReadFloat() -- duration (helix's action bar shows the progress)
	net.ReadString() -- reason

	unconscious = true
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
	draw.SimpleText("UNCONSCIOUS", "ixUnconsciousTitle", ScrW() / 2, ScrH() / 2,
		Color(150, 150, 150, fadeAlpha), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
end)

-- block the scoreboard/menu while out (the ragdoll already locks movement)
hook.Add("ScoreboardShow", "ixUnconsciousBlockScoreboard", function()
	if (unconscious) then
		return true
	end
end)