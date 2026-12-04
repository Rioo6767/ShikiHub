--[[
    ShikiHub (basis TD Macro v2.6, Delta Mobile) - UI hub + logo melayang
    Fitur sama persis dengan TD Macro v2.6:
    Record/Play (Place, Upgrade, Sell, Target), Save/Load/Delete makro,
    Auto Play, Auto Replay, Auto Speed 1.5x/2x, Auto Vote Difficulty,
    Anti AFK, Auto Summon x10, Auto Vote Skip, Sell All @Wave,
    Match-End Guard, Diagnosis + Copy Log

    Perubahan: hanya tampilan (UI). Logika tidak diubah.
    - Logo melayang: bisa digeser, tap = buka/tutup menu (logo tetap ada)
    - Menu besar (hampir layar penuh): tombol "-" atau tap logo = tutup ke logo
    - Tombol "X" = hentikan skrip sepenuhnya
    - Tab: Macro | Auto | Log, kotak "Cari" memfilter fitur
    - Efek animasi tombol (tekan mengecil, lepas memantul), menu pop-in, geser antar tab
]]

----------------------------------------------------------------
-- CONFIG
----------------------------------------------------------------
local CONFIG = {
    RemoteFolder = "Remotes",
    Remotes = {
        Place   = "PlaceTower",
        Upgrade = "UpgradeTower",
        Sell    = "SellTower",
        Target  = "SetTargetMode",
        Match   = "MatchAction",
        Vote    = "DifficultyVote",
        Skip    = "SkipVote",
    },
    SpeedRemote      = "GameSpeed",
    SummonRemote     = "RollUnit",
    SummonAmount     = 10,
    SummonDelay      = 1.5,
    SkipInterval     = 3,
    RetryDelay       = 0.4,
    VoteDelay        = 7,
    ActivityInterval = 25,
    GapMin           = 0.5,
    GapMax           = 1.1,
    PosJitter        = 0.25,
    MacroDir         = "TDMacros",
    SettingsFile     = "TDMacro_Settings.json",
    LogFile          = "TDMacro_LastLog.txt",
    OldFile          = "TDMacro_Place.json",
    LogoFile         = "ShikiHub_logo.png",   -- otomatis dibuat dari logo tertanam
    LogoAsset        = "",                    -- atau isi "rbxassetid://123456" (prioritas)

    CashNames  = {"cash", "money", "coins", "gold"},
    SpeedNames = {"gamespeed", "speed"},

    -- Override manual (opsional):
    -- GetCash  = function() return game.Players.LocalPlayer.leaderstats.Cash.Value end,
    -- GetWave  = function() return 1 end,
    -- IsSuccess = function(result) return result == true end,
    -- IsMatchEnded = function() return false end,
}

----------------------------------------------------------------
-- SERVICES
----------------------------------------------------------------
local Players           = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService        = game:GetService("RunService")
local UserInputService  = game:GetService("UserInputService")
local HttpService       = game:GetService("HttpService")
local TweenService      = game:GetService("TweenService")
local CoreGui           = game:GetService("CoreGui")
local VirtualUser       = game:GetService("VirtualUser")
local LocalPlayer       = Players.LocalPlayer

local env = (getgenv and getgenv()) or _G
if env.__TDMacroCleanup then pcall(env.__TDMacroCleanup) end

local alive = true
local connections = {}
local function track(c) table.insert(connections, c) return c end

----------------------------------------------------------------
-- STATE
----------------------------------------------------------------
local state = { wave = 0, waveTime = 0, cash = nil, speed = 1, remoteSpeed = nil }
local speedMode = "auto"
local recording, playing = false, false
local matchOver, lastEnd = false, 0
local runToken = 0
local steps = {}
local towerInstances, instToId, claimed, nameById = {}, {}, {}, {}
local activeName, selectedName = nil, nil
local settings = {
    selected = nil, autoPlay = false, autoReplay = false,
    autoSpeed = 0, autoVote = false, difficulty = "Medium",
    antiAfk = false, autoSummon = false,
    autoSkip = false, sellAll = false, sellWave = 101,
    deleted = {},
}
local DIFFS = {"Easy", "Medium", "Hard", "Insane", "Nightmare"}
local R = {}
local SpeedRemote

----------------------------------------------------------------
-- UI (gaya hub: header, sidebar tab + cari, baris toggle ungu)
----------------------------------------------------------------
local C = {
    red   = Color3.fromRGB(190, 55, 70),
    green = Color3.fromRGB(45, 150, 95),
    gray  = Color3.fromRGB(34, 32, 46),
    blue  = Color3.fromRGB(125, 55, 215),
    dark  = Color3.fromRGB(13, 12, 19),
}
local COL = {
    ok   = Color3.fromRGB(110, 230, 150),
    bad  = Color3.fromRGB(255, 120, 120),
    warn = Color3.fromRGB(255, 205, 100),
}

local function mk(class, props, parent)
    local o = Instance.new(class)
    for k, v in pairs(props) do o[k] = v end
    if parent then o.Parent = parent end
    return o
end
local function corner(o, r)
    mk("UICorner", { CornerRadius = UDim.new(0, r or 6) }, o)
end

local gui, info, addLine
local recBtn, playBtn, nameBox, saveBtn, loadBtn, delBtn, copyBtn, listFrame
local U = {}

