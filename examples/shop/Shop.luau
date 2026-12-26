-- A sample module to test: a shop that sells items for coins
local Shop = {}

local PRICES = { apple = 2, rope = 10, lantern = 25 }

function Shop.new(coins)
	local shop = { coins = coins, items = {} }

	function shop.buy(item, count)
		local price = PRICES[item]
		if not price then
			error("no such item")
		end
		if type(count) ~= "number" or count % 1 ~= 0 or count < 1 then
			error("count must be a whole number above 0")
		end
		if price * count > shop.coins then
			error("not enough coins")
		end
		shop.coins -= price * count
		shop.items[item] = (shop.items[item] or 0) + count
	end

	return shop
end

return Shop
