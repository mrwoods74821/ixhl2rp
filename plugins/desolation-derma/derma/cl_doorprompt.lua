-- desolation door prompt: when you look at a door up close, "OPEN" fades in
-- on the door face in the Mailart face; once the door is open it reads
-- "CLOSE". the panel is fixed to the door surface (swings with it, stays
-- parallel to the face). while the door is moving the text fades out
-- quickly, then fades back in quickly once it stops. purely presentational
-- — open/close still goes through helix's PlayerUse path, so access checks
-- stay server-side.

local PROMPT_FONT = "ixCWDoorPrompt"

surface.CreateFont(PROMPT_FONT, {
	font = ix.cw.font,
	size = 72,
	weight = 600,
	antialias = true,
	extended = true
})

-- fade speeds (alpha units per second)
local FADE_IN_SPEED = 720     -- ~0.35s to full when first looking at a still door
local FADE_OUT_SPEED = 720    -- ~0.35s to gone when looking away
local MOVE_FADE_SPEED = 2400  -- ~0.1s to hide while the door is moving
local MOVE_RETURN_SPEED = 2400 -- ~0.1s to return once the door stops moving
-- prompt only appears while aiming at the door within this range (units)
local PROMPT_RANGE = 128
-- 3D2D scale: 72px font * 0.1 = 7.2 world units tall
local PROMPT_SCALE = 0.1
-- angular/linear speed thresholds above which a door counts as "moving"
local MOVE_ANG_THRESHOLD = 2     -- degrees per second
local MOVE_POS_THRESHOLD = 2     -- units per second

-- per-door state, keyed by EntIndex: alpha, lastTime, lastAngles, lastPos, moving
local fadeState = {}
ix.cw.doorPromptState = fadeState

-- door state enum (prop_door_rotating m_eDoorState): 0 closed, 1 opening,
-- 2 open, 3 closing. func_door_rotating doesn't expose it, so fall back to
-- the animation sequence name there.
local function IsDoorOpen(door)
	local state = door:GetInternalVariable("m_eDoorState")

	if (state != nil) then
		-- opening (1) counts as open so the prompt reads CLOSE as it swings
		return state == 1 or state == 2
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

-- is the door physically moving right now? measure angle + position delta
-- since the last frame. works for both func_ and prop_ door types (both
-- rotate via angle change; velocity/sequence/cycle stay static).
local function IsDoorMoving(door, state, dt)
	local angles = door:GetAngles()
	local pos = door:GetPos()

	local moving = false

	if (state.lastAngles and dt > 0) then
		local dYaw = math.abs(math.AngleDifference(angles.y, state.lastAngles.y))
		local dPitch = math.abs(math.AngleDifference(angles.p, state.lastAngles.p))
		local dRoll = math.abs(math.AngleDifference(angles.r, state.lastAngles.r))
		local angSpeed = (dYaw + dPitch + dRoll) / dt

		local posSpeed = pos:Distance(state.lastPos or pos) / dt

		moving = angSpeed > MOVE_ANG_THRESHOLD or posSpeed > MOVE_POS_THRESHOLD
	end

	state.lastAngles = angles
	state.lastPos = pos

	return moving
end

-- spawn flags (Source SDK doors.h):
--   256  SF_DOOR_PUSE   — opens via the player's +use button (use-in-radius)
--   1024 SF_DOOR_PTOUCH — opens when a player touches it
--   2048 SF_DOOR_LOCKED — initially locked (runtime lock is m_bLocked)
--   32768 SF_DOOR_IGNORE_USE — completely ignores +use
local SF_DOOR_PUSE = 256
local SF_DOOR_PTOUCH = 1024
local SF_DOOR_IGNORE_USE = 32768

