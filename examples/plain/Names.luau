-- A sample module in plain Luau: turns a title into a file name
local Names = {}

function Names.slug(title)
	if type(title) ~= "string" then
		error("a title must be text")
	end
	local words = string.gsub(string.lower(title), "[^%w]+", "-")
	return (string.gsub(words, "^%-*(.-)%-*$", "%1"))
end

return Names
