-- Time limits, setup, cleanup and isolation, checked through the real command line
local fs = require("@lune/fs")
local process = require("@lune/process")
local task = require("@lune/task")
local proofkit = require("@proofkit")
local helpers = require("../helpers")
local expect = proofkit.expect

local HEAD = 'local task = require("@lune/task")\nlocal fs = require("@lune/fs")\n'
	.. 'local expect = require("@proofkit").expect\n'

local function leftRunning(): string
	if process.os == "windows" then
		-- Only lune processes, so this search doesn't find itself
		local script = "Get-CimInstance Win32_Process -Filter \"Name='lune.exe'\" | "
			.. "Where-Object { $_.CommandLine -match 'proofkit-[0-9]+-[0-9]+' } | ForEach-Object { $_.CommandLine }"
		return process.exec("powershell", { "-NoProfile", "-Command", script }).stdout
	end
	return process.exec("pgrep", { "-af", "proofkit-[0-9]+-[0-9]+" }).stdout
end

return function(test)
	test("before, body, after, then cleanups last added first", function()
		local project = helpers.project("order", {
			["order.spec.luau"] = HEAD .. [[
return function(test)
	local log = {}
	local function note(word)
		return function()
			table.insert(log, word)
			fs.writeFile("log.txt", table.concat(log, " "))
		end
	end
	test("one", function(t)
		t.cleanup(note("first"))
		t.cleanup(note("second"))
		note("body")()
		expect(1).toBe(2)
	end)
	test.before(note("before"))
	test.after(note("after"))
end
]],
		})
		local code, output = helpers.run(project)
		expect(code).toBe(1)
		expect(output).toContain("tests/order.spec.luau:16: expected 2, got 1")
		expect(fs.readFile(`{project}/log.txt`)).toBe("before body after second first")
	end)

	test("an error in a cleanup fails the test without hiding the first failure", function()
		local project = helpers.project("cleanup", {
			["c.spec.luau"] = HEAD .. [[
return function(test)
	test("two problems", function(t)
		t.cleanup(function()
			print("still ran")
		end)
		t.cleanup(function()
			error("cleanup broke")
		end)
		expect("body").toBe("fine")
	end)
	test("only the cleanup", function(t)
		t.cleanup(function()
			error("cleanup broke")
		end)
	end)
end
]],
		})
		local code, output = helpers.run(project)
		expect(code).toBe(1)
		expect(output).toContain('expected "fine", got "body"')
		expect(output).toContain("in cleanup: tests/c.spec.luau:")
		expect(output).toContain("still ran")
		expect(output).toContain("0 passed, 2 failed")
	end)

	test("an unexpected error shows where it came from, without proofkit's frames", function()
		local project = helpers.project("stack", {
			["s.spec.luau"] = [[
local function price(item)
	return item.cost
end
return function(test)
	test("buys", function()
		price(nil)
	end)
end
]],
		})
		local _, output = helpers.run(project)
		expect(output).toContain("tests/s.spec.luau:2: attempt to index nil")
		expect(output).toContain("at tests/s.spec.luau:6")
		expect(output).never.toContain("tools/proofkit")
	end)

	test("a hang that yields is stopped, named and cleaned up", function()
		local project = helpers.project("yield", {
			["h.spec.luau"] = HEAD .. [[
return function(test)
	test("waits forever", function(t)
		t.cleanup(function()
			fs.writeFile("cleaned", "yes")
		end)
		task.wait(60)
	end)
	test("has its own limit", { timeout = 0.2 }, function()
		coroutine.yield()
	end)
	test("still runs", function() end)
end
]],
		})
		local code, output = helpers.run(project, "--timeout", "0.5")
		expect(code).toBe(1)
		expect(output).toContain("FAILED h > waits forever\n    took longer than the time limit of 0.5s")
		expect(output).toContain("FAILED h > has its own limit\n    took longer than the time limit of 0.2s")
		expect(output).toContain("1 passed, 2 failed")
		expect(fs.readFile(`{project}/cleaned`)).toBe("yes")
	end)

	test("isolate kills a loop that never yields", { timeout = 30 }, function()
		local project = helpers.project("spin", {
			["a.spec.luau"] = HEAD .. [[
return function(test)
	test("fine", function()
		print("output from the test")
	end)
	test("spins", function()
		while true do
		end
	end)
	test("never reached", function() end)
end
]],
			["b.spec.luau"] = 'return function(test) test("next file", function() end) end',
		})
		local code, output = helpers.run(project, "--isolate", "--timeout", "0.5", "-v")
		expect(code).toBe(1)
		expect(output).toContain("output from the test")
		expect(output).toContain("FAILED a > spins\n    took longer than the time limit of 0.5s and never yielded")
		expect(output).toContain("NOT RUN a > never reached")
		expect(output).toContain("PASS b > next file")
		expect(output).toContain("2 passed, 1 failed, 1 not run")
		task.wait(0.2)
		expect(leftRunning()).toBe("")
	end)

	test("isolate handles a file that never finishes loading, or ends its process", { timeout = 40 }, function()
		local project = helpers.project("load", {
			["a.spec.luau"] = "while true do end",
			["b.spec.luau"] = [[
local process = require("@lune/process")
return function(test)
	test("exits", function()
		process.exit(3)
	end)
end
]],
		})
		local code, output = helpers.run(project, "--isolate", "--timeout", "0.5")
		expect(code).toBe(1)
		expect(output).toContain("FAILED a (could not run)")
		expect(output).toContain("FAILED b > exits\n    the test process ended early")
		expect(leftRunning()).toBe("")
	end)

	test("isolate survives text that isn't valid UTF-8", function()
		local project = helpers.project("bytes", {
			["b.spec.luau"] = HEAD .. [[
return function(test)
	test("bad bytes \255 in the name", function()
		expect("\255\254bad é").toBe("ok")
	end)
	test("skips with bytes", function(t)
		t.skip("\237\160\128")
	end)
	test("still runs", function() end)
end
]],
		})
		local code, output = helpers.run(project, "--isolate", "-v")
		expect(output).toContain([[got "\xFF\xFEbad é"]])
		expect(output).toContain([[b > bad bytes \xFF in the name]])
		expect(output).toContain("PASS b > still runs")
		expect(output).toContain("1 passed, 1 failed, 1 skipped")
		expect(output).never.toContain("not run")
		expect(code).toBe(1)
	end)

	test("cleanup refuses anything but a function", function()
		local project = helpers.project("cleanup-value", {
			["c.spec.luau"] = [[
return function(test)
	test("passes a result by mistake", function(t)
		t.cleanup(nil)
	end)
end
]],
		})
		local code, output = helpers.run(project)
		expect(output).toContain("t.cleanup needs a function, got nil")
		expect(code).toBe(1)
	end)

	test("a bad option says so", function()
		local project = helpers.project("usage", {})
		local code, output = helpers.run(project, "--timeout", "soon")
		expect(code).toBe(2)
		expect(output).toContain("--timeout needs a number")
	end)
end
