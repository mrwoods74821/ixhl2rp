-- Skyrim-style lockpicking, server authority. Ported from Exho's DarkRP
-- Skyrim Lockpick (Workshop 3665127890) to Helix: item-based instead of a
-- SWEP, helix doors instead of DarkRP doors, combine-locked doors excluded.
--
-- flow: item Use -> Start (validates door, picks secret angle) -> client
-- minigame sends angle checks -> server answers canTurn -> client reports
-- unlock/break/end. The secret angle never leaves the server. Breaking a
-- pick removes one Lockpick item; if it was the last one the session ends.

util.AddNetworkString("ixLockpickStart")
util.AddNetworkString("ixLockpickCheck")
util.AddNetworkString("ixLockpickCanTurn")
util.AddNetworkString("ixLockpickUnlock")
util.AddNetworkString("ixLockpickBreak")
util.AddNetworkString("ixLockpickEnd")

-- resources for the minigame UI + sounds + item model (bundled in schema
-- content; AddFile so dedicated-server clients download them)
for _, v in ipairs(file.Find("materials/vectorerror/gui/lockpicking/*.png", "GAME")) do
	resource.AddFile("materials/vectorerror/gui/lockpicking/" .. v)
end

for _, v in ipairs(file.Find("sound/vectorerror/function/lockpicking/*.wav", "GAME")) do
	resource.AddFile("sound/vectorerror/function/lockpicking/" .. v)
end

resource.AddFile("models/hello neighbor/alpha props/lockpick.mdl")
resource.AddFile("materials/models/hello neighbor/alpha props/lockpick/lockpick_m.vmt")
resource.AddFile("materials/models/hello neighbor/alpha props/lockpick/lockpick_m.vtf")

local sessions = {}
local EndSession

local function GetSession(client)
	return sessions[client]
end

function EndSession(client, bNotifyClient)
	local session = sessions[client]

	if (!session) then
		return
	end

	sessions[client] = nil

	if (bNotifyClient and IsValid(client)) then
		net.Start("ixLockpickEnd")
		net.Send(client)
	end

	hook.Run("LockpickEnded", client, session.door, false)
end

-- movement keys that cancel the pick (W/S/D). A is the turn key and is
-- stripped from movement instead.
local cancelKeys = IN_FORWARD + IN_BACK + IN_MOVERIGHT

-- freeze the picker while a session is active; W/S/D break out and cancel
hook.Add("SetupMove", "ixLockpickFreeze", function(client, move)
	if (!sessions[client]) then
		return
	end

	if (bit.band(move:GetButtons(), cancelKeys) != 0) then
		EndSession(client, true)

		return
	end

	move:SetButtons(bit.band(move:GetButtons(), bit.bnot(IN_MOVELEFT)))
	move:SetForwardSpeed(0)
	move:SetSideSpeed(0)
	move:SetUpSpeed(0)
	move:SetVelocity(vector_origin)
end)

-- no jumping/crouching out of the pick either
hook.Add("StartCommand", "ixLockpickCommand", function(client, command)
	if (!sessions[client]) then
		return
	end

	if (bit.band(command:GetButtons(), cancelKeys) != 0) then
		EndSession(client, true)

		return
	end

	command:RemoveKey(IN_MOVELEFT + IN_JUMP + IN_DUCK + IN_ATTACK + IN_ATTACK2)
	command:ClearMovement()
end)

-- can this door be picked? locked doors only, and never doors secured by
-- a combine lock (those are Combine-only by design).
local function CanPickDoor(client, door)
	if (!IsValid(door) or !door:IsDoor()) then
		return false, "You need to look at a door."
	end

	if (IsValid(door.ixLock)) then
		return false, "This lock is Combine tech. A pick won't touch it."
	end

	if (!door:IsLocked()) then
		return false, "That door isn't locked."
	end

	local reach = ix.config.Get("lockpickReach", 32)

	if (client:GetShootPos():DistToSqr(door:NearestPoint(client:GetShootPos())) > reach * reach) then
		return false, "You're too far from the door."
	end

	return true
end

-- start a session from the item's Use function. validates the eye-traced
-- door and networks the go-ahead to the client.
function ix.lockpick.Start(client, item)
	if (sessions[client]) then
		client:Notify("You're already picking a lock.")

		return
	end

	local trace = client:GetEyeTrace()
	local door = trace.Entity
	local bCan, reason = CanPickDoor(client, door)

	if (!bCan) then
		client:Notify(reason)

		return
	end

	sessions[client] = {
		door = door,
		item = item,
		angle = math.random(15, 165),
		canTurn = false,
		nextCheck = 0
	}

	net.Start("ixLockpickStart")
	net.WriteEntity(door)
	net.Send(client)

	hook.Run("LockpickStarted", client, door)