-- Aset (logo + ikon) tertanam di skrip: ditulis ke file lalu dipakai, jadi semua user melihat yang sama
local ASSETS = {}
do
    local EMBED = {
        macro = {
            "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"
        },
        auto = {
            "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAAEN0lEQVR42u2ay4tcVRDGv7p9EyTxwWCYWQhC3IiLAc",
            "GAZqEkkEBAggEFBUHiRt05/geThSuFgK40i5hIJIvg3sfCjYKvhaPgKoqCYhInQTTx0d335yJ14HDpx52e7tPdp1PQ",
            "nEvDzDl1qr76vqrb0i2bPQOKRXbeFt55YN/CZQHQ8vUIcDYVFIoZijzAXZLelfTLLJ0vxQWUvp7nph2Ns2JRnH/Zna",
            "+AAwtxARHu9wMdoAv8CdybPR0CBWDACnDJI48/35E9JUbR/9Ad/9fXT/1ykkS/mBbuzawLrEs6LKkjKeD9NzOrJFnu",
            "kT/sEe/42vb1RFwcs8oAT+sKWHG+J4p0WK+lPFOR0HmTVJgZ7vyKpCo6Q7iAjfAnufL9yVrKB+6vgBvAA9lRYIT7p3",
            "o4T0SB14A7s6LAiO/vA6662KlqF9D19QtgR8roFylw75/3JC3VCp9qeP/LzNo5FcGWmXUkvS7p4Rrf97qA72oFcX4v",
            "AGiZWQc4LmnNnR/G7b+mvoBJ8r2AVeB6H9z3qgFHUneBxYRwb8BuSeck7eqD+9hMUlvSldQaoJwU7oE3Ja02SP1wOX",
            "9L+sn1gm2HCbzuTFXsPN+H7wel/8VpnNnGiXszq4B9kj6RdJtDbNgeQQ5fdIlc+HdNz0btf5WS3jCzTcBcek9e57vg",
            "WQJ+qEU2tZ0FyqaFtBwz7k9J2tuQ8npFsjvi/h3PuPNm9pzXD1Ljfm0LuB+nhXnChmdgkayPiJqcR/wgnSF8P26rHG",
            "pXgdVRNESxHdz7cGPJ+T4UvFQqDk/9QtILZvZtGLWlTv0LtVRMZf/5uubn2DENvl+fEu7Dfu+knB/2G2qmdj7Q6+fA",
            "ru0WPdui84FeliV94ysJZ4tBIF2RtGpml4MAS9YLmBnAGR9qtr2/H+UAxQhFL/QNx9z5Vsqi1/J0e21KCi8U2RfH2T",
            "LbCPh/rEF7OyjqlWfPaVdvTZVeKektM3vJ6W46Hd+YsunQFqgzFNmPQsUfp9IrR2WBbezXlvREw8FH6O5+lPRMeLOU",
            "pMObYNdYAl816BjDy5Lr3mLP98uS6Bdge4A/ai9EBqX+8eRiZ8IC6qBHvttA5q4nl7kJ5POJIQoyfH8hG+dro/IPBj",
            "BAyIovvbe3LN4RRvjfDfzcpwCG3v53YO/cF70+0X+oz0uSKkr9QymLXqobDvs86s91/d51vn/FzD6ee6U3gAHe74H/",
            "8Pz2ODX+LAqgncD3NfwH5z+LRuuWm/MB//f7bwGr2iVcApbDBaQ+X5Fwj/2Sdrq+D1r+hqSjZnb55qhh9MHGPOD/TC",
            "R08pK5DfDfAr52p//x9WRWSm+IALrHfwXemWRvP8vp/2REexvA3bNS8SddBIODD3rh25T0rJltetFDOVuPBuhY9kWv",
            "B/5vd+dfzb7o9cH/01FvX2pRLEr/x4HlOCtu2SJZNlOdXO1/nGEdz5yw6pMAAAAASUVORK5CYII="
        },
        log = {
            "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"
        },
        search = {
            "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"
        },
        chevron = {
            "iVBORw0KGgoAAAANSUhEUgAAAEAAAABACAYAAACqaXHeAAACYUlEQVR42u2aPW4UQRBGe34IECQLGZkP4MTClshA8g",
            "m4ABJgfBynxmdw4oDICQnJOrF8CCJjIQIkvDv7SKrlUmuHmbWxtP66S1pNa2aT73V1VXV1h1CsWLFixe7PgBqoshXv",
            "xlVu4lt7bgEvUiDq4h/Z8yXwGzgHJllAcDO/A1xxY1NgYjGhll7zwHvglwnvgGsbH9v3Ri4mOPEf3Kx3bjyz55EcBK",
            "Cx5xsTeZ2I14YAVLa2nwKfTeSc5ZZCqGUguPFRInYIQqvkCXE5nLrlsMzi+wOfOlVK3xp4bqmvzxMW7v2eT6FKGWEy",
            "AkJXINwEzCwgzHOGcJErhJgZNt3+oPtHTFgAr1QhbA9A6Oz3A9hWg9CuAAH7T4HgIDSKEC6d22cFIXaNdl1mWAxA2F",
            "D1hL0BCDE9nsm11lx2GAthCjyTarev4AmxlP4m11tcAmHRAyFuo99KxYMEwjvgT09miN7x5X8AWFcXOg8hdCGEKoRA",
            "z3+eRG4SAIC2qqq55fuvIYTH9ikNdNi7kzWfxHupDmMm+G4N2OrBZ4IVN0mxINqRqAVusUO8dCWxjPiNET2C6Pq7vo",
            "xW6RKdZdUlumOfsFEUP8t55vM4MHGnRUPi/ft9lYDnzwuPR54XHqrMvBef14nxHcU3CuLrkeLniuLbLGfeR23gYGTA",
            "O1USnzY4ZwO9valdpKgVNjfpNbluhHiNFnfPNbk8xPuov+Sa3KKnr693bzi5JneYQIjiL6QvTSfFz37i9lfApsS2do",
            "WY8NHE/5Q73R0BIRZDn4DXEpub26ZG2TU/djlkK75YsWLF1t3+AnVmG5n4LqckAAAAAElFTkSuQmCC"
        },
        logo = {
            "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"
        }
    }
    local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    local map = {}
    for i = 1, 64 do map[chars:byte(i)] = i - 1 end
    local function decode(data)
        local out, buf, bits = {}, 0, 0
        for i = 1, #data do
            local v = map[data:byte(i)]
            if v then
                buf = buf * 64 + v
                bits = bits + 6
                if bits >= 8 then
                    bits = bits - 8
                    local p = 2 ^ bits
                    out[#out + 1] = string.char(math.floor(buf / p))
                    buf = buf % p
                end
            end
        end
        return table.concat(out)
    end
    local gca = getcustomasset or getsynasset
    for name, parts in pairs(EMBED) do
        pcall(function()
            if not (writefile and gca) then return end
            local file = "ShikiHub_" .. name .. ".png"
            writefile(file, decode(table.concat(parts)))
            ASSETS[name] = gca(file)
        end)
    end
    if CONFIG.LogoAsset and CONFIG.LogoAsset ~= "" then ASSETS.logo = CONFIG.LogoAsset end
end

do
    local T = {
        bg = Color3.fromRGB(13, 12, 19), row = Color3.fromRGB(22, 21, 31),
        row2 = Color3.fromRGB(34, 32, 46), input = Color3.fromRGB(10, 9, 15),
        accent = Color3.fromRGB(150, 70, 255), accentDark = Color3.fromRGB(58, 30, 100),
        text = Color3.fromRGB(240, 238, 250), dim = Color3.fromRGB(135, 132, 155),
        line = Color3.fromRGB(80, 45, 140), olive = Color3.fromRGB(44, 48, 36),
    }
    local FONT_B, FONT = Enum.Font.GothamSemibold, Enum.Font.GothamMedium
    local LEFT, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right

    local function stroke(o, col, th, tr)
        return mk("UIStroke", { Color = col or T.line, Thickness = th or 1, Transparency = tr or 0 }, o)
    end
    local function label(parent, props)
        props.BackgroundTransparency = 1
        return mk("TextLabel", props, parent)
    end

    gui = mk("ScreenGui", { Name = "ShikiHubUI", ResetOnSpawn = false, DisplayOrder = 999 })
    pcall(function() gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling end)
    do
        local done = false
        if gethui then
            local ok, h = pcall(gethui)
            if ok and h then gui.Parent = h done = true end
        end
        if not done then
            pcall(function() gui.Parent = CoreGui end)
            if not gui.Parent then gui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
        end
    end

    -- Efek animasi tombol (tekan = mengecil, lepas = memantul)
    local function fx() end -- tanpa efek gerak pada tombol (hanya toggle yang beranimasi)
    U.fx = fx

    -- Kotak logo: pakai gambar jika ada, kalau tidak huruf "S"
    local function makeLogoBox(parent, size, pos)
        local box = mk("TextButton", {
            Position = pos, Size = UDim2.new(0, size, 0, size),
            BackgroundColor3 = Color3.fromRGB(125, 55, 215), Text = "",
            AutoButtonColor = false, BorderSizePixel = 0,
        }, parent)
        corner(box, math.floor(size * 0.28))
        if ASSETS.logo then
            local m = math.floor(size * 0.2)
            mk("ImageLabel", {
                Position = UDim2.new(0, m, 0, m), Size = UDim2.new(1, -2 * m, 1, -2 * m),
                BackgroundTransparency = 1, Image = ASSETS.logo, ScaleType = Enum.ScaleType.Fit,
            }, box)
        else
            label(box, {
                Size = UDim2.new(1, 0, 1, 0), Text = "S", TextColor3 = Color3.new(1, 1, 1),
                Font = Enum.Font.GothamBold, TextSize = math.floor(size * 0.6),
            })
        end
        return box
    end

    local main = mk("Frame", {
        Name = "Main", AnchorPoint = Vector2.new(0.5, 0.5),
        Size = UDim2.new(0.8, 0, 0.86, 0), Position = UDim2.new(0.5, 0, 0.5, 0),
        BackgroundColor3 = T.bg, BackgroundTransparency = 0.04, BorderSizePixel = 0,
        ClipsDescendants = true, Visible = false,
    }, gui)
    mk("UIAspectRatioConstraint", { AspectRatio = 1.6, AspectType = Enum.AspectType.FitWithinMaxSize, DominantAxis = Enum.DominantAxis.Width }, main)
    mk("UISizeConstraint", { MaxSize = Vector2.new(620, 390) }, main)
    corner(main, 10)
    stroke(main, T.line, 1, 0.4)
    local mainScale = mk("UIScale", { Scale = 1 }, main)

    -- Header
    local header = mk("Frame", { Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1 }, main)
    makeLogoBox(header, 28, UDim2.new(0, 10, 0, 5))
    local pill = mk("TextLabel", {
        Position = UDim2.new(0, 46, 0, 6), Size = UDim2.new(0, 150, 0, 26),
        BackgroundColor3 = T.row, Text = "ShikiHub",
        TextColor3 = T.text, Font = FONT_B, TextSize = 13, BorderSizePixel = 0,
    }, header)
    corner(pill, 13)
    stroke(pill, T.line, 1, 0.2)
    local minBtn = mk("TextButton", {
        Position = UDim2.new(1, -66, 0, 6), Size = UDim2.new(0, 28, 0, 26), BackgroundTransparency = 1,
        Text = "–", TextColor3 = T.text, Font = FONT_B, TextSize = 20,
    }, header)
    local closeBtn = mk("TextButton", {
        Position = UDim2.new(1, -36, 0, 6), Size = UDim2.new(0, 28, 0, 26), BackgroundTransparency = 1,
        Text = "X", TextColor3 = Color3.fromRGB(255, 120, 120), Font = FONT_B, TextSize = 16,
    }, header)
    fx(minBtn)
    fx(closeBtn)
    local sep = mk("Frame", {
        Position = UDim2.new(0, 0, 0, 38), Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.accent, BackgroundTransparency = 0.6, BorderSizePixel = 0,
    }, main)

    local bodyF = mk("Frame", {
        Position = UDim2.new(0, 0, 0, 40), Size = UDim2.new(1, 0, 1, -40), BackgroundTransparency = 1,
    }, main)

    -- Logo melayang (selalu tampil, bisa digeser, tap = buka/tutup menu)
    local logoBtn = makeLogoBox(gui, 50, UDim2.new(0, 14, 0.4, 0))
    logoBtn.ZIndex = 20
    stroke(logoBtn, Color3.fromRGB(190, 150, 255), 1.5, 0.3)
    fx(logoBtn)

    local menuOpen = false
    local function setMenu(v)
        if v == menuOpen then return end
        menuOpen = v
        if v then
            mainScale.Scale = 0.92
            main.Visible = true
            TweenService:Create(mainScale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
                { Scale = 1 }):Play()
        else
            TweenService:Create(mainScale, TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
                { Scale = 0.92 }):Play()
            task.delay(0.16, function() if not menuOpen then main.Visible = false end end)
        end
    end
    U.setMenu = setMenu

    minBtn.MouseButton1Click:Connect(function() setMenu(false) end)
    closeBtn.MouseButton1Click:Connect(function()
        if env.__TDMacroCleanup then pcall(env.__TDMacroCleanup) end
    end)

    do
        local cur, dStart, dPos, moved
        logoBtn.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                cur, dStart, dPos, moved = input, input.Position, logoBtn.Position, false
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End and cur == input then
                        cur = nil
                        if not moved then setMenu(not menuOpen) end
                    end
                end)
            end
        end)
        track(UserInputService.InputChanged:Connect(function(input)
            if cur and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
                local d = input.Position - dStart
                if d.Magnitude > 8 then moved = true end
                if moved then
                    logoBtn.Position = UDim2.new(dPos.X.Scale, dPos.X.Offset + d.X,
                                                 dPos.Y.Scale, dPos.Y.Offset + d.Y)
                end
            end
        end))
    end

    -- Drag menu dari header
    do
        local dragging, dragStart, startPos
        track(header.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1
            or input.UserInputType == Enum.UserInputType.Touch then
                dragging, dragStart, startPos = true, input.Position, main.Position
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then dragging = false end
                end)
            end
        end))
        track(UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
            or input.UserInputType == Enum.UserInputType.Touch) then
                local d = input.Position - dragStart
                main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X,
                                          startPos.Y.Scale, startPos.Y.Offset + d.Y)
            end
        end))
    end

    -- Sidebar
    local side = mk("Frame", {
        Position = UDim2.new(0, 8, 0, 6), Size = UDim2.new(0, 124, 1, -12), BackgroundTransparency = 1,
    }, bodyF)
    local search = mk("TextBox", {
        Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = T.row, Text = "",
        PlaceholderText = "Cari", PlaceholderColor3 = T.dim, TextColor3 = T.text,
        Font = FONT_B, TextSize = 13, ClearTextOnFocus = false, BorderSizePixel = 0,
        TextXAlignment = LEFT,
    }, side)
    corner(search, 8)
    stroke(search, T.line, 1, 0.5)
    if ASSETS.search then
        mk("UIPadding", { PaddingLeft = UDim.new(0, 30) }, search)
        mk("ImageLabel", {
            Position = UDim2.new(0, 9, 0, 7), Size = UDim2.new(0, 16, 0, 16),
            BackgroundTransparency = 1, Image = ASSETS.search, ImageColor3 = T.dim,
        }, side)
    else
        mk("UIPadding", { PaddingLeft = UDim.new(0, 10) }, search)
    end

    -- Konten
    local content = mk("Frame", {
        Position = UDim2.new(0, 140, 0, 6), Size = UDim2.new(1, -148, 1, -12), BackgroundTransparency = 1,
    }, bodyF)
    local pageTitle = label(content, {
        Position = UDim2.new(0, 2, 0, 0), Size = UDim2.new(0, 70, 0, 28), Text = "Macro",
        TextXAlignment = LEFT, TextColor3 = T.text, Font = Enum.Font.GothamBold, TextSize = 20,
    })
    info = label(content, {
        Position = UDim2.new(0, 74, 0, 5), Size = UDim2.new(1, -76, 0, 18),
        TextXAlignment = RIGHT, TextColor3 = T.dim, Font = Enum.Font.Code, TextSize = 11,
        Text = "Wave - | Cash - | x1", TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local host = mk("Frame", {
        Position = UDim2.new(0, 0, 0, 32), Size = UDim2.new(1, 0, 1, -32), BackgroundTransparency = 1,
    }, content)

    local pages, order, rows = {}, {}, {}
    local function newPage(name, scroll)
        local p
        if scroll then
            p = mk("ScrollingFrame", {
                Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, BorderSizePixel = 0,
                ScrollBarThickness = 3, ScrollBarImageColor3 = T.accent,
                CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
                Visible = false,
            }, host)
            mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 4) }, p)
        else
            p = mk("Frame", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Visible = false }, host)
        end
        pages[name] = p
        order[p] = 0
        return p
    end
    newPage("Macro", true)
    newPage("Auto", true)
    newPage("Log", false)
    U.pages = pages

    local function row(page, h, key)
        order[page] = order[page] + 1
        local r = mk("Frame", {
            LayoutOrder = order[page], Size = UDim2.new(1, -8, 0, h),
            BackgroundColor3 = T.row, BorderSizePixel = 0,
        }, page)
        corner(r, 6)
        rows[#rows + 1] = { f = r, key = string.lower(key or ""), page = page }
        return r
    end
    local function rowTexts(r, title, desc, rightPad)
        label(r, {
            Position = UDim2.new(0, 12, 0, desc and 7 or 0),
            Size = UDim2.new(1, -(rightPad + 12), 0, desc and 18 or 38),
            Text = title, TextXAlignment = LEFT, TextColor3 = T.text, Font = FONT_B, TextSize = 13,
        })
        if desc then
            label(r, {
                Position = UDim2.new(0, 12, 0, 25), Size = UDim2.new(1, -(rightPad + 12), 0, 22),
                Text = desc, TextXAlignment = LEFT, TextYAlignment = Enum.TextYAlignment.Top,
                TextWrapped = true, TextColor3 = T.dim, Font = FONT, TextSize = 11,
            })
        end
    end

    -- Toggle (pill ungu seperti di video)
    function U.toggle(page, title, desc, cb)
        local r = row(page, desc and 52 or 38, title .. " " .. (desc or ""))
        local click = mk("TextButton", { Size = UDim2.new(1, 0, 1, 0), BackgroundTransparency = 1, Text = "" }, r)
        fx(click, r)
        rowTexts(r, title, desc, 64)
        local pillF = mk("Frame", {
            Position = UDim2.new(1, -54, 0.5, -11), Size = UDim2.new(0, 42, 0, 22),
            BackgroundColor3 = T.accentDark, BorderSizePixel = 0,
        }, r)
        corner(pillF, 11)
        stroke(pillF, T.accent, 1, 0.3)
        local knob = mk("Frame", {
            Position = UDim2.new(0, 3, 0.5, -8), Size = UDim2.new(0, 16, 0, 16),
            BackgroundColor3 = Color3.fromRGB(235, 232, 245), BorderSizePixel = 0,
        }, pillF)
        corner(knob, 8)
        local on = false
        local function set(v, silent)
            on = v and true or false
            pcall(function()
                TweenService:Create(knob, TweenInfo.new(0.12), {
                    Position = on and UDim2.new(1, -19, 0.5, -8) or UDim2.new(0, 3, 0.5, -8),
                }):Play()
            end)
            pcall(function()
                TweenService:Create(pillF, TweenInfo.new(0.15), {
                    BackgroundColor3 = on and T.accent or T.accentDark,
                }):Play()
            end)
            if not silent and cb then cb(on) end
        end
        click.MouseButton1Click:Connect(function() set(not on) end)
        set(false, true)
        return set
    end

    -- Tombol lebar (seperti "Steal One Now")
    function U.button(page, text, cb, color)
        local r = row(page, 36, text)
        local b = mk("TextButton", {
            Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = color or T.olive,
            Text = text, TextColor3 = T.text, Font = FONT_B, TextSize = 13, BorderSizePixel = 0,
        }, r)
        corner(b, 6)
        fx(b)
        if cb then b.MouseButton1Click:Connect(cb) end
        return b
    end

    -- Dua tombol sebaris
    function U.pair(page, ta, ca, tb, cb2, key)
        local r = row(page, 42, key)
        local a = mk("TextButton", {
            Position = UDim2.new(0, 6, 0.5, -16), Size = UDim2.new(0.5, -9, 0, 32),
            BackgroundColor3 = ca, Text = ta, TextColor3 = Color3.new(1, 1, 1),
            Font = FONT_B, TextSize = 14, BorderSizePixel = 0,
        }, r)
        corner(a, 6)
        local b = mk("TextButton", {
            Position = UDim2.new(0.5, 3, 0.5, -16), Size = UDim2.new(0.5, -9, 0, 32),
            BackgroundColor3 = cb2, Text = tb, TextColor3 = Color3.new(1, 1, 1),
            Font = FONT_B, TextSize = 14, BorderSizePixel = 0,
        }, r)
        corner(b, 6)
        fx(a)
        fx(b)
        return a, b
    end

    -- Baris dengan kotak angka (seperti "300" di video)
    function U.numRow(page, title, desc, initial)
        local r = row(page, desc and 52 or 38, title .. " " .. (desc or ""))
        rowTexts(r, title, desc, 80)
        local box = mk("TextBox", {
            Position = UDim2.new(1, -68, 0.5, -13), Size = UDim2.new(0, 56, 0, 26),
            BackgroundColor3 = T.input, Text = tostring(initial), TextColor3 = T.text,
            Font = FONT_B, TextSize = 13, ClearTextOnFocus = false, BorderSizePixel = 0,
        }, r)
        corner(box, 6)
        stroke(box, T.accent, 1, 0.2)
        return box
    end

    -- Grup yang bisa dibuka (chevron)
    function U.group(page, title, valueText)
        order[page] = order[page] + 1
        local g = mk("Frame", {
            LayoutOrder = order[page], Size = UDim2.new(1, -8, 0, 38),
            AutomaticSize = Enum.AutomaticSize.Y, BackgroundColor3 = T.row,
            BorderSizePixel = 0, ClipsDescendants = true,
        }, page)
        corner(g, 6)
        rows[#rows + 1] = { f = g, key = string.lower(title), page = page }
        mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, g)
        local head = mk("TextButton", {
            LayoutOrder = 0, Size = UDim2.new(1, 0, 0, 38), BackgroundTransparency = 1, Text = "",
        }, g)
        label(head, {
            Position = UDim2.new(0, 12, 0, 0), Size = UDim2.new(1, -120, 1, 0), Text = title,
            TextXAlignment = LEFT, TextColor3 = T.text, Font = FONT_B, TextSize = 13,
        })
        local val = label(head, {
            Position = UDim2.new(1, -104, 0, 0), Size = UDim2.new(0, 80, 1, 0), Text = valueText or "",
            TextXAlignment = RIGHT, TextColor3 = T.accent, Font = FONT_B, TextSize = 12,
        })
        local chev = label(head, {
            Position = UDim2.new(1, -22, 0, 0), Size = UDim2.new(0, 16, 1, 0), Text = "›",
            TextColor3 = T.text, Font = FONT_B, TextSize = 18,
        })
        local chevImg
        if ASSETS.chevron then
            chev.Text = ""
            chevImg = mk("ImageLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -16, 0.5, 0),
                Size = UDim2.new(0, 14, 0, 14), BackgroundTransparency = 1,
                Image = ASSETS.chevron, ImageColor3 = T.text,
            }, head)
        end
        local body = mk("Frame", {
            LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1, Visible = false,
        }, g)
        mk("UIListLayout", {
            SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 3),
            HorizontalAlignment = Enum.HorizontalAlignment.Center,
        }, body)
        mk("UIPadding", { PaddingBottom = UDim.new(0, 6) }, body)
        head.MouseButton1Click:Connect(function()
            body.Visible = not body.Visible
            if chevImg then chevImg.Rotation = body.Visible and 90 or 0
            else chev.Text = body.Visible and "v" or "›" end
        end)
        return body, function(t) val.Text = tostring(t) end
    end
    function U.groupItem(body, text)
        local b = mk("TextButton", {
            LayoutOrder = #body:GetChildren(), Size = UDim2.new(1, -16, 0, 28),
            BackgroundColor3 = T.row2, Text = text, TextColor3 = T.text,
            Font = FONT_B, TextSize = 12, BorderSizePixel = 0,
        }, body)
        corner(b, 6)
        fx(b)
        return b
    end

    -- Tab sidebar
    local tabBtns = {}
    local current = "Macro"

    local function applyFilter()
        local q = string.lower(search.Text)
        for _, r in ipairs(rows) do
            r.f.Visible = (q == "") or (string.find(r.key, q, 1, true) ~= nil)
        end
    end
    local function switch(name)
        local changed = (current ~= name)
        current = name
        for n, p in pairs(pages) do p.Visible = (n == name) end
        pageTitle.Text = name
        for n, t in pairs(tabBtns) do t(n == name) end
        applyFilter()
    end
    U.switch = switch

    local tabDefs = { { "Macro", "macro" }, { "Auto", "auto" }, { "Log", "log" } }
    for i, def in ipairs(tabDefs) do
        local name, icon = def[1], def[2]
        local b = mk("TextButton", {
            Position = UDim2.new(0, 0, 0, 38 + (i - 1) * 34), Size = UDim2.new(1, 0, 0, 30),
            BackgroundColor3 = T.accentDark, BackgroundTransparency = 1, Text = "", BorderSizePixel = 0,
        }, side)
        corner(b, 6)
        fx(b)
        local bar = mk("Frame", {
            Position = UDim2.new(0, 0, 0.5, -8), Size = UDim2.new(0, 3, 0, 16),
            BackgroundColor3 = T.accent, BorderSizePixel = 0, Visible = false,
        }, b)
        corner(bar, 2)
        local ico = mk("ImageLabel", {
            Position = UDim2.new(0, 11, 0.5, -9), Size = UDim2.new(0, 18, 0, 18),
            BackgroundTransparency = 1, Image = ASSETS[icon] or "", ImageColor3 = T.dim,
        }, b)
        local nm = label(b, {
            Position = UDim2.new(0, 34, 0, 0), Size = UDim2.new(1, -38, 1, 0), Text = name,
            TextXAlignment = LEFT, TextColor3 = T.dim, Font = FONT_B, TextSize = 13,
        })
        tabBtns[name] = function(active)
            b.BackgroundTransparency = active and 0.2 or 1
            bar.Visible = active
            ico.ImageColor3 = active and T.text or T.dim
            nm.TextColor3 = active and T.text or T.dim
        end
        b.MouseButton1Click:Connect(function() switch(name) end)
    end

    search:GetPropertyChangedSignal("Text"):Connect(function()
        applyFilter()
        if search.Text ~= "" then
            local here, first = false, nil
            for _, r in ipairs(rows) do
                if r.f.Visible then
                    if r.page == pages[current] then here = true break end
                    first = first or r.page
                end
            end
            if not here and first then
                for n, p in pairs(pages) do
                    if p == first then switch(n) break end
                end
            end
        end
    end)

    -- Halaman Macro
    local pm = pages.Macro
    recBtn, playBtn = U.pair(pm, "Record", C.red, "Play", C.green, "record play makro")

    local nr = row(pm, 40, "nama makro save load del")
    nameBox = mk("TextBox", {
        Position = UDim2.new(0, 8, 0.5, -14), Size = UDim2.new(1, -196, 0, 28),
        BackgroundColor3 = T.input, TextColor3 = T.text,
        PlaceholderText = "nama makro", PlaceholderColor3 = T.dim,
        Text = "", Font = Enum.Font.Code, TextSize = 12, ClearTextOnFocus = false, BorderSizePixel = 0,
        TextXAlignment = LEFT,
    }, nr)
    corner(nameBox, 6)
    stroke(nameBox, T.line, 1, 0.5)
    local function smallBtn(text, x, color)
        local b = mk("TextButton", {
            Position = UDim2.new(1, x, 0.5, -14), Size = UDim2.new(0, 56, 0, 28),
            BackgroundColor3 = color, Text = text, TextColor3 = Color3.new(1, 1, 1),
            Font = FONT_B, TextSize = 12, BorderSizePixel = 0,
        }, nr)
        corner(b, 6)
        fx(b)
        return b
    end
    saveBtn = smallBtn("Save", -182, C.blue)
    loadBtn = smallBtn("Load", -122, C.green)
    delBtn  = smallBtn("Del", -62, C.red)

    local lrw = row(pm, 96, "makro tersimpan daftar list")
    listFrame = mk("ScrollingFrame", {
        Position = UDim2.new(0, 6, 0, 6), Size = UDim2.new(1, -12, 1, -12),
        BackgroundColor3 = T.input, BorderSizePixel = 0, ScrollBarThickness = 3,
        ScrollBarImageColor3 = T.accent,
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, lrw)
    corner(listFrame, 6)
    mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 2) }, listFrame)

    -- Halaman Log
    local pl = pages.Log
    local lbar = mk("Frame", { Size = UDim2.new(1, 0, 0, 32), BackgroundTransparency = 1 }, pl)
    rows[#rows + 1] = { f = lbar, key = "copy log salin", page = pl }
    copyBtn = mk("TextButton", {
        Size = UDim2.new(1, 0, 1, 0), BackgroundColor3 = T.olive, Text = "Copy Log",
        TextColor3 = T.text, Font = FONT_B, TextSize = 13, BorderSizePixel = 0,
    }, lbar)
    corner(copyBtn, 6)
    fx(copyBtn)

    local console = mk("ScrollingFrame", {
        Position = UDim2.new(0, 0, 0, 38), Size = UDim2.new(1, 0, 1, -38),
        BackgroundColor3 = T.input, BorderSizePixel = 0, ScrollBarThickness = 4,
        ScrollBarImageColor3 = T.accent,
        CanvasSize = UDim2.new(0, 0, 0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y,
    }, pl)
    corner(console, 6)
    mk("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 1) }, console)

    local lineOrder = 0
    addLine = function(text, color)
        lineOrder = lineOrder + 1
        mk("TextLabel", {
            LayoutOrder = lineOrder, Size = UDim2.new(1, -6, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
            BackgroundTransparency = 1, TextWrapped = true, TextXAlignment = LEFT,
            TextYAlignment = Enum.TextYAlignment.Top, Font = Enum.Font.Code, TextSize = 11,
            TextColor3 = color or Color3.fromRGB(210, 215, 230), Text = text,
        }, console)
        local labels = {}
        for _, k in ipairs(console:GetChildren()) do
            if k:IsA("TextLabel") then table.insert(labels, k) end
        end
        if #labels > 100 then labels[1]:Destroy() end
        task.defer(function() pcall(function() console.CanvasPosition = Vector2.new(0, 1e6) end) end)
    end

    switch("Macro")
    setMenu(true) -- menu terbuka saat pertama execute
end

local function fmtCash(c) return c and tostring(math.floor(c)) or "?" end

-- Log juga disimpan ke file (untuk diagnosis setelah teleport)
local logBuf, logDirty = {}, false
local function flushLog()
    if writefile then
        pcall(function() writefile(CONFIG.LogFile, table.concat(logBuf, "\n")) end)
    end
    logDirty = false
end
local function log(msg, color)
    local line = string.format("[W%s %.1fs $%s] %s",
        tostring(state.wave), state.waveTime, fmtCash(state.cash), msg)
    print("[TDMacro] " .. line)
    addLine(line, color)
    table.insert(logBuf, os.date("%H:%M:%S") .. " " .. line)
    if #logBuf > 120 then table.remove(logBuf, 1) end
    logDirty = true
end

-- Baca log sesi sebelumnya SEKARANG (sebelum tertimpa)
local prevLog
if isfile and readfile then
    pcall(function()
        if isfile(CONFIG.LogFile) then prevLog = readfile(CONFIG.LogFile) end
    end)
end

-- Tombol Copy Log
copyBtn.MouseButton1Click:Connect(function()
    local txt = ""
    if prevLog and #prevLog > 0 then
        txt = "== SESI SEBELUMNYA ==\n" .. prevLog .. "\n"
    end
    txt = txt .. "== SESI INI ==\n" .. table.concat(logBuf, "\n")
    local ok = false
    if setclipboard then ok = pcall(setclipboard, txt)
    elseif toclipboard then ok = pcall(toclipboard, txt) end
    log(ok and "Log disalin ke clipboard." or "Executor tidak support clipboard.", ok and COL.ok or COL.bad)
end)

local function refreshButtons()
    recBtn.Text  = recording and "Stop Rec" or "Record"
    playBtn.Text = playing and "Stop" or "Play"
end

----------------------------------------------------------------
-- FILE: SETTINGS & MAKRO
----------------------------------------------------------------
if not (writefile and readfile and isfile and makefolder and isfolder and listfiles and delfile) then
    task.defer(function() log("Executor kurang support file (save/load mungkin gagal).", COL.bad) end)
end

local function sanitize(n)
    n = tostring(n or ""):gsub("[^%w_%-]", "_")
    return n:sub(1, 24)
end
local function ensureDir()
    if isfolder and makefolder and not isfolder(CONFIG.MacroDir) then pcall(makefolder, CONFIG.MacroDir) end
end
local function macroPath(n) return CONFIG.MacroDir .. "/" .. n .. ".json" end

local function saveSettings()
    if writefile then
        pcall(function() writefile(CONFIG.SettingsFile, HttpService:JSONEncode(settings)) end)
    end
end
local function loadSettings()
    if isfile and readfile and isfile(CONFIG.SettingsFile) then
        local ok, d = pcall(function() return HttpService:JSONDecode(readfile(CONFIG.SettingsFile)) end)
        if ok and type(d) == "table" then
            for k, v in pairs(d) do settings[k] = v end
        end
    end
    if type(settings.deleted) ~= "table" then settings.deleted = {} end
end

local function writeMacro(name)
    if not (writefile and makefolder) then return false end
    ensureDir()
    local ok = pcall(function()
        writefile(macroPath(name), HttpService:JSONEncode({ version = 2, steps = steps }))
    end)
    if ok and settings.deleted[name] then
        settings.deleted[name] = nil
        saveSettings()
    end
    return ok
end
local function readMacro(name)
    if settings.deleted[name] then return nil end
    if not (readfile and isfile) then return nil end
    local p = macroPath(name)
    if not isfile(p) then return nil end
    local ok, d = pcall(function() return HttpService:JSONDecode(readfile(p)) end)
    if not ok or type(d) ~= "table" then return nil end
    return d.steps or d
end
local function listMacros()
    local out = {}
    if listfiles and isfolder and isfolder(CONFIG.MacroDir) then
        local ok, files = pcall(listfiles, CONFIG.MacroDir)
        if ok and type(files) == "table" then
            for _, f in ipairs(files) do
                local n = tostring(f):match("([^/\\]+)%.json$")
                if n and not settings.deleted[n] then table.insert(out, n) end
            end
        end
    end
    table.sort(out)
    return out
end

local nameBoxRef = nameBox
local function refreshList()
    for _, c in ipairs(listFrame:GetChildren()) do
        if c:IsA("TextButton") then c:Destroy() end
    end
    for i, n in ipairs(listMacros()) do
        local b = mk("TextButton", {
            LayoutOrder = i, Size = UDim2.new(1, -6, 0, 22),
            BackgroundColor3 = (n == selectedName) and C.blue or C.gray,
            Text = ((n == activeName) and "• " or "") .. n,
            TextColor3 = Color3.new(1, 1, 1), Font = Enum.Font.Code, TextSize = 12,
            TextXAlignment = Enum.TextXAlignment.Left, BorderSizePixel = 0,
        }, listFrame)
        corner(b, 4)
        if U.fx then U.fx(b) end
        b.MouseButton1Click:Connect(function()
            selectedName = n
            nameBoxRef.Text = n
            refreshList()
        end)
    end
end

----------------------------------------------------------------
-- HELPER GUI / TEKS
----------------------------------------------------------------
local function parseNum(s)
    if type(s) == "number" then return s end
    s = tostring(s):gsub(",", "")
    local n = s:match("%-?%d+%.?%d*")
    return n and tonumber(n) or nil
end
local function hasName(name, pats, exact)
    local n = string.lower(name)
    for _, p in ipairs(pats) do
        if exact then
            if n == p then return true end
        elseif string.find(n, p, 1, true) then
            return true
        end
    end
    return false
end
local function readAny(v)
    if typeof(v) == "Instance" then
        local ok, val = pcall(function() return v.Value end)
        if not ok then return nil end
        v = val
    end
    if type(v) == "number" then return v end
    if type(v) == "string" then return parseNum(v) end
    return nil
end

local function isVisible(d)
    local cur = d
    while cur and cur ~= game do
        if cur:IsA("GuiObject") and not cur.Visible then return false end
        if cur:IsA("ScreenGui") and not cur.Enabled then return false end
        cur = cur.Parent
    end
    return true
end

local function stripTags(s) return (tostring(s):gsub("<[^>]+>", "")) end

local function inBlockedUI(d)
    local cur = d
    while cur and cur ~= game do
        local n = string.lower(cur.Name)
        if string.find(n, "difficulty", 1, true) or string.find(n, "vote", 1, true) then
            return true
        end
        cur = cur.Parent
    end
    return false
end

local function waveFromText(text, strict)
    local s = string.lower(stripTags(text))
    local n = s:match("wave%s*(%d+)%s*/%s*%d+")
    if n then return tonumber(n) end
    if not strict then
        n = s:match("^%s*wave%s*:?%s*(%d+)%s*$")
        if n then return tonumber(n) end
    end
    return nil
end

local function argsToStr(t)
    local parts = {}
    local n = t.n or #t
    for i = 1, n do parts[#parts + 1] = tostring(t[i]) end
    return table.concat(parts, ", ")
end

----------------------------------------------------------------
-- DETEKSI CASH / WAVE / SPEED
----------------------------------------------------------------
local function makeFinder(label, pats, exactOnly)
    local fn, lastSearch = nil, 0
    local function search()
        for pass = 1, (exactOnly and 1 or 2) do
            local exact = (pass == 1)
            for _, root in ipairs({LocalPlayer, ReplicatedStorage}) do
                for _, d in ipairs(root:GetDescendants()) do
                    if d:IsA("ValueBase") and hasName(d.Name, pats, exact) and readAny(d) ~= nil then
                        log(label .. " terdeteksi: " .. d:GetFullName(), COL.warn)
                        return function() return readAny(d) end
                    end
                end
            end
            for _, root in ipairs({LocalPlayer, ReplicatedStorage, workspace}) do
                for k, v in pairs(root:GetAttributes()) do
                    if hasName(k, pats, exact) and readAny(v) ~= nil then
                        log(label .. " terdeteksi: attribute " .. k .. " di " .. root.Name, COL.warn)
                        return function() return readAny(root:GetAttribute(k)) end
                    end
                end
            end
            local pg = LocalPlayer:FindFirstChild("PlayerGui")
            if pg then
                for _, d in ipairs(pg:GetDescendants()) do
                    if (d:IsA("TextLabel") or d:IsA("TextButton"))
                    and hasName(d.Name, pats, exact)
                    and not d:IsDescendantOf(gui)
                    and not inBlockedUI(d)
                    and parseNum(d.Text) ~= nil then
                        log(label .. " terdeteksi: UI " .. d:GetFullName(), COL.warn)
                        return function() return parseNum(d.Text) end
                    end
                end
            end
        end
        return nil
    end
    return function()
        if fn then
            local ok, v = pcall(fn)
            if ok and v ~= nil then return v end
            fn = nil
        end
        if tick() - lastSearch > 3 then
            lastSearch = tick()
            local ok, f = pcall(search)
            if ok and f then
                fn = f
                local ok2, v = pcall(fn)
                if ok2 then return v end
            end
        end
        return nil
    end
end

local function makeWaveFinder()
    local fn, lastSearch = nil, 0
    local WN = {"wave", "currentwave"}
    local function search()
        for _, root in ipairs({LocalPlayer, ReplicatedStorage}) do
            for _, d in ipairs(root:GetDescendants()) do
                if d:IsA("ValueBase") and hasName(d.Name, WN, true) and readAny(d) ~= nil then
                    log("Wave terdeteksi: " .. d:GetFullName(), COL.warn)
                    return function() return readAny(d) end
                end
            end
        end
        for _, root in ipairs({LocalPlayer, ReplicatedStorage, workspace}) do
            for k, v in pairs(root:GetAttributes()) do
                if hasName(k, WN, true) and type(v) == "number" then
                    log("Wave terdeteksi: attribute " .. k .. " di " .. root.Name, COL.warn)
                    return function() return readAny(root:GetAttribute(k)) end
                end
            end
        end
        local pg = LocalPlayer:FindFirstChild("PlayerGui")
        if pg then
            for pass = 1, 2 do
                for _, d in ipairs(pg:GetDescendants()) do
                    if (d:IsA("TextLabel") or d:IsA("TextButton"))
                    and not d:IsDescendantOf(gui)
                    and not inBlockedUI(d)
                    and isVisible(d)
                    and waveFromText(d.Text, pass == 1) ~= nil then
                        log("Wave terdeteksi: UI " .. d:GetFullName(), COL.warn)
                        return function()
                            if not d.Parent or not isVisible(d) then return nil end
                            return waveFromText(d.Text, false)
                        end
                    end
                end
            end
        end
        return nil
    end
    return function()
        if fn then
            local ok, v = pcall(fn)
            if ok and v ~= nil then return v end
            fn = nil
        end
        if tick() - lastSearch > 3 then
            lastSearch = tick()
            local ok, f = pcall(search)
            if ok and f then
                fn = f
                local ok2, v = pcall(fn)
                if ok2 then return v end
            end
        end
        return nil
    end
end

local findCash  = makeFinder("Cash",  CONFIG.CashNames)
local findWave  = makeWaveFinder()
local findSpeed = makeFinder("Speed", CONFIG.SpeedNames, true)

local function safeCall(f, fallback)
    local ok, v = pcall(f)
    if ok and v ~= nil then return readAny(v) or v end
    return fallback
end

----------------------------------------------------------------
-- REMOTES
----------------------------------------------------------------
do
    local folder = ReplicatedStorage:FindFirstChild(CONFIG.RemoteFolder)
        or ReplicatedStorage:WaitForChild(CONFIG.RemoteFolder, 10)
    for key, name in pairs(CONFIG.Remotes) do
        R[key] = folder and (folder:FindFirstChild(name) or folder:WaitForChild(name, 5))
        if not R[key] then log("Remote " .. name .. " TIDAK ketemu!", COL.bad) end
    end
    SpeedRemote = ReplicatedStorage:FindFirstChild(CONFIG.SpeedRemote)
        or ReplicatedStorage:WaitForChild(CONFIG.SpeedRemote, 5)
    if not SpeedRemote then log("Remote GameSpeed TIDAK ketemu!", COL.bad) end
end

local FAIL_WORDS = {"not enough", "insufficient", "fail", "cannot", "can't", "invalid", "error", "limit", "max", "too "}
local function isSuccess(res)
    if CONFIG.IsSuccess then
        local ok, v = pcall(CONFIG.IsSuccess, res)
        return ok and v and true or false
    end
    if res == nil or res == false then return false end
    if type(res) == "string" then
        local l = string.lower(res)
        for _, w in ipairs(FAIL_WORDS) do
            if string.find(l, w, 1, true) then return false end
        end
    end
    return true
end

----------------------------------------------------------------
-- TOWER TRACKING
----------------------------------------------------------------
local function pivotPos(inst)
    local ok, cf = pcall(function() return inst:GetPivot() end)
    return ok and cf.Position or nil
end
local function xzDist(a, b) return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude end
local function isOwnTower(inst)
    local prefix = string.lower(LocalPlayer.Name) .. "_"
    return string.lower(inst.Name):sub(1, #prefix) == prefix
end

local function findTowerNear(name, pos)
    local folder = workspace:FindFirstChild("Towers")
    if not folder then return nil end
    local best, bestD
    for pass = 1, 2 do
        for _, inst in ipairs(folder:GetChildren()) do
            if not claimed[inst] and (pass == 2 or isOwnTower(inst))
            and string.find(string.lower(inst.Name), string.lower(name), 1, true) then
                local p = pivotPos(inst)
                if p then
                    local d = xzDist(p, pos)
                    if d < 8 and (not bestD or d < bestD) then best, bestD = inst, d end
                end
            end
        end
        if best then break end
    end
    return best
end

local function bindPlaced(id, name, pos)
    task.spawn(function()
        for _ = 1, 40 do
            if towerInstances[id] or not alive then return end
            local inst = findTowerNear(name, pos)
            if inst then
                claimed[inst] = true
                towerInstances[id] = inst
                instToId[inst] = id
                return
            end
            task.wait(0.1)
        end
    end)
end

local function resolveId(inst)
    if instToId[inst] then return instToId[inst] end
    local p = pivotPos(inst)
    if not p then return nil end
    local bestId, bestD
    for _, s in ipairs(steps) do
        if s.type == "place" and not towerInstances[s.id] then
            local d = xzDist(p, Vector3.new(s.x, s.y, s.z))
            if d < 8 and (not bestD or d < bestD) then bestId, bestD = s.id, d end
        end
    end
    if bestId then
        towerInstances[bestId] = inst
        instToId[inst] = bestId
        claimed[inst] = true
    end
    return bestId
end

----------------------------------------------------------------
-- HOOK + RECORD
----------------------------------------------------------------
local Shared = env.__TDMacroShared2
if not Shared then
    Shared = { recording = false, handlers = {} }
    env.__TDMacroShared2 = Shared
    if hookmetamethod and getnamecallmethod and newcclosure and checkcaller then
        local old
        old = hookmetamethod(game, "__namecall", newcclosure(function(self, ...)
            local method = getnamecallmethod()
            if method == "InvokeServer" or method == "FireServer" then
                local h = Shared.handlers and Shared.handlers[self]
                if h and h.method == method and (Shared.recording or h.all) then
                    local mine = checkcaller()
                    if h.all or not mine then
                        local args = { ... }
                        local st = Shared.state
                        local wave, t = st.wave, st.waveTime
                        if method == "InvokeServer" then
                            local res = table.pack(old(self, ...))
                            task.spawn(h.cb, args, res, wave, t, mine)
                            return table.unpack(res, 1, res.n)
                        else
                            old(self, ...)
                            task.spawn(h.cb, args, nil, wave, t, mine)
                            return
                        end
                    end
                end
            end
            return old(self, ...)
        end))
    else
        task.defer(function() log("Executor tidak support hookmetamethod, Record tidak bisa.", COL.bad) end)
    end
end

local function recPlace(args, res, wave, t)
    if not recording then return end
    local name, pos, rot = args[1], args[2], args[3]
    if type(name) ~= "string" or typeof(pos) ~= "Vector3" then return end
    local first = res[1]
    if not isSuccess(first) then
        log(string.format("GAGAL place %s (tidak direkam) | result: %s", name, tostring(first)), COL.bad)
        return
    end
    local count = 0
    for _, s in ipairs(steps) do if s.type == "place" then count = count + 1 end end
    local id = count + 1
    nameById[id] = name
    table.insert(steps, {
        type = "place", id = id, name = name,
        x = pos.X, y = pos.Y, z = pos.Z, rot = rot or 0, wave = wave, t = t,
    })
    log(string.format("RECORD place #%d %s @ (%.1f, %.1f, %.1f) | wave %s t=%.1fs",
        id, name, pos.X, pos.Y, pos.Z, tostring(wave), t), COL.ok)
    bindPlaced(id, name, pos)
end

local function recUS(kind)
    return function(args, res, wave, t)
        if not recording then return end
        local inst = args[1]
        if typeof(inst) ~= "Instance" then return end
        if not isSuccess(res[1]) then
            log(string.format("GAGAL %s %s (tidak direkam) | result: %s", kind, inst.Name, tostring(res[1])), COL.bad)
            return
        end
        local id = resolveId(inst)
        if not id then
            log(string.format("%s berhasil tapi tower tidak dikenali (tidak direkam): %s", kind, inst.Name), COL.bad)
            return
        end
        table.insert(steps, { type = kind, id = id, wave = wave, t = t })
        log(string.format("RECORD %s #%d %s | wave %s t=%.1fs", kind, id, nameById[id] or inst.Name, tostring(wave), t), COL.ok)
    end
end

local function recTarget(args, _, wave, t)
    if not recording then return end
    local inst, mode = args[1], args[2]
    if typeof(inst) ~= "Instance" or type(mode) ~= "string" then return end
    local id = resolveId(inst)
    if not id then
        log("Target diubah tapi tower tidak dikenali (tidak direkam): " .. inst.Name, COL.bad)
        return
    end
    table.insert(steps, { type = "target", id = id, mode = mode, wave = wave, t = t })
    log(string.format("RECORD target #%d %s -> %s | wave %s t=%.1fs", id, nameById[id] or inst.Name, mode, tostring(wave), t), COL.ok)
end

local function onSpeedSeen(args, _, _, _, mine)
    local v = tonumber(args[1])
    if v then
        state.remoteSpeed = v
        if not mine then log("Speed game -> x" .. tostring(v)) end
    end
end

Shared.state = state
Shared.recording = false
Shared.handlers = {}
local function addHandler(remote, method, cb, all)
    if remote then Shared.handlers[remote] = { method = method, cb = cb, all = all } end
end
addHandler(R.Place,   "InvokeServer", recPlace)
addHandler(R.Upgrade, "InvokeServer", recUS("upgrade"))
addHandler(R.Sell,    "InvokeServer", recUS("sell"))
addHandler(R.Target,  "FireServer",   recTarget)
addHandler(SpeedRemote, "FireServer", onSpeedSeen, true)

local function startRecord()
    steps = {}
    towerInstances, instToId, claimed, nameById = {}, {}, {}, {}
    state.waveTime = 0
    recording = true
    Shared.recording = true
    refreshButtons()
    log("RECORD dimulai (place/upgrade/sell/target).", COL.ok)
end

local function stopRecord()
    recording = false
    Shared.recording = false
    refreshButtons()
    local name = sanitize(nameBox.Text)
    if name == "" then name = "Macro_" .. os.date("%H%M%S") end
    if #steps > 0 and writeMacro(name) then
        activeName, selectedName = name, name
        settings.selected = name
        saveSettings()
        nameBox.Text = name
        log("RECORD selesai. " .. #steps .. " step disimpan sebagai '" .. name .. "'.", COL.ok)
    else
        log("RECORD selesai. " .. #steps .. " step (belum tersimpan, tekan Save).", COL.warn)
    end
    refreshList()
end

----------------------------------------------------------------
-- PLAY
----------------------------------------------------------------
local function active(tok) return playing and tok == runToken and not matchOver end

local function waitFor(tok, cond)
    while active(tok) and not cond() do task.wait(0.05) end
    return active(tok)
end

-- Jeda acak minimum antar aksi
local lastInvoke = 0
local function humanGap()
    local gap = CONFIG.GapMin + math.random() * (CONFIG.GapMax - CONFIG.GapMin)
    local w = lastInvoke + gap - tick()
    if w > 0 then task.wait(w) end
    lastInvoke = tick()
end

local function describe(s)
    local nm = nameById[s.id] or "?"
    if s.type == "place" then return string.format("place #%d %s", s.id, s.name) end
    if s.type == "target" then return string.format("target #%d %s -> %s", s.id, nm, tostring(s.mode)) end
    return string.format("%s #%d %s", s.type, s.id, nm)
end

local function getTowerInst(id, tok)
    for _ = 1, 150 do
        local inst = towerInstances[id]
        if inst and inst.Parent then return inst end
        if not active(tok) then return nil end
        task.wait(0.1)
    end
    return nil
end

local function retryInvoke(tok, label, fn)
    local tries = 0
    while active(tok) do
        local ok, res = pcall(fn)
        if ok and isSuccess(res) then return true, res end
        tries = tries + 1
        if tries == 1 or tries % 10 == 0 then
            log(string.format("%s gagal (percobaan %d), menunggu cash... result: %s",
                label, tries, ok and tostring(res) or "error"), COL.warn)
        end
        local delay = CONFIG.RetryDelay + math.random(20, 60) / 100
        if tries > 5 then delay = math.min(1.2, delay + (tries - 5) * 0.1) end
        task.wait(delay)
    end
    return false
end

local function stopPlay(silent)
    local was = playing
    playing = false
    runToken = runToken + 1
    refreshButtons()
    if was and not silent then log("PLAY dihentikan.", COL.warn) end
end

local function startPlay()
    if #steps == 0 then log("Belum ada makro (Record atau Load dulu).", COL.bad) return end
    if not R.Place then
        log("Bukan di dalam match (remote PlaceTower tidak ada), makro tidak dijalankan.", COL.warn)
        return
    end
    if matchOver then
        log("Match sedang berakhir, makro tidak dijalankan.", COL.warn)
        return
    end
    runToken = runToken + 1
    local tok = runToken
    playing = true
    towerInstances, instToId, claimed, nameById = {}, {}, {}, {}
    for _, s in ipairs(steps) do
        if s.type == "place" then nameById[s.id] = s.name end
    end
    state.waveTime = 0
    lastInvoke = 0
    refreshButtons()
    log("PLAY mulai, " .. #steps .. " step.", COL.ok)

    task.spawn(function()
        for i, s in ipairs(steps) do
            if not active(tok) then break end
            local reached = waitFor(tok, function()
                return state.wave > s.wave or (state.wave == s.wave and state.waveTime >= s.t)
            end)
            if not reached then break end

            humanGap()
            if not active(tok) then break end

            log(string.format("Step %d/%d: %s (rekaman wave %s t=%.1fs)",
                i, #steps, describe(s), tostring(s.wave), s.t))

            if s.type == "place" then
                if not R.Place then log("Remote Place tidak ada.", COL.bad) break end
                local pos = Vector3.new(s.x, s.y, s.z)
                local tries = 0
                local ok = retryInvoke(tok, "Place " .. s.name, function()
                    tries = tries + 1
                    local p = pos
                    -- jitter hanya 2 percobaan pertama; setelah itu pakai posisi asli
                    if CONFIG.PosJitter > 0 and tries <= 2 then
                        local j = CONFIG.PosJitter
                        p = Vector3.new(pos.X + (math.random() * 2 - 1) * j, pos.Y,
                                        pos.Z + (math.random() * 2 - 1) * j)
                    end
                    return R.Place:InvokeServer(s.name, p, s.rot)
                end)
                if ok then
                    log("OK " .. describe(s), COL.ok)
                    bindPlaced(s.id, s.name, pos)
                end
            elseif s.type == "upgrade" or s.type == "sell" then
                local remote = (s.type == "upgrade") and R.Upgrade or R.Sell
                if not remote then log("Remote " .. s.type .. " tidak ada.", COL.bad) break end
                local inst = getTowerInst(s.id, tok)
                if not inst then
                    if active(tok) then log("Tower #" .. s.id .. " tidak ditemukan, step dilewati.", COL.bad) end
                else
                    local ok = retryInvoke(tok, describe(s), function()
                        return remote:InvokeServer(inst)
                    end)
                    if ok then log("OK " .. describe(s), COL.ok) end
                end
            elseif s.type == "target" then
                if not R.Target then log("Remote Target tidak ada.", COL.bad) break end
                local inst = getTowerInst(s.id, tok)
                if not inst then
                    if active(tok) then log("Tower #" .. s.id .. " tidak ditemukan, step dilewati.", COL.bad) end
                else
                    pcall(function() R.Target:FireServer(inst, s.mode) end)
                    log("OK " .. describe(s), COL.ok)
                end
            end
        end

        if tok == runToken and playing then
            playing = false
            refreshButtons()
            log("PLAY selesai.", COL.ok)
        end
    end)
end

----------------------------------------------------------------
-- AUTO FEATURES
----------------------------------------------------------------
local function applySpeed()
    local v = settings.autoSpeed
    if v and v > 0 and SpeedRemote and not matchOver then
        pcall(function() SpeedRemote:FireServer(v) end)
        state.remoteSpeed = v
        log("Auto speed -> x" .. tostring(v), COL.ok)
    end
end

local function scheduleVote()
    if not settings.autoVote then return end
    log("Auto vote " .. settings.difficulty .. " dalam " .. CONFIG.VoteDelay .. " detik...", COL.warn)
    task.delay(CONFIG.VoteDelay, function()
        if alive and settings.autoVote and R.Vote and not matchOver then
            pcall(function() R.Vote:FireServer(settings.difficulty) end)
            log("Auto vote difficulty: " .. settings.difficulty, COL.ok)
        end
    end)
end

----------------------------------------------------------------
-- ANTI AFK (ringan: hanya VirtualUser, tanpa gerak/lompat/tombol)
----------------------------------------------------------------
local afkConn
local function setAntiAfk(on)
    if afkConn then
        pcall(function() afkConn:Disconnect() end)
        afkConn = nil
    end
    if on then
        afkConn = LocalPlayer.Idled:Connect(function()
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
            log("Anti AFK: aktivitas dikirim (cegah kick idle).", COL.ok)
        end)
    end
end

task.spawn(function()
    task.wait(10)
    while alive do
        if settings.antiAfk and not recording and not matchOver then
            pcall(function()
                VirtualUser:CaptureController()
                VirtualUser:ClickButton2(Vector2.new())
            end)
        end
        task.wait(CONFIG.ActivityInterval)
    end
end)

----------------------------------------------------------------
-- MATCH-END GUARD + AUTO REPLAY
----------------------------------------------------------------
local endedUntil = 0

local function markMatchOver(why)
    if matchOver then return end
    matchOver = true
    lastEnd = tick()
    if playing then
        stopPlay(true)
        log("Match selesai (" .. tostring(why) .. "), makro dihentikan.", COL.warn)
    else
        log("Fase akhir match (" .. tostring(why) .. ").", COL.warn)
    end
end

local END_PATS = {"matchend", "gameend", "endgame", "gameover", "matchresult", "matchover", "matchfinish", "victory", "defeat", "result"}
do
    local roots = { ReplicatedStorage }
    local rf = ReplicatedStorage:FindFirstChild(CONFIG.RemoteFolder)
    if rf then table.insert(roots, rf) end
    for _, root in ipairs(roots) do
        for _, r in ipairs(root:GetChildren()) do
            if r:IsA("RemoteEvent") and hasName(r.Name, END_PATS, false) then
                track(r.OnClientEvent:Connect(function()
                    endedUntil = tick() + 20
                    log("Event match selesai dari remote: " .. r.Name, COL.warn)
                    markMatchOver("remote " .. r.Name)
                end))
                log("Memantau remote match-end: " .. r.Name)
            end
        end
    end
end

local FRAME_PATS = {"victory", "defeat", "gameover", "matchresult", "endscreen", "matchend", "gameend", "resultsscreen"}
local BTN_NAMES  = { again = true, playagain = true, replay = true }

local function ancestorHas(d, pats)
    local cur = d.Parent
    for _ = 1, 4 do
        if not cur or cur == game then return false end
        if hasName(cur.Name, pats, false) then return true end
        cur = cur.Parent
    end
    return false
end

local function scanEndUI()
    local r = { ended = false }
    if CONFIG.IsMatchEnded then
        local ok, v = pcall(CONFIG.IsMatchEnded)
        if ok and v then r.ended, r.why = true, "config" end
    end
    if tick() < endedUntil then r.ended, r.why = true, r.why or "remote event" end

    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if not pg then return r end
    local ownInPg = gui:IsDescendantOf(pg)

    for _, d in ipairs(pg:GetDescendants()) do
        if not (ownInPg and d:IsDescendantOf(gui)) then
            if d:IsA("GuiButton") then
                local txt = d:IsA("TextButton") and string.lower(stripTags(d.Text)) or ""
                local n = string.lower(d.Name)
                if (BTN_NAMES[n] or txt == "again" or txt == "replay"
                    or string.find(txt, "play again", 1, true)) and isVisible(d) then
                    r.ended, r.button = true, d
                    r.why = r.why or ("tombol " .. d.Name)
                end
            elseif d:IsA("TextLabel") then
                local txt = string.lower(stripTags(d.Text))
                if string.find(txt, "again", 1, true) and isVisible(d) then
                    r.ended = true
                    r.why = r.why or ("teks " .. d.Name)
                    local v, t = txt:match("(%d+)%s*/%s*(%d+)")
                    if v then r.voted, r.total = tonumber(v), tonumber(t) end
                elseif not r.voted then
                    local v, t = txt:match("^%s*(%d+)%s*/%s*(%d+)%s*$")
                    if v and ancestorHas(d, {"again", "replay"}) and isVisible(d) then
                        r.voted, r.total = tonumber(v), tonumber(t)
                    end
                end
            elseif (d:IsA("GuiObject") or d:IsA("ScreenGui"))
                and hasName(d.Name, FRAME_PATS, false) and isVisible(d) then
                r.ended = true
                r.why = r.why or ("UI " .. d.Name)
            end
        end
    end
    return r
end

local replaying = false
local lastReplay = 0

-- Kirim "Again" SEKALI (vote bisa bersifat toggle, jadi tidak boleh di-spam).
-- Kirim ulang (maks 1x) hanya jika counter vote terbaca dan masih 0 setelah 6 detik.
local function doReplay(why)
    replaying = true
    if not R.Match then
        log("Remote MatchAction tidak ada.", COL.bad)
        replaying = false
        return
    end
    log("Match selesai (" .. tostring(why) .. "), mengirim Again (1x)...", COL.warn)

    local sent, sentAt, missing, t0 = 0, 0, 0, tick()
    while alive and settings.autoReplay do
        local r = scanEndUI()
        if not r.ended then
            missing = missing + 1
            if missing >= 2 then
                log("Layar akhir hilang, replay dianggap berhasil.", COL.ok)
                break
            end
        else
            missing = 0
            if r.voted and r.total and r.total > 0 and r.voted >= r.total then
                log(string.format("Vote Again tercatat (%d/%d).", r.voted, r.total), COL.ok)
                break
            end
            if sent == 0 then
                pcall(function() R.Match:FireServer("Again") end)
                sent, sentAt = 1, tick()
                log("Auto replay: Again", COL.ok)
            elseif sent == 1 and r.total and r.voted == 0 and tick() - sentAt >= 6 then
                pcall(function() R.Match:FireServer("Again") end)
                sent, sentAt = 2, tick()
                log(string.format("Vote masih %d/%d setelah 6 detik, kirim Again sekali lagi.",
                    r.voted, r.total), COL.warn)
            end
            if tick() - t0 > 40 then break end
        end
        task.wait(1)
    end

    lastReplay = tick()
    endedUntil = 0
    replaying = false
end

local endStreak = 0
task.spawn(function()
    while alive do
        task.wait(1)
        local r = scanEndUI()
        if r.ended then
            endStreak = endStreak + 1
            if endStreak >= 2 or r.why == "remote event" then
                markMatchOver(r.why)
            end
            if settings.autoReplay and not replaying and tick() - lastReplay > 20 then
                task.spawn(doReplay, r.why)
            end
        else
            endStreak = 0
            if matchOver and tick() - lastEnd > 3 then
                matchOver = false
            end
        end
    end
end)

task.spawn(function()
    while alive do
        task.wait(20)
        if settings.autoSpeed > 0 and not matchOver then
            pcall(function() SpeedRemote:FireServer(settings.autoSpeed) end)
            state.remoteSpeed = settings.autoSpeed
        end
    end
end)

local function onNewMatch()
    task.wait(3)
    if not alive then return end
    if matchOver or (tick() - lastEnd) < 5 or state.wave > 1 or scanEndUI().ended then
        log("Wave kembali ke awal saat fase akhir match, diabaikan (bukan match baru).", COL.warn)
        return
    end
    log("Match baru terdeteksi.", COL.warn)
    endedUntil = 0
    if not recording then
        towerInstances, instToId, claimed = {}, {}, {}
    end
    if settings.autoSpeed > 0 then task.delay(2, applySpeed) end
    scheduleVote()
    if settings.autoPlay and #steps > 0 and not recording then
        stopPlay(true)
        task.delay(0.5, function() if alive and not recording then startPlay() end end)
    end
end

----------------------------------------------------------------
-- DIAGNOSIS: remote AFK, event server, Idled, teleport, perpindahan karakter
----------------------------------------------------------------
local function onAfkRemote(args, _, _, _, mine)
    log("REMOTE AFK dipanggil (" .. (mine and "oleh skrip" or "oleh game") .. "): "
        .. argsToStr(args), COL.warn)
end

local function monitorAfkRemotes()
    local n = 0
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if n >= 6 then break end
        local isEvent, isFunc = d:IsA("RemoteEvent"), d:IsA("RemoteFunction")
        if (isEvent or isFunc) and string.find(string.lower(d.Name), "afk", 1, true) then
            n = n + 1
            log("Remote AFK ditemukan: " .. d:GetFullName(), COL.warn)
            if isEvent then
                addHandler(d, "FireServer", onAfkRemote, true)
            else
                addHandler(d, "InvokeServer", onAfkRemote, true)
            end
        end
    end
    if n == 0 then log("Tidak ada remote bernama 'afk' di ReplicatedStorage.") end
end

local lastEvLog = {}
local function evSummary(...)
    local t = table.pack(...)
    local out = {}
    for i = 1, math.min(t.n, 3) do
        local s = tostring(t[i])
        if #s > 30 then s = s:sub(1, 30) .. ".." end
        out[#out + 1] = s
    end
    return table.concat(out, ", ")
end

local function watchServerEvents()
    local n = 0
    for _, d in ipairs(ReplicatedStorage:GetDescendants()) do
        if d:IsA("RemoteEvent") and n < 150 then
            n = n + 1
            local name = d.Name
            local lname = string.lower(name)
            local key = string.find(lname, "afk", 1, true) or string.find(lname, "tele", 1, true)
                or string.find(lname, "lobby", 1, true) or string.find(lname, "kick", 1, true)
                or string.find(lname, "zone", 1, true)
            track(d.OnClientEvent:Connect(function(...)
                if not (matchOver or key) then return end
                local now = tick()
                if lastEvLog[name] and now - lastEvLog[name] < 3 then return end
                lastEvLog[name] = now
                log("Server event: " .. name .. " (" .. evSummary(...) .. ")", key and COL.bad or COL.warn)
            end))
        end
    end
    log("Memantau " .. n .. " RemoteEvent dari server (diagnosis).")
end

track(LocalPlayer.OnTeleport:Connect(function(st, placeId)
    log("Roblox OnTeleport: " .. tostring(st) .. " place=" .. tostring(placeId), COL.bad)
    flushLog()
end))

track(LocalPlayer.Idled:Connect(function(t)
    log("Roblox Idled event: idle " .. tostring(t) .. "s", COL.bad)
end))

local afkParts = {}
local function findAfkParts()
    local n = 0
    for _, d in ipairs(workspace:GetDescendants()) do
        if n >= 4 then break end
        if (d:IsA("BasePart") or d:IsA("Model"))
        and string.find(string.lower(d.Name), "afk", 1, true) then
            local p = pivotPos(d)
            if p then
                n = n + 1
                afkParts[#afkParts + 1] = { name = d:GetFullName(), pos = p }
                log(string.format("Objek AFK: %s @ (%.0f, %.0f, %.0f)", d:GetFullName(), p.X, p.Y, p.Z))
            end
        end
    end
    if n == 0 then log("Tidak ada objek bernama 'AFK' di workspace.") end
end

local function watchPlayerAfk()
    for _, d in ipairs(LocalPlayer:GetDescendants()) do
        if d:IsA("ValueBase") and string.find(string.lower(d.Name), "afk", 1, true) then
            log("Value AFK ditemukan: " .. d:GetFullName() .. " = " .. tostring(d.Value), COL.warn)
            track(d.Changed:Connect(function(v)
                log("Value " .. d.Name .. " -> " .. tostring(v), COL.bad)
            end))
        end
    end
    track(LocalPlayer.AttributeChanged:Connect(function(name)
        local l = string.lower(name)
        if string.find(l, "afk", 1, true) or string.find(l, "zone", 1, true) then
            log("Attribute pemain: " .. name .. " = " .. tostring(LocalPlayer:GetAttribute(name)), COL.bad)
        end
    end))
end

local function watchExtra()
    local n = 0
    for _, d in ipairs(game:GetDescendants()) do
        if n >= 100 then break end
        if d:IsA("RemoteEvent") and not d:IsDescendantOf(ReplicatedStorage) then
            n = n + 1
            track(d.OnClientEvent:Connect(function(...)
                if matchOver then
                    log("Event non-RS: " .. d:GetFullName() .. " (" .. evSummary(...) .. ")", COL.bad)
                end
            end))
        end
    end
    track(LocalPlayer.AttributeChanged:Connect(function(a)
        if matchOver then
            log("Attr pemain: " .. a .. " = " .. tostring(LocalPlayer:GetAttribute(a)), COL.bad)
        end
    end))
    track(workspace.AttributeChanged:Connect(function(a)
        if matchOver then
            log("Attr workspace: " .. a .. " = " .. tostring(workspace:GetAttribute(a)), COL.warn)
        end
    end))
    local pg = LocalPlayer:FindFirstChild("PlayerGui")
    if pg then
        track(pg.ChildAdded:Connect(function(c)
            if matchOver then log("GUI baru: " .. c.Name, COL.warn) end
        end))
    end
    log("Diagnosis tambahan aktif (" .. n .. " event non-RS).")
end

-- Deteksi karakter berpindah jauh (teleport)
task.spawn(function()
    local last
    while alive do
        task.wait(0.5)
        local char = LocalPlayer.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        if hrp then
            local p = hrp.Position
            if last and (p - last).Magnitude > 80 then
                local near = ""
                for _, a in ipairs(afkParts) do
                    if (p - a.pos).Magnitude < 60 then near = " (dekat " .. a.name .. ")" end
                end
                log(string.format("Karakter pindah %.0f studs -> (%.0f, %.0f, %.0f)%s",
                    (p - last).Magnitude, p.X, p.Y, p.Z, near), COL.bad)
                flushLog()
            end
            last = p
        else
            last = nil
        end
    end
end)

----------------------------------------------------------------
-- POLLING + WAKTU (tidak terpengaruh speed)
----------------------------------------------------------------
track(RunService.Heartbeat:Connect(function(dt)
    state.waveTime = state.waveTime + dt * state.speed
end))

task.spawn(function()
    while alive do
        local c = CONFIG.GetCash and safeCall(CONFIG.GetCash) or findCash()
        if type(c) == "number" then state.cash = c end

        local sp
        if type(speedMode) == "number" then
            sp = speedMode
        elseif state.remoteSpeed then
            sp = state.remoteSpeed
        else
            sp = CONFIG.GetSpeed and safeCall(CONFIG.GetSpeed) or findSpeed()
        end
        if type(sp) ~= "number" or sp < 0.25 or sp > 10 then sp = 1 end
        state.speed = sp

        local w = CONFIG.GetWave and safeCall(CONFIG.GetWave) or findWave()
        if type(w) == "number" and w ~= state.wave then
            local oldW = state.wave
            state.wave = w
            state.waveTime = 0
            log("Wave berganti -> " .. tostring(w))
            if w < oldW and w <= 1 then task.spawn(onNewMatch) end
        end

        info.Text = string.format("W%s | $%s | x%s%s | %s%s",
            tostring(state.wave), fmtCash(state.cash), tostring(state.speed),
            type(speedMode) == "number" and "(m)" or "", activeName or "-",
            matchOver and " | END" or "")
        task.wait(0.1)
    end
end)

----------------------------------------------------------------
-- TOMBOL MACRO
----------------------------------------------------------------
recBtn.MouseButton1Click:Connect(function()
    if playing then log("Stop Play dulu.", COL.warn) return end
    if recording then stopRecord() else startRecord() end
end)

playBtn.MouseButton1Click:Connect(function()
    if recording then log("Stop Record dulu.", COL.warn) return end
    if playing then stopPlay() else startPlay() end
end)

saveBtn.MouseButton1Click:Connect(function()
    if recording then log("Stop Record dulu.", COL.warn) return end
    if #steps == 0 then log("Tidak ada makro untuk disimpan.", COL.bad) return end
    local name = sanitize(nameBox.Text)
    if name == "" then name = selectedName or ("Macro_" .. os.date("%H%M%S")) end
    if writeMacro(name) then
        activeName, selectedName = name, name
        settings.selected = name
        saveSettings()
        nameBox.Text = name
        log("Makro disimpan: " .. name .. " (" .. #steps .. " step)", COL.ok)
        refreshList()
    else
        log("Gagal menyimpan makro.", COL.bad)
    end
end)

loadBtn.MouseButton1Click:Connect(function()
    if recording or playing then log("Stop Record/Play dulu.", COL.warn) return end
    if not selectedName then log("Pilih makro dari daftar dulu.", COL.bad) return end
    local d = readMacro(selectedName)
    if not d then log("Gagal memuat makro: " .. selectedName, COL.bad) return end
    steps = d
    activeName = selectedName
    settings.selected = selectedName
    saveSettings()
    log("Makro dimuat: " .. selectedName .. " (" .. #steps .. " step)", COL.ok)
    refreshList()
end)

local delArm = 0
delBtn.MouseButton1Click:Connect(function()
    if recording or playing then log("Stop Record/Play dulu.", COL.warn) return end
    if not selectedName then log("Pilih makro dari daftar dulu.", COL.bad) return end
    if tick() - delArm > 3 then
        delArm = tick()
        delBtn.Text = "Yakin?"
        log("Tekan Del sekali lagi untuk menghapus '" .. selectedName .. "'.", COL.warn)
        task.delay(3, function() delBtn.Text = "Del" end)
        return
    end
    delArm = 0
    delBtn.Text = "Del"
    local n = selectedName
    local p = macroPath(n)

    settings.deleted[n] = true
    if settings.selected == n then settings.selected = nil end
    saveSettings()

    if delfile then pcall(function() delfile(p) end) end
    if isfile and isfile(p) and delfile then pcall(function() delfile(p) end) end

    if activeName == n then activeName = nil steps = {} end
    selectedName = nil
    nameBox.Text = ""
    log("Makro dihapus permanen: " .. n, COL.warn)
    refreshList()
end)

----------------------------------------------------------------
-- HALAMAN AUTO (toggle ala hub)
----------------------------------------------------------------
local pageAuto = U.pages.Auto
local function makeToggle(title, desc, onChange)
    return U.toggle(pageAuto, title, desc, onChange)
end

local setSpeed15, setSpeed2

local setAutoPlay = makeToggle("Auto Play Makro", "Jalankan makro otomatis saat match baru", function(v)
    settings.autoPlay = v saveSettings()
    log("Auto Play makro: " .. (v and "ON" or "OFF"), COL.warn)
end)
local setAutoReplay = makeToggle("Auto Replay", "Kirim Again 1x saat match selesai", function(v)
    settings.autoReplay = v saveSettings()
    log("Auto Replay: " .. (v and "ON" or "OFF"), COL.warn)
end)
setSpeed15 = makeToggle("Auto Speed x1.5", nil, function(v)
    if v then
        settings.autoSpeed = 1.5
        setSpeed2(false, true)
        applySpeed()
    elseif settings.autoSpeed == 1.5 then
        settings.autoSpeed = 0
    end
    saveSettings()
end)
setSpeed2 = makeToggle("Auto Speed x2", nil, function(v)
    if v then
        settings.autoSpeed = 2
        setSpeed15(false, true)
        applySpeed()
    elseif settings.autoSpeed == 2 then
        settings.autoSpeed = 0
    end
    saveSettings()
end)

local speedModeBtn = U.button(pageAuto, "Hitung speed: Auto", function()
    if speedMode == "auto" then speedMode = 1
    elseif speedMode == 1 then speedMode = 1.5
    elseif speedMode == 1.5 then speedMode = 2
    elseif speedMode == 2 then speedMode = 3
    else speedMode = "auto" end
    U.speedModeBtn.Text = "Hitung speed: " .. (speedMode == "auto" and "Auto" or ("x" .. speedMode))
    log("Mode hitung speed: " .. tostring(speedMode))
end)
U.speedModeBtn = speedModeBtn

local setAutoVote = makeToggle("Auto Vote", "Vote difficulty otomatis (jeda 7 detik)", function(v)
    settings.autoVote = v saveSettings()
    if v then scheduleVote() end
end)

local diffBody, diffSetValue = U.group(pageAuto, "Difficulty", settings.difficulty)
local diffOpts = {}
local setDifficulty
setDifficulty = function(d, silent)
    settings.difficulty = d
    diffSetValue(d)
    for n, b in pairs(diffOpts) do
        b.BackgroundColor3 = (n == d) and C.blue or Color3.fromRGB(34, 32, 46)
    end
    if not silent then saveSettings() end
end
for _, d in ipairs(DIFFS) do
    local b = U.groupItem(diffBody, d)
    diffOpts[d] = b
    b.MouseButton1Click:Connect(function() setDifficulty(d, false) end)
end

local setAntiAfkToggle = makeToggle("Anti AFK", "Ringan, hanya VirtualUser", function(v)
    settings.antiAfk = v
    setAntiAfk(v)
    saveSettings()
    log("Anti AFK: " .. (v and "ON" or "OFF"), COL.warn)
end)
local setAutoSummon = makeToggle("Auto Summon x" .. CONFIG.SummonAmount, "Roll unit otomatis (di lobby)", function(v)
    settings.autoSummon = v
    saveSettings()
    log("Auto Summon x" .. CONFIG.SummonAmount .. ": " .. (v and "ON" or "OFF"), COL.warn)
end)
local setAutoSkip = makeToggle("Auto Vote Skip", "Vote skip wave otomatis", function(v)
    settings.autoSkip = v
    saveSettings()
    log("Auto Vote Skip: " .. (v and "ON" or "OFF"), COL.warn)
end)
local setSellAll = makeToggle("Sell All @Wave", "Jual semua tower sendiri saat wave target", function(v)
    settings.sellAll = v
    saveSettings()
    log("Sell All @Wave " .. tostring(settings.sellWave) .. ": " .. (v and "ON" or "OFF"), COL.warn)
end)
local sellBox = U.numRow(pageAuto, "Wave target", "Minimal wave 2", settings.sellWave)
sellBox.FocusLost:Connect(function()
    local n = math.floor(tonumber(sellBox.Text) or 0)
    if n >= 2 then
        settings.sellWave = n
        saveSettings()
        log("Target wave sell all: " .. n, COL.ok)
    else
        log("Wave tidak valid (minimal 2).", COL.bad)
    end
    sellBox.Text = tostring(settings.sellWave)
end)

----------------------------------------------------------------
-- AUTO SUMMON
----------------------------------------------------------------
local summonRemote
local function getSummonRemote()
    if summonRemote and summonRemote.Parent then return summonRemote end
    local f = ReplicatedStorage:FindFirstChild(CONFIG.RemoteFolder)
    summonRemote = f and f:FindFirstChild(CONFIG.SummonRemote)
    return summonRemote
end

task.spawn(function()
    local lastRes, fails, warned = nil, 0, false
    while alive do
        if settings.autoSummon then
            local rem = getSummonRemote()
            if rem then
                warned = false
                local ok, res = pcall(function()
                    return rem:InvokeServer(CONFIG.SummonAmount)
                end)
                local s = ok and tostring(res) or ("error: " .. tostring(res))
                if s ~= lastRes then
                    lastRes = s
                    log("Summon x" .. CONFIG.SummonAmount .. " -> " .. s,
                        (ok and isSuccess(res)) and COL.ok or COL.warn)
                end
                if ok and isSuccess(res) then
                    fails = 0
                    task.wait(CONFIG.SummonDelay)
                else
                    fails = fails + 1
                    task.wait(math.min(10, CONFIG.SummonDelay + fails))
                end
            else
                if not warned then
                    warned = true
                    log("Remote " .. CONFIG.SummonRemote .. " tidak ketemu (mungkin bukan di lobby).", COL.bad)
                end
                task.wait(3)
            end
        else
            lastRes, fails = nil, 0
            task.wait(0.5)
        end
    end
end)

----------------------------------------------------------------
-- SELL ALL @WAVE: jual semua tower milik sendiri saat wave >= target
----------------------------------------------------------------
local function listOwnTowers()
    local out = {}
    local folder = workspace:FindFirstChild("Towers")
    if folder then
        for _, inst in ipairs(folder:GetChildren()) do
            if isOwnTower(inst) then out[#out + 1] = inst end
        end
    end
    return out
end

local function sellAllTowers()
    if not R.Sell then
        log("Remote SellTower tidak ada, sell all gagal.", COL.bad)
        return
    end
    local total, sold = 0, 0
    for pass = 1, 3 do
        local list = listOwnTowers()
        if #list == 0 then break end
        if pass == 1 then
            total = #list
            log("Sell all: " .. total .. " tower dijual...", COL.warn)
        end
        for _, inst in ipairs(list) do
            if not alive then return end
            if inst.Parent then
                local ok, res = pcall(function() return R.Sell:InvokeServer(inst) end)
                if ok and isSuccess(res) then sold = sold + 1 end
                task.wait(0.15 + math.random() * 0.2)
            end
        end
        task.wait(0.5)
    end
    local left = #listOwnTowers()
    if total == 0 then
        log("Sell all: tidak ada tower milik kamu di workspace.Towers.", COL.bad)
    else
        log(string.format("Sell all selesai: %d/%d terjual, sisa %d.", sold, total, left),
            left == 0 and COL.ok or COL.warn)
    end
end

local sellArmed = true
task.spawn(function()
    while alive do
        task.wait(1)
        local target = tonumber(settings.sellWave) or 101
        local w = state.wave
        if w < target then
            sellArmed = true -- wave kembali ke awal = match baru, siap lagi
        elseif settings.sellAll and sellArmed and not matchOver and not recording then
            sellArmed = false
            log("Wave " .. tostring(w) .. " tercapai (target " .. target .. "), sell all tower.", COL.warn)
            if playing then stopPlay(true) end
            pcall(sellAllTowers)
        end
    end
end)

----------------------------------------------------------------
-- AUTO VOTE SKIP
----------------------------------------------------------------
task.spawn(function()
    local lastWave, warned = nil, false
    while alive do
        if settings.autoSkip and not matchOver and not recording then
            if R.Skip then
                pcall(function() R.Skip:FireServer(true) end)
                if state.wave ~= lastWave then
                    lastWave = state.wave
                    log("Auto vote skip dikirim (wave " .. tostring(state.wave) .. ").", COL.ok)
                end
            elseif not warned then
                warned = true
                log("Remote SkipVote tidak ketemu (mungkin bukan di dalam match).", COL.bad)
            end
            task.wait(CONFIG.SkipInterval + math.random() * 0.5)
        else
            task.wait(0.5)
        end
    end
end)

----------------------------------------------------------------
-- CLEANUP
----------------------------------------------------------------
env.__TDMacroCleanup = function()
    alive = false
    recording, playing = false, false
    if Shared then Shared.recording = false Shared.handlers = {} end
    if afkConn then pcall(function() afkConn:Disconnect() end) afkConn = nil end
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    pcall(function() gui:Destroy() end)
end

----------------------------------------------------------------
-- STARTUP
----------------------------------------------------------------
task.spawn(function()
    -- tampilkan log sesi sebelumnya (berguna setelah teleport)
    if prevLog and #prevLog > 0 then
        local lines = {}
        for l in prevLog:gmatch("[^\n]+") do table.insert(lines, l) end
        addLine("== Log sesi sebelumnya (" .. math.min(25, #lines) .. " baris terakhir) ==", COL.warn)
        for i = math.max(1, #lines - 24), #lines do
            addLine(lines[i], Color3.fromRGB(150, 155, 170))
        end
        addLine("== Akhir log sesi sebelumnya (tekan Copy Log untuk menyalin semua) ==", COL.warn)
    end

    -- penulis log ke file (batch tiap 0.5 detik)
    task.spawn(function()
        while alive do
            task.wait(0.5)
            if logDirty then flushLog() end
        end
    end)

    loadSettings()

    if isfile and isfile(CONFIG.OldFile) and delfile then
        pcall(delfile, CONFIG.OldFile)
    end

    for name in pairs(settings.deleted) do
        local p = macroPath(name)
        if isfile and isfile(p) and delfile then pcall(delfile, p) end
        if not (isfile and isfile(p)) then settings.deleted[name] = nil end
    end
    if settings.selected and settings.deleted[settings.selected] then
        settings.selected = nil
    end
    saveSettings()

    setAutoPlay(settings.autoPlay, true)
    setAutoReplay(settings.autoReplay, true)
    setSpeed15(settings.autoSpeed == 1.5, true)
    setSpeed2(settings.autoSpeed == 2, true)
    setAutoVote(settings.autoVote, true)
    setAntiAfkToggle(settings.antiAfk, true)
    setAntiAfk(settings.antiAfk)
    setAutoSummon(settings.autoSummon, true)
    setAutoSkip(settings.autoSkip, true)
    setSellAll(settings.sellAll, true)
    sellBox.Text = tostring(settings.sellWave)
    if not table.find(DIFFS, settings.difficulty) then settings.difficulty = "Medium" end
    setDifficulty(settings.difficulty, true)

    if settings.selected then
        local d = readMacro(settings.selected)
        if d then
            steps = d
            activeName, selectedName = settings.selected, settings.selected
            nameBox.Text = settings.selected
            log("Makro aktif: " .. settings.selected .. " (" .. #steps .. " step)", COL.ok)
        else
            log("Makro '" .. tostring(settings.selected) .. "' tidak ditemukan.", COL.bad)
            settings.selected = nil
            saveSettings()
        end
    end
    refreshList()
    refreshButtons()
    pcall(monitorAfkRemotes)
    pcall(watchServerEvents)
    pcall(findAfkParts)
    pcall(watchPlayerAfk)
    pcall(watchExtra)
    log("ShikiHub siap." .. (settings.antiAfk and " Anti AFK ON." or ""), COL.ok)

    task.wait(3)
    if not alive then return end
    if settings.autoSpeed > 0 then applySpeed() end
    scheduleVote()
    if settings.autoPlay and #steps > 0 and not recording then
        for _ = 1, 10 do
            if not scanEndUI().ended then break end
            task.wait(1)
        end
        if alive and not matchOver then
            log("Auto Play makro: " .. tostring(activeName), COL.ok)
            startPlay()
        end
    end
end)
