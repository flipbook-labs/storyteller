local FlipbookBatteries = require("@lpm/flipbook-batteries@v0.14.0")

local run = FlipbookBatteries.run

run("lute", { "run", "extract-api" })

run("npm", { "run", "build" }, {
	cwd = "docs",
})
