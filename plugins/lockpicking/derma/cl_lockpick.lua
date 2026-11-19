-- Skyrim-style lockpicking minigame, client. Ported from Exho's DarkRP
-- Skyrim Lockpick (Workshop 3665127890): rotate the pick with the mouse,
-- hold E to turn the cylinder. At the sweet spot the lock jiggles and the
-- server confirms canTurn; forcing it elsewhere snaps the pick. Q or
-- moving cancels. The server owns the secret angle and all outcomes.

local matLock = Material("vectorerror/gui/lockpicking/lock1.png")
local matLockinside = Material("vectorerror/gui/lockpicking/lockinside.png")
local matLockpick = Material("vectorerror/gui/lockpicking/lockpick.png")

local frame
local canTurn = false

local nextTurnSound, nextPickSound, nextHintSound = 0, 0, 0

local function PlayTurningSounds()
	if (CurTime() > nextTurnSound) then
		surface.PlaySound("vectorerror/function/lockpicking/cylinderturn_" .. math.random(3) .. ".wav")
		nextTurnSound = CurTime() + math.Rand(0.2, 0.5)
		surface.PlaySound("vectorerror/function/lockpicking/cylindersqueak_" .. math.random(3) .. ".wav")
	end
end

local function PlayPickSounds()
	if (CurTime() > nextPickSound) then
		surface.PlaySound("vectorerror/function/lockpicking/pickmovement_" .. math.random(6) .. ".wav")
		nextPickSound = CurTime() + math.Rand(0.5, 1.5)
	end
end

local function PlayHintSound()
	if (CurTime() > nextHintSound) then
		surface.PlaySound("vectorerror/function/lockpicking/lockpick_hint.wav")
		nextHintSound = CurTime() + math.Rand(0.5, 1.5)
	end
end

local function DrawTexturedRectRotatedPoint(x, y, w, h, rot, x0, y0)
	local c = math.cos(math.rad(rot))
	local s = math.sin(math.rad(rot))
	local newx = y0 * s - x0 * c
	local newy = y0 * c + x0 * s

	surface.DrawTexturedRectRotated(x + newx, y + newy, w, h, rot)
end

local function SendEnd()
	net.Start("ixLockpickEnd")
	net.SendToServer()
end

local function CloseFrame(bNotifyServer)
	if (IsValid(frame)) then
		frame:Remove()
	end

	frame = nil

	if (bNotifyServer) then
		SendEnd()
	end
end