end

-- consume one lockpick item from the player's inventory. returns true if
-- any picks remain afterwards.
local function ConsumePick(client)
	local character = client:GetCharacter()

	if (!character) then
		return false
	end

	local inventory = character:GetInventory()
	local picks = inventory:GetItemsByUniqueID("lockpick", true)

	if (#picks == 0) then
		return false
	end

	picks[1]:Remove()

	return inventory:GetItemCount("lockpick", true) > 0
end

net.Receive("ixLockpickCheck", function(length, client)
	local session = GetSession(client)

	if (!session) then
		return
	end

	local angle = net.ReadUInt(8)

	-- anti-bruteforce: at most one check per 0.1s
	if (session.nextCheck > CurTime()) then
		return
	end

	session.nextCheck = CurTime() + 0.1

	local tolerance = ix.config.Get("lockpickTolerance", 10)
	local bCanTurn = math.abs(angle - session.angle) <= tolerance

	if (bCanTurn != session.canTurn) then
		session.canTurn = bCanTurn

		net.Start("ixLockpickCanTurn")
		net.WriteBool(bCanTurn)
		net.Send(client)
	end
end)

net.Receive("ixLockpickUnlock", function(length, client)
	local session = GetSession(client)

	if (!session) then
		return
	end

	local door = session.door

	-- re-validate everything at the moment of success
	local bCan = CanPickDoor(client, door)

	if (!bCan or !session.canTurn) then
		EndSession(client, true)

		return
	end

	sessions[client] = nil

	door:Fire("unlock")
	door:Fire("open", "", 0.6)
	door:Fire("setanimation", "open", 0.6)

	local partner = door:GetDoorPartner()

	if (IsValid(partner)) then
		partner:Fire("unlock")
		partner:Fire("open", "", 0.6)
		partner:Fire("setanimation", "open", 0.6)
	end

	door:EmitSound("vectorerror/function/lockpicking/unlock_" .. math.random(3) .. ".wav")
	client:Notify("The lock clicks open.")

	hook.Run("LockpickEnded", client, door, true)
end)

net.Receive("ixLockpickBreak", function(length, client)
	local session = GetSession(client)

	if (!session) then
		return
	end

	local door = session.door

	-- a failed turn only risks a snap; the roll decides
	local bSnapped = math.random(100) <= ix.config.Get("lockpickBreakChance", 50)

	if (!bSnapped) then
		-- pick survived: the cylinder springs back, keep the same angle
		session.canTurn = false

		client:Notify("The pick bends but holds. The cylinder springs back.")

		net.Start("ixLockpickCanTurn")
		net.WriteBool(false)
		net.Send(client)

		net.Start("ixLockpickStart")
		net.WriteEntity(door)
		net.Send(client)

		return
	end

	local bHasMore = ConsumePick(client)

	client:EmitSound("vectorerror/function/lockpicking/pickbreak_" .. math.random(3) .. ".wav")

	if (bHasMore) then
		-- picks remain: reset the angle and let the client keep going
		session.angle = math.random(15, 165)
		session.canTurn = false

		client:Notify("Your lockpick snapped. You ready another.")

		net.Start("ixLockpickCanTurn")
		net.WriteBool(false)
		net.Send(client)

		net.Start("ixLockpickStart")
		net.WriteEntity(door)
		net.Send(client)
	else
		client:Notify("Your last lockpick snapped.")
		EndSession(client, true)
	end
end)

net.Receive("ixLockpickEnd", function(length, client)
	EndSession(client, false)
end)

-- server-side session guard: drop the session if the player dies, moves
-- away, stops looking at the door, or the door stops being pickable.
timer.Create("ixLockpickGuard", 0.25, 0, function()
	for client, session in pairs(sessions) do
		if (!IsValid(client) or !client:Alive()) then
			EndSession(client, true)
			continue
		end

		local door = session.door
		local bCan = CanPickDoor(client, door)
		local trace = client:GetEyeTrace()

		if (!bCan or trace.Entity != door) then
			EndSession(client, true)
		end
	end
end)

hook.Add("PlayerDeath", "ixLockpickClearDeath", function(client)
	EndSession(client, false)
end)

hook.Add("PlayerDisconnected", "ixLockpickClearDisconnect", function(client)
	sessions[client] = nil
end)

hook.Add("PlayerSwitchWeapon", "ixLockpickClearWeapon", function(client)
	-- pulling out a weapon abandons the pick (no item loss)
	EndSession(client, true)
end)