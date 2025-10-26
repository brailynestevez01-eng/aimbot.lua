--[[
AIMLOCK PEGADO (Hard-Lock) - Versión completa para Xeno
Uso: Pegar/ejecutar en Xeno cuando tu personaje ya esté cargado.
Advertencia: Úsalo solo en pruebas privadas/experimentales.
]]

-- Servicios
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local LocalPlayer = Players.LocalPlayer

-- Esperar LocalPlayer si falta
if not LocalPlayer then
    repeat task.wait() LocalPlayer = Players.LocalPlayer until LocalPlayer
end

-- Estado / Config inicial
local Camera = workspace.CurrentCamera
local enabled = false
local FOV = 900 -- px (radio en pantalla)
local targetPartName = "Head" -- "Head" o "HumanoidRootPart"
local showLine = true
local ignoreTeam = false -- si quieres ignorar teammates en el futuro
local allowWhenTyping = false -- si false, desactiva aim mientras escribes (por seguridad del experimento)

-- Utilitarios de log (usa rconsoleprint si existe)
local function log(msg)
    if rconsoleprint then
        rconsoleprint("[AimPegado] "..tostring(msg).."\n")
    else
        print("[AimPegado] "..tostring(msg))
    end
end

log("Iniciando AimPegado... esperando cámara y personaje.")

-- Asegurar Camera
if not Camera then
    Camera = workspace:WaitForChild("CurrentCamera", 5)
end

-- Crear Drawing (línea) si está disponible
local drawLine
local okDrawing, DrawingObj = pcall(function() return Drawing end)
if okDrawing and DrawingObj and DrawingObj.new then
    local okCreate, err = pcall(function()
        drawLine = Drawing.new("Line")
        drawLine.Color = Color3.fromRGB(255, 0, 0)
        drawLine.Thickness = 2
        drawLine.Visible = false
    end)
    if not okCreate then
        drawLine = nil
        log("Warning: Drawing falló -> "..tostring(err))
    else
        log("Drawing inicializado correctamente.")
    end
else
    log("Drawing no disponible en este ejecutor. Línea visual deshabilitada.")
end

-- Mantener referencia del personaje y reconectar en respawn
local character = LocalPlayer.Character
local humanoid = character and character:FindFirstChildOfClass("Humanoid")
local function refreshCharacter(char)
    character = char
    humanoid = character and character:FindFirstChildOfClass("Humanoid")
    log("Personaje conectado / respawneado.")
end

if LocalPlayer.Character then
    refreshCharacter(LocalPlayer.Character)
else
    LocalPlayer.CharacterAdded:Wait()
    refreshCharacter(LocalPlayer.Character)
end
LocalPlayer.CharacterAdded:Connect(refreshCharacter)

-- Comprueba si el jugador está escribiendo en chat (básico). Ajusta según el juego.
local isTyping = false
pcall(function()
    local TextService = game:GetService("TextService")
    -- no hay evento directo; mantenemos isTyping false por defecto
end)

-- Función que devuelve el objetivo más cercano al centro (según targetPartName)
local function getClosestTarget()
    if not Camera then Camera = workspace.CurrentCamera end
    local center = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
    local best = nil
    local bestDist = FOV

    for _, pl in ipairs(Players:GetPlayers()) do
        if pl ~= LocalPlayer then
            -- (opcional) ignorar teammates si implementas equipos: if ignoreTeam and pl.Team == LocalPlayer.Team then continue end
            local char = pl.Character
            if char and char.Parent and char:FindFirstChild(targetPartName) then
                local part = char:FindFirstChild(targetPartName)
                if part then
                    local screenPos, onScreen = Camera:WorldToViewportPoint(part.Position)
                    if onScreen then
                        local screenVec = Vector2.new(screenPos.X, screenPos.Y)
                        local dist = (screenVec - center).Magnitude
                        if dist < bestDist then
                            bestDist = dist
                            best = {player = pl, part = part, screen = screenVec}
                        end
                    end
                end
            end
        end
    end

    return best
end

-- Función para comprobar si el juego está reescribiendo la cámara (observacional)
local lastCameraCFrame = Camera and Camera.CFrame
local function cameraIsBeingLockedByGame()
    if not Camera then return false end
    local now = Camera.CFrame
    local last = lastCameraCFrame
    lastCameraCFrame = now
    -- si la cam cambia mucho sin nosotros, es probable que el juego controle la cámara.
    if not last then return false end
    local diff = (now.Position - last.Position).Magnitude
    return diff > 0.5 -- heurística pequeña
end