local function OpenPanel(door)
	CloseFrame(false)

	canTurn = false

	local baseH = ScrH() / 2.5
	local baseW = baseH
	local insideH = baseH * 0.29
	local insideW = insideH

	local lockRotation = 0
	local newRotation = 0
	local pickRotation = 0
	local oldPickRotation = 0

	local rotatingLock = false
	local canRotate = true
	local bFinished = false

	local holdTime = 0
	local nextCheck = 0
	local hasJiggled = false

	surface.PlaySound("vectorerror/function/lockpicking/enter.wav")

	frame = vgui.Create("DFrame")
	frame:SetSize(ScrW() / 2, ScrH())
	frame:Center()
	frame:ShowCloseButton(false)
	frame:SetTitle("")
	frame:MakePopup()
	frame:SetKeyboardInputEnabled(false)

	frame.Paint = function(pnl)
		local x = pnl:GetWide() / 2 - baseW / 2
		local y = pnl:GetWide() - baseH

		draw.SimpleText("Hold A to turn the lock. Q or moving stops.", "ixMediumFont",
			x + baseW / 2, y + baseH + 30, color_white, TEXT_ALIGN_CENTER)

		-- black backing so no transparency peeks through the cylinder
		surface.SetDrawColor(color_black)
		surface.DrawRect(x + baseW / 4, y + baseH / 4, baseW / 2, baseH / 2)

		-- outside lock
		surface.SetDrawColor(200, 200, 200, 255)
		surface.SetMaterial(matLock)
		surface.DrawTexturedRect(x, y, baseW, baseH)

		-- inside cylinder
		lockRotation = Lerp(10 * FrameTime(), lockRotation, newRotation)
		newRotation = math.Clamp(newRotation, -90, 0)

		local cx, cy = x + baseW / 2, y + baseH / 2 + (insideH / 6)

		surface.SetDrawColor(200, 200, 200, 255)
		surface.SetMaterial(matLockinside)
		surface.DrawTexturedRectRotated(cx, cy, insideW, insideH, lockRotation)

		if (rotatingLock) then
			PlayTurningSounds()

			-- cylinder turned halfway: check the server's verdict
			if (math.abs(lockRotation) > 45) then
				if (canTurn) then
					if (math.abs(lockRotation) > 80 and !bFinished) then
						-- turned far enough at the right angle: unlock
						bFinished = true
						pnl.Think = function() end

						timer.Simple(0.5, function()
							net.Start("ixLockpickUnlock")
							net.SendToServer()
							CloseFrame(false)
						end)
					end
				else
					canRotate = false
				end
			end

			if (math.abs(lockRotation) > 15) then
				holdTime = holdTime + FrameTime()

				if (CurTime() > nextCheck) then
					net.Start("ixLockpickCheck")
					net.WriteUInt(math.abs(pickRotation), 8)
					net.SendToServer()

					nextCheck = CurTime() + 0.5
				end

				-- forcing the wrong angle risks snapping the pick; the
				-- server rolls the break chance and replies with a fresh
				-- start (survived or picks left) or end (last pick broke)
				if (holdTime > ix.config.Get("lockpickBreakTime", 0.3) and !canTurn and !bFinished) then
					holdTime = 0
					bFinished = true
					pnl.Think = function() end

					net.Start("ixLockpickBreak")
					net.SendToServer()
				end
			end
		else
			if (CurTime() > nextCheck) then
				net.Start("ixLockpickCheck")
				net.WriteUInt(math.abs(pickRotation), 8)
				net.SendToServer()

				nextCheck = CurTime() + 0.5
			end

			holdTime = 0

			-- pick angle from the mouse position around the cylinder
			local mX, mY = pnl:ScreenToLocal(gui.MouseX(), gui.MouseY())
			pickRotation = math.deg(math.atan2(mY - cy, mX - cx))
			pickRotation = math.Clamp(pickRotation, -180, 0)

			if (oldPickRotation != pickRotation) then
				PlayPickSounds()
				oldPickRotation = pickRotation

				if (canTurn) then
					PlayHintSound()
				end
			end
		end

		-- the pick itself
		surface.SetDrawColor(200, 200, 200, 255)
		surface.SetMaterial(matLockpick)
		DrawTexturedRectRotatedPoint(cx, cy, baseW, 30, 180 - pickRotation, baseW / 2, 0)
	end

	frame.Think = function(pnl)
		if (bFinished) then
			return
		end

		if (!IsValid(LocalPlayer()) or !LocalPlayer():Alive()) then
			CloseFrame(true)

			return
		end

		if (input.IsKeyDown(KEY_Q)) then
			CloseFrame(true)

			return
		end

		if (input.IsKeyDown(KEY_W) or input.IsKeyDown(KEY_S) or input.IsKeyDown(KEY_D)) then
			CloseFrame(true)

			return
		end

		-- A turns the cylinder (the server strips A from movement)
		if (input.IsKeyDown(KEY_A) and canRotate) then
			rotatingLock = true
			newRotation = newRotation - 5
		else
			rotatingLock = false
			newRotation = newRotation + (200 * FrameTime())

			if (newRotation > -5) then
				canRotate = true
			end
		end

		-- jiggle when the sweet spot is found
		if (canTurn) then
			if (!hasJiggled) then
				lockRotation = lockRotation - 10
				hasJiggled = true
			end
		else
			hasJiggled = false
		end
	end
end

net.Receive("ixLockpickStart", function()
	local door = net.ReadEntity()

	OpenPanel(door)
end)

net.Receive("ixLockpickCanTurn", function()
	canTurn = net.ReadBool()
end)

net.Receive("ixLockpickEnd", function()
	CloseFrame(false)
end)