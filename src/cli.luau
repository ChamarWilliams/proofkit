-- lune run <path to this file> [-- folder -k words -v]
local process = require("@lune/process")
local runner = require("./runner")

process.exit(runner.run(process.args))
