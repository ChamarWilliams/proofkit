-- The installer, the workflow it can write, and GitHub annotations
local fs = require("@lune/fs")
local process = require("@lune/process")
local proofkit = require("@proofkit")
local helpers = require("../helpers")
local expect = proofkit.expect

local function snapshot(folder: string, into: { [string]: string }?): { [string]: string }
	local found = into or {}
	for _, name in fs.readDir(folder) do
		local path = `{folder}/{name}`
		if fs.isDir(path) then
			snapshot(path, found)
		else
			found[path] = fs.readFile(path)
		end
	end
	return found
end

return function(test)
	test("one command in an empty folder, and twice changes nothing", function()
		local project = helpers.emptyProject("empty")
		helpers.install(project, "--github")
		local first = snapshot(project)
		helpers.install(project, "--github")
		expect(snapshot(project)).toEqual(first)
		local code, output = helpers.run(project)
		expect(output).toContain("1 passed, 0 failed")
		expect(code).toBe(0)
		expect(first[`{project}/.github/workflows/proofkit.yml`]).toContain("lune run test -- --isolate")
	end)

	test("an existing workflow is left alone, and none is written unless asked", function()
		local project = helpers.emptyProject("workflow")
		helpers.install(project)
		expect(fs.isDir(`{project}/.github`)).toBe(false)
		fs.writeDir(`{project}/.github/workflows`)
		fs.writeFile(`{project}/.github/workflows/proofkit.yml`, "mine")
		helpers.install(project, "--github")
		expect(fs.readFile(`{project}/.github/workflows/proofkit.yml`)).toBe("mine")
	end)

	test("failures are annotated on GitHub, with newlines and percent signs escaped", function()
		local project = helpers.project("annotate", {
			["a.spec.luau"] = [[
local expect = require("@proofkit").expect
return function(test)
	test("50% off", function()
		expect({ price = 1 }).toEqual({ price = 2 })
	end)
end
]],
		})
		local function run(onGitHub: string): string
			local result = process.exec(
				"lune",
				{ "run", "test" },
				{ cwd = project, env = { GITHUB_ACTIONS = onGitHub } }
			)
			return result.stdout
		end
		expect(run("true")).toContain(
			"::error file=tests/a.spec.luau,line=4::a > 50%25 off: tests/a.spec.luau:4: expected {price=2}, got {price=1}%0A"
		)
		expect(run("false")).never.toContain("::error")
	end)

	test("--new writes a passing test file, and never over one", function()
		local project = helpers.project("new", {})
		local code = helpers.run(project, "--new", "ui/menu")
		expect(code).toBe(0)
		local path = `{project}/tests/ui/menu.spec.luau`
		expect(fs.isFile(path)).toBe(true)
		local _, output = helpers.run(project)
		expect(output).toContain("1 passed, 0 failed")
		fs.writeFile(path, "mine")
		code = helpers.run(project, "--new", "ui/menu")
		expect(code).toBe(2)
		expect(fs.readFile(path)).toBe("mine")
		for _, bad in { "../out", "foo/", "a//b" } do
			code = helpers.run(project, "--new", bad)
			expect(code).toBe(2)
		end
		expect(fs.isDir(`{project}/tests/foo`)).toBe(false)
	end)
end
