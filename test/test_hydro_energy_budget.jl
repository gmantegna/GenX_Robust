module TestHydroEnergyBudget

using Test
using JuMP
using DataFrames
using GenX

const T = 12
const RESERVOIR_CONSTRAINTS = [:cHydroReservoirStart, :cHydroReservoirInterior,
    :cHydroMinFlow, :cHydroMaxOutflow, :cHydroMaxEnergy]
const OTHER_CONSTRAINTS = [:cRampUp, :cRampDown, :cHydroMaxPower]

# Two reservoir hydro resources; `budget_columns` are the columns of Hourly_energy_budget.csv
function build_hydro_model(budget_columns)
    hydro(id, name) = GenX.Hydro(Dict{Symbol, Any}(:id => id,
        :zone => 1,
        :resource => name,
        :min_power => 0.1,
        :hydro_energy_to_power_ratio => 10.0))
    inputs = Dict{Any, Any}("RESOURCES" => [hydro(1, "hydro_1"), hydro(2, "hydro_2")],
        "RESOURCE_NAMES" => ["hydro_1", "hydro_2"],
        "T" => T,
        "Z" => 1,
        "hours_per_subperiod" => 6,
        "REP_PERIOD" => 2,
        "START_SUBPERIODS" => 1:6:T,
        "INTERIOR_SUBPERIODS" => setdiff(1:T, 1:6:T),
        "HYDRO_RES" => [1, 2],
        "HYDRO_RES_KNOWN_CAP" => [1, 2],
        "STOR_HYDRO_SHORT_DURATION" => [1, 2],
        "STOR_HYDRO_LONG_DURATION" => Int[],
        "pP_Max" => fill(0.5, 2, T))
    if !isnothing(budget_columns)
        inputs["df_hourly_energy_budget"] = DataFrame([name => fill(0.5, T)
                                                       for name in ["Time_Index"; budget_columns]])
    end
    setup = Dict{Any, Any}("OperationalReserves" => 0, "CapacityReserveMargin" => 0)

    EP = Model()
    @variable(EP, vP[y = 1:2, t = 1:T]>=0)
    @variable(EP, eTotalCap[y = 1:2]>=0)
    @expression(EP, ePowerBalance[t = 1:T, z = 1:1], zero(AffExpr))
    @expression(EP, eGenerationByZone[z = 1:1, t = 1:T], zero(AffExpr))
    redirect_stdout(devnull) do
        GenX.hydro_res!(EP, inputs, setup)
    end
    return EP, inputs
end

# The resources for which the constraint is built
resources_with(EP, name) = haskey(EP, name) ? collect(axes(EP[name], 1)) : Int[]

@testset "columns: $columns" for (columns, budgeted) in [(nothing, []),
    (["hydro_1"], [1]),
    (["hydro_1", "hydro_2"], [1, 2]),
    (["another_resource"], [])]
    EP, inputs = build_hydro_model(columns)
    @test GenX.hourly_budget_rids(inputs) == budgeted
    @test all(resources_with(EP, c) == setdiff(1:2, budgeted) for c in RESERVOIR_CONSTRAINTS)
    @test all(resources_with(EP, c) == 1:2 for c in OTHER_CONSTRAINTS)
end

end # module TestHydroEnergyBudget
