local luautest = require("@luautest")
local expect, Signal = luautest.expect, luautest.Signal

local function message(body: () -> ()): string
	local ok, problem = pcall(body)
	assert(not ok, "that check should have failed")
	return problem
end

return function(test)
	test("never turns a check around", function()
		expect(1).never.toBe(2)
		expect({ 1 }).never.toEqual({ 2 })
		expect(false).never.toBeTruthy()
		expect("abc").never.toContain("z")
		expect(0).never.toBeNil()
		expect(function() end).never.toError()
		expect(message(function()
			expect(5).never.toBe(5)
		end)).toContain("expected never 5, got 5")
	end)

	test("toBeNil and toBeAtLeast", function()
		expect(nil).toBeNil()
		expect(3).toBeAtLeast(3)
		expect(message(function()
			expect(2).toBeAtLeast(3)
		end)).toContain("expected at least 3, got 2")
	end)

	test("a value of the wrong type fails, even after never", function()
		for _, body in
			{
				function()
					expect(nil).never.toContain("x")
				end,
				function()
					expect("1").never.toBeAtMost(0)
				end,
				function()
					expect(nil).never.toBeNear(1, 1)
				end,
				function()
					expect(5).never.toError()
				end,
			}
		do
			expect(message(body)).toContain("needs a")
		end
	end)

	test("toError matches plain text", function()
		expect(function()
			error("price (gold) must be positive")
		end).toError("price (gold)")
		expect(message(function()
			expect(function() end).toError()
		end)).toContain("expected an error, got no error")
		expect(message(function()
			expect(function()
				error("boom")
			end).toError("bang")
		end)).toContain('expected an error containing "bang"')
	end)

	test("toError lets a skip through", function(t)
		expect(message(function()
			expect(function()
				t.skip("later")
			end).toError()
		end)).toContain("luautest.skip: later")
	end)

	test("toEqual names each difference, five at most", function()
		local text = message(function()
			expect({ player = { health = 90, name = "a" } }).toEqual({ player = { health = 100, name = "a" } })
		end)
		expect(text).toContain(".player.health: expected 100, got 90")
		expect(text).toContain("tests/specs/checks.spec.luau:")
		text = message(function()
			expect({ 1, 2, 3, 4, 5, 6, 7 }).toEqual({})
		end)
		expect(text).toContain("[5]: expected nil, got 5")
		expect(text).never.toContain("[6]:")
		expect(text).toContain("and more")
	end)

	test("toEqual survives tables that contain themselves", function()
		local a, b = { n = 1 }, { n = 1 }
		a.self, b.self = a, b
		expect(a).toEqual(b)
		b.n = 2
		expect(a).never.toEqual(b)
	end)

	test("signals fire in connection order and allow disconnecting while firing", function()
		local signal, heard = Signal.new(), {}
		local second
		for index = 1, 20 do
			local connection
			connection = signal:Connect(function()
				table.insert(heard, index)
				if index == 1 then
					second.Disconnect()
					connection.Disconnect()
				end
			end)
			if index == 2 then
				second = connection
			end
		end
		signal:Fire()
		expect(#heard).toBe(19)
		expect(heard[2]).toBe(3)
		expect(heard[19]).toBe(20)
		expect(signal.Count).toBe(18)
	end)
end
