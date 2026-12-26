local UserInputService = game:GetService("UserInputService")

local function FastDraggable(Gui, Handle)
    Handle = Handle or Gui
    Handle.Active = true
    Handle.Selectable = true

    local Dragging = false
    local MouseDragging = false
    local ActiveTouchId = nil
    local DragStart = nil
    local StartPosition = nil

    local function Begin(Input)
        if Dragging then
            return
        end
        local InputType = Input.UserInputType
        if InputType ~= Enum.UserInputType.MouseButton1 and InputType ~= Enum.UserInputType.Touch then
            return
        end
        Dragging = true
        MouseDragging = InputType == Enum.UserInputType.MouseButton1
        ActiveTouchId = InputType == Enum.UserInputType.Touch and Input.TouchId or nil
        DragStart = Input.Position
        StartPosition = Gui.Position
    end

    local function Update(Position)
        if not Dragging or not DragStart or not StartPosition then
            return
        end
        local Delta = Position - DragStart
        Gui.Position = UDim2.new(
            StartPosition.X.Scale,
            StartPosition.X.Offset + Delta.X,
            StartPosition.Y.Scale,
            StartPosition.Y.Offset + Delta.Y
        )
    end

    local function Finish(Input)
        if MouseDragging and Input.UserInputType == Enum.UserInputType.MouseButton1 then
            Dragging = false
            MouseDragging = false
        elseif ActiveTouchId ~= nil and Input.UserInputType == Enum.UserInputType.Touch and Input.TouchId == ActiveTouchId then
            Dragging = false
            ActiveTouchId = nil
        end
    end

    Handle.InputBegan:Connect(Begin)

    UserInputService.InputChanged:Connect(function(Input)
        if MouseDragging and Dragging and Input.UserInputType == Enum.UserInputType.MouseMovement then
            Update(Input.Position)
        end
    end)

    UserInputService.TouchMoved:Connect(function(Input)
        if ActiveTouchId ~= nil and Input.TouchId == ActiveTouchId then
            Update(Input.Position)
        end
    end)

    UserInputService.InputEnded:Connect(Finish)
    UserInputService.TouchEnded:Connect(Finish)
end

return FastDraggable