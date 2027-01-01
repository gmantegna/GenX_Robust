# Diagnosis branch: only the DCOPF test
using GenX
using Test
using Logging

include("utilities.jl")

@testset "DCOPF" begin
    include("test_DCOPF.jl")
end
