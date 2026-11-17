
ix.currency.symbol = ""
ix.currency.singular = "token"
ix.currency.plural = "tokens"

ix.config.SetDefault("scoreboardRecognition", true)
ix.config.SetDefault("communityURL", "https://discord.gg/WnjnvJXe3x")
ix.config.SetDefault("font", "Mailart Rubberstamp")
ix.config.SetDefault("genericFont", "Times New Roman")
ix.config.SetDefault("color", Color(255, 235, 105, 255))
ix.config.SetDefault("intro", false)
ix.config.SetDefault("allowGlobalOOC", false)
ix.config.SetDefault("permakill", true)
ix.config.SetDefault("thirdperson", true)
ix.config.SetDefault("music", "desolation/music/gui/desolation-menu.mp3")
ix.config.SetDefault("maxAttributes", 60)

ix.config.Add("rationTokens", 20, "The amount of tokens that a person will get from a ration", nil, {
	data = {min = 0, max = 1000},
	category = "economy"
})

ix.config.Add("rationInterval", 300, "How long a person needs to wait in seconds to get their next ration", nil, {
	data = {min = 0, max = 86400},
	category = "economy"
})
