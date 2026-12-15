using DataGraphs: DataGraphs, DataGraph, EdgeDataView, VertexDataView, VertexEdgeDataTypes,
    edge_data, edge_data_type, underlying_graph, vertex_data, vertex_data_type
using Dictionaries: Dictionaries, AbstractDictionary, AbstractIndices, Dictionary,
    IndexError, Indices, dictionary, unset!
using Graphs: AbstractGraph, SimpleDiGraph, a_star, add_edge!, bfs_tree,
    connected_components, degree, dfs_tree, dijkstra_shortest_paths, dst, edges, edgetype,
    grid, has_edge, has_vertex, indegree, is_directed, ne, nv, outdegree, path_graph,
    rem_edge!, rem_vertex!, src, steiner_tree, vertices
using GraphsFlows: GraphsFlows
using NamedGraphs: NamedDiGraph, NamedEdge, NamedGraph, decoded_vertex, directed_graph,
    empty_graph, named_grid, named_path_graph, rename_vertices, similar_graph, subgraph,
    vertextype, ⊔
using Test: @test, @test_broken, @testset

# Every pair of distinct vertices has the same hash, and there is no `isless`.
struct CollidingVertex
    x::Int
end
Base.hash(::CollidingVertex, h::UInt) = hash(:CollidingVertex, h)

struct DirectedData
    src::Int
    dst::Int
end
function DataGraphs.reverse_data_direction(::AbstractGraph, data::DirectedData)
    return DirectedData(data.dst, data.src)
end

