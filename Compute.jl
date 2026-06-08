#=
compute(Matrix)

Current example is erroring (LoadError: cannot document the following expression: \n 3.1 + 1):
    c = quote
        "x = $x"
        (x + 1, x, x - 1)
    end
    println(compute(c, [:x => 3.1]; full_compute = true, global_scope = true))
end

like the entire compute macro
=#
"""
    compute(Expr, Var_Pairs; global_scope::Bool, full_compute::Bool)

Evaluate an Expr locally by replacing internal symbols to depth from Var_Pairs. (Remember that variable, function, and macro assignments will be assigned in global scope if evaluated, i.e. `compute(:(x = 2.1))`. Use `@compute` scope to make local assignments and evaluate blocks. Generally avoid assignments and blocks in compute function.)

If `global_scope = true`, when a symbol internal to the Expr is not present defaults to global scope of the variable, elseif `false` the function errors

If `full_compute = true`, compute returns the evaluated value of the Expr, elseif `false` returns the expression with symbols replaced at depth

See also: [`@compute`](@ref).

# Examples
```jldoctest
julia> compute(:(x + 1), Dict(:x => 2.1))
3.1

julia> compute(:(x + 1), [:x => 2.1])
3.1

julia> global x = 2.1
julia> compute(:(x + 1), Dict(:y => 12.3...); global_scope = true)
3.1

julia> compute(:(x + 1), Dict(:y => 12.3...))
ERROR: LoadError: While global_scope = false, Variable: x passed to compute not present in Dict(:y => 12.3...)

julia> compute(:x, Dict(:x => 2.1))
2.1

julia> compute(:(x + 1), Dict(:x => 2.1); full_compute = false)
:(2.1 + 1)
```

compute requires an overload for every type internal to the Expr as it calls itself recursively for evaluation, to enable compatability with a new type follow the template:

```jldoctest
function compute(value::MyType, Var_Pairs::Dict{Symbol, <: Any}; global_scope::Bool = false, full_compute::Bool = true)
    
    value.SubObject = compute(value.SubObject, Var_Pairs; global_scope = global_scope, full_compute = full_compute)
    ...

    or

    value = compute(convert(KnownType, value), Var_Pairs; global_scope = global_scope, full_compute = full_compute)
    ...
end
```
"""
function compute(x::Expr, Var_Pairs::Dict{Symbol, <: Any} = Dict{Symbol, Any}(); global_scope::Bool = false, full_compute::Bool = true)
    ret::Expr = Expr(x.head)
    for i::UInt = ( ∈(x.head, (:call, :macrocall, :kw, :(=))) ? (push!(ret.args, x.args[1]); 2) : 1 ):length(x.args)
        push!(ret.args, compute(x.args[i], Var_Pairs; global_scope = global_scope, full_compute = false))
    end
    full_compute ? eval(ret) : ret
end
function compute(x::Symbol, Var_Pairs::Dict{Symbol, <: Any} = Dict{Symbol, Any}(); global_scope::Bool = false, full_compute::Bool = true)
    if x in keys(Var_Pairs)
        return compute(Var_Pairs[x], Var_Pairs; global_scope = global_scope, full_compute = false)
    else
        global_scope ? (return full_compute ? eval(x) : x) : error("While global_scope = false & full_compute = true, Variable: $x passed to compute not present in $Var_Pairs")
end end
compute(x::QuoteNode, Var_Pairs::Dict{Symbol, <: Any} = Dict{Symbol, Any}(); global_scope::Bool = false, full_compute::Bool = true) = QuoteNode(compute(x.value, Var_Pairs; global_scope = global_scope, full_compute = full_compute))
compute(x::LineNumberNode, Var_Pairs = nothing; global_scope = nothing, full_compute = nothing) = x

compute(x, Var_Pairs::Array{Pair{Symbol, T}}; global_scope::Bool = false, full_compute::Bool = true) where {T} = compute(x, Dict{Symbol, Any}(Var_Pairs); global_scope = global_scope, full_compute = full_compute)
compute(x, Var_Pairs::Pair{Symbol, T} ...; global_scope::Bool = false, full_compute::Bool = true) where {T} = compute(x, Dict{Symbol, Any}(Var_Pairs); global_scope = global_scope, full_compute = full_compute)

function compute(x::Dict{T, C}, Var_Pairs::Dict{Symbol, <: Any}; global_scope::Bool = false, full_compute::Bool = true) where {T, C}
    ret::Dict{T, C} = Dict{T, C}()
    for x_key::Symbol = keys(x)
        ret[x_key] = compute(x[x_key], Var_Pairs; global_scope = global_scope, full_compute = full_compute)
    end
    ret
