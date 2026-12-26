--!strict
-- --isolate: each spec file runs in its own process, so a loop that never yields can be killed

local process = require("@lune/process")
local serde = require("@lune/serde")
local task = require("@lune/task")

local files = require("./files")

-- Marks the lines a child writes for its parent; anything else is the test's own output
local MARK = "\1luautest "
local GRACE = 1
local STARTUP = 10

local CLI = (string.match(debug.info(1, "s"), "^(.*[/\\])") or "./") .. "cli"

local isolate = {}

local function send(kind: string, data: { [string]: any })
	data.kind = kind
	print(MARK .. serde.encode("json", data))
end

-- Runs in the child
function isolate.child(path: string, options: any)
	send("ready", {})
	files.run(path, options, {
		plan = function(names)
			send("plan", { names = names })
		end,
		start = function(name, limit)
			send("start", { name = name, limit = limit })
		end,
		step = function()
			send("step", {})
		end,
		result = function(name, outcome, message)
			send("result", { name = name, outcome = outcome, message = message })
		end,
		broken = function(name, message)
			send("broken", { name = name, message = message })
		end,
	})
	send("done", {})
end

-- Killing the child may only kill a toolchain launcher such as Rokit's, leaving Lune running,
-- so also end every process that was given this child's token
local function killAll(child: any, token: string)
	pcall(child.kill, child)
	if process.os == "windows" then
		local script = "Get-CimInstance Win32_Process | Where-Object "
			.. `\{ $_.CommandLine -like '*{token}*' -and $_.ProcessId -ne $PID } `
			.. "| ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"
		pcall(process.exec, "powershell", { "-NoProfile", "-Command", script })
	else
		pcall(process.exec, "pkill", { "-KILL", "-f", token })
	end
end

local function childArguments(path: string, token: string, options: any): { string }
	local arguments = { "run", CLI, "--", options.folder, "--child", token, path }
	table.insert(arguments, "--timeout")
	table.insert(arguments, tostring(options.timeout))
	if options.seed then
		table.insert(arguments, "--seed")
		table.insert(arguments, string.format("%.0f", options.seed))
	end
	if options.filter then
		table.insert(arguments, "-k")
		table.insert(arguments, options.filter)
	end
	return arguments
end

local serial = 0

function isolate.run(path: string, options: any, reporter: any)
	serial += 1
	local token = `luautest-{os.time()}-{math.random(100000, 999999)}-{serial}`
	local child = process.create("lune", childArguments(path, token, options))

	local name = files.suiteName(path, options.folder)
	local planned: { string } = {}
	local reported: { [number]: boolean } = {}
	local finished, running, nextIndex = false, nil :: string?, 0
	local limit = options.timeout
	local deadline = os.clock() + STARTUP + limit
	local errors = ""

	local function handle(line: string)
		local at = string.find(line, MARK, 1, true)
		if not at then
			print(line)
			return
		end
		if at > 1 then
			print(string.sub(line, 1, at - 1))
		end
		local message = serde.decode("json", string.sub(line, at + #MARK))
		if message.kind == "ready" then
			deadline = os.clock() + limit + GRACE
		elseif message.kind == "plan" then
			planned = message.names
			deadline = os.clock() + limit + GRACE
		elseif message.kind == "start" then
			running, limit = message.name, message.limit
			nextIndex += 1
			deadline = os.clock() + limit + GRACE
		elseif message.kind == "step" then
			deadline = os.clock() + limit + GRACE
		elseif message.kind == "result" then
			reported[nextIndex] = true
			running = nil
			limit = options.timeout
			deadline = os.clock() + limit + GRACE
			reporter.result(message.name, message.outcome, message.message)
		elseif message.kind == "broken" then
			reporter.broken(message.name, message.message)
		elseif message.kind == "done" then
			finished = true
		end
	end

	local open = 2
	task.spawn(function()
		local buffer = ""
		while true do
			local data = child.stdout:read()
			if not data then
				break
			end
			buffer ..= data
			while true do
				local at = string.find(buffer, "\n", 1, true)
				if not at then
					break
				end
				handle((string.gsub(string.sub(buffer, 1, at - 1), "\r$", "")))
				buffer = string.sub(buffer, at + 1)
			end
		end
		if buffer ~= "" then
			handle(buffer)
		end
		open -= 1
	end)
	task.spawn(function()
		while true do
			local data = child.stderr:read()
			if not data then
				break
			end
			errors ..= data
		end
		open -= 1
	end)

	local stuck = false
	while open > 0 and not finished do
		if os.clock() > deadline then
			stuck = true
			break
		end
		task.wait(0.01)
	end
	-- Always, so a test that left something running doesn't outlive its file
	killAll(child, token)
	if finished then
		return
	end

	local why = if stuck
		then `took longer than the time limit of {limit}s and never yielded, so its process was killed`
		else `the test process ended early\n    {errors}`
	if running then
		reporter.result(running, "fail", why)
		reported[nextIndex] = true
	else
		reporter.broken(`{name} (could not run)`, why)
	end
	for index, planName in planned do
		if not reported[index] then
			reporter.notRun(planName)
		end
	end
end

return isolate
