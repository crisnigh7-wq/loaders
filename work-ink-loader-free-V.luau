local keySystem = loadstring(game:HttpGet("https://sdk.luaprot.net/key-ui.lua"))()
keySystem.scriptId = "10415885656031931119"
keySystem.keyURL = "https://luaprot.net/ad/16260ef8" -- workink
keySystem.scriptName = "Fust Survival free" -- free version

local FILE_NAME = "FustSurvivalFree_Workink_SavedKey_" .. keySystem.scriptId .. ".txt"

-- 1. Check for a saved key and validate it before showing the UI
if isfile and readfile and isfile(FILE_NAME) then
	local savedKey = readfile(FILE_NAME)
	if savedKey and savedKey ~= "" then
		keySystem.sdk.scriptId = keySystem.scriptId

		local result = keySystem.sdk:checkKey(savedKey)
		if result and result.status == "VALID" then
			keySystem.sdk:loadScript()
			return
		end
	end
end

-- 2. Save the key locally when the user enters a valid key in the UI
keySystem.validCallback = function(enteredKey)
	if writefile and enteredKey then
		writefile(FILE_NAME, enteredKey)
	end
	keySystem.sdk:loadScript()
end

-- 3. Open the key UI only if no valid saved key was found
keySystem:show()