end
compute(x::Vector{T}, Var_Pairs::Dict{Symbol, <: Any}; global_scope::Bool = false, full_compute::Bool = true) where {T} = T[(println(compute(i, Var_Pairs; global_scope = global_scope, full_compute = full_compute)); compute(i, Var_Pairs; global_scope = global_scope, full_compute = full_compute)) for i::T = x]
compute(x::NTuple, Var_Pairs::Dict{Symbol, <: Any}; global_scope::Bool = false, full_compute::Bool = true) = (compute(i, Var_Pairs; global_scope = global_scope, full_compute = full_compute) for i = x)

compute(x::Number, Var_Pairs = nothing; global_scope = nothing, full_compute = nothing) = x
compute(x::AbstractChar, Var_Pairs = nothing; global_scope = nothing, full_compute = nothing) = x
compute(x::AbstractString, Var_Pairs = nothing; global_scope = nothing, full_compute = nothing) = x

# c = quote
#     (x + 1, [1.2x, 3.0, x], x - 1)
# end
# println(@time compute(c, [:x => :(t + 2.1), :t => 3.21]; full_compute = true, global_scope = true))
# r = Union{Expr, Symbol, Number}[:x, :(x^2 - 1.2)]
# x = 3.1
# c = Dict{Symbol, Number}(:x => 2.1)
# @time compute(r, c)
# @time compute(r; global_scope = true)

# d = Dict(:x => :(2t -3), :y => :t, :x => :(1.2-t^2))
# t = 3.2
# println(@time compute(d; global_scope = true))

#=
    for integrating with custom structs and types generally follow the template:

function compute(x::MyType, Var_Pairs::Dict{Symbol, <: Any} = Dict{Symbol, Any}(); global_scope::Bool = false, full_compute::Bool = true)
    x::MyType = deepcopy(x)
    ...
    x.SubObject = compute(x.SubObject, Var_Pairs; global_scope = global_scope, full_compute = full_compute)
end

    there should always be a function with all four arguments, but unused arguments may be defaulted to nothing, noting that other function initializations can disclude arguments as desired
    Every sub-object should typically be computed at depth with compute(sub_object, Var_Pairs; global_scope = global_scope, full_compute = full_compute)

=#

"""
    @compute let Variable_Assertions...; ...; end

Create a local shadowing scope for Expr evaluations, returns the final line of code block.

@compute does not overwrite variables external to outermost compute scope

See also: [`compute`](@ref).

# Examples
```jldoctest
julia> x = 1.3
julia> @compute let x, y = :(x + 2.1)
           x -= 1.0
           3.23 + \$y
       end
5.63

julia> @compute let
           r = :(x + 3)
           x = 2
           (\$r, r)
       end
(5, :(x + 3))

julia> @compute let
           r = :(x + 3)
           @compute let c = 1
               c + \$r
           end
       end
4
```
"""
macro compute(code::Expr, scope::Dict{Symbol, Any} = Dict{Symbol, Any}(), global_scope::Bool = true, return_scope::Bool = false)
    if code.head != :let
        error("@compute not paired with let kw:\n\n@compute let x = ..., y = ..., ...\n  x + y\n  ...\nend\n")
    end

    #construct Dict
    for i::UInt = eachindex(code.args[1])
        if typeof(code.args[1][i]) == Expr
            if (code.args[1][i].head == :(=))&&(typeof(code.args[1][i].args[1]) == Symbol)
                scope[codes.args[1][i].args[1]] = codes.args[1][i].args[2] #!!!!!!!!!!!!!!! needs to intake real value; quote block
            end
        elseif typeof(code.args[1][i]) == Symbol
            scope[code.args[1][i]] = code.args[1][i] #!!!!!!!!!!!!!!! needs to intake real value
        end
    end

    #evaluate block; need to find how to make compatible with inplace functions
    code = code.args[2].args[2:2:end]
    for i::UInt = eachindex(code)
        if (typeof(code[i]) == Expr)&&(code[i].head == :(=))
            if typeof(code[i].args[1]) != Symbol
                error("$(typeof(code[i].args[1])) $(code[i].args[1]) cannot be assigned a value")
            end
            scope[code[i].args[1]] = compute(code[i].args[2], scope; global_scope = global_scope, full_compute = true)
            code[i].args[2] = scope[code[i].args[1]]
        else
            code[i] = compute(code[i], scope; global_scope = global_scope, full_compute = true)
        end
    end

    return code[end]
end

macro dumple(code)
    dump(code)
end
# @dumple let r = 3, t = 5.4
#     r + t
# end
# c = 2.3
# println(@compute begin x = 2
#     r = 3 + 3
# end)