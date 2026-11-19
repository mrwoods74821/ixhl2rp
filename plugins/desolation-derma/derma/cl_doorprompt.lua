-- desolation door prompt: when you look at a door, "+use OPEN" fades in on
-- the door face in the Mailart face; once the door is open it reads CLOSE.
-- purely presentational — the actual open/close still goes through helix's
-- PlayerUse -> door:Use path, so access checks stay server-side.

local PROMPT_FONT = "ixCWDoorPrompt"

surface.CreateFont(PROMPT_FONT, {
	font = ix.cw.font,
	size = 72,
	weight = 600,
	antialias = true,
	extended = true
})

-- fade speed (alpha units per second). ~0.35s to full, ~0.35s to gone.
local FADE_SPEED = 720
-- how close you must be to the door for the prompt to appear (units)
local PROMPT_RANGE = 128
-- 3D2D scale: 72px font * 0.1 = 7.2 world units tall, readable up close
local PROMPT_SCALE = 0.1

-- per-door fade state, keyed by EntIndex. alpha 0..255, plus the last
-- frame time so the fade is framerate-independent.
local fadeState = {}

-- resolve the player's +use key as a human-readable label
local function GetUseKey()
	local binding = input.LookupBinding("+use")

	if (!binding or binding == "") then
		return "USE"
	end

	return string.upper(binding)
end

-- is this door currently open? prop_door_rotating doesn't network m_bOpen
-- to the client, but its animation sequence does: "open"/"openbar" mean
-- open, "idle"/"locked" mean closed. func_door types expose m_bOpen.
local function IsDoorOpen(door)
	local open = door:GetInternalVariable("m_bOpen")

	if (open != nil) then
		return open == true or open == 1
	end

	local seqName = door:GetSequenceName(door:GetSequence())

	if (isstring(seqName)) then
		seqName = seqName:lower()

		if (seqName:find("open") != nil) then
			return true
		end
	end

	return false
end

-- compute the 3D2D anchor on the door face nearest the viewer, mirroring
-- helix's DrawDoorInfo placement so the prompt sits on the door surface.
local function GetDoorFace(door, clientPosition)
	local position = door:LocalToWorld(door:OBBCenter())
	local mins, maxs = door:GetCollisionBounds()
	local size = maxs - mins
	local trace = {
		collisiongroup = COLLISION_GROUP_WORLD,
		ignoreworld = true,
		endpos = position
	}

	if (size.z < size.x and size.z < size.y) then
		trace.start = position - door:GetUp() * size.z
	elseif (size.x < size.y) then
		trace.start = position - door:GetForward() * size.x
	else
		trace.start = position - door:GetRight() * size.y
	end

	trace = util.TraceLine(trace)

	local angles = trace.HitNormal:Angle()
	angles:RotateAroundAxis(angles:Forward(), 90)
	angles:RotateAroundAxis(angles:Right(), 90)

	-- pull the anchor just off the surface so it doesn't z-fight
	local anchor = trace.HitPos + trace.HitNormal * 2

	return anchor, angles
end

local function DrawPrompt(door, alpha, clientPosition)
	local open = IsDoorOpen(door)
	local text = GetUseKey() .. (open and " CLOSE" or " OPEN")

	local anchor, angles = GetDoorFace(door, clientPosition)

	surface.SetFont(PROMPT_FONT)
	local textWidth, textHeight = surface.GetTextSize(text)

	cam.Start3D2D(anchor, angles, PROMPT_SCALE)
		-- soft shadow for legibility against any door material
		surface.SetTextColor(0, 0, 0, alpha * 0.6)
		surface.SetTextPos(-textWidth * 0.5 + 3, -textHeight * 0.5 + 3)
		surface.DrawText(text)

		-- amber desolation prompt
		surface.SetTextColor(245, 224, 91, alpha)
		surface.SetTextPos(-textWidth * 0.5, -textHeight * 0.5)
		surface.DrawText(text)
	cam.End3D2D()
end

hook.Add("PostDrawTranslucentRenderables", "ixCWDoorPrompt", function(bDepth, bSkybox)
	if (bDepth or bSkybox) then
		return
	end

	local client = LocalPlayer()

	if (!IsValid(client) or !client:GetCharacter() or !client:Alive()) then
		return
	end

	-- the door under the crosshair, within use range
	local trace = util.TraceLine({
		start = client:GetShootPos(),
		endpos = client:GetShootPos() + client:GetAimVector() * PROMPT_RANGE,
		filter = client
	})

	local target = trace.Entity
	local now = RealTime()

	-- advance every tracked door's fade toward its target alpha
	for entIndex, state in pairs(fadeState) do
		local door = Entity(entIndex)
		local wanted = 0

		if (IsValid(door) and door == target and door:IsDoor() and !door:GetNetVar("disabled")) then
			wanted = 255
		end

		local dt = now - (state.lastTime or now)
		state.lastTime = now

		if (state.alpha < wanted) then
			state.alpha = math.min(state.alpha + FADE_SPEED * dt, wanted)
		elseif (state.alpha > wanted) then
			state.alpha = math.max(state.alpha - FADE_SPEED * dt, wanted)
		end

		if (state.alpha <= 0) then
			fadeState[entIndex] = nil
		elseif (IsValid(door)) then
			DrawPrompt(door, state.alpha, client:GetPos())
		end
	end

	-- start tracking the aimed door if it's new
	if (IsValid(target) and target:IsDoor() and !target:GetNetVar("disabled") and !fadeState[target:EntIndex()]) then
		fadeState[target:EntIndex()] = {alpha = 0, lastTime = now}
	end
end)