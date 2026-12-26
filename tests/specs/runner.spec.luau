-- Runs the real command line against throwaway projects
local fs = require("@lune/fs")
local process = require("@lune/process")
local luautest = require("@luautest")
local expect = luautest.expect

local TMP = process.env.TMPDIR or process.env.TEMP or "/tmp"

local function write(path: string, text: string)
	fs.writeFile(path, text)
end

local function newProject(name: string): string
	local project = `{TMP}/luautest-{name}`
	if fs.isDir(project) then
		fs.removeDir(project)
	end
	fs.writeDir(project)
	-- Lets a toolchain manager such as Rokit find lune from inside the project
	write(`{project}/rokit.toml`, fs.readFile("rokit.toml"))
	return project
end

local function lune(folder: string, ...: string): (number, string)
	local result = process.exec("lune", { "run", ... }, { cwd = folder })
	return result.code, result.stdout .. result.stderr
end

local function install(project: string)
	local code, output = lune(".", "install", "--", project)
	assert(code == 0, output)
end

return function(test)
	test("installing gives a project a passing first test", function()
		local project = newProject("fresh")
		install(project)
		local code, output = lune(project, "test")
		expect(output).toContain("1 passed, 0 failed")
		expect(code).toBe(0)
	end)

	test("failures, skips, filters and helpers", function()
		local project = newProject("mixed")
		install(project)
		fs.removeFile(`{project}/tests/example.spec.luau`)
		fs.writeDir(`{project}/tests/deep`)
		write(`{project}/tests/deep/helper.luau`, "return 2\n")
		write(
			`{project}/tests/deep/math.spec.luau`,
			[[
local luautest = require("@luautest")
local two = require("./helper")
return function(test)
	test("good", function()
		luautest.expect(two).toBe(2)
	end)
	test("bad", function()
		luautest.expect(two).toBe(3)
	end)
	test("later", function(skip)
		skip("not built yet")
	end)
end
]]
		)
		local code, output = lune(project, "test")
		expect(code).toBe(1)
		expect(output).toContain("FAILED deep/math > bad")
		expect(output).toContain("SKIP deep/math > later: not built yet")
		expect(output).toContain("1 passed, 1 failed, 1 skipped")

		code, output = lune(project, "test", "--", "-k", "GOOD", "-v")
		expect(code).toBe(0)
		expect(output).toContain("PASS deep/math > good")

		code = lune(project, "test", "--", "-k", "nothing-has-this-name")
		expect(code).toBe(2)
	end)

	test("a spec that cannot load is a failure", function()
		local project = newProject("broken")
		install(project)
		write(`{project}/tests/broken.spec.luau`, "return function(")
		local code, output = lune(project, "test")
		expect(code).toBe(1)
		expect(output).toContain("broken (could not load)")
	end)

	test("installing again keeps your own files and aliases", function()
		local project = newProject("again")
		write(`{project}/.luaurc`, '{ "aliases": { "mine": "./src" } }')
		install(project)
		write(`{project}/tests/example.spec.luau`, "-- edited")
		install(project)
		expect(fs.readFile(`{project}/tests/example.spec.luau`)).toBe("-- edited")
		expect(fs.readFile(`{project}/.luaurc`)).toContain('"mine"')
		expect(fs.readFile(`{project}/.luaurc`)).toContain('"luautest"')
	end)
end
