--!strict
-- What one spec file declares: its tests, its fixtures and what runs around them

export type Case = { name: string, timeout: number?, body: (...any) -> (), case: any?, runs: number? }
export type Suite = {
	name: string,
	cases: { Case },
	befores: { (any) -> () },
	afters: { (any) -> () },
	sharedAfters: { (any) -> () },
	fixtures: { [string]: (any) -> any },
	sharedFixtures: { [string]: (any) -> any },
	test: any,
	declareShared: (declare: (any) -> ()) -> (),
	seal: () -> (),
}

local suite = {}

-- Names t already uses, so a fixture can't take them
local RESERVED = { skip = true, cleanup = true, clock = true, network = true }

function suite.new(name: string, filter: string?): Suite
	local sealed, sharing = false, false
	local result = {
		name = name,
		cases = {},
		befores = {},
		afters = {},
		sharedAfters = {},
		fixtures = {},
		sharedFixtures = {},
	} :: any

	local function open(what: string)
		if sealed then
			error(`{what} has to be called while the spec file loads, not inside a test`, 3)
		end
	end

	local function add(testName: string, timeout: number?, body: any, case: any?)
		local fullName = `{name} > {testName}`
		if filter and not string.find(string.lower(fullName), filter, 1, true) then
			return
		end
		table.insert(result.cases, { name = fullName, timeout = timeout, body = body, case = case })
	end

	local function noTestsInShared()
		if sharing then
			error("shared.luau can declare fixtures, before and after, but not tests", 3)
		end
	end

	local function fill(template: string, case: any): string
		return (
			string.gsub(template, "{([%w_]+)}", function(key: string): string?
				if type(case) == "table" then
					return if case[key] ~= nil then tostring(case[key]) else nil
				end
				return if key == "value" then tostring(case) else nil
			end)
		)
	end

	result.test = setmetatable({
		before = function(body: (any) -> ())
			open("test.before")
			table.insert(result.befores, body)
		end,
		after = function(body: (any) -> ())
			open("test.after")
			table.insert(if sharing then result.sharedAfters else result.afters, body)
		end,
		fixture = function(fixtureName: string, build: (any) -> any)
			open("test.fixture")
			if type(fixtureName) ~= "string" or type(build) ~= "function" then
				error('a fixture needs a name and a function: test.fixture("name", function(t) end)', 2)
			end
			if RESERVED[fixtureName] then
				error(`t.{fixtureName} is already taken, so a fixture can't be called "{fixtureName}"`, 2)
			end
			local into = if sharing then result.sharedFixtures else result.fixtures
			if into[fixtureName] then
				error(`there is already a fixture called "{fixtureName}"`, 2)
			end
			into[fixtureName] = build
		end,
		random = function(testName: string, options: any, body: any)
			open("test.random")
			noTestsInShared()
			if type(options) == "function" then
				options, body = {}, options
			end
			if type(testName) ~= "string" or type(body) ~= "function" then
				error('test.random needs a name and a function: test.random("name", function(t, random) end)', 2)
			end
			local runs = options.runs or 100
			if type(runs) ~= "number" or runs < 1 or runs % 1 ~= 0 then
				error("test.random needs a whole number of runs above 0", 2)
			end
			local before = #result.cases
			add(testName, options.timeout, body)
			if #result.cases > before then
				result.cases[#result.cases].runs = runs
			end
		end,
		each = function(template: string, cases: { any }, options: any, body: any)
			open("test.each")
			noTestsInShared()
			if type(options) == "function" then
				options, body = {}, options
			end
			if type(template) ~= "string" or type(cases) ~= "table" or type(body) ~= "function" then
				error(
					'test.each needs a name, a list and a function: test.each("name", { 1 }, function(t, case) end)',
					2
				)
			end
			if #cases == 0 then
				error(`test.each "{template}" was given an empty list`, 2)
			end
			local used: { [string]: number } = {}
			for _, case in ipairs(cases) do
				local testName = fill(template, case)
				used[testName] = (used[testName] or 0) + 1
				if used[testName] > 1 then
					testName ..= ` #{used[testName]}`
				end
				add(testName, options.timeout, body, case)
			end
		end,
	}, {
		__call = function(_, testName: string, options: any, body: any)
			open("test")
			noTestsInShared()
			if type(options) == "function" then
				options, body = {}, options
			end
			if type(testName) ~= "string" or type(body) ~= "function" then
				error('a test needs a name and a function: test("name", function(t) end)', 2)
			end
			add(testName, options.timeout, body)
		end,
	})

	function result.declareShared(declare: (any) -> ())
		sharing = true
		local ok, problem = pcall(declare, result.test)
		sharing = false
		if not ok then
			error(problem, 0)
		end
	end

	function result.seal()
		sealed = true
	end

	return result
end

return suite
