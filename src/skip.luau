--!strict
-- How a test says it was skipped: an error with a known start

local PREFIX = "proofkit.skip: "

local skip = {}

function skip.raise(reason: string?)
	error(PREFIX .. tostring(reason or "skipped"), 0)
end

-- The reason if this error is a skip, otherwise nil
function skip.reason(problem: any): string?
	if type(problem) == "string" and string.sub(problem, 1, #PREFIX) == PREFIX then
		return string.sub(problem, #PREFIX + 1)
	end
	return nil
end

return skip
