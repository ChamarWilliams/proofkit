-- Checks used inside tests; each one errors with what it got and what it wanted

local function show(value: any): string
	if type(value) == "string" then
		return `"{value}"`
	end
	if type(value) ~= "table" then
		return tostring(value)
	end
	local parts = {}
	for key, item in value do
		table.insert(parts, `{tostring(key)}={if type(item) == "table" then "{...}" else tostring(item)}`)
	end
	table.sort(parts)
	return "{" .. table.concat(parts, ", ") .. "}"
end

local function isSame(left: any, right: any): boolean
	if type(left) ~= "table" or type(right) ~= "table" then
		return left == right
	end
	for key, value in left do
		if not isSame(value, right[key]) then
			return false
		end
	end
	for key in right do
		if left[key] == nil then
			return false
		end
	end
	return true
end

return function(actual: any)
	local function check(condition: boolean, wanted: string)
		if not condition then
			error(`expected {wanted}, got {show(actual)} (line {debug.info(3, "l")})`, 0)
		end
	end

	return {
		toBe = function(wanted: any)
			check(actual == wanted, show(wanted))
		end,
		toEqual = function(wanted: any)
			check(isSame(actual, wanted), show(wanted))
		end,
		toBeTruthy = function()
			check(not not actual, "a truthy value")
		end,
		toBeFalsy = function()
			check(not actual, "nil or false")
		end,
		toBeAtMost = function(limit: number)
			check(actual <= limit, `at most {limit}`)
		end,
		toBeNear = function(wanted: number, tolerance: number)
			check(math.abs(actual - wanted) <= tolerance, `{wanted} within {tolerance}`)
		end,
		toContain = function(text: string)
			check(type(actual) == "string" and string.find(actual, text, 1, true) ~= nil, `text containing "{text}"`)
		end,
	}
end
