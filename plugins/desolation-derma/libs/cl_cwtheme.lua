-- desolation clockwork-style theme: constants, fonts, 9-slice backgrounds.
-- lives in libs/ so the plugin loader includes it BEFORE derma/ (and before
-- any other plugin's derma that alphabetically follows desolation-derma).
-- the vgui controls built on this theme stay in derma/cl_cwcontrols.lua.

-- clockwork-style derma controls, rebuilt natively for helix.
-- replicates cwLabelButton / cwPanelList / cwBasicForm / cwSpawnIcon /
-- the 9-sliced grunge backgrounds from clockwork's framework derma,
-- using the desolation content assets (verified identical to hl2rp2's).

-- theme constants (clockwork hl2rp schema/cl_theme.lua)
ix.cw = ix.cw or {}
ix.cw.font = "Mailart Rubberstamp"
ix.cw.information = Color(255, 228, 54)
ix.cw.targetID = Color(241, 208, 94)
ix.cw.formColor = Color(245, 224, 91)
ix.cw.formHelp = Color(255, 255, 255)
ix.cw.disabled = Color(205, 205, 205)
ix.cw.shadow = Color(0, 0, 0, 150)

-- resolution scale factor: 1.0 at the 1080p reference height, clamped so
-- tiny windows stay legible and ultrawide/4K screens don't blow up. all
-- fixed-pixel derma sizes and the form/input fonts multiply by this.
function ix.cw.Scale()
	return math.Clamp(ScrH() / 1080, 0.7, 1.6)
end

-- scaled pixel helper (rounded to keep surface sizes integral)
function ix.cw.S(px)
	return math.max(1, math.floor(px * ix.cw.Scale() + 0.5))
end

surface.CreateFont("ixCWMenuSmall", {
	font = ix.cw.font, size = ScreenScale(14), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixCWMenuTiny", {
	font = ix.cw.font, size = ScreenScale(12), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixCWFormLabel", {
	font = ix.cw.font, size = ix.cw.S(21), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixCWFormTitle", {
	font = ix.cw.font, size = ix.cw.S(24), weight = 600, antialias = true, extended = true
})

-- readable input fonts: typed text uses a plain font (not the decorative
-- Mailart face) so players can read names/descriptions easily. the
-- description uses a smaller size than the single-line name field.
surface.CreateFont("ixCWInput", {
	font = "Roboto", size = ix.cw.S(18), weight = 500, antialias = true, extended = true
})
surface.CreateFont("ixCWInputSmall", {
	font = "Roboto", size = ix.cw.S(16), weight = 500, antialias = true, extended = true
})

-- story option descriptions: Times New Roman, the size the option rows
-- measure their wrapped height with
surface.CreateFont("ixCWStoryDesc", {
	font = "Times New Roman", size = ix.cw.S(16), weight = 500, antialias = true, extended = true
})

-- button font for the settings/config/directory panels: plain Times New
-- Roman so the interactive controls read clearly (titles stay Mailart).
surface.CreateFont("ixCWButton", {
	font = "Times New Roman", size = ScreenScale(14), weight = 600, antialias = true, extended = true
})

-- weight bar readout: Times New Roman, a touch smaller than the button font
surface.CreateFont("ixCWWeight", {
	font = "Times New Roman", size = ScreenScale(9), weight = 600, antialias = true, extended = true
})

-- tooltip title: Mailart, amber (desolation tooltips are text-only)
surface.CreateFont("ixCWTooltipTitle", {
	font = ix.cw.font, size = ix.cw.S(23), weight = 600, antialias = true, extended = true
})

-- tooltip description: plain readable body text, a touch larger than stock
surface.CreateFont("ixCWTooltipText", {
	font = "Times New Roman", size = ix.cw.S(19), weight = 500, antialias = true, extended = true
})

hook.Add("ScreenResolutionChanged", "ixCWFonts", function()
	surface.CreateFont("ixCWMenuSmall", {
		font = ix.cw.font, size = ScreenScale(14), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWMenuTiny", {
		font = ix.cw.font, size = ScreenScale(12), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWFormLabel", {
		font = ix.cw.font, size = ix.cw.S(21), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWFormTitle", {
		font = ix.cw.font, size = ix.cw.S(24), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWInput", {
		font = "Roboto", size = ix.cw.S(18), weight = 500, antialias = true, extended = true
	})
	surface.CreateFont("ixCWInputSmall", {
		font = "Roboto", size = ix.cw.S(16), weight = 500, antialias = true, extended = true
	})
	surface.CreateFont("ixCWStoryDesc", {
		font = "Times New Roman", size = ix.cw.S(16), weight = 500, antialias = true, extended = true
	})
	surface.CreateFont("ixCWButton", {
		font = "Times New Roman", size = ScreenScale(14), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWWeight", {
		font = "Times New Roman", size = ScreenScale(9), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWTooltipTitle", {
		font = ix.cw.font, size = ix.cw.S(23), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWTooltipText", {
		font = "Times New Roman", size = ix.cw.S(19), weight = 500, antialias = true, extended = true
	})
end)

-- 9-slice drawing (clockwork render:AddSlice9 / SLICE_OBJECT:Draw).
-- corners stay fixed-size, edges and center stretch.
local slices = {}

function ix.cw.Slice(path, corner)
	local key = path .. ":" .. corner

	if (slices[key]) then
		return slices[key]
	end

	local material = Material(path, "noclamp")
	local w, h = material:Width(), material:Height()
	local slice = {
		material = material,
		corner = corner,
		left = corner / w,
		right = (w - corner) / w,
		top = corner / h,
		bottom = (h - corner) / h
	}

	function slice:Draw(x, y, w, h, color, overrideCorner)
		local c = overrideCorner or self.corner
		local l, r, t, b = self.left, self.right, self.top, self.bottom

		surface.SetMaterial(self.material)
		surface.SetDrawColor(color or color_white)

		-- corners
		surface.DrawTexturedRectUV(x, y, c, c, 0, 0, l, t)
		surface.DrawTexturedRectUV(x + w - c, y, c, c, r, 0, 1, t)
		surface.DrawTexturedRectUV(x, y + h - c, c, c, 0, b, l, 1)
		surface.DrawTexturedRectUV(x + w - c, y + h - c, c, c, r, b, 1, 1)

		-- edges
		surface.DrawTexturedRectUV(x + c, y, w - c * 2, c, l, 0, r, t)
		surface.DrawTexturedRectUV(x + c, y + h - c, w - c * 2, c, l, b, r, 1)
		surface.DrawTexturedRectUV(x, y + c, c, h - c * 2, 0, t, l, b)
		surface.DrawTexturedRectUV(x + w - c, y + c, c, h - c * 2, r, t, 1, b)

		-- center
		surface.DrawTexturedRectUV(x + c, y + c, w - c * 2, h - c * 2, l, t, r, b)
	end

	slices[key] = slice
	return slice
end

-- grunge backgrounds used across the menus
ix.cw.bgTransparent = ix.cw.Slice("vectorerror/gui/transparent.png", 20)
ix.cw.bgSmall = ix.cw.Slice("vectorerror/gui/small.png", 6)
ix.cw.bgSmallDark = ix.cw.Slice("vectorerror/gui/small_dark.png", 6)
ix.cw.bgLarge = ix.cw.Slice("vectorerror/gui/large.png", 28)

