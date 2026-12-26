local JestGlobals = require("@pkg/JestGlobals")

local new = require("@root/test-utils/new")

local getScanRoots = require("./getScanRoots")

local afterEach = JestGlobals.afterEach
local expect = JestGlobals.expect
local test = JestGlobals.test

local containers: { Instance } = {}

local function createFolder(name: string, parent: Instance?): Folder
	local folder = new("Folder", {
		Name = name,
		Parent = parent,
	}) :: Folder
	table.insert(containers, folder)
	return folder
end

afterEach(function()
	for _, container in containers do
		container:Destroy()
	end
	table.clear(containers)
end)

test("returns empty and single-root lists unchanged", function()
	local root = createFolder("Root")

	expect(getScanRoots({})).toEqual({})
	expect(getScanRoots({ root })).toEqual({ root })
end)

test("deduplicates repeated roots while keeping first-seen order", function()
	local rootA = createFolder("RootA")
	local rootB = createFolder("RootB")

	expect(getScanRoots({
		rootA,
		rootB,
		rootA,
		rootB,
	})).toEqual({ rootA, rootB })
end)

test("drops roots already covered by an ancestor regardless of order", function()
	local parentRoot = createFolder("Parent")
	local childRoot = createFolder("Child", parentRoot)
	local grandchildRoot = createFolder("Grandchild", childRoot)
	local siblingRoot = createFolder("Sibling")

	expect(getScanRoots({
		parentRoot,
		childRoot,
		grandchildRoot,
		siblingRoot,
	})).toEqual({ parentRoot, siblingRoot })
	expect(getScanRoots({
		grandchildRoot,
		childRoot,
		parentRoot,
		siblingRoot,
	})).toEqual({ parentRoot, siblingRoot })
end)

test("includes a previously nested root again after it is reparented outside the ancestor", function()
	local parentRoot = createFolder("Parent")
	local nestedRoot = createFolder("Nested", parentRoot)
	local outsideRoot = createFolder("Outside")

	expect(getScanRoots({ parentRoot, nestedRoot })).toEqual({ parentRoot })

	nestedRoot.Parent = outsideRoot

	expect(getScanRoots({ parentRoot, nestedRoot })).toEqual({ parentRoot, nestedRoot })
end)
