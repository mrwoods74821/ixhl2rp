netstream.Hook("ixCraftItem", function(ply, data, data2)
	local id = istable(data) and data[1] or data
	local char = ply:GetChar()

	if (!char or !id) then
		return
	end

	local inv = char:GetInventory()
	local recipe = STORED_RECIPES[id]

	if (!recipe or !inv) then
		return
	end

	local requirements = recipe.req or {}
	local results = recipe.results or {}
	local skills = recipe.skill
	local guns = recipe.guns or false

	-- blueprint recipes require the studied blueprint (server-side gate)
	if (recipe.blueprint) then
		local blueprints = char:GetData("blueprints", {})

		if (!table.HasValue(blueprints, recipe.blueprint)) then
			ply:Notify("You have not studied the blueprint for this recipe.")

			return
		end
	end

	local missing = {}

	for k, v in pairs(requirements) do
		if (inv:GetItemCount(k) < v) then
			local i = ix.item.Get(k)
			missing[#missing + 1] = i and i.name or k
		end
	end

	if (#missing > 0) then
		ply:Notify("You do not have enough items to complete this recipe! You need more of: " .. table.concat(missing, ", "))

		return
	end

	if (skills) then
		for k, v in pairs(skills) do
			if (char:GetAttribute(k, 0) < v) then
				ply:Notify("You do not have enough skill to craft this item.")

				return
			end
		end
	end

	-- consume requirements first; tools (isTool) are kept, matching the
	-- original plugin behavior (a scrap hammer is not used up)
	for k, v in pairs(requirements) do
		for i = 1, v do
			local item = inv:HasItem(k)

			if (item and !item.isTool) then
				item:Remove()
			end
		end
	end

	local received = {}

	for k, v in pairs(results) do
		inv:Add(k, v)
		received[#received + 1] = k .. " (" .. v .. "x)"
	end

	ply:Notify("You have successfully crafted this recipe.")

	char:UpdateAttrib("eng", 0.1)

	if (guns) then
		char:UpdateAttrib("guns", 1)
	end

	ix.log.AddRaw(ply:Name() .. " has crafted " .. tostring(id) .. " and received: " .. table.concat(received, ", "))
end)