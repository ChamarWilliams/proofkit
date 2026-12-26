-- lune run <proofkit folder>/install -- <project folder> [--github]
-- Copies proofkit into a project. Never overwrites your tests, .lune/test.luau or other aliases.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")

local project: string? = nil
local github, extra = false, false
for _, argument in process.args do
	if argument == "--github" then
		github = true
	elseif argument == "--" then
		continue -- Lune passes the separator through
	elseif project == nil and string.sub(argument, 1, 1) ~= "-" then
		project = argument
	else
		extra = true
	end
end
if not project or extra or not fs.isDir(project) then
	print("usage: lune run <proofkit folder>/install -- <project folder> [--github]")
	process.exit(2)
end

local ALIAS = "./tools/proofkit/src"

-- Read .luaurc first, so a file we can't parse stops the install before anything changes
local configPath = `{project}/.luaurc`
local config: any = {}
if fs.isFile(configPath) then
	local ok, decoded = pcall(serde.decode, "json", fs.readFile(configPath))
	if not ok then
		print(
			`Could not read {configPath} (comments are not supported here). Add this alias yourself:\n  "proofkit": "{ALIAS}"`
		)
		process.exit(1)
	end
	config = decoded
end
config.aliases = config.aliases or {}
if config.aliases.proofkit and config.aliases.proofkit ~= ALIAS then
	print(`{configPath} already has a different "proofkit" alias. Nothing was changed.`)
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
copy(`{here}/src`, `{project}/tools/proofkit/src`)
copy(`{here}/studio`, `{project}/tools/proofkit/studio`)
-- The MIT license asks to travel with copies
fs.writeFile(`{project}/tools/proofkit/LICENSE`, fs.readFile(`{here}/LICENSE`))

if not config.aliases.proofkit then
	config.aliases.proofkit = ALIAS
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
	'local process = require("@lune/process")\nlocal proofkit = require("@proofkit")\n\nprocess.exit(proofkit.run(process.args))\n'
)
if not fs.isDir(`{project}/tests`) then
	fs.writeDir(`{project}/tests`)
	createIfMissing(
		`{project}/tests/example.spec.luau`,
		[[
local expect = require("@proofkit").expect

-- Replace this with your own code: require it here, then test what it does
local function addItem(inventory, item)
	inventory[item] = (inventory[item] or 0) + 1
end

return function(test)
	test("picking up an item twice makes a stack of two", function()
		local inventory = {}
		addItem(inventory, "apple")
		addItem(inventory, "apple")
		expect(inventory).toEqual({ apple = 2 })
	end)
end
]]
	)
end

-- A workflow of the project's own, so it can be edited without depending on this repository
local WORKFLOW = [==[
name: tests
on: [push, pull_request]

permissions:
  contents: read

jobs:
  proofkit:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - name: Install the project's Rokit tools
        env:
          GH_TOKEN: ${{ github.token }}
        run: |
          curl -sSfL -o rokit.zip https://github.com/rojo-rbx/rokit/releases/download/v1.2.0/rokit-1.2.0-linux-x86_64.zip
          unzip -o rokit.zip -d "$RUNNER_TEMP/rokit"
          rm rokit.zip
          "$RUNNER_TEMP/rokit/rokit" self-install
          echo "$HOME/.rokit/bin" >> "$GITHUB_PATH"
          # Signed in, so GitHub's limit on anonymous downloads doesn't fail the run
          "$HOME/.rokit/bin/rokit" authenticate github --token "$GH_TOKEN" --skip-verify
          "$HOME/.rokit/bin/rokit" install --no-trust-check
      - run: lune run test -- --isolate
]==]
if github then
	fs.writeDir(`{project}/.github/workflows`)
	local path = `{project}/.github/workflows/proofkit.yml`
	if fs.isFile(path) then
		print(`left {path} as it is`)
	else
		createIfMissing(path, WORKFLOW)
	end
end

print("proofkit installed. Run your tests with: lune run test")
