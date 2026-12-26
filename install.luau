-- lune run <luautest folder>/install -- <project folder>
-- Copies luautest into a project. Never overwrites your tests, .lune/test.luau or other aliases.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

-- Lune passes the "--" separator through
local project = if process.args[1] == "--" then process.args[2] else process.args[1]
if not project or not fs.isDir(project) then
	print("usage: lune run <luautest folder>/install -- <project folder>")
	process.exit(2)
end

local ALIAS = "./tools/luautest/src"

-- Read .luaurc first, so a file we can't parse stops the install before anything changes
local configPath = `{project}/.luaurc`
local config: any = {}
if fs.isFile(configPath) then
	local ok, decoded = pcall(serde.decode, "json", fs.readFile(configPath))
	if not ok then
		print(
			`Could not read {configPath} (comments are not supported here). Add this alias yourself:\n  "luautest": "{ALIAS}"`
		)
		process.exit(1)
	end
	config = decoded
end
config.aliases = config.aliases or {}
if config.aliases.luautest and config.aliases.luautest ~= ALIAS then
	print(`{configPath} already has a different "luautest" alias. Nothing was changed.`)
	process.exit(1)
end

-- The files to copy sit next to this script
local here = string.match(debug.info(1, "s"), "^(.*)[/\\]") or "."
local function copy(from: string, to: string)
	fs.writeDir(to)
	for _, name in fs.readDir(from) do
		if fs.isFile(`{from}/{name}`) then
			fs.writeFile(`{to}/{name}`, fs.readFile(`{from}/{name}`))
		end
	end
end
copy(`{here}/src`, `{project}/tools/luautest/src`)
copy(`{here}/studio`, `{project}/tools/luautest/studio`)

if not config.aliases.luautest then
	config.aliases.luautest = ALIAS
	fs.writeFile(configPath, serde.encode("json", config, true))
end

local function createIfMissing(path: string, text: string)
	if not fs.isFile(path) then
		fs.writeFile(path, text)
		print(`created {path}`)
	end
end
fs.writeDir(`{project}/.lune`)
createIfMissing(
	`{project}/.lune/test.luau`,
	'local process = require("@lune/process")\nlocal luautest = require("@luautest")\n\nprocess.exit(luautest.run(process.args))\n'
)
if not fs.isDir(`{project}/tests`) then
	fs.writeDir(`{project}/tests`)
	createIfMissing(
		`{project}/tests/example.spec.luau`,
		'local luautest = require("@luautest")\nlocal expect = luautest.expect\n\nreturn function(test)\n\ttest("adds numbers", function()\n\t\texpect(1 + 1).toBe(2)\n\tend)\nend\n'
	)
end
print("luautest installed. Run your tests with: lune run test")
