-- desolation door prompt: when you look at a door up close, "<use> OPEN"
-- fades in on the door face in the Mailart face; once the door is open it
-- reads CLOSE. the text is anchored to the door's player-facing surface,
-- so it stays glued to the door (and swings with it) as you look around.
-- purely presentational — open/close still goes through helix's PlayerUse
-- path, so access checks stay server-side.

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
-- prompt only appears while aiming at the door within this range (units)
local PROMPT_RANGE = 128
-- 3D2D scale: 72px font * 0.1 = 7.2 world units tall
local PROMPT_SCALE = 0.1

-- per-door fade state, keyed by EntIndex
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

-- anchor point on the door surface that faces the viewer. cast a ray from
-- the door center toward the viewer and exit the door's OBB: the exit point
-- is on the near face, and it follows the door's rotation when it swings.
local function GetDoorFace(door, viewerPos)
	local center = door:LocalToWorld(door:OBBCenter())
	local dir = (viewerPos - center):GetNormalized()

	if (dir:LengthSqr() < 0.0001) then
		return center, dir:Angle()
	end

	-- direction in the door's local space
	local localOrigin = door:WorldToLocal(center)
	local localDir = door:WorldToLocal(center + dir) - localOrigin

	local mins, maxs = door:GetCollisionBounds()

	-- ray-box exit distance from the center (slab method)
	local tExit = math.huge

	for _, axis in ipairs({"x", "y", "z"}) do
		local d = localDir[axis]

		if (math.abs(d) > 0.0001) then
			local bound = d > 0 and maxs[axis] or mins[axis]
			local t = bound / d

			if (t > 0 and t < tExit) then
				tExit = t
			end
		end
	end

	if (tExit == math.huge) then
		tExit = 0
	end

	-- just off the surface so it doesn't z-fight
	local anchor = center + dir * (tExit + 2)

	-- orient the readable face TOWARD the viewer, upright. 3D2D text is
	-- single-sided (the official ENTITY:Draw example draws front+back
	-- separately), so the plane normal must point at the viewer. verified
	-- against the Source SDK AngleVectors/VectorAngles: with right = up x dir
	-- and angles = right:AngleEx(right x up), the readable normal equals dir
	-- and the text stays upright for horizontal viewing.
	local worldUp = Vector(0, 0, 1)
	local right = worldUp:Cross(dir):GetNormalized()

	if (right:LengthSqr() < 0.0001) then
		-- looking straight up/down at the door; pick an arbitrary horizontal right
		right = Vector(1, 0, 0)
	end

	local angles = right:AngleEx(right:Cross(worldUp))

	return anchor, angles
end

local function DrawPrompt(door, alpha, viewerPos)
	local open = IsDoorOpen(door)
	local text = GetUseKey() .. (open and " CLOSE" or " OPEN")

	local anchor, angles = GetDoorFace(door, viewerPos)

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
	local shootPos = client:GetShootPos()
	local trace = util.TraceLine({
		start = shootPos,
		endpos = shootPos + client:GetAimVector() * PROMPT_RANGE,
		filter = client
	})

	local target = trace.Entity
	local now = RealTime()
	local viewerPos = client:GetPos() + Vector(0, 0, 64)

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
			DrawPrompt(door, state.alpha, viewerPos)
		end
	end

	-- start tracking the aimed door if it's new
	if (IsValid(target) and target:IsDoor() and !target:GetNetVar("disabled") and !fadeState[target:EntIndex()]) then
		fadeState[target:EntIndex()] = {alpha = 0, lastTime = now}
	end
end)