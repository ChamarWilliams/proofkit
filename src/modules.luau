-- Stand-ins for `game` and `require`: a script's require(A.B.name) returns the module a test registered as "name"
local modules = {}

local function pathTo(name: string): any
	return setmetatable({ ModuleName = name }, {
		__index = function(_, child)
			return pathTo(child)
		end,
	})
end

-- services overrides whole services, such as Players; registered maps a module's name to its stand-in.
-- defaults holds stand-ins every test wants, such as a silent logger; registered wins over it.
-- Both tables are read at require time, so a test can add to them after this call
function modules.new(
	services: { [string]: any },
	registered: { [string]: any },
	defaults: { [string]: any }?
): { [string]: any }
	return {
		game = {
			GetService = function(_, name)
				return services[name] or pathTo(name)
			end,
		},
		require = function(path)
			local found = registered[path.ModuleName]
			if found == nil and defaults then
				found = defaults[path.ModuleName]
			end
			if found == nil then
				error(`This test has no stand-in for the module "{path.ModuleName}"`, 0)
			end
			return found
		end,
	}
end

modules.pathTo = pathTo

return modules
