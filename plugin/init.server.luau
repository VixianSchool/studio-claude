--!strict
-- ClaudeChat: Cursor-style chat panel for Studio.
-- Talks to the local bridge (bridge/server.js), which runs Claude Code in this repo.
-- Claude edits the Luau files; Rojo syncs them back into Studio.

local HttpService = game:GetService("HttpService")

local BRIDGE = "http://127.0.0.1:34875"
local POLL_INTERVAL = 1
local POLL_TIMEOUT = 15 * 60

local COLOR_BG = Color3.fromRGB(37, 37, 38)
local COLOR_USER = Color3.fromRGB(56, 62, 82)
local COLOR_CLAUDE = Color3.fromRGB(48, 48, 50)
local COLOR_ERROR = Color3.fromRGB(90, 45, 45)
local COLOR_TEXT = Color3.fromRGB(220, 220, 220)
local COLOR_DIM = Color3.fromRGB(150, 150, 150)

local toolbar = plugin:CreateToolbar("Claude")
local toggleButton = toolbar:CreateButton("ClaudeChat", "Toggle the Claude chat panel", "rbxassetid://14978048121")

local widget = plugin:CreateDockWidgetPluginGui(
	"ClaudeChat",
	DockWidgetPluginGuiInfo.new(Enum.InitialDockState.Right, false, false, 340, 480, 280, 240)
)
widget.Title = "Claude"

toggleButton.Click:Connect(function()
	widget.Enabled = not widget.Enabled
end)
widget:GetPropertyChangedSignal("Enabled"):Connect(function()
	toggleButton:SetActive(widget.Enabled)
end)

-- UI ------------------------------------------------------------------------

local root = Instance.new("Frame")
root.Size = UDim2.fromScale(1, 1)
root.BackgroundColor3 = COLOR_BG
root.BorderSizePixel = 0
root.Parent = widget

local topBar = Instance.new("Frame")
topBar.Size = UDim2.new(1, 0, 0, 28)
topBar.BackgroundTransparency = 1
topBar.Parent = root

local newChatButton = Instance.new("TextButton")
newChatButton.Size = UDim2.new(0, 80, 0, 22)
newChatButton.Position = UDim2.new(1, -86, 0, 3)
newChatButton.BackgroundColor3 = COLOR_CLAUDE
newChatButton.BorderSizePixel = 0
newChatButton.Text = "New chat"
newChatButton.TextColor3 = COLOR_DIM
newChatButton.TextSize = 12
newChatButton.Font = Enum.Font.Gotham
newChatButton.Parent = topBar

local messages = Instance.new("ScrollingFrame")
messages.Size = UDim2.new(1, -12, 1, -104)
messages.Position = UDim2.new(0, 6, 0, 30)
messages.BackgroundTransparency = 1
messages.BorderSizePixel = 0
messages.ScrollBarThickness = 4
messages.AutomaticCanvasSize = Enum.AutomaticSize.Y
messages.CanvasSize = UDim2.new()
messages.Parent = root

local listLayout = Instance.new("UIListLayout")
listLayout.SortOrder = Enum.SortOrder.LayoutOrder
listLayout.Padding = UDim.new(0, 6)
listLayout.Parent = messages

local inputBox = Instance.new("TextBox")
inputBox.Size = UDim2.new(1, -76, 0, 60)
inputBox.Position = UDim2.new(0, 6, 1, -68)
inputBox.BackgroundColor3 = COLOR_CLAUDE
inputBox.BorderSizePixel = 0
inputBox.TextColor3 = COLOR_TEXT
inputBox.PlaceholderText = "Ask Claude… (Enter to send)"
inputBox.PlaceholderColor3 = COLOR_DIM
inputBox.Text = ""
inputBox.TextSize = 14
inputBox.Font = Enum.Font.Gotham
inputBox.TextWrapped = true
inputBox.TextXAlignment = Enum.TextXAlignment.Left
inputBox.TextYAlignment = Enum.TextYAlignment.Top
inputBox.ClearTextOnFocus = false
inputBox.Parent = root

local inputCorner = Instance.new("UICorner")
inputCorner.CornerRadius = UDim.new(0, 6)
inputCorner.Parent = inputBox

