--!strict
-- Runs one test: before, body, after, then cleanups, each step under the time limit

local task = require("@lune/task")

local context = require("./context")
local expect = require("./expect")
local random = require("./random")
local rng = require("./rng")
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
local function guarded(fn: () -> (), limit: number, named: number): (boolean, string?)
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
		return false, `took longer than the time limit of {named}s`
	end
	return ok, if ok then nil else problem
end

-- One pass of a test: before, body, after and cleanups, with fresh fixtures
local function once(suite: any, case: any, limit: number, onStep: () -> (), seed: number): (Outcome, string?, boolean)
	local cleanups: { () -> () } = {}
	local failures: { string } = {}
	local skipped: string? = nil
	local used = { network = false }

	local t = context.new(suite, cleanups, seed, used)
	local source = if case.runs then random.new(seed) else case.case

	local function step(label: string?, fn: () -> (), allowed: number)
		onStep()
		local ok, problem = guarded(fn, allowed, case.limit)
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
		case.body(t, source)
	end, limit)
	-- Teardown gets the whole limit again, so a slow body can't leave things behind
	local whole = case.limit
	for _, afters in { suite.afters, suite.sharedAfters } do
		for _, after in afters do
			step("in test.after", function()
				after(t)
			end, whole)
		end
	end
	-- Last added runs first, and one that errors doesn't stop the rest
	while #cleanups > 0 do
		local cleanup = table.remove(cleanups) :: () -> ()
		step("in cleanup", cleanup, whole)
	end

	if #failures > 0 then
		return "fail", table.concat(failures, "\n    "), used.network
	end
	if skipped then
		return "skip", skipped, used.network
	end
	return "pass", nil, used.network
end

-- onStep is told before each step starts, so a parent process can tell a slow test from a stuck one.
-- The seed comes from the test's name unless one is given, so every run of it is the same
function execute.case(suite: any, case: any, limit: number, onStep: () -> (), given: number?): (Outcome, string?)
	local seed = given or rng.hash(case.name)
	local runs = case.runs or 1
	local startedAt = os.clock()
	case.limit = limit

	for run = 1, runs do
		local left = if run == 1 then limit else limit - (os.clock() - startedAt)
		if left <= 0 then
			return "fail", `took longer than the time limit of {limit}s after {run - 1} of {runs} runs`
		end
		local runSeed = if case.runs then rng.hash(`{seed}/{run}`) else seed
		local outcome, message, usedNetwork = once(suite, case, left, onStep, runSeed)
		if outcome == "fail" then
			if case.runs then
				message = `{message}\n    on run {run} of {runs}, seed {seed} (replay with --seed {seed})`
			elseif usedNetwork then
				message = `{message}\n    network seed {seed} (replay with --seed {seed})`
			end
			return outcome, message
		elseif outcome == "skip" then
			return outcome, message
		end
	end
	return "pass", nil
end

return execute
