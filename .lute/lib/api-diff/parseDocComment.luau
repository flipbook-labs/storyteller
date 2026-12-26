local syntaxTypes = require("@std/syntax/types")

local types = require("./types")

local STRIPPED_TAGS: { [string]: boolean } = {
	class = true,
	within = true,
}

local function countNewlines(text: string): number
	local _, count = text:gsub("\n", "")
	return count
end

local function isLintIgnoreComment(text: string): boolean
	return text:match("^%-%-%s*lute%-lint%-") ~= nil
end

local function extractTripleDashLine(text: string): string?
	if text:sub(1, 3) ~= "---" then
		return nil
	end
	if text:sub(4, 4) == "-" then
		return nil
	end
	local rest = text:sub(4)
	if rest:sub(1, 1) == " " then
		return rest:sub(2)
	end
	return rest
end

-- Plain `--[[ ... ]]` blocks are regular implementation comments (such as
-- lint-ignore rationales). Only `--[=[ ... ]=]` blocks with one or more `=`
-- signs count as doc comments.
local function extractDocBlockBody(text: string): string?
	local eq = text:match("^%-%-%[(=+)%[")
	if not eq then
		return nil
	end
	local openLen = 4 + #eq
	local closeLen = 2 + #eq
	if #text < openLen + closeLen then
		return nil
	end
	return text:sub(openLen + 1, #text - closeLen)
end

local function dedentLines(raw: string): { string }
	local rawLines = raw:gsub("\r\n", "\n"):split("\n")

	while #rawLines > 0 and rawLines[1]:match("^%s*$") do
		table.remove(rawLines, 1)
	end
	while #rawLines > 0 and rawLines[#rawLines]:match("^%s*$") do
		table.remove(rawLines)
	end

	local minIndent: number? = nil
	for _, line in rawLines do
		if not line:match("^%s*$") then
			local indent = #(line:match("^[ \t]*") or "")
			if minIndent == nil or indent < minIndent then
				minIndent = indent
			end
		end
	end

	local stripCount = minIndent or 0
	local result: { string } = {}
	for _, line in rawLines do
		if line:match("^%s*$") then
			table.insert(result, "")
		else
			local trimmedRight = line:sub(stripCount + 1):gsub("[ \t]+$", "")
			table.insert(result, trimmedRight)
		end
	end
	return result
end

local function extractSummary(description: string): string?
	if description == "" then
		return nil
	end

	local lines = description:split("\n")
	local paragraph: { string } = {}
	local inFence = false

	for _, line in lines do
		if line:match("^```") then
			inFence = not inFence
			if #paragraph > 0 then
				break
			end
			continue
		end
		if inFence then
			continue
		end

		local trimmed = line:match("^%s*(.-)%s*$") or ""
		if trimmed == "" then
			if #paragraph > 0 then
				break
			end
		elseif trimmed:sub(1, 1) ~= "#" then
			table.insert(paragraph, trimmed)
		end
	end

	if #paragraph == 0 then
		return nil
	end
	return table.concat(paragraph, " ")
end

local function buildDocComment(lines: { string }): types.DocComment?
	local bodyLines: { string } = {}
	local tags: { types.DocTag } = {}
	local deprecated: string? = nil
	local since: string? = nil
	local inFence = false

	for _, line in lines do
		if line:match("^```") then
			inFence = not inFence
			table.insert(bodyLines, line)
			continue
		end

		if not inFence then
			local tagName, tagValue = line:match("^@([%a_][%w_%-]*)%s*(.*)$")
			if tagName then
				local cleanedValue = (tagValue or ""):match("^%s*(.-)%s*$") or ""
				if not STRIPPED_TAGS[tagName] then
					table.insert(tags, {
						name = tagName,
						value = cleanedValue,
					})
					if tagName == "deprecated" then
						deprecated = cleanedValue
					elseif tagName == "since" then
						since = cleanedValue
					end
				end
				continue
			end
		end

		table.insert(bodyLines, line)
	end

	while #bodyLines > 0 and bodyLines[1] == "" do
		table.remove(bodyLines, 1)
	end
	while #bodyLines > 0 and bodyLines[#bodyLines] == "" do
		table.remove(bodyLines)
	end

	local description = table.concat(bodyLines, "\n")
	if description == "" and #tags == 0 then
		return nil
	end

	return {
		description = description,
		summary = extractSummary(description),
		tags = tags,
		deprecated = deprecated,
		since = since,
	}
end

local function countFollowingNewlines(triviaList: { syntaxTypes.Trivia }, startIndex: number): number
	local total = 0
	local cursor = startIndex
	while cursor <= #triviaList and triviaList[cursor].tag == "whitespace" do
		total += countNewlines(triviaList[cursor].text)
		cursor += 1
	end
	return total
end

local function parseAttachedDoc(triviaList: { syntaxTypes.Trivia }): types.DocComment?
	local tripleDashLines: { string } = {}
	local index = #triviaList
	local pendingNewlines = 0

	while index >= 1 do
		local item = triviaList[index]
		if item.tag == "whitespace" then
			pendingNewlines += countNewlines(item.text)
			if pendingNewlines >= 2 then
				break
			end
		elseif item.tag == "comment" then
			pendingNewlines = 0
			local docLine = extractTripleDashLine(item.text)
			if docLine ~= nil then
				table.insert(tripleDashLines, 1, docLine)
			elseif not (#tripleDashLines == 0 and isLintIgnoreComment(item.text)) then
				break
			end
		elseif item.tag == "blockcomment" then
			if #tripleDashLines > 0 then
				break
			end
			local body = extractDocBlockBody(item.text)
			if body then
				return buildDocComment(dedentLines(body))
			end
			break
		end
		index -= 1
	end

	if #tripleDashLines > 0 then
		return buildDocComment(tripleDashLines)
	end
	return nil
end

local function parseDetachedDoc(triviaList: { syntaxTypes.Trivia }): types.DocComment?
	local index = 1
	while index <= #triviaList do
		local item = triviaList[index]
		if item.tag == "blockcomment" then
			local body = extractDocBlockBody(item.text)
			if body then
				local hasBlankLineAfter = countFollowingNewlines(triviaList, index + 1) >= 2
				local hasClassTag = body:match("@class%s+") ~= nil
				if hasBlankLineAfter or hasClassTag then
					return buildDocComment(dedentLines(body))
				end
			end
		elseif item.tag == "comment" then
			local firstLine = extractTripleDashLine(item.text)
			if firstLine ~= nil then
				local collected: { string } = { firstLine }
				local cursor = index + 1
				while cursor <= #triviaList do
					local wsEnd = cursor
					local wsNewlines = 0
					while wsEnd <= #triviaList and triviaList[wsEnd].tag == "whitespace" do
						wsNewlines += countNewlines(triviaList[wsEnd].text)
						wsEnd += 1
					end
					if wsNewlines <= 1 and wsEnd <= #triviaList and triviaList[wsEnd].tag == "comment" then
						local nextDocLine = extractTripleDashLine(triviaList[wsEnd].text)
						if nextDocLine ~= nil then
							table.insert(collected, nextDocLine)
							cursor = wsEnd + 1
							continue
						end
					end
					break
				end

				local hasBlankLineAfter = countFollowingNewlines(triviaList, cursor) >= 2
				if hasBlankLineAfter then
					return buildDocComment(collected)
				end
				index = cursor
				continue
			end
		end
		index += 1
	end
	return nil
end

local function parseDocComment(triviaList: { syntaxTypes.Trivia }, allowDetached: boolean?): types.DocComment?
	if allowDetached then
		return parseDetachedDoc(triviaList)
	end
	return parseAttachedDoc(triviaList)
end

return parseDocComment
