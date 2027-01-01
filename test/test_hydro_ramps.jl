module TestHydroRamps

using Test
using JuMP
using GenX

# One reservoir hydro resource with ramp limits below 1, in two subperiods of 6 hours
const T = 12
const HOURS_PER_SUBPERIOD = 6
const RAMP_UP_LIMITS = Dict(:cRampUp => (1, 0.12),
    :cRampUp2 => (2, 0.15),
    :cRampUp3 => (3, 0.2),
    :cRampUp4 => (4, 0.25))
const RAMP_DOWN_LIMITS = Dict(:cRampDown => (1, 0.1),
    :cRampDown2 => (2, 0.15),
    :cRampDown3 => (3, 0.2),
    :cRampDown4 => (4, 0.25))

function build_hydro_model(operational_reserves::Int)
    hydro = GenX.Hydro(Dict{Symbol, Any}(:id => 1,
        :zone => 1,
        :reg_max => 1.0,
        :rsv_max => 1.0,
        :ramp_up_percentage => 0.12,
        :ramp_dn_percentage => 0.1,
        :ramp_percentage_2_hour => 0.15,
        :ramp_percentage_3_hour => 0.2,
        :ramp_percentage_4_hour => 0.25))
    start_subperiods = 1:HOURS_PER_SUBPERIOD:T
    inputs = Dict{Any, Any}("RESOURCES" => [hydro],
        "T" => T,
        "Z" => 1,
        "hours_per_subperiod" => HOURS_PER_SUBPERIOD,
        "REP_PERIOD" => 2,
        "START_SUBPERIODS" => start_subperiods,
        "INTERIOR_SUBPERIODS" => setdiff(1:T, start_subperiods),
        "HYDRO_RES" => [1],
        "HYDRO_RES_KNOWN_CAP" => Int[],
        "STOR_HYDRO_SHORT_DURATION" => [1],
        "STOR_HYDRO_LONG_DURATION" => Int[],
        "REG" => [1],
        "RSV" => [1],
        "pP_Max" => ones(1, T))
    setup = Dict{Any, Any}("OperationalReserves" => operational_reserves,
        "CapacityReserveMargin" => 0)

    EP = Model()
    @variable(EP, vP[y = 1:1, t = 1:T]>=0)
    @variable(EP, eTotalCap[y = 1:1]>=0)
    if operational_reserves > 0
        @variable(EP, vREG[y in [1], t = 1:T]>=0)
        @variable(EP, vRSV[y in [1], t = 1:T]>=0)
    end
    @expression(EP, ePowerBalance[t = 1:T, z = 1:1], zero(AffExpr))
    @expression(EP, eGenerationByZone[z = 1:1, t = 1:T], zero(AffExpr))
    redirect_stdout(devnull) do
        GenX.hydro_res!(EP, inputs, setup)
    end
    return EP
end

# Output (and reserves) now, less output h hours ago, is at most the limit times the capacity
function expected_ramp_up(EP, t, h, limit, operational_reserves)
    before = GenX.hoursbefore(HOURS_PER_SUBPERIOD, t, h)
    expr = EP[:vP][1, t] - EP[:vP][1, before] - limit * EP[:eTotalCap][1]
    if operational_reserves > 0
        expr += EP[:vREG][1, t] + EP[:vRSV][1, t] - EP[:vREG][1, before]
    end
    return expr
end

# Output (and reserves) h hours ago, less output now, is at most the limit times the capacity
function expected_ramp_down(EP, t, h, limit, operational_reserves)
    before = GenX.hoursbefore(HOURS_PER_SUBPERIOD, t, h)
    expr = EP[:vP][1, before] - EP[:vP][1, t] - limit * EP[:eTotalCap][1]
    if operational_reserves > 0
        expr += EP[:vREG][1, before] + EP[:vRSV][1, before] - EP[:vREG][1, t]
    end
    return expr
end

@testset "OperationalReserves = $reserves" for reserves in 0:1
    EP = build_hydro_model(reserves)
    @testset "$name" for (name, (h, limit)) in RAMP_UP_LIMITS
        @test all(JuMP.isequal_canonical(constraint_object(EP[name][1, t]).func,
            expected_ramp_up(EP, t, h, limit, reserves)) for t in 1:T)
    end
    @testset "$name" for (name, (h, limit)) in RAMP_DOWN_LIMITS
        @test all(JuMP.isequal_canonical(constraint_object(EP[name][1, t]).func,
            expected_ramp_down(EP, t, h, limit, reserves)) for t in 1:T)
    end
end

end # module TestHydroRamps
