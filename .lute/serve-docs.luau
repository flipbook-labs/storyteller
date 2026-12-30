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

run("npm", { "install" }, {
	cwd = "docs",
})

run("npm", { "run", "dev" }, {
	cwd = "docs",
})