-- should this door show a prompt to this viewer at all?
--  * touch-opens doors (1024) open automatically: never any text.
--  * doors without the +use flags (256/1024) are Combine-operated (the
--    schema's PlayerUseDoor force-opens exactly those for Combine): only
--    Combine players see a prompt on them.
--  * doors that ignore +use entirely: no text.
local function ShouldShowPrompt(door, client)
	if (door:HasSpawnFlags(SF_DOOR_PTOUCH) or door:HasSpawnFlags(SF_DOOR_IGNORE_USE)) then
		return false
	end

	if (!door:HasSpawnFlags(SF_DOOR_PUSE) and !door:HasSpawnFlags(SF_DOOR_PTOUCH)) then
		return client:IsCombine()
	end

	return true
end

-- the word to display: LOCKED while locked, otherwise OPEN/CLOSE by state.
local function GetPromptText(door, bOpen)
	if (door:IsLocked()) then
		return "LOCKED"
	end

	return bOpen and "CLOSE" or "OPEN"
end

-- the door's flat face: its thinnest OBB axis is the surface normal. the
-- panel is fixed to the door (uses the door's own axes), so it swings with
-- the door and stays parallel to the surface instead of billboarding.
-- returns center, outward unit normal, in-plane up unit vector.
local function GetDoorPlane(door)
	local center = door:LocalToWorld(door:OBBCenter())
	local mins, maxs = door:GetCollisionBounds()
	local size = maxs - mins

	-- thinnest local axis = the face normal
	local axis
	if (size.x <= size.y and size.x <= size.z) then
		axis = door:GetForward()
	elseif (size.y <= size.x and size.y <= size.z) then
		axis = door:GetRight()
	else
		axis = door:GetUp()
	end

	-- in-plane up: world up projected onto the face plane (keeps text upright)
	local worldUp = Vector(0, 0, 1)
	local up = worldUp - axis * worldUp:Dot(axis)

	if (up:LengthSqr() < 0.0001) then
		-- horizontal door (normal ~ world up); use the door forward as up
		up = door:GetForward()
	end

	up = up:GetNormalized()

	return center, axis:GetNormalized(), up
end

-- distance from the door center to its ACTUAL surface along a direction.
-- the collision hull is often padded larger than the visible slab, so using
-- the hull half-thickness makes the panel float on some doors. trace from
-- outside the hull inward toward the center and stop at the door's real
-- surface (same approach helix's door renderer uses). cached per door since
-- the surface distance in local space is constant even as the door swings.
local surfaceCache = {}

local function MeasureSurfaceDistance(door, center, dir)
	local mins, maxs = door:GetCollisionBounds()
	local reach = math.max(maxs.x - mins.x, maxs.y - mins.y, maxs.z - mins.z) + 8

	local tr = util.TraceLine({
		start = center + dir * reach,
		endpos = center,
		filter = function(ent) return ent == door end,
		whitelist = true
	})

	if (tr.Hit and tr.Entity == door) then
		return center:Distance(tr.HitPos)
	end

	-- fallback: hull half-thickness along this axis
	local localDir = door:WorldToLocal(center + dir) - door:WorldToLocal(center)
	local ax = math.abs(localDir.x) > 0.5 and (maxs.x - mins.x)
		or (math.abs(localDir.y) > 0.5 and (maxs.y - mins.y) or (maxs.z - mins.z))

	return ax * 0.5
end

local function GetSurfaceDistance(door, center, dir)
	local cached = surfaceCache[door]

	if (!cached) then
		-- measure both faces once; the normal only flips sign as the door
		-- swings, so the two stored distances cover every later query.
		local front = MeasureSurfaceDistance(door, center, dir)
		local back = MeasureSurfaceDistance(door, center, -dir)
		cached = {refDir = dir, front = front, back = back}
		surfaceCache[door] = cached
	end

	-- same orientation as when measured -> front; flipped -> back
	if (cached.refDir:Dot(dir) > 0) then
		return cached.front
	end

	return cached.back
end

-- build a 3D2D angle whose readable face points along `normal`, upright
-- along `up`. verified against Source SDK AngleVectors/VectorAngles:
-- right = up x normal ; angles = right:AngleEx(right x up).
local function FaceAngles(normal, up)
	local right = up:Cross(normal):GetNormalized()

	if (right:LengthSqr() < 0.0001) then
		right = Vector(1, 0, 0)
	end

	return right:AngleEx(right:Cross(up))
end

local function DrawTextPanel(anchor, angles, text, textWidth, textHeight, alpha)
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

local function DrawPrompt(door, alpha, displayText)
	local text = displayText or "OPEN"

	surface.SetFont(PROMPT_FONT)
	local textWidth, textHeight = surface.GetTextSize(text)

	local center, normal, up = GetDoorPlane(door)

	-- anchor each face just off the door's ACTUAL surface (measured, not the
	-- padded collision hull), so the panel sits on the door on every door.
	local frontDist = GetSurfaceDistance(door, center, normal)
	local backDist = GetSurfaceDistance(door, center, -normal)

	-- front face: readable from the +normal side
	local frontAnchor = center + normal * (frontDist + 1)
	DrawTextPanel(frontAnchor, FaceAngles(normal, up), text, textWidth, textHeight, alpha)

	-- back face: readable from the -normal side (3D2D text is single-sided)
	local backAnchor = center - normal * (backDist + 1)
	DrawTextPanel(backAnchor, FaceAngles(-normal, up), text, textWidth, textHeight, alpha)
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

	-- advance every tracked door's fade toward its target alpha
	for entIndex, state in pairs(fadeState) do
		local door = Entity(entIndex)
		local dt = now - (state.lastTime or now)
		state.lastTime = now

		local bTargeted = IsValid(door) and door == target and door:IsDoor() and !door:GetNetVar("disabled") and ShouldShowPrompt(door, client)
		local bMoving = IsValid(door) and IsDoorMoving(door, state, dt)

		-- target alpha: full when targeted and still, zero otherwise. while
		-- the door is moving we fade out fast; once it stops we fade back in.
		local wanted = (bTargeted and !bMoving) and 255 or 0
		local speed

		if (wanted > state.alpha) then
			-- returning after a move is quick; first appearance is normal
			speed = state.wasMoving and MOVE_RETURN_SPEED or FADE_IN_SPEED
		else
			-- moving doors hide quickly; looking away uses the normal fade
			speed = (bTargeted and bMoving) and MOVE_FADE_SPEED or FADE_OUT_SPEED
		end

		state.wasMoving = bMoving

		if (state.alpha < wanted) then
			state.alpha = math.min(state.alpha + speed * dt, wanted)
		elseif (state.alpha > wanted) then
			state.alpha = math.max(state.alpha - speed * dt, wanted)
		end

		-- latch the displayed word: only refresh it while the panel is fully
		-- hidden, so it never changes mid-fade. the switch lands during the
		-- quick motion fade-out and shows the new word on fade-in.
		if (IsValid(door) and state.alpha <= 0) then
			state.displayText = GetPromptText(door, IsDoorOpen(door))
		end

		if (state.alpha <= 0 and !bTargeted) then
			fadeState[entIndex] = nil
		elseif (IsValid(door) and state.alpha > 0) then
			DrawPrompt(door, state.alpha, state.displayText)
		end
	end

	-- start tracking the aimed door if it's new and eligible for a prompt
	if (IsValid(target) and target:IsDoor() and !target:GetNetVar("disabled") and ShouldShowPrompt(target, client) and !fadeState[target:EntIndex()]) then
		fadeState[target:EntIndex()] = {alpha = 0, lastTime = now}
	end
end)