--!strict
-- Turns Luau stack frames into "file.luau:line", leaving out luautest's own frames

local fs = require("@lune/fs")
local process = require("@lune/process")

local OWN = string.match(debug.info(1, "s"), "^(.*[/\\])") or ""

local stack = {}

local function isOwn(source: string): boolean
	if OWN == "" or string.sub(source, 1, #OWN) ~= OWN then
		return false
	end
	return string.sub(source, -5) ~= ".spec"
end

-- Chunk names leave off ".luau" and may be absolute; show the path as you would open it
function stack.file(source: string): string
	local path = source
	if string.sub(path, 1, #process.cwd) == process.cwd then
		path = string.sub(path, #process.cwd + 1)
	end
	-- Error text can look like a path; Windows raises on names it can't hold rather than saying no
	local found, isFile = pcall(fs.isFile, path .. ".luau")
	if string.sub(path, -5) ~= ".luau" and found and isFile then
		path ..= ".luau"
	end
	return path
end

-- The first line outside luautest that led here, such as "tests/shop.spec.luau:12"
function stack.caller(): string?
	local level = 2
	while true do
		local source, line = debug.info(level, "sl")
		if not source then
			return nil
		end
		if source ~= "[C]" and line > 0 and not isOwn(source) then
			return `{stack.file(source)}:{line}`
		end
		level += 1
	end
end

-- Rewrites debug.traceback() text, one frame per line
function stack.frames(traceback: string): { string }
	local frames = {}
	for text in string.gmatch(traceback, "[^\n]+") do
		local source, line, rest = string.match(text, "^(.-):(%d+)(.*)$")
		if source and source ~= "[C]" and not isOwn(source) then
			local name = string.match(rest, "^ function (.+)$")
			table.insert(frames, `{stack.file(source)}:{line}{if name then ` in {name}` else ""}`)
		end
	end
	return frames
end

-- Gives "path:12: message" errors the file's real name
function stack.message(message: string): string
	local source, rest = string.match(message, "^([^\n]-)(:%d+: .*)$")
	if source then
		return stack.file(source) .. rest
	end
	return message
end

return stack
