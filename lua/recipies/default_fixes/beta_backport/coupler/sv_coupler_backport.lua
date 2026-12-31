-- Backport of gmod_train_couple:Think and coupling geometry from MetrostroiAddon.
MEL.DefineRecipe("coupler_backport", "gmod_train_couple")
RECIPE.BackportPriority = 3
RECIPE.Description = "Stabilize couplers during spawning and align couplers of different lengths."

local function couple(coupler, other)
    -- Workshop resets both angles and doubles one coupler's reach. Keep the
    -- alignment on curves during spawning and allow mixed lengths anywhere.
    local spawning = coupler.TrainSpawnerCoupleFix and other.TrainSpawnerCoupleFix
    if not spawning and coupler.CouplingPointOffset == other.CouplingPointOffset then return end
    other:SetAngles(coupler:LocalToWorldAngles(Angle(0, 180, 0)))
    local delta = coupler:LocalToWorld(coupler.CouplingPointOffset) - other:LocalToWorld(other.CouplingPointOffset)
    other:SetPos(other:GetPos() + delta)
    if IsValid(constraint.Weld(coupler, other, 0, 0, 0)) then
        sound.Play("subway_trains/bogey/couple.mp3", (coupler:GetPos() + other:GetPos()) / 2, 70, 100, 1)
        coupler:OnCouple(other)
        other:OnCouple(coupler)
    end
    return MEL.Return
end

function RECIPE:Inject(ent)
    if CLIENT or MEL.InjectIntoSpawnedEnt then return end
    MEL.InjectIntoServerFunction(ent, "Couple", couple, -1)

    -- Install the backported method before MEL saves the default Think.
    -- A recipe reload rebuilds the regular hooks from that default.
    function ent:Think()
        if self.TrainSpawnerCoupleFix then
            local physics = self:GetPhysicsObject()
            if IsValid(physics) then
                physics:SetAngleVelocityInstantaneous(-physics:GetAngleVelocity())
            end
            self:NextThink(CurTime())
        else
            self:NextThink(CurTime() + 1)
        end
        return true
    end
end
