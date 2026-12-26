local process = require("@lune/process")
local luautest = require("@luautest")

process.exit(luautest.run(process.args))
