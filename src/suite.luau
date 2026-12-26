--!strict
-- What one spec file declares: its tests and what runs around them

export type Case = { name: string, timeout: number?, body: (...any) -> () }
export type Suite = {
	name: string,
	cases: { Case },
	befores: { (any) -> () },
	afters: { (any) -> () },
	test: any,
	seal: () -> (),
}

local suite = {}

function suite.new(name: string, filter: string?): Suite
	local sealed = false
	local result = { name = name, cases = {}, befores = {}, afters = {} } :: any

	local function open(what: string)
		if sealed then
			error(`{what} has to be called while the spec file loads, not inside a test`, 3)
		end
	end

	local function declare(testName: string, options: any, body: any)
		if type(options) == "function" then
			options, body = {}, options
		end
		if type(testName) ~= "string" or type(body) ~= "function" then
			error('a test needs a name and a function: test("name", function(t) end)', 3)
		end
		local fullName = `{name} > {testName}`
		if filter and not string.find(string.lower(fullName), filter, 1, true) then
			return
		end
		table.insert(result.cases, { name = fullName, timeout = options.timeout, body = body })
	end

	result.test = setmetatable({
		before = function(body: (any) -> ())
			open("test.before")
			table.insert(result.befores, body)
		end,
		after = function(body: (any) -> ())
			open("test.after")
			table.insert(result.afters, body)
		end,
	}, {
		__call = function(_, testName: string, options: any, body: any)
			open("test")
			declare(testName, options, body)
		end,
	})

	function result.seal()
		sealed = true
	end

	return result
end

return suite