local sendButton = Instance.new("TextButton")
sendButton.Size = UDim2.new(0, 60, 0, 60)
sendButton.Position = UDim2.new(1, -66, 1, -68)
sendButton.BackgroundColor3 = Color3.fromRGB(88, 101, 242)
sendButton.BorderSizePixel = 0
sendButton.Text = "Send"
sendButton.TextColor3 = Color3.new(1, 1, 1)
sendButton.TextSize = 14
sendButton.Font = Enum.Font.GothamBold
sendButton.Parent = root

local sendCorner = Instance.new("UICorner")
sendCorner.CornerRadius = UDim.new(0, 6)
sendCorner.Parent = sendButton

local messageCount = 0

local function addMessage(text: string, bubbleColor: Color3): TextLabel
	messageCount += 1
	local label = Instance.new("TextLabel")
	label.LayoutOrder = messageCount
	label.Size = UDim2.new(1, -8, 0, 0)
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.BackgroundColor3 = bubbleColor
	label.BorderSizePixel = 0
	label.Text = text
	label.TextColor3 = COLOR_TEXT
	label.TextSize = 14
	label.Font = Enum.Font.Gotham
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.RichText = false

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = label

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 8)
	padding.Parent = label

	label.Parent = messages
	task.defer(function()
		messages.CanvasPosition = Vector2.new(0, math.huge)
	end)
	return label
end

-- Bridge calls ----------------------------------------------------------------

local function request(method: string, path: string, body: any?): (boolean, any)
	local ok, response = pcall(function()
		return HttpService:RequestAsync({
			Url = BRIDGE .. path,
			Method = method,
			Headers = { ["Content-Type"] = "application/json" },
			Body = if body then HttpService:JSONEncode(body) else nil,
		})
	end)
	if not ok then
		return false, tostring(response)
	end
	local decoded
	pcall(function()
		decoded = HttpService:JSONDecode(response.Body)
	end)
	if not response.Success then
		return false, (decoded and decoded.error) or ("HTTP " .. response.StatusCode)
	end
	return true, decoded
end

local busy = false

local function sendMessage()
	local text = inputBox.Text:gsub("^%s+", ""):gsub("%s+$", "")
	if text == "" or busy then
		return
	end
	busy = true
	inputBox.Text = ""
	addMessage(text, COLOR_USER)
	local pending = addMessage("Thinking…", COLOR_CLAUDE)
	pending.TextColor3 = COLOR_DIM

	task.spawn(function()
		local ok, result = request("POST", "/chat", { message = text })
		if not ok then
			pending.Text = "Bridge error: " .. tostring(result) .. "\n\nIs it running? node bridge/server.js"
			pending.BackgroundColor3 = COLOR_ERROR
			pending.TextColor3 = COLOR_TEXT
			busy = false
			return
		end

		local started = os.clock()
		while os.clock() - started < POLL_TIMEOUT do
			task.wait(POLL_INTERVAL)
			local pollOk, job = request("GET", "/poll")
			if pollOk and job and job.status ~= "running" then
				pending.Text = tostring(job.result)
				pending.TextColor3 = COLOR_TEXT
				if job.status == "error" then
					pending.BackgroundColor3 = COLOR_ERROR
				end
				busy = false
				return
			end
		end
		pending.Text = "Timed out waiting for Claude."
		pending.BackgroundColor3 = COLOR_ERROR
		pending.TextColor3 = COLOR_TEXT
		busy = false
	end)
end

sendButton.MouseButton1Click:Connect(sendMessage)
inputBox.FocusLost:Connect(function(enterPressed)
	if enterPressed then
		sendMessage()
	end
end)

newChatButton.MouseButton1Click:Connect(function()
	if busy then
		return
	end
	task.spawn(function()
		request("POST", "/reset")
	end)
	for _, child in messages:GetChildren() do
		if child:IsA("TextLabel") then
			child:Destroy()
		end
	end
	messageCount = 0
end)

addMessage("Hi! I'm Claude. I edit the Luau files in this repo — keep `rojo serve` and `node bridge/server.js` running and changes appear live.", COLOR_CLAUDE)
