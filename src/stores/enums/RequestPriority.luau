export type RequestPriority = "Background" | "Interactive"

local RequestPriority = table.freeze({
	Background = "Background" :: "Background",
	Interactive = "Interactive" :: "Interactive",
})

return RequestPriority
