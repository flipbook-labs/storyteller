local FlipbookBatteries = require("@lpm/flipbook-batteries@v0.14.0")

local run = FlipbookBatteries.run

run("lute", {
	"run",
	"extract-api",
	"--ref",
	"main",
	"--out",
	"docs/src/data/api.json",
})

run("npm", { "run", "build" }, {
	cwd = "docs",
})
