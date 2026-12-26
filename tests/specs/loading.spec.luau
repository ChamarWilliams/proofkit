local proofkit = require("@proofkit")
local expect, source, modules = proofkit.expect, proofkit.source, proofkit.modules

local SHOP = "tests/fixtures/Shop.luau"

return function(test)
	test("a module runs with stand-ins for game and require", function()
		local Shop = source.module(SHOP, modules.new({}, { Prices = { Apple = 5 } }))
		expect(Shop.cost("Apple", 3)).toBe(15)
	end)

	test("defaults and later additions are both found", function()
		local registered = {}
		local stubs = modules.new({}, registered, { Prices = { Apple = 1 } })
		expect(source.module(SHOP, stubs).cost("Apple", 2)).toBe(2)
		registered.Prices = { Apple = 9 }
		expect(source.module(SHOP, stubs).cost("Apple", 2)).toBe(18)
	end)

	test("a missing stand-in names the module", function()
		local ok, message = pcall(source.module, SHOP, modules.new({}, {}))
		expect(ok).toBe(false)
		expect(message).toContain('no stand-in for the module "Prices"')
	end)

	test("one function can be cut out of a file", function()
		expect(source.functionText(SHOP, "Shop.cost")).toContain("return Prices[name] * count")
	end)

	test("renamed code fails with a hint", function()
		local ok, message = pcall(source.between, SHOP, "function Shop.sell", "return Shop")
		expect(ok).toBe(false)
		expect(message).toContain("Update the test")
	end)
end
