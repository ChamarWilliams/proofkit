local Prices = require(game.GetService(game, "ReplicatedStorage").Shared.Prices)

local Shop = {}

function Shop.cost(name, count)
	return Prices[name] * count
end

return Shop
