local React = require("@pkg/React")
local ReactRoblox = require("@pkg/ReactRoblox")

local act = ReactRoblox.act

type Options = {
	wrapper: (props: {
		children: React.ReactNode,
	}, context: unknown) -> React.ReactNode,
}

type PackedValues = {
	values: { unknown },
	count: number,
}

local function renderHook<T...>(hook: () -> T..., options: Options?): () -> T...
	local result = React.createRef()

	local function storeValues<U...>(...: U...)
		local packed: PackedValues = {
			values = { ... },
			count = select("#", ...),
		}
		result.current = packed
	end

	local function TestComponent(): React.ReactNode
		storeValues(hook())
		return nil
	end

	local container = Instance.new("Folder")
	local root = ReactRoblox.createRoot(container)

	local element: React.ReactNode = (React.createElement(TestComponent) :: unknown) :: React.ReactNode

	if options and options.wrapper then
		element = (React.createElement(options.wrapper, nil, element) :: unknown) :: React.ReactNode
	end

	act(function()
		root:render(element)
	end)

	return function()
		local packed = result.current :: PackedValues
		local unpackValues = (table.unpack :: unknown) :: (values: { unknown }, first: number, last: number) -> T...
		return unpackValues(packed.values, 1, packed.count)
	end
end

return renderHook
