-- Builds throwaway projects with luautest installed, and runs commands in them
local fs = require("@lune/fs")
local process = require("@lune/process")

local TMP = process.env.TMPDIR or process.env.TEMP or "/tmp"

local helpers = {}

function helpers.lune(folder: string, ...: string): (number, string)
	local result = process.exec("lune", { "run", ... }, { cwd = folder })
	return result.code, result.stdout .. result.stderr
end

function helpers.emptyProject(name: string): string
	local project = `{TMP}/luautest-{name}`
	if fs.isDir(project) then
		fs.removeDir(project)
	end
	fs.writeDir(project)
	-- Lets a toolchain manager such as Rokit find lune from inside the project
	fs.writeFile(`{project}/rokit.toml`, fs.readFile("rokit.toml"))
	return project
end

function helpers.install(project: string, ...: string)
	local code, output = helpers.lune(".", "install", "--", project, ...)
	assert(code == 0, output)
end

-- A project whose only tests are the ones given, as { ["a.spec.luau"] = text }
function helpers.project(name: string, sources: { [string]: string }): string
	local project = helpers.emptyProject(name)
	helpers.install(project)
	fs.removeFile(`{project}/tests/example.spec.luau`)
	for file, text in sources do
		fs.writeFile(`{project}/tests/{file}`, text)
	end
	return project
end

function helpers.run(project: string, ...: string): (number, string)
	return helpers.lune(project, "test", "--", ...)
end

return helpers
