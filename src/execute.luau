--!strict
-- Runs one test: before, body, after, then cleanups, each step under the time limit

local task = require("@lune/task")

local expect = require("./expect")
local skip = require("./skip")
local stack = require("./stack")

export type Outcome = "pass" | "fail" | "skip"

local execute = {}

-- Formats a failure. Not called from the error handler itself, which can't use fs without breaking
local function describe(problem: any, traceback: string): any
	if skip.reason(problem) then
		return problem
	end
	local message = tostring(problem)
	if expect.isFailure(message) then
		return message
	end
	message = stack.message(message)
	for _, frame in stack.frames(traceback) do
		message ..= `\n      at {frame}`
	end
	return message
end

-- Runs fn in its own thread and stops waiting for it after limit seconds of real time.
-- This thread polls, because waking it from a timer it later cancels can crash Lune 0.11.1
local function guarded(fn: () -> (), limit: number): (boolean, string?)
	local done, ok, problem = false, true, nil :: any
	local startedAt = os.clock()

	local thread = coroutine.create(function()
		local raw, traceback = nil :: any, ""
		ok = xpcall(fn, function(err)
			raw, traceback = err, debug.traceback()
		end)
		if not ok then
			problem = describe(raw, traceback)
		end
		done = true
	end)
	task.spawn(thread)

	while not done and os.clock() - startedAt <= limit do
		task.wait(0.001)
	end
	if not done then
		pcall(task.cancel, thread)
	end
	-- A body that never yields can't be interrupted, but it still counts as too slow
	if not done or (ok and os.clock() - startedAt > limit) then
		return false, `took longer than the time limit of {limit}s`
	end
	return ok, if ok then nil else problem
end

-- onStep is told before each step starts, so a parent process can tell a slow test from a stuck one
function execute.case(suite: any, case: any, limit: number, onStep: () -> ()): (Outcome, string?)
	local cleanups: { () -> () } = {}
	local failures: { string } = {}
	local skipped: string? = nil

	local t = setmetatable({
		cleanup = function(fn: () -> ())
			table.insert(cleanups, fn)
		end,
		skip = skip.raise,
	}, {
		__call = function(_, reason: string?)
			skip.raise(reason)
		end,
	})

	local function step(label: string?, fn: () -> ())
		onStep()
		local ok, problem = guarded(fn, limit)
		if ok then
			return
		end
		local reason = skip.reason(problem)
		if reason then
			skipped = skipped or reason
		else
			table.insert(failures, if label then `{label}: {problem}` else problem :: string)
		end
	end

	step(nil, function()
		for _, before in suite.befores do
			before(t)
		end
		case.body(t)
	end)
	for _, after in suite.afters do
		step("in test.after", function()
			after(t)
		end)
	end
	-- Last added runs first, and one that errors doesn't stop the rest
	while #cleanups > 0 do
		local cleanup = table.remove(cleanups) :: () -> ()
		step("in cleanup", cleanup)
	end

	if #failures > 0 then
		return "fail", table.concat(failures, "\n    ")
	end
	if skipped then
		return "skip", skipped
	end
	return "pass", nil
end

return execute
