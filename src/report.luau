--!strict
-- Prints what happens and works out the exit code

local process = require("@lune/process")

local function escape(text: string, property: boolean): string
	local result = string.gsub(string.gsub(string.gsub(text, "%%", "%%25"), "\r", "%%0D"), "\n", "%%0A")
	if property then
		result = string.gsub(string.gsub(result, ":", "%%3A"), ",", "%%2C")
	end
	return result
end

-- A line GitHub shows beside the changed code
local function annotation(name: string, message: string): string
	local first = string.match(message, "^[^\n]*") or ""
	local file, line = string.match((string.gsub(first, "^in [%a.]+: ", "")), "^(.-%.luau):(%d+)")
	if not file then
		file, line = string.match(message, "\n%s+at (.-%.luau):(%d+)")
	end
	local where = if file then ` file={escape((string.gsub(file, "\\", "/")), true)},line={line}` else ""
	return `::error{where}::{escape(`{name}: {message}`, false)}`
end

local report = {}

function report.new(verbose: boolean)
	local passed, skipped, notRun, count = 0, 0, 0, 0
	local failures: { { Name: string, Message: string } } = {}
	local startedAt = os.clock()

	local self = {}

	function self.plan(_names: { string }) end
	function self.start(_name: string, _limit: number) end
	function self.step() end

	function self.result(name: string, outcome: string, message: string?)
		count += 1
		if outcome == "pass" then
			passed += 1
			if verbose then
				print(`  PASS {name}`)
			end
		elseif outcome == "skip" then
			skipped += 1
			print(`  SKIP {name}: {message}`)
		else
			table.insert(failures, { Name = name, Message = message or "" })
			print(`  FAIL {name}`)
		end
	end

	function self.broken(name: string, message: string)
		self.result(name, "fail", message)
	end

	function self.notRun(name: string)
		count += 1
		notRun += 1
		print(`  NOT RUN {name}`)
	end

	local reported = 0
	function self.fileDone(path: string)
		if count > reported then
			print(`{path}: {count - reported} run`)
		end
		reported = count
	end

	function self.finish(): number
		for _, failure in failures do
			print(`\nFAILED {failure.Name}\n    {failure.Message}`)
			if process.env.GITHUB_ACTIONS == "true" then
				print(annotation(failure.Name, failure.Message))
			end
		end
		local more = if skipped > 0 then `, {skipped} skipped` else ""
		if notRun > 0 then
			more ..= `, {notRun} not run`
		end
		print(`\n{passed} passed, {#failures} failed{more} in {string.format("%.2f", os.clock() - startedAt)}s`)
		if count == 0 then
			print("No tests matched.")
			return 2
		end
		return if #failures > 0 or notRun > 0 then 1 else 0
	end

	return self
end

return report