-- Main loop: hard-lock (forzar Camera.CFrame cada RenderStepped)
local aimConn
aimConn = RunService.RenderStepped:Connect(function()
    -- Si deshabilitado, ocultar línea y salir
    if not enabled then
        if drawLine then drawLine.Visible = false end
        return
    end

    -- Si estamos escribiendo y allowWhenTyping=false, no apuntar
    if isTyping and not allowWhenTyping then
        if drawLine then drawLine.Visible = false end
        return
    end

    -- refrescar Camera
    if not Camera then Camera = workspace.CurrentCamera end
    if not Camera then return end

    local target = getClosestTarget()
    if target and target.part and target.player then
        -- Hard-lock: construir CFrame que mira desde la posición actual de la cámara al objetivo
        local camPos = Camera.CFrame.Position
        -- Evitar saltos bruscos: opcionalmente podrías Lerp la rotación, pero aquí forzamos directo
        local desiredCFrame = CFrame.new(camPos, target.part.Position)
        -- Escribir Camera.CFrame (pudo ser sobrescrito por el juego; repetimos en cada frame)
        local ok, err = pcall(function()
            Camera.CFrame = desiredCFrame
        end)
        if not ok then
            -- Si falló, no abortamos; lo notificamos en consola la primera vez
            log("Warning: no se pudo forzar Camera.CFrame: "..tostring(err))
        end

        -- Dibujar línea desde centro a objetivo
        if drawLine and showLine then
            local center = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)
            drawLine.From = center
            drawLine.To = target.screen
            drawLine.Visible = true
        end
    else
        if drawLine then drawLine.Visible = false end
    end
end)

-- GUI: si hay uno anterior, destruirlo
if game.CoreGui:FindFirstChild("AimPegadoGUI") then
    pcall(function() game.CoreGui.AimPegadoGUI:Destroy() end)
end

local sg = Instance.new("ScreenGui", game.CoreGui)
sg.Name = "AimPegadoGUI"

local frame = Instance.new("Frame", sg)
frame.Size = UDim2.new(0, 230, 0, 160)
frame.Position = UDim2.new(0.02, 0, 0.1, 0)
frame.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
frame.BorderSizePixel = 0
frame.Active = true
frame.Draggable = true

local title = Instance.new("TextLabel", frame)
title.Size = UDim2.new(1, 0, 0, 30)
title.Position = UDim2.new(0, 0, 0, 0)
title.BackgroundColor3 = Color3.fromRGB(45, 45, 45)
title.Text = "🎯 Aim Pegado"
title.TextColor3 = Color3.fromRGB(255, 255, 255)
title.Font = Enum.Font.SourceSansBold
title.TextSize = 18

local toggleBtn = Instance.new("TextButton", frame)
toggleBtn.Size = UDim2.new(1, -10, 0, 34)
toggleBtn.Position = UDim2.new(0, 5, 0, 36)
toggleBtn.Text = "Activar Aim Pegado"
toggleBtn.Font = Enum.Font.SourceSansBold
toggleBtn.TextSize = 14
toggleBtn.BackgroundColor3 = Color3.fromRGB(70, 130, 180)
toggleBtn.TextColor3 = Color3.fromRGB(255, 255, 255)

local partLabel = Instance.new("TextLabel", frame)
partLabel.Size = UDim2.new(1, -10, 0, 20)
partLabel.Position = UDim2.new(0, 5, 0, 76)
partLabel.BackgroundTransparency = 1
partLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
partLabel.Text = "Parte: "..targetPartName

local switchBtn = Instance.new("TextButton", frame)
switchBtn.Size = UDim2.new(1, -10, 0, 22)
switchBtn.Position = UDim2.new(0, 5, 0, 98)
switchBtn.Text = "Cambiar Head / HRP"
switchBtn.Font = Enum.Font.SourceSans
switchBtn.TextSize = 14
switchBtn.BackgroundColor3 = Color3.fromRGB(100, 100, 100)
switchBtn.TextColor3 = Color3.fromRGB(255, 255, 255)

local fovLabel = Instance.new("TextLabel", frame)
fovLabel.Size = UDim2.new(1, -10, 0, 18)
fovLabel.Position = UDim2.new(0, 5, 0, 126)
fovLabel.BackgroundTransparency = 1
fovLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
fovLabel.Text = "FOV: "..FOV.." (↑/↓)"

-- Botones y eventos
toggleBtn.MouseButton1Click:Connect(function()
    enabled = not enabled
    toggleBtn.Text = enabled and "Desactivar Aim Pegado" or "Activar Aim Pegado"
    log("Aim Pegado: "..(enabled and "ON" or "OFF"))
end)

switchBtn.MouseButton1Click:Connect(function()
    if targetPartName == "Head" then targetPartName = "HumanoidRootPart"
    else targetPartName = "Head" end
    partLabel.Text = "Parte: "..targetPartName
    log("Parte objetivo ahora: "..targetPartName)
end)

-- Ajuste de FOV con teclas Up/Down
UserInputService.InputBegan:Connect(function(input, gameProcessed)
    if gameProcessed then return end
    if input.KeyCode == Enum.KeyCode.Up then
        FOV = FOV + 100
        fovLabel.Text = "FOV: "..FOV.." (↑/↓)"
        log("FOV -> "..FOV)
    elseif input.KeyCode == Enum.KeyCode.Down then
        FOV = math.max(50, FOV - 100)
        fovLabel.Text = "FOV: "..FOV.." (↑/↓)"
        log("FOV -> "..FOV)
    elseif input.KeyCode == Enum.KeyCode.RightShift then
        -- atajo para toggle rápido
        enabled = not enabled
        toggleBtn.Text =

