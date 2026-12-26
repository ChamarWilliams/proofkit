-- Fixtures and test.each, checked through the real command line
local fs = require("@lune/fs")
local luautest = require("@luautest")
local helpers = require("../helpers")
local expect = luautest.expect

local HEAD = 'local fs = require("@lune/fs")\nlocal expect = require("@luautest").expect\n'

return function(test)
	test("two tests never share a fixture's value, and it is built once per test", function()
		local project = helpers.project("fresh-values", {
			["a.spec.luau"] = HEAD .. [[
return function(test)
	local builds = 0
	test.fixture("box", function()
		builds += 1
		return {}
	end)
	local function use(t)
		expect(t.box.used).toBeNil()
		t.box.used = true
		expect(t.box.used).toBe(true)
		fs.writeFile("builds", tostring(builds))
	end
	test("one", use)
	test("two", use)
	test("clocks are fresh too", function(t)
		t.clock:advance(5)
		expect(t.clock.Now).toBe(105)
	end)
	test("so this one starts over", function(t)
		expect(t.clock.Now).toBe(100)
	end)
end
]],
		})
		local code, output = helpers.run(project)
		expect(output).toContain("4 passed, 0 failed")
		expect(code).toBe(0)
		expect(fs.readFile(`{project}/builds`)).toBe("2")
	end)

	test("cleanups run in reverse through nested and half-built fixtures", function()
		local project = helpers.project("nested", {
			["n.spec.luau"] = HEAD .. [[
return function(test)
	local function note(word)
		return function()
			local before = if fs.isFile("log") then fs.readFile("log") else ""
			fs.writeFile("log", before .. word .. " ")
		end
	end
	test.fixture("inner", function(t)
		t.cleanup(note("inner"))
		return 1
	end)
	test.fixture("outer", function(t)
		t.cleanup(note("outer-first"))
		local value = t.inner
		t.cleanup(note("outer-second"))
		return value
	end)
	test.fixture("half", function(t)
		t.cleanup(note("half"))
		local _ = t.outer
		error("broke halfway")
	end)
	test("uses it", function(t)
		local _ = t.half
	end)
end
]],
		})
		local code, output = helpers.run(project)
		expect(code).toBe(1)
		expect(output).toContain("tests/n.spec.luau:23: broke halfway")
		expect(fs.readFile(`{project}/log`)).toBe("outer-second inner outer-first half ")
	end)

	test("circles, unknown names and taken names are explained", function()
		local project = helpers.project("mistakes", {
			["a.spec.luau"] = HEAD .. [[
return function(test)
	test.fixture("arena", function(t)
		return t.player
	end)
	test.fixture("player", function(t)
		return t.arena
	end)
	test("circle", function(t)
		local _ = t.arena
	end)
	test("typo", function(t)
		local _ = t.arnea
	end)
end
]],
			["b.spec.luau"] = 'return function(test) test.fixture("clock", function() end) end',
			["c.spec.luau"] = 'return function(test) test.each("x", {}, function() end) end',
		})
		local code, output = helpers.run(project)
		expect(code).toBe(1)
		expect(output).toContain("fixtures need each other in a circle: arena > player > arena")
		expect(output).toContain('t has no "arnea". Known fixtures: arena, clock, network, player')
		expect(output).toContain("t.clock is already taken")
		expect(output).toContain("was given an empty list")
	end)

	test("shared fixtures, and a file's own fixture wins", function()
		local project = helpers.project("shared", {
			["shared.luau"] = [[
return function(test)
	test.fixture("name", function()
		return "shared"
	end)
	test.fixture("greeting", function(t)
		return "hello " .. t.name
	end)
	test.before(function(t)
		t.ready = true
	end)
end
]],
			["a.spec.luau"] = HEAD .. [[
return function(test)
	test("uses the shared one", function(t)
		expect(t.ready).toBe(true)
		expect(t.greeting).toBe("hello shared")
	end)
end
]],
			["b.spec.luau"] = HEAD .. [[
return function(test)
	test.fixture("name", function()
		return "own"
	end)
	test("overrides it", function(t)
		expect(t.greeting).toBe("hello own")
	end)
end
]],
		})
		for _, flags in { "-v", "--isolate" } do
			local code, output = helpers.run(project, flags)
			expect(output).toContain("2 passed, 0 failed")
			expect(code).toBe(0)
		end
		fs.writeFile(`{project}/tests/shared.luau`, 'return function(test) test("no", function() end) end')
		local code, output = helpers.run(project)
		expect(code).toBe(1)
		expect(output).toContain("not tests")
	end)

	test("each case is its own test with a filled, unique name", function()
		local project = helpers.project("each", {
			["e.spec.luau"] = HEAD
				.. [[
return function(test)
	test.each("level {level} costs {price}", { { level = 1, price = 5 }, { level = 2, price = 9 } }, function(t, case)
		expect(case.price).toBe(5)
	end)
	test.each("number {value}", { 7, 7, 8 }, function(t, value)
		expect(value).toBeAtLeast(7)
	end)
end
]],
		})
		local code, output = helpers.run(project, "-v")
		expect(code).toBe(1)
		expect(output).toContain("PASS e > level 1 costs 5")
		expect(output).toContain("FAIL e > level 2 costs 9")
		expect(output).toContain("PASS e > number 7 #2")
		expect(output).toContain("4 passed, 1 failed")
		code, output = helpers.run(project, "-k", "costs 9")
		expect(output).toContain("0 passed, 1 failed")
	end)
end
