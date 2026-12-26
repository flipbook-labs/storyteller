local assert = require("@std/test/assert")
local test = require("@std/test")

local formatType = require("./formatType")
local parseAnnotatedLocals = require("./parseAnnotatedLocals")

test.suite("parseAnnotatedLocals", function(suite)
	suite:case("extracts annotated local types from luau-lsp --annotate output", function()
		local source = [[
local BooleanControl:{default:boolean?,type:'Boolean'}=BaseControl()
local NumberControl:{default:number?,step:number?,type:'Number'}=BaseNumberControl()
]]

		local locals = parseAnnotatedLocals(source)

		assert.eq(formatType(locals.BooleanControl), '{ default: boolean?, type: "Boolean" }')
		assert.eq(formatType(locals.NumberControl), '{ default: number?, step: number?, type: "Number" }')
	end)

	suite:case("reads an annotation that ends in a generic right before the equals sign", function()
		-- luau-lsp prints no space before `=`, so the source contains `>=`.
		local locals = parseAnnotatedLocals("local loader:Promise<ModuleLoader>=create()\n")

		assert.eq(formatType(locals.loader), "Promise<ModuleLoader>")
	end)

	suite:case("keeps the other locals when one annotation is not valid Luau", function()
		-- luau-lsp can print keywords such as `function` as table field names.
		local source = [[
local gt:{function:()->(),string:()->(string)}=require(script.Parent.GreenTea)
local StringControl:{default:string?}=BaseControl()
]]

		local locals = parseAnnotatedLocals(source)

		assert.eq(locals.gt, nil)
		assert.eq(formatType(locals.StringControl), "{ default: string? }")
	end)

	suite:case("skips locals that luau-lsp could not resolve", function()
		local source = [[
local broken:Unifiable<Error>=missing()
local loose:any=missing()
local StringControl:{default:string?}=BaseControl()
]]

		local locals = parseAnnotatedLocals(source)

		assert.eq(locals.broken, nil)
		assert.eq(locals.loose, nil)
		assert.eq(formatType(locals.StringControl), "{ default: string? }")
	end)
end)
