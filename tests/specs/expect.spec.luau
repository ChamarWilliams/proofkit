local expect = require("@proofkit").expect

return function(test)
	test("matchers pass when they should", function()
		expect(1).toBe(1)
		expect({ a = { b = 2 } }).toEqual({ a = { b = 2 } })
		expect(true).toBeTruthy()
		expect(nil).toBeFalsy()
		expect(3).toBeAtMost(3)
		expect(1.05).toBeNear(1, 0.1)
		expect("hello world").toContain("lo w")
	end)

	test("a failure says what it got and wanted", function()
		local ok, message = pcall(function()
			expect({ a = 1 }).toEqual({ a = 2 })
		end)
		expect(ok).toBe(false)
		expect(message).toContain("expected {a=2}, got {a=1}")
	end)

	-- Luau would call __call to loop over such a table, and never finish
	test("a callable table can be compared without hanging", function()
		local callable = setmetatable({}, {
			__call = function(self)
				return self
			end,
		})
		expect(callable).toBe(callable)
		expect(callable).toEqual(callable)
		expect(function()
			expect(callable).toBe(1)
		end).toError("expected 1")
	end)
end
