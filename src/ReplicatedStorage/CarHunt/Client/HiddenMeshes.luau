-- Performance: Roblox still draws a part's SpecialMesh while the part is fully transparent.
-- Every parked car carries hidden sphere meshes (legs, eyes, teeth, boots) that only show when
-- the car comes alive; about a thousand of them were 70% of the lot's drawing cost (580k -> 167k
-- triangles, 355 -> about 200 draw calls, seen from a garage door).
--
-- This shrinks each mesh to nothing while its part is invisible and gives the mesh its size back
-- the moment the part shows (CarRig switches the parts between Transparency 0 and 1). It is
-- client-only and only touches SpecialMesh.Scale, which no other script changes.
local Hidden = {}

function Hidden.watch(root)
    local full = {} -- SpecialMesh -> its real Scale
    local function update(mesh)
        local part = mesh.Parent
        local size = full[mesh]
        if not size or not part or not part:IsA("BasePart") then return end
        local want = part.Transparency >= 1 and Vector3.zero or size
        if mesh.Scale ~= want then mesh.Scale = want end
    end
    local function track(mesh)
        if full[mesh] or not mesh:IsA("SpecialMesh") or not mesh.Parent or not mesh.Parent:IsA("BasePart") then return end
        full[mesh] = mesh.Scale
        local part = mesh.Parent
        local conn = part:GetPropertyChangedSignal("Transparency"):Connect(function() update(mesh) end)
        mesh.AncestryChanged:Connect(function()
            if mesh.Parent ~= part then
                conn:Disconnect()
                if mesh.Parent == nil or not mesh:IsDescendantOf(game) then full[mesh] = nil end
            end
        end)
        update(mesh)
    end
    for _, d in ipairs(root:GetDescendants()) do track(d) end
    root.DescendantAdded:Connect(function(d)
        -- New cars (refills, practice cars, garage displays) arrive part by part; check the mesh
        -- once its part is in place.
        if d:IsA("SpecialMesh") then task.defer(track, d) end
    end)
    return {count = function() local n = 0; for _ in pairs(full) do n += 1 end; return n end}
end

-- For a copy shown in a ViewportFrame (book thumbnails, the catch card): drop the parts that
-- are invisible anyway.
function Hidden.strip(model)
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("BasePart") and d.Transparency >= 1 and d.Name ~= "Body" and not d:IsA("Model") then
            local mesh = d:FindFirstChildOfClass("SpecialMesh")
            if mesh then mesh:Destroy() end
        end
    end
    return model
end

return Hidden
