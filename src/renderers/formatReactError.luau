export type ErrorInfo = {
	componentStack: string?,
}

local function formatReactError(err: unknown, info: ErrorInfo?): string
	local formatted: string
	if typeof(err) == "table" then
		local errTable = err :: {
			message: unknown,
			stack: unknown,
		}
		local message = if typeof(errTable.message) == "string" and errTable.message ~= ""
			then errTable.message
			else nil
		local stack = if typeof(errTable.stack) == "string" and errTable.stack ~= "" then errTable.stack else nil

		if message and stack then
			formatted = if stack:find(message, 1, true) then stack else `{message}\n{stack}`
		elseif message then
			formatted = message
		elseif stack then
			formatted = stack
		else
			formatted = tostring(err)
		end
	elseif err ~= nil then
		formatted = tostring(err)
	else
		formatted = "Unknown error"
	end

	local componentStack = if info
			and typeof(info.componentStack) == "string"
			and info.componentStack ~= ""
		then info.componentStack
		else nil

	if componentStack then
		local trimmedComponentStack = componentStack:gsub("^\n+", "")
		if trimmedComponentStack ~= "" then
			local trimmedFormatted = formatted:gsub("\n+$", "")
			return `{trimmedFormatted}\n{trimmedComponentStack}`
		end
	end

	return formatted
end

return formatReactError
