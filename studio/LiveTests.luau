--!strict
-- Runs tests inside a running Roblox Studio session. Each ModuleScript in the folder returns
-- function(test) test("name", function(t) ... end) end

local RunService = game:GetService("RunService")

local SKIP = "luautest.skip: "

local LiveTests = {}

export type Options = {
	filter: string?,
	-- Add your game's own helpers to t; call onCleanup to undo what a helper made
	setup: ((t: any, onCleanup: (() -> ()) -> ()) -> ())?,
}

local isRunning = false

local function collect(folder: Instance, filter: string?)
	local tests = {}
	for _, module in folder:GetChildren() do
		(require :: any)(module)(function(name: string, body: (any) -> ())
			local fullName = `{module.Name} > {name}`
			if not filter or string.find(string.lower(fullName), string.lower(filter), 1, true) then
				table.insert(tests, { Name = fullName, Body = body })
			end
		end)
	end
	table.sort(tests, function(left, right)
		return left.Name < right.Name
	end)
	return tests
end

local function runTest(body: (any) -> (), options: Options): (string, string?)
	local cleanups: { () -> () } = {}
	local t: any = {
		expect = function(condition: any, message: string)
			if not condition then
				error(message, 0)
			end
		end,
		skip = function(reason: string)
			error(SKIP .. reason, 0)
		end,
		waitFor = function(seconds: number, condition: () -> any): boolean
			local deadline = os.clock() + seconds
			while os.clock() < deadline do
				if condition() then
					return true
				end
				RunService.Heartbeat:Wait()
			end
			return not not condition()
		end,
	}
	local ok, err = pcall(function()
		if options.setup then
			options.setup(t, function(cleanup)
				table.insert(cleanups, cleanup)
			end)
		end
		body(t)
	end)
	for index = #cleanups, 1, -1 do
		local cleaned, problem = pcall(cleanups[index])
		if not cleaned then
			warn(`[LiveTests] cleanup failed: {problem}`)
		end
	end
	if ok then
		return "PASS", nil
	end
	local message = tostring(err)
	if string.sub(message, 1, #SKIP) == SKIP then
		return "SKIP", string.sub(message, #SKIP + 1)
	end
	return "FAIL", message
end

-- Returns the report as text. Studio only, so it can't run on a live server by accident
function LiveTests.run(folder: Instance, options: Options?): string
	local chosen: Options = options or {}
	if not RunService:IsStudio() then
		return "Live tests only run in Studio."
	end
	if isRunning then
		return "Live tests are already running."
	end
	isRunning = true

	local counts = { PASS = 0, FAIL = 0, SKIP = 0 }
	local lines = {}
	local ok, err = pcall(function()
		for _, test in collect(folder, chosen.filter) do
			local outcome, message = runTest(test.Body, chosen)
			counts[outcome] += 1
			local line = if message then `{outcome} {test.Name}: {message}` else `{outcome} {test.Name}`
			table.insert(lines, line)
			if outcome == "FAIL" then
				warn(`[LiveTests] {line}`)
			else
				print(`[LiveTests] {line}`)
			end
		end
	end)
	isRunning = false
	if not ok then
		return `Live tests could not run: {err}`
	end

	table.insert(lines, `{counts.PASS} passed, {counts.FAIL} failed, {counts.SKIP} skipped`)
	return table.concat(lines, "\n")
end

return LiveTests
