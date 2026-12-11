-- Book / Garage / Horns window. The window is StarterGui.HuntGui.HuntMenu, built in Studio; its rows
-- are copies of the templates in HuntMenu.Templates (Entry, ShopEntry, Note, Footnote). Restyle the
-- window and the templates in the editor; keep the names this script looks up (Header.Title,
-- Header.Summary, Header.Close, Entries, and each template's Portrait, Slot, Tier, Heading,
-- Detail, Action and State).
-- The shop also lists the coin upgrades (Book.Upgrades) under a SectionNote row, one UpgradeEntry
-- each: Badge.Frame.Gem takes the upgrade's colour, Tier shows the level, LevelBar.Fill the progress.
-- Pictures: species cards, horn tiers, the header icon and the check/lock marks come from the
-- attributes on HuntGui.Art (Card_<name without spaces>, Horn1-3, Book, Garage, Horns, Check, Lock,
-- Stand). Rows show them in Portrait.CardArt, HornArt and StateIcon; without art they fall back to
-- the 3D thumbnail and plain text.
local Storage = game:GetService("ReplicatedStorage")
local Menus = {}
local SILHOUETTE = Color3.fromRGB(24, 47, 47)
local HIDDEN_BG = Color3.fromRGB(170, 184, 169)
local CAN_BUY, CANNOT_BUY = Color3.fromRGB(255, 198, 64), Color3.fromRGB(196, 202, 190)

local function need(parent, path)
    local node = parent
    for name in path:gmatch("[^%.]+") do
        local child = node:WaitForChild(name, 10)
        if not child then
            error("HuntGui is missing " .. node:GetFullName() .. "." .. name .. " (it is looked up by name; rename it back)")
        end
        node = child
    end
    return node
end

-- Fill a ViewportFrame with a turned copy of a car (a dark silhouette while it is undiscovered).
function Menus.thumbnail(view, model, hidden)
    if hidden then view.BackgroundColor3 = HIDDEN_BG end
    if not model then return end
    local world = Instance.new("WorldModel")
    world.Parent = view
    local car = require(script.Parent.HiddenMeshes).strip(model:Clone())
    car:PivotTo(CFrame.new())
    if hidden then
        for _, p in ipairs(car:GetDescendants()) do
            if p:IsA("BasePart") then p.Material = Enum.Material.SmoothPlastic; p.Color = SILHOUETTE end
        end
        view.Ambient = Color3.fromRGB(47, 55, 49)
    end
    car.Parent = world
    local cam = Instance.new("Camera")
    local radius = car.Body.Size.Z
    cam.FieldOfView = 40
    cam.CFrame = CFrame.lookAt(Vector3.new(-1.15, 0.62, 1.0) * radius, Vector3.new(0, 0.9, 0))
    cam.Parent = view
    view.CurrentCamera = cam
end

