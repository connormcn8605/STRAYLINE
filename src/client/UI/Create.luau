--!strict
-- Tiny declarative instance builder:
--   New("Frame", { Size = ..., [Children] = { New("UICorner", {}) } })
-- Event connections: pass a function under an "On<EventName>" key,
-- e.g. OnActivated = function() end.

local Theme = require(script.Parent.Theme)

local Create = {}

function Create.New(className: string, props: { [string]: any }?, children: { any }?): any
	local inst = Instance.new(className :: any)
	local parent: Instance? = nil
	local p: { [string]: any } = props or {}
	for key, value in p do
		if key == "Parent" then
			parent = value
		elseif key:sub(1, 2) == "On" and typeof(value) == "function" then
			(inst :: any)[key:sub(3)]:Connect(value)
		else
			(inst :: any)[key] = value
		end
	end
	local list: { any } = children or {}
	for _, child in list do
		child.Parent = inst
	end
	if parent then
		inst.Parent = parent
	end
	return inst
end

local New = Create.New

function Create.label(text: string, size: number, props: { [string]: any }?): TextLabel
	local p: { [string]: any } = {
		BackgroundTransparency = 1,
		Text = text,
		TextSize = size,
		Font = Theme.fontBody,
		TextColor3 = Theme.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Size = UDim2.new(1, 0, 0, size + 6),
	}
	local extra: { [string]: any } = props or {}
	for k, v in extra do
		p[k] = v
	end
	return New("TextLabel", p)
end

function Create.panel(props: { [string]: any }?, children: { any }?): Frame
	local p: { [string]: any } = {
		BackgroundColor3 = Theme.panel,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
	}
	local extra: { [string]: any } = props or {}
	for k, v in extra do
		p[k] = v
	end
	local frame = New("Frame", p, children)
	New("UIStroke", { Color = Theme.stroke, Thickness = 1, Parent = frame })
	return frame
end

function Create.button(text: string, props: { [string]: any }?): TextButton
	local p: { [string]: any } = {
		BackgroundColor3 = Theme.panelLight,
		BorderSizePixel = 0,
		AutoButtonColor = true,
		Text = text,
		TextSize = 16,
		Font = Theme.fontHead,
		TextColor3 = Theme.text,
		Size = UDim2.fromOffset(160, 34),
	}
	local extra: { [string]: any } = props or {}
	for k, v in extra do
		p[k] = v
	end
	local b = New("TextButton", p)
	New(
		"UIStroke",
		{ Color = Theme.stroke, Thickness = 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = b }
	)
	return b
end

function Create.padding(px: number): UIPadding
	return New("UIPadding", {
		PaddingTop = UDim.new(0, px),
		PaddingBottom = UDim.new(0, px),
		PaddingLeft = UDim.new(0, px),
		PaddingRight = UDim.new(0, px),
	})
end

function Create.list(padding: number, horizontal: boolean?): UIListLayout
	return New("UIListLayout", {
		Padding = UDim.new(0, padding),
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		SortOrder = Enum.SortOrder.LayoutOrder,
	})
end

return Create
