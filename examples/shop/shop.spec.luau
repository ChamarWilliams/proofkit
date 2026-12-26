-- Setup shared by tests, one test over many inputs, errors, and random input
local expect = require("@proofkit").expect
local Shop = require("./Shop")

return function(test)
	test.fixture("shop", function()
		return Shop.new(100)
	end)

	test("buying takes coins and adds the item", function(t)
		t.shop.buy("rope", 3)
		expect(t.shop.coins).toBe(70)
		expect(t.shop.items).toEqual({ rope = 3 })
	end)

	test.each("{count} x {item} costs {total}", {
		{ item = "apple", count = 5, total = 10 },
		{ item = "lantern", count = 2, total = 50 },
	}, function(t, case)
		t.shop.buy(case.item, case.count)
		expect(t.shop.coins).toBe(100 - case.total)
	end)

	test("you can't spend what you don't have", function(t)
		expect(function()
			t.shop.buy("lantern", 5)
		end).toError("not enough coins")
		expect(t.shop.coins).toBe(100)
	end)

	test.random("no count makes coins go up or below zero", function(t, random)
		pcall(t.shop.buy, "apple", random:any())
		expect(t.shop.coins).toBeAtLeast(0)
		expect(t.shop.coins).toBeAtMost(100)
	end)
end