function Menus.new(screen, book, player, buy, boost)
    local self = {}
    local models = Storage:WaitForChild("CarBlinkedBookModels")
    local frame = need(screen, "HuntMenu")
    local title, summary = need(frame, "Header.Title"), need(frame, "Header.Summary")
    local close = need(frame, "Header.Close")
    local list = need(frame, "Entries")
    local templates = need(frame, "Templates")
    local entryT, shopT = need(templates, "Entry"), need(templates, "ShopEntry")
    local noteT, footT = need(templates, "Note"), need(templates, "Footnote")
    local upgradeT, sectionT = templates:FindFirstChild("UpgradeEntry"), templates:FindFirstChild("SectionNote")
    local headerIcon = frame.Header:FindFirstChild("Icon")
    local art = screen:FindFirstChild("Art")
    frame.Visible = false
    local function pic(key)
        local id = art and art:GetAttribute(key)
        return type(id) == "string" and id ~= "" and id or nil
    end
    local function cardKey(name) return "Card_" .. (name:gsub("%W", "")) end
    -- Card art over the portrait tile: a dark silhouette while undiscovered, faded for an open stand.
    -- Returns false when there is no art, so the caller can use the 3D thumbnail instead.
    local function showCard(row, key, hidden, faded)
        local id, img = pic(key), row.Portrait:FindFirstChild("CardArt")
        if not id or not img then return false end
        img.Image = id
        img.Visible = true
        img.ImageColor3 = hidden and SILHOUETTE or Color3.new(1, 1, 1)
        img.ImageTransparency = faded and 0.3 or 0
        if hidden then row.Portrait.BackgroundColor3 = HIDDEN_BG end
        return true
    end
    local mode, signature, shopInfo, shopButton
    local boostButtons = {} -- {button, cost} for the upgrade rows, recoloured as coins change
    local function attr(n, d) local v = player:GetAttribute(n); if v == nil then return d end; return v end
    local function clear()
        for _, c in ipairs(list:GetChildren()) do
            if c:IsA("GuiObject") then c:Destroy() end
        end
    end
    local function add(template, order)
        local row = template:Clone()
        row.LayoutOrder = order
        row.Visible = true
        row.Parent = list
        return row
    end
    local function set(row, heading, detail)
        local h, d = row:FindFirstChild("Heading"), row:FindFirstChild("Detail")
        if h then h.Text = heading end
        if d then d.Text = detail end
    end
    function self.close() mode = nil; frame.Visible = false end
    function self.show(m)
        if mode == m then self.close(); return end
        mode = m; signature = nil; list.CanvasPosition = Vector2.zero; frame.Visible = true; self.refresh()
        return true
    end
    function self.isOpen() return frame.Visible end
    -- The window sizes itself (scale size + UISizeConstraint in the editor). On a short screen (a
    -- phone held sideways) it also takes more of the height and slims its header, which shows about
    -- 2.4 rows at a time instead of 1.7. The editor's values are remembered and come back on a tall
    -- screen, so restyle the window freely in the editor.
    local header = frame:FindFirstChild("Header")
    local compactParts = {}
    local function compactPart(path, values)
        local inst = frame
        for part in path:gmatch("[^.]+") do inst = inst and inst:FindFirstChild(part) end
        if not inst then return end
        local home = {}
        for property in pairs(values) do home[property] = inst[property] end
        table.insert(compactParts, {inst = inst, home = home, short = values})
    end
    if header then
        compactPart("", {Size = UDim2.fromScale(0.94, 0.96)})
        compactPart("Header", {Size = UDim2.new(1, 0, 0, 52)})
        compactPart("Header.Icon", {Position = UDim2.fromOffset(10, 7), Size = UDim2.fromOffset(38, 38)})
        compactPart("Header.Title", {Position = UDim2.fromOffset(56, 4), Size = UDim2.new(1, -152, 0, 26), TextSize = 22})
        compactPart("Header.Summary", {Position = UDim2.fromOffset(56, 31), Size = UDim2.new(1, -152, 0, 16), TextSize = 13})
        compactPart("Entries", {Position = UDim2.fromOffset(12, 58), Size = UDim2.new(1, -18, 1, -66)})
    end
    local compact = false
    function self.layout(size)
        local short = size.Y < 480
        if short == compact then return end
        compact = short
        for _, part in ipairs(compactParts) do
            for property, value in pairs(short and part.short or part.home) do part.inst[property] = value end
        end
    end
    function self.refresh()
        if not mode then return end
        local tier = attr("HuntTier", 1)
        local coins = attr("HuntCoins", 0)
        local found, keys = 0, {mode, tostring(tier), tostring(attr("HuntTrained", false))}
        for i in ipairs(book.Species) do
            local count = attr("HuntOwned" .. i, 0); keys[#keys + 1] = tostring(count); if count > 0 then found = found + 1 end
        end
        for i = 1, 3 do keys[#keys + 1] = attr("HuntStand" .. i, "") end
        local challenge = attr("HuntChallenge", false)
        local spotted = attr("HuntSpotted", false)
        local streak = attr("HuntStreak", 0)
        keys[#keys + 1] = tostring(challenge) .. tostring(spotted) .. tostring(streak)
        for _, u in ipairs(book.Upgrades or {}) do keys[#keys + 1] = tostring(attr("HuntUp" .. u.key, 0)) end
        local key = table.concat(keys, "|")
        local saveState = attr("HuntSave", "loading")
        local saveNote = ({["local"] = "Local session", online = "Cloud saves on", retry = "Save retrying", loading = "Loading save", blocked = "Save unavailable"})[saveState] or ""
        if headerIcon then
            local id = pic(({Book = "Book", Garage = "Garage"})[mode] or "Horns")
            headerIcon.Visible = id ~= nil
            if id then headerIcon.Image = id end
        end
        if mode == "Book" then
            title.Text = "Collection book"; summary.Text = string.format("%d / %d species found", found, #book.Species)
        elseif mode == "Garage" then
            title.Text = "Your garage"; summary.Text = string.format("Best three earn +%d/s  ·  %s", attr("HuntRate", 0), saveNote)
        else
            title.Text = "Horns & upgrades"; summary.Text = coins .. " coins  ·  Equipped: " .. book.Horns[tier].name
        end
        if key ~= signature then
            signature = key; clear(); shopButton = nil; shopInfo = nil; boostButtons = {}
            if mode == "Book" then
                for i, s in ipairs(book.Species) do
                    local count = attr("HuntOwned" .. i, 0)
                    local row = add(entryT, i)
                    if not showCard(row, cardKey(s.name), count == 0) then
                        Menus.thumbnail(row.Portrait, models:FindFirstChild(s.name), count == 0)
                    end
                    if count > 0 then set(row, s.name .. "  ×" .. count, "Row " .. s.row .. "  ·  +" .. book.rateText(book.standRate(s.name, count)) .. "/s  ·  " .. s.clue)
                    else set(row, "Undiscovered", "Row " .. s.row .. "  ·  " .. s.clue) end
                end
            elseif mode == "Garage" then
                for i = 1, 3 do
                    local s = attr("HuntStand" .. i, "")
                    local row = add(entryT, i)
                    if s ~= "" then
                        if not showCard(row, cardKey(s), false) then
                            Menus.thumbnail(row.Portrait, models:FindFirstChild(s), false)
                        end
                        local owned = book.ByName[s] and attr("HuntOwned" .. book.ByName[s].index, 1) or 1
                        local extra = math.clamp(owned - 1, 0, book.Copies.max)
                        set(row, s, string.format("Stand %d  ·  +%s coin/s%s", i, book.rateText(book.standRate(s, owned)),
                            extra > 0 and string.format("  ·  ×%d caught (+%d%%)", owned, math.floor(extra * book.Copies.step * 100 + 0.5)) or ""))
                    elseif not showCard(row, "Stand", false, true) then
                        row.Portrait.Visible = false
                        row.Slot.Visible = true
                        row.Slot.Text = "0" .. i
                    end
                    if s == "" then
                        set(row, "Open stand", "Catch a new species to fill it.")
                    end
                end
                if challenge then
                    local row = add(noteT, 4)
                    set(row, spotted and "Spotted sign earned!" or "Spotted garage sign  ·  " .. streak .. "/3",
                        spotted and "Your garage now wears the polka-dot trim."
                        or "Reveal three different public creatures in a row. A decoy resets the streak.")
                end
                add(footT, 5).Text = "Every catch stays in your collection book."
            else
                for i, h in ipairs(book.Horns) do
                    local row = add(shopT, i)
                    local badge = row:FindFirstChild("Tier")
                    if badge then badge.Text = tostring(i) end
                    local hornArt, hornId = row:FindFirstChild("HornArt"), pic("Horn" .. i)
                    if hornArt and hornId then hornArt.Image = hornId end
                    set(row, h.name, string.format("Row %s  ·  %d studs", h.row, h.reach))
                    if i == tier + 1 then
                        shopButton = row.Action
                        shopButton.Visible = true
                        shopInfo = h
                        shopButton.Activated:Connect(function() buy(i) end)
                    else
                        row.State.Visible = true
                        row.State.Text = i == tier and "Equipped" or (i < tier and "Owned" or (h.price .. " coins"))
                        local mark, markId = row:FindFirstChild("StateIcon"), pic(i <= tier and "Check" or "Lock")
                        if mark and markId then mark.Image = markId; mark.Visible = true end
                    end
                end
                if upgradeT and book.Upgrades and boost then
                    local trained = attr("HuntTrained", false)
                    if sectionT then
                        local head = add(sectionT, 10)
                        if not trained then set(head, "Upgrades", "Catch your practice car first to unlock upgrades.") end
                    end
                    for i, u in ipairs(book.Upgrades) do
                        local level = attr("HuntUp" .. u.key, 0)
                        local cost = book.upgradeCost(u, level)
                        local row = add(upgradeT, 10 + i)
                        local gem = row:FindFirstChild("Gem", true)
                        if gem then gem.BackgroundColor3 = u.color end
                        local badge = row:FindFirstChild("Tier")
                        if badge then badge.Text = tostring(level) end
                        local fill = row:FindFirstChild("LevelBar") and row.LevelBar:FindFirstChild("Fill")
                        if fill then fill.Size = UDim2.fromScale(level / u.max, 1); fill.BackgroundColor3 = u.color end
                        -- Short enough for a phone: "+40% → +60% garage income".
                        local detail
                        if not cost then detail = book.upgradeText(u, level) .. "  ·  max"
                        elseif level == 0 then detail = "Next: " .. book.upgradeText(u, 1)
                        else detail = book.upgradeShort(u, level) .. " → " .. book.upgradeText(u, level + 1) end
                        set(row, string.format("%s  ·  Lv %d/%d", u.name, level, u.max), detail)
                        if cost and trained then
                            row.Action.Visible = true
                            row.Action.Text = "Buy · " .. cost
                            row.Action.Activated:Connect(function() boost(u.key) end)
                            table.insert(boostButtons, {row.Action, cost})
                            row.State.Visible = false
                        else
                            row.Action.Visible = false
                            row.State.Visible = true
                            row.State.Text = cost and "Locked" or "MAX"
                        end
                    end
                end
            end
        end
        if shopButton then
            shopButton.Text = "Buy · " .. shopInfo.price
            shopButton.BackgroundColor3 = coins >= shopInfo.price and CAN_BUY or CANNOT_BUY
        end
        for _, b in ipairs(boostButtons) do
            b[1].BackgroundColor3 = coins >= b[2] and CAN_BUY or CANNOT_BUY
        end
    end
    function self.model(name) return models:FindFirstChild(name) end
    close.Activated:Connect(self.close)
    return self
end
return Menus