@testset "DataGraphs.jl" begin
    @eval module $(gensym())
    using DataGraphs: DataGraphs
    using Suppressor: @suppress
    using Test: @testset
    @testset "Examples" begin
        examples_path = joinpath(pkgdir(DataGraphs), "examples")
        @testset "Run examples: $filename" for filename in readdir(examples_path)
            if endswith(filename, ".jl")
                @suppress include(joinpath(examples_path, filename))
            end
        end
    end
    end

    @testset "Basics" begin
        g = named_grid(4)
        dg = DataGraph(g; vertex_data_type = String, edge_data_type = Symbol)
        @test !isassigned(dg, NamedEdge(1, 2))
        @test !isassigned(dg, 1 => 2)
        @test !isassigned(dg, NamedEdge(1 => 2))
        @test !isassigned(dg, 1 => 3)
        @test !isassigned(dg, 1)
        @test !isassigned(dg, 2)
        @test !isassigned(dg, 3)
        @test !isassigned(dg, 4)

        @test degree(g, 1) == 1
        @test indegree(g, 1) == 1
        @test outdegree(g, 1) == 1
        @test degree(g, 2) == 2
        @test indegree(g, 2) == 2
        @test outdegree(g, 2) == 2

        @test has_edge(dg, 1, 2)
        @test has_edge(dg, 1 => 2)
        @test !has_edge(dg, 1, 3)
        @test !has_edge(dg, 1 => 3)
        @test has_vertex(dg, 1)
        @test has_vertex(dg, 4)
        @test !has_vertex(dg, 0)
        @test !has_vertex(dg, 5)

        dg[1] = "V1"
        dg[2] = "V2"
        dg[3] = "V3"
        dg[4] = "V4"
        @test isassigned(dg, 1)
        @test isassigned(dg, 1.0)
        @test dg[1] == "V1"
        @test dg[2] == "V2"
        @test dg[3] == "V3"
        @test dg[4] == "V4"

        dg[1 => 2] = :E12
        dg[2 => 3] = :E23
        dg[NamedEdge(3, 4)] = :E34
        #@test isassigned(dg, (1, 2))
        @test isassigned(dg, NamedEdge(2, 3))
        @test isassigned(dg, NamedEdge(2.0, 3.0))
        @test isassigned(dg, 3 => 4)
        @test isassigned(dg, 3.0 => 4.0)
        @test dg[NamedEdge(1, 2)] == :E12
        @test dg[2 => 3] == :E23
        @test dg[3 => 4] == :E34

        # Regression test
        # g = NamedGraph([(1, 1), (1, (1, 1))])
        dg = DataGraph(NamedGraph([(1, 1), (1, (1, 1))]))
        dg[(1, 1) => (1, (1, 1))] = "X"
        @test dg[(1, 1) => (1, (1, 1))] == "X"

        vdata = map(v -> "V$v", Indices(1:4))
        edata =
            map(e -> "E$(src(e))$(dst(e))", Indices(NamedEdge.([1 => 2, 2 => 3, 3 => 4])))
        # TODO: Make a more compact constructor that directly accepts
        # vertex and edge data? Maybe `DataGraph(g; vertex_data=vdata, edge_data=edata)`
        # or `DataGraph(g; vertex_data=v -> "V$v", edge_data=e -> "E$(src(e))$(dst(e))")`.
        dg = DataGraph(g; vertex_data_type = eltype(vdata), edge_data_type = eltype(edata))
        for v in vertices(dg)
            dg[v] = vdata[v]
        end
        for e in edges(dg)
            dg[e] = edata[e]
        end

        @test dg[1] == "V1"
        @test dg[2] == "V2"
        @test dg[3] == "V3"
        @test dg[4] == "V4"
        @test dg[1 => 2] == "E12"
        @test dg[2 => 3] == "E23"
        @test dg[3 => 4] == "E34"

        @test DataGraph(g) isa DataGraph{Int, Any, Any, NamedGraph{Int}, NamedEdge{Int}}

        dg_uint16 = DataGraph{UInt16}(dg)
        @test dg_uint16 isa
            DataGraph{UInt16, String, String, NamedGraph{UInt16}, NamedEdge{UInt16}}
        @test vertextype(dg_uint16) === UInt16
        @test edgetype(dg_uint16) === NamedEdge{UInt16}
        @test vertex_data_type(dg_uint16) === String
        @test edge_data_type(dg_uint16) === String
        @test dg_uint16[1] == "V1"
        @test dg_uint16[2] == "V2"
        @test dg_uint16[3] == "V3"
        @test dg_uint16[4] == "V4"
        @test dg_uint16[1 => 2] == "E12"
        @test dg_uint16[2 => 3] == "E23"
        @test dg_uint16[3 => 4] == "E34"

        # Vertices with mixed types
        dg = DataGraph(NamedGraph(grid((4,)), [1, "X", 2, "Y"]))
        @test nv(dg) == 4
        @test ne(dg) == 3
        dg[1] = "vertex_1"
        dg["X"] = "vertex_X"
        dg[2] = "vertex_2"
        dg["Y"] = "vertex_Y"
        @test dg[1] == "vertex_1"
        @test dg["X"] == "vertex_X"
        @test dg[2] == "vertex_2"
        @test dg["Y"] == "vertex_Y"

        dg[1 => "X"] = "edge_1X"
        dg["X" => 2] = "edge_X2"
        dg[2 => "Y"] = "edge_2Y"
        @test dg[1 => "X"] == "edge_1X"
        @test dg["X" => 1] == "edge_1X"
        @test dg["X" => 2] == "edge_X2"
        @test dg[2 => "X"] == "edge_X2"
        @test dg[2 => "Y"] == "edge_2Y"
        @test dg["Y" => 2] == "edge_2Y"

        dg["X" => 1] = "edge_X1"
        dg[2 => "X"] = "edge_2X"
        dg["Y" => 2] = "edge_Y2"
        @test dg[1 => "X"] == "edge_X1"
        @test dg["X" => 1] == "edge_X1"
        @test dg["X" => 2] == "edge_2X"
        @test dg[2 => "X"] == "edge_2X"
        @test dg[2 => "Y"] == "edge_Y2"
        @test dg["Y" => 2] == "edge_Y2"
    end
    @testset "(un)directed graph" begin
        dg = DataGraph(named_path_graph(3))
        dg[1 => 2] = "edge_12"
        @test dg[1 => 2] == "edge_12"
        @test dg[2 => 1] == "edge_12"
        dg[2 => 1] = "edge_21"
        @test dg[1 => 2] == "edge_21"
        @test dg[2 => 1] == "edge_21"

        dg = DataGraph(named_path_graph(3))

        dg[1 => 2] = "edge_12"

        ddg = directed_graph(dg)
        @test !is_directed(dg)
        @test is_directed(ddg)
        @test isassigned(ddg, 1 => 2)
        @test isassigned(ddg, 2 => 1)
        @test ddg[1 => 2] == ddg[2 => 1]

        ddg[1 => 2] = "edge_12"
        ddg[2 => 1] = "edge_21"

        @test ddg[1 => 2] == "edge_12"
        @test ddg[2 => 1] == "edge_21"
    end

    @testset "Edge data orientation" begin
        @testset "Stored in the graph's orientation" begin
            dg = DataGraph(named_path_graph(3))
            dg[2 => 1] = "x"
            @test haskey(dg.edge_data, NamedEdge(1, 2))
            @test isassigned(dg, 1 => 2)
            @test isassigned(dg, NamedEdge(1.0, 2.0 + 0.0im))
            @test isassigned(dg, NamedEdge(2.0 + 0.0im, 1.0))
            @test dg[NamedEdge(1.0 + 0.0im, 2.0)] == "x"
            dg[1 => 2] = "y"
            @test length(dg.edge_data) == 1
            @test dg[2 => 1] == "y"
            rem_edge!(dg, NamedEdge(1, 2))
            @test isempty(dg.edge_data)
            @test !isassigned(dg, 2 => 1)
        end

        @testset "Stored in the orientation of `edges`" begin
            g = NamedGraph([3, 2, 1])
            add_edge!(g, 1 => 2)
            add_edge!(g, 2 => 3)
            dg = DataGraph(g)
            dg[1 => 2] = "a"
            dg[2 => 3] = "b"
            @test issetequal(keys(dg.edge_data), collect(edges(dg)))
            @test haskey(dg.edge_data, NamedEdge(2, 1))
            @test haskey(dg.edge_data, NamedEdge(3, 2))
        end

        @testset "Lookups after vertex removal" begin
            g = NamedGraph([1, 2, 3, 4])
            for e in [1 => 2, 2 => 3, 3 => 4, 2 => 4]
                add_edge!(g, e)
            end
            dg = DataGraph(g)
            for v in vertices(dg)
                dg[v] = v
            end
            for e in edges(dg)
                dg[e] = DirectedData(src(e), dst(e))
            end
            # Vertex 4 moves into the slot of vertex 1, which flips the orientation
            # `edges` gives its edges.
            rem_vertex!(dg, 1)
            @test issetequal(collect(edges(dg)), NamedEdge.([2 => 3, 4 => 3, 4 => 2]))
            @test length(dg.edge_data) == 3
            for (s, d) in [2 => 3, 3 => 4, 2 => 4]
                @test dg[s => d] == DirectedData(s, d)
                @test dg[d => s] == DirectedData(d, s)
            end
            dg[4 => 3] = DirectedData(4, 3)
            @test length(dg.edge_data) == 3
            @test dg[3 => 4] == DirectedData(3, 4)
        end

        @testset "Hash collisions" begin
            a, b, c = CollidingVertex.(1:3)
            dg = DataGraph(NamedGraph(path_graph(3), [a, b, c]))
            @test !isassigned(dg, a => b)
            dg[a => b] = "ab"
            dg[c => b] = "cb"
            @test isassigned(dg, a => b)
            @test isassigned(dg, b => a)
            @test dg[a => b] == "ab"
            @test dg[b => a] == "ab"
            @test dg[b => c] == "cb"
            @test dg[c => b] == "cb"
            dg[b => a] = "ba"
            @test dg[a => b] == "ba"
            @test length(dg.edge_data) == 2
            rem_edge!(dg, NamedEdge(b, a))
            @test !isassigned(dg, a => b)
            @test length(dg.edge_data) == 1
        end

        @testset "Directional data" begin
            dg = DataGraph(named_path_graph(3))
            dg[1 => 2] = DirectedData(1, 2)
            dg[3 => 2] = DirectedData(3, 2)
            @test dg[1 => 2] == DirectedData(1, 2)
            @test dg[2 => 1] == DirectedData(2, 1)
            @test dg[2 => 3] == DirectedData(2, 3)
            @test dg[3 => 2] == DirectedData(3, 2)
            dg[2 => 1] = DirectedData(2, 1)
            @test dg[1 => 2] == DirectedData(1, 2)
            @test length(dg.edge_data) == 2

            ddg = directed_graph(dg)
            @test ddg[1 => 2] == DirectedData(1, 2)
            @test ddg[2 => 1] == DirectedData(2, 1)
            @test ddg[3 => 2] == DirectedData(3, 2)
            @test ddg[2 => 3] == DirectedData(2, 3)

            dg = DataGraph(NamedDiGraph(3))
            add_edge!(dg, 1 => 2)
            dg[1 => 2] = DirectedData(1, 2)
            @test dg[1 => 2] == DirectedData(1, 2)
            @test !isassigned(dg, 2 => 1)
        end

        @testset "== across insertion orientations" begin
            g = named_path_graph(3)
            dg1 = DataGraph(g)
            dg1[1 => 2] = DirectedData(1, 2)
            dg1[2 => 3] = "b"
            dg2 = DataGraph(g)
            dg2[2 => 1] = DirectedData(2, 1)
            dg2[3 => 2] = "b"
            @test dg1 == dg2
            @test hash(dg1) == hash(dg2)
            dg2[2 => 1] = DirectedData(1, 2)
            @test dg1 != dg2
        end

        # `edges` lists these graphs' edges in opposite orientations.
        g1 = NamedGraph([1, 2, 3])
        add_edge!(g1, 1 => 2)
        add_edge!(g1, 2 => 3)
        g2 = NamedGraph([3, 2, 1])
        add_edge!(g2, 1 => 2)
        add_edge!(g2, 2 => 3)

        @testset "== across edge listing orientations" begin
            dg1 = DataGraph(g1)
            dg1[1 => 2] = DirectedData(1, 2)
            dg1[2 => 3] = DirectedData(2, 3)
            dg2 = DataGraph(g2)
            dg2[1 => 2] = DirectedData(1, 2)
            dg2[2 => 3] = DirectedData(2, 3)
            @test dg1 == dg2
            @test hash(dg1) == hash(dg2)
            dg2[3 => 2] = DirectedData(2, 3)
            @test dg1 != dg2
        end

        @testset "== across vertex orders" begin
            dg1 = DataGraph(g1)
            dg2 = DataGraph(g2)
            for v in 1:3
                dg1[v] = "V$v"
                dg2[v] = "V$v"
            end
            @test dg1 == dg2
            @test hash(dg1) == hash(dg2)
            dg2[1] = "X"
            @test dg1 != dg2
            dg2[1] = "V1"
            dg2[1 => 2] = "E12"
            @test dg1 != dg2
        end

        @testset "union across orientations" begin
            dg1 = DataGraph(g1)
            dg1[1 => 2] = DirectedData(1, 2)
            dg2 = DataGraph(g2)
            dg2[2 => 1] = DirectedData(2, 1)
            dg2[3 => 2] = DirectedData(3, 2)
            u = union(dg1, dg2)
            @test length(u.edge_data) == 2
            @test u[1 => 2] == DirectedData(1, 2)
            @test u[2 => 1] == DirectedData(2, 1)
            @test u[2 => 3] == DirectedData(2, 3)
            u = union(dg1, dg2; merge_edge_data = (x, y) -> (x, y))
            @test length(u.edge_data) == 2
            @test u[1 => 2] == (DirectedData(1, 2), DirectedData(1, 2))
        end
    end

    @testset "setindex! on an edge not in the graph" begin
        g = NamedDiGraph([1, 2, 3])
        add_edge!(g, 1 => 2)
        for dg in (DataGraph(named_path_graph(3)), DataGraph(g))
            # An edge with a vertex not in the graph.
            @test_throws IndexError dg[1 => 4] = "E14"
            @test_throws IndexError dg[4 => 1] = "E41"
            @test !has_vertex(dg, 4)
            @test !isassigned(dg, 1 => 4)
            # An edge between vertices of the graph is added.
            dg[1 => 3] = "E13"
            @test has_edge(dg, 1 => 3)
            @test dg[1 => 3] == "E13"
        end
    end

    @testset "rem_vertex! and rem_edge!" begin
        dg = DataGraph(named_path_graph(4))
        dg[2] = "V2"
        dg[2 => 3] = "E23"
        # Vertex 1 has no data and neither does its edge.
        @test rem_vertex!(dg, 1)
        @test !has_vertex(dg, 1)
        @test !rem_vertex!(dg, 1)
        # Vertex 3 has no data, one edge with data and one without.
        @test rem_vertex!(dg, 3)
        @test !has_vertex(dg, 3)
        @test isempty(dg.edge_data)
        @test dg[2] == "V2"

        dg = DataGraph(named_path_graph(3))
        @test rem_edge!(dg, NamedEdge(1, 2))
        @test !has_edge(dg, 1 => 2)
        @test !rem_edge!(dg, NamedEdge(1, 2))

        for (e_set, e_rem) in ((1 => 2, 1 => 2), (1 => 2, 2 => 1), (2 => 1, 1 => 2))
            dg = DataGraph(named_path_graph(3))
            dg[e_set] = "E"
            @test rem_edge!(dg, e_rem)
            @test !has_edge(dg, e_rem)
            @test !isassigned(dg, e_set)
            @test isempty(dg.edge_data)
            @test !rem_edge!(dg, e_rem)
        end
    end

    @testset "get and get! functions" begin
        g = named_grid(4)
        dg = DataGraph(g; vertex_data_type = String, edge_data_type = Symbol)

        # Test for vertices
        @test get(dg, 1, "default") == "default"
        @test !isassigned(dg, 1)

        @test get!(dg, 2, "default") == "default"
        @test isassigned(dg, 2)
        @test dg[2] == "default"

        # Test for edges
        @test get(dg, 1 => 2, :default) == :default
        @test !isassigned(dg, 1 => 2)

        @test get!(dg, 1 => 2, :default) == :default
        @test isassigned(dg, 1 => 2)
        @test dg[1 => 2] == :default
    end

    @testset "subgraph" begin
        dg = DataGraph(named_path_graph(4))
        dg[1] = "V1"
        dg[2] = "V2"
        dg[3] = "V3"
        dg[4] = "V4"
        dg[1 => 2] = "E12"
        dg[2 => 3] = "E23"
        dg[3 => 4] = "E34"
        sg = subgraph(dg, [2, 3, 4])
        @test nv(sg) == 3
        @test ne(sg) == 2
        @test !has_vertex(sg, 1)
        @test has_vertex(sg, 2)
        @test has_vertex(sg, 3)
        @test has_vertex(sg, 4)
        @test !has_edge(sg, 1 => 2)
        @test !has_edge(sg, 2 => 1)
        @test has_edge(sg, 2 => 3)
        @test has_edge(sg, 3 => 2)
        @test has_edge(sg, 3 => 4)
        @test has_edge(sg, 4 => 3)
        @test isnothing(get(sg, 1, nothing))
        @test sg[2] == "V2"
        @test sg[3] == "V3"
        @test sg[4] == "V4"
        @test isnothing(get(sg, 1 => 2, nothing))
        @test isnothing(get(sg, 2 => 1, nothing))
        @test sg[2 => 3] == "E23"
        @test sg[3 => 2] == "E23"
        @test sg[3 => 4] == "E34"
        @test sg[4 => 3] == "E34"
    end

    @testset "Constructors specifying vertex type" begin
        dg = DataGraph{Float64}(
            named_path_graph(4); vertex_data_type = String, edge_data_type = Symbol
        )
        @test nv(dg) == 4
        @test ne(dg) == 3
        @test edgetype(dg) === NamedEdge{Float64}
        @test vertextype(dg) === Float64
        @test vertex_data_type(dg) === String
        @test edge_data_type(dg) === Symbol
        @test issetequal(vertices(dg), Float64.(1:4))
        @test vertices(dg) isa AbstractIndices{Float64}
        @test eltype(vertices(dg)) === Float64
        @test has_edge(dg, 1.0 => 2.0)
        @test has_edge(dg, 2.0 => 3.0)
        @test has_edge(dg, 3.0 => 4.0)
        @test vertex_data(dg) isa AbstractDictionary{Float64, String}
        @test !any(k -> isassigned(vertex_data(dg), k), keys(vertex_data(dg)))
        @test keytype(vertex_data(dg)) === Float64
        @test eltype(vertex_data(dg)) === String
        @test edge_data(dg) isa AbstractDictionary{NamedEdge{Float64}, Symbol}
        @test !any(k -> isassigned(edge_data(dg), k), keys(edge_data(dg)))
        @test keytype(edge_data(dg)) === NamedEdge{Float64}
        @test eltype(edge_data(dg)) === Symbol
    end

    @testset "Disjoint unions" begin
        g = DataGraph(
            named_grid((2, 2));
            vertex_data_type = String,
            edge_data_type = String
        )

        for v in vertices(g)
            g[v] = "V$v"
        end
        for e in edges(g)
            g[e] = "E$e"
        end

        gg = g ⊔ g

        @test has_vertex(gg, ((1, 1), 1))
        @test has_vertex(gg, ((1, 1), 2))
        @test has_edge(gg, ((1, 1), 1) => ((1, 2), 1))
        @test has_edge(gg, ((1, 1), 2) => ((1, 2), 2))
        @test nv(gg) == 2nv(g)
        @test ne(gg) == 2ne(g)

        # TODO: Define `vcat`, `hcat`, `hvncat`?
        gg = [g; g]

        @test_broken has_vertex(gg, (1, 1))
        @test_broken has_vertex(gg, (2, 1))
        @test_broken has_vertex(gg, (3, 1))
        @test_broken has_vertex(gg, (4, 1))
        @test_broken has_edge(gg, (1, 1) => (1, 2))
        @test_broken has_edge(gg, (3, 1) => (3, 2))
        @test_broken nv(gg) == 2nv(g)
        @test_broken ne(gg) == 2ne(g)

        gg = [g;; g]

        @test_broken has_vertex(gg, (1, 1))
        @test_broken has_vertex(gg, (1, 2))
        @test_broken has_vertex(gg, (1, 3))
        @test_broken has_vertex(gg, (1, 4))
        @test_broken has_edge(gg, (1, 1) => (1, 2))
        @test_broken has_edge(gg, (1, 3) => (1, 4))
        @test_broken nv(gg) == 2nv(g)
        @test_broken ne(gg) == 2ne(g)
    end

    @testset "union" begin
        g1 = DataGraph(named_grid(4))
        g1[1] = ["A", "B", "C"]
        g1[1 => 2] = ["E", "F"]

        g2 = DataGraph(NamedGraph(5))
        add_edge!(g2, 1 => 5)
        g2[1] = ["C", "D", "E"]

        # Same as:
        # union(g1, g2; merge_data=(x, y) -> y)
        g = union(g1, g2)
        @test nv(g) == 5
        @test ne(g) == 4
        @test has_edge(g, 1 => 2)
        @test has_edge(g, 2 => 3)
        @test has_edge(g, 3 => 4)
        @test has_edge(g, 1 => 5)
        @test g[1] == ["C", "D", "E"]
        @test g[1 => 2] == ["E", "F"]

        g = union(g1, g2; merge_data = union)
        @test nv(g) == 5
        @test ne(g) == 4
        @test has_edge(g, 1 => 2)
        @test has_edge(g, 2 => 3)
        @test has_edge(g, 3 => 4)
        @test has_edge(g, 1 => 5)
        @test g[1] == ["A", "B", "C", "D", "E"]
        @test g[1 => 2] == ["E", "F"]
    end
    @testset "connected_components" begin
        g1 = named_path_graph(3)
        g2 = rename_vertices(v -> nv(g1) + v, g1)
        dg1 = DataGraph(g1)
        dg1[1] = "A1"
        dg1[2] = "B1"
        dg1[3] = "C1"
        dg1[1 => 2] = "A1" => "B1"
        dg1[2 => 3] = "B1" => "C1"
        dg2 = DataGraph(g2)
        dg2[4] = "A2"
        dg2[5] = "B2"
        dg2[6] = "C2"
        dg2[4 => 5] = "A2" => "B2"
        dg2[5 => 6] = "B2" => "C2"
        dg = union(dg1, dg2)
        comps = connected_components(dg)
        @test length(comps) == 2
        @test issetequal(comps[1], [1, 2, 3])
        @test issetequal(comps[2], [4, 5, 6])
    end
    @testset "reverse" begin
        g = DataGraph(NamedDiGraph(4))
        add_edge!(g, 1 => 2)
        add_edge!(g, 3 => 4)
        g[1 => 2] = :A
        g[3 => 4] = "X"
        rg = reverse(g)
        @test has_edge(rg, 2 => 1)
        @test has_edge(rg, 4 => 3)
        @test rg[2 => 1] == :A
        @test isassigned(rg, 2 => 1)
        @test !isassigned(rg, 1 => 2)
        @test rg[4 => 3] == "X"
        @test !isassigned(rg, 3 => 4)
        @test isassigned(rg, 4 => 3)
    end
    @testset "Tree traversal" begin
        g = DataGraph(named_grid(4))

        t = bfs_tree(g, 2)
        es = [2 => 1, 2 => 3, 3 => 4]
        @test underlying_graph(t) isa NamedDiGraph{Int}
        @test nv(t) == nv(g)
        @test ne(t) == nv(g) - 1
        @test all(e -> has_edge(t, e), es)

        t = dfs_tree(g, 2)
        @test underlying_graph(t) isa NamedDiGraph{Int}
        @test nv(t) == nv(g)
        @test ne(t) == nv(g) - 1
        @test all(e -> has_edge(t, e), es)

        g = DataGraph(named_grid((4, 2)))

        t = bfs_tree(g, (1, 1))
        es = [
            (1, 1) => (1, 2),
            (1, 1) => (2, 1),
            (2, 1) => (2, 2),
            (2, 1) => (3, 1),
            (3, 1) => (3, 2),
            (3, 1) => (4, 1),
            (4, 1) => (4, 2),
        ]
        @test underlying_graph(t) isa NamedDiGraph{Tuple{Int, Int}}
        @test nv(t) == nv(g)
        @test ne(t) == nv(g) - 1
        @test all(e -> has_edge(t, e), es)

        t = dfs_tree(g, (1, 1))
        es = [
            (1, 1) => (2, 1),
            (2, 1) => (3, 1),
            (3, 1) => (4, 1),
            (4, 1) => (4, 2),
            (4, 2) => (3, 2),
            (3, 2) => (2, 2),
            (2, 2) => (1, 2),
        ]
        @test underlying_graph(t) isa NamedDiGraph{Tuple{Int, Int}}
        @test nv(t) == nv(g)
        @test ne(t) == nv(g) - 1
        @test all(e -> has_edge(t, e), es)
    end
    @testset "dijkstra_shortest_paths" begin
        g = DataGraph(named_grid(4))
        ps = dijkstra_shortest_paths(g, [1])
        @test ps.dists == dictionary([1 => 0, 2 => 1, 3 => 2, 4 => 3])
        @test ps.parents == dictionary([1 => 1, 2 => 1, 3 => 2, 4 => 3])
        @test ps.pathcounts == dictionary([1 => 1.0, 2 => 1.0, 3 => 1.0, 4 => 1.0])
    end
    @testset "a_star" begin
        g = DataGraph(named_grid(4))
        path = a_star(g, 1, 3)
        @test path == NamedEdge.([1 => 2, 2 => 3])
    end
    @testset "steiner_tree" begin
        g = DataGraph(named_grid(5))
        t = steiner_tree(g, [2, 4])
        @test nv(t) == 3
        @test ne(t) == 2
    end
    @testset "GraphsFlows.mincut (vertextype=$(eltype(verts))" for verts in (
            [1, 2, 3, 4], ["A", "B", "C", "D"],
        )
        g = DataGraph(NamedGraph(path_graph(4), verts))
        part1, part2, flow = GraphsFlows.mincut(g, verts[1], verts[4])
        @test verts[1] ∈ part1
        @test verts[4] ∈ part2
        @test flow == 1
    end
    @testset "Indexing by decoded vertex" begin
        g = DataGraph(
            NamedGraph(path_graph(3), ["a", "b", "c"]);
            vertex_data_type = String,
            edge_data_type = Symbol
        )
        v1, v2, v3 = map(c -> decoded_vertex(g, c), 1:3)
        g[v1] = "v_a"
        g[v2] = "v_b"
        g[v3] = "v_c"
        g[v1 => v2] = :e_ab
        g[v2 => v3] = :e_bc
        @test g["a"] == "v_a"
        @test g["b"] == "v_b"
        @test g["c"] == "v_c"
        @test g["a" => "b"] === :e_ab
        @test g["b" => "a"] === :e_ab
        @test g["b" => "c"] === :e_bc
        @test g["c" => "b"] === :e_bc
        @test g[v1] == "v_a"
        @test g[v2] == "v_b"
        @test g[v3] == "v_c"
        @test g[v1 => v2] === :e_ab
        @test g[v2 => v1] === :e_ab
        @test g[v2 => v3] === :e_bc
        @test g[v3 => v2] === :e_bc
    end

    @testset "Data views" begin
        g = DataGraph(
            NamedGraph(path_graph(3), ["a", "b", "c"]);
            vertex_data_type = Int,
            edge_data_type = Float64
        )
        g["b"] = 2
        g["c"] = 3
        g["a" => "b"] = -1.0
        g["b" => "c"] = -2.0

        vdata = vertex_data(g)
        @test vdata isa VertexDataView

        @test keytype(VertexDataView(g)) === String
        @test eltype(VertexDataView(g)) === Int

        @test collect(keys(vdata)) == ["a", "b", "c"]

        @test haskey(vdata, "a")
        @test haskey(vdata, "b")
        @test haskey(vdata, "c")

        @test !isassigned(vdata, "a")
        @test isassigned(vdata, "b")
        @test isassigned(vdata, "c")

        @test_throws Dictionaries.IndexError vdata["a"]
        @test_throws Dictionaries.IndexError collect(vdata)

        g["a"] = 1
        vdata = vertex_data(g)
        @test collect(keys(vdata)) == collect(vertices(g))
        vdata["a"] = 4
        @test g["a"] == 4
        @test vdata["a"] == 4

        @test length(keys(EdgeDataView(g))) == 2
        @test keytype(EdgeDataView(g)) === NamedEdge{String}
        @test eltype(EdgeDataView(g)) === Float64

        edata = edge_data(g)
        @test edata["a" => "b"] == -1.0
        @test edata[edgetype(g)("b" => "c")] == -2.0

        vertex_data(g) .= dictionary(["b" => 2, "a" => 1, "c" => 3])
        @test collect(vertex_data(g)) == [1, 2, 3]

        edge_data(g) .= dictionary([("a" => "b") => 1, ("b" => "c") => 2])
        @test collect(edge_data(g)) == [1.0, 2.0]

        unset!(g.vertex_data, "b")
        @test !isassigned(g, "b")

        vertex_data(g) .= 4
        @test g["a"] == 4
        @test g["b"] == 4
        @test g["c"] == 4

        vdv = view(vertex_data(g), Indices(["a", "b"]))

        @test isassigned(vdv, "a")
        @test isassigned(vdv, "b")
        @test !isassigned(vdv, "c")
        @test_throws IndexError vdv["c"]

        view(vertex_data(g), Indices(["b", "a"])) .= Dictionary(["a", "b"], [1, 2])

        @test g["a"] == 1
        @test g["b"] == 2

        vdv["a"] = 2
        vdv["b"] = 1

        @test g["a"] == 2
        @test g["b"] == 1

        view(g, Indices(["b", "a"])) .= Dictionary(["a", "b"], [3, 4])

        @test g["a"] == 3
        @test g["b"] == 4

        unset!(g.edge_data, edgetype(g)("b" => "c"))
        @test !isassigned(g, "b" => "c")

        edge_data(g) .= 4
        @test g["a" => "b"] == 4.0
        @test g["b" => "c"] == 4.0

        edv = view(edge_data(g), Indices(["a" => "b", "b" => "c"]))

        @test isassigned(edv, "a" => "b")
        edv["a" => "b"] = 5.0
        @test g["a" => "b"] == 5.0
    end

    @testset "`similar_graph`" begin
        g = DataGraph(
            NamedGraph(path_graph(3), ["a", "b", "c"]);
            vertex_data_type = Int,
            edge_data_type = Float64
        )

        g["a"] = 1
        g["b"] = 2
        g["c"] = 3
        g["a" => "b"] = -1.0
        g["b" => "c"] = -2.0

        g2 = similar_graph(g)

        # Test that graph has no data.
        @test !isassigned(g2, "a")
        @test !isassigned(g2, "b")
        @test !isassigned(g2, "c")
        @test !isassigned(g2, "a" => "b")
        @test !isassigned(g2, "b" => "c")

        @test underlying_graph(g2) == underlying_graph(g)
        @test !(underlying_graph(g2) === underlying_graph(g))

        g2 = similar_graph(g, ["x", "y", "z", "w"])

        @test has_vertex(g2, "x")
        @test has_vertex(g2, "y")
        @test has_vertex(g2, "z")
        @test has_vertex(g2, "w")

        g_copy = copy(g)
        @test g_copy == g
        @test !(g_copy === g)

        g_copy = copyto!(similar_graph(g_copy), g)
        @test g_copy["a"] == 1
        @test g_copy["b"] == 2
        @test g_copy["c"] == 3
        @test g_copy["a" => "b"] == -1.0
        @test g_copy["b" => "c"] == -2.0

        g2 = similar_graph(g, ["u", "v"])
        @test similar_graph(g2) isa typeof(g)
        @test has_vertex(g2, "u")
        @test has_vertex(g2, "v")
        @test ne(g2) == 0

        g2 = similar_graph(g, VertexEdgeDataTypes(Float64, Int))
        @test has_vertex(g2, "a")
        @test has_edge(g2, "a" => "b")
        @test vertex_data_type(g2) === Float64
        @test edge_data_type(g2) === Int

        g2 = similar_graph(g, VertexEdgeDataTypes(String, Tuple), [:a, :b])
        @test vertex_data_type(g2) === String
        @test edge_data_type(g2) === Tuple
        @test has_vertex(g2, :a)
        @test has_vertex(g2, :b)
        @test ne(g2) == 0
    end
end
