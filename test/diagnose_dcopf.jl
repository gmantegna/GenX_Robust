# Diagnosis: print the solved DCOPF model, its solution and solves with other solver options
say(args...) = println(stderr, "DIAG ", args...)

function section(f, title)
    say("=== ", title)
    try
        f()
    catch e
        say("FAILED: ", sprint(showerror, e))
    end
end

version_of(m) = strip(only(filter(startswith("version"),
    readlines(joinpath(dirname(dirname(pathof(m))), "Project.toml")))))

function status(EP)
    say("termination ", termination_status(EP), " | primal ", primal_status(EP),
        " | dual ", dual_status(EP), " | raw ", raw_status(EP))
    say("objective_value ", objective_value(EP), " | recomputed ",
        value(objective_function(EP)))
end

function feasibility(EP; atol = 1e-5)
    report = primal_feasibility_report(EP; atol = atol)
    say("violations above ", atol, ": ", length(report))
    for (c, d) in sort(collect(report), by = last, rev = true)[1:min(end, 25)]
        say("  ", d, "  ", c)
    end
end

function diagnose(EP, test_path)
    section("versions") do
        say("Julia ", VERSION, " | HiGHS.jl ", version_of(HiGHS), " | JuMP ",
            version_of(JuMP), " | library ", unsafe_string(HiGHS.Highs_version()))
    end
    section("status") do
        status(EP)
    end
    section("options") do
        for o in ["solver", "presolve", "run_crossover", "time_limit",
            "primal_feasibility_tolerance", "dual_feasibility_tolerance",
            "ipm_optimality_tolerance", "ipm_iteration_limit"]
            say(o, " = ", get_optimizer_attribute(EP, o))
        end
    end
    section("feasibility") do
        feasibility(EP)
    end
    section("objective by term") do
        for (k, v) in sort(collect(object_dictionary(EP)), by = x -> string(first(x)))
            v isa AffExpr && say(k, " = ", value(v))
        end
    end
    section("variables") do
        for v in all_variables(EP)
            say(name(v), " = ", value(v))
        end
    end
    lp = joinpath(mktempdir(), "dcopf.lp")
    mps = joinpath(mktempdir(), "dcopf.mps")
    section("model") do
        write_to_file(EP, lp)
        write_to_file(EP, mps)
        foreach(l -> println(stderr, "LP ", l), eachline(lp))
    end
    section("same model read from MPS, other options") do
        for (solver, presolve, crossover) in [("ipm", "choose", "off"), ("ipm", "off", "off"),
            ("ipm", "choose", "on"), ("simplex", "choose", "off"), ("simplex", "off", "off")]
            m = read_from_file(mps)
            set_optimizer(m, HiGHS.Optimizer)
            set_silent(m)
            set_optimizer_attribute(m, "solver", solver)
            set_optimizer_attribute(m, "presolve", presolve)
            set_optimizer_attribute(m, "run_crossover", crossover)
            optimize!(m)
            say("-- ", solver, " presolve=", presolve, " crossover=", crossover)
            status(m)
        end
    end
    section("same JuMP model solved again, with the solver's log") do
        log = joinpath(mktempdir(), "highs.log")
        set_optimizer_attribute(EP, "log_file", log)
        optimize!(EP)
        status(EP)
        foreach(l -> println(stderr, "LOG ", l), eachline(log))
    end
end
