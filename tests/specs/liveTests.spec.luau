-- Loads the Studio runner with a stand-in for RunService
local proofkit = require("@proofkit")
local expect, source, modules = proofkit.expect, proofkit.source, proofkit.modules

local function load(isStudio: boolean, suites: { [string]: any }): (any, any)
	local stubs = modules.new({
		RunService = {
			IsStudio = function()
				return isStudio
			end,
		},
	}, {})
	stubs.require = function(module)
		return suites[module.Name]
	end
	local children = {}
	for name in suites do
		table.insert(children, { Name = name })
	end
	local folder = {
		GetChildren = function()
			return children
		end,
	}
	return source.module("studio/LiveTests.luau", stubs), folder
end

return function(test)
	test("reports passes, failures and skips, and cleans up", function()
		local cleaned = 0
		local LiveTests, folder = load(true, {
			door = function(suite)
				suite("opens", function(t)
					t.expect(t.answer == 42, "setup helper missing")
				end)
				suite("locks", function(t)
					t.expect(false, "it swung open")
				end)
				suite("creaks", function(t)
					t.skip("no sound yet")
				end)
			end,
		})
		local report = LiveTests.run(folder, {
			setup = function(t, onCleanup)
				t.answer = 42
				onCleanup(function()
					cleaned += 1
				end)
			end,
		})
		expect(report).toContain("PASS door > opens")
		expect(report).toContain("FAIL door > locks: it swung open")
		expect(report).toContain("1 passed, 1 failed, 1 skipped")
		expect(cleaned).toBe(3)
	end)

	test("refuses to run outside Studio", function()
		local LiveTests, folder = load(false, {})
		expect(LiveTests.run(folder)).toBe("Live tests only run in Studio.")
	end)
end
