local process = require("@lune/process")
local proofkit = require("@proofkit")

process.exit(proofkit.run(process.args))
