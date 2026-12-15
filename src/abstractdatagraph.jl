using Dictionaries: Indices, set!, unset!
using Graphs: Graphs, AbstractEdge, IsDirected, a_star, add_edge!, add_vertex!, edges,
    indegree, induced_subgraph, ne, nv, outdegree, steiner_tree, vertices
using NamedGraphs: NamedGraphs, AbstractEdges, AbstractNamedGraph, AbstractVertices,
    NamedDiGraph, NamedGraph, Vertices, add_edges!, decoded_vertex, encoded_graph,
    encoded_graph_type, encoded_vertex, incident_edges, rem_edges, similar_graph,
    subgraph_edges, vertextype
using SimpleTraits: SimpleTraits, @traitfn, Not

struct VertexEdgeDataTypes{VD, ED}
    vertex_data_type::VD
    edge_data_type::ED
end

abstract type AbstractDataGraph{V, VD, ED} <: AbstractNamedGraph{V} end

vertex_data_type(::Type{<:AbstractGraph}) = Any
edge_data_type(::Type{<:AbstractGraph}) = Any

vertex_data_type(::Type{<:AbstractDataGraph{V, VD, ED}}) where {V, VD, ED} = VD
edge_data_type(::Type{<:AbstractDataGraph{V, VD, ED}}) where {V, VD, ED} = ED

# Minimal interface
# TODO: Define for `AbstractGraph` as a `DataGraphInterface`.
underlying_graph(::AbstractDataGraph) = not_implemented()

# `isassigned`
is_vertex_assigned(::AbstractDataGraph, vertex) = not_implemented()
is_edge_assigned(::AbstractDataGraph, edge) = not_implemented()

# `getindex`
get_vertex_data(::AbstractDataGraph, vertex) = not_implemented()
get_edge_data(::AbstractDataGraph, edge) = not_implemented()

# `setindex!`
set_vertex_data!(::AbstractDataGraph, data, vertex) = not_implemented()
set_edge_data!(::AbstractDataGraph, data, edge) = not_implemented()

# Quasi-derived interface; only required if inference fails

underlying_graph_type(T::Type{<:AbstractGraph}) = Base.promote_op(underlying_graph, T)

function get_vertices_data(g::AbstractGraph, vertices)
    return map(v -> getindex(g, v), Indices(vertices))
end
function get_edges_data(g::AbstractGraph, edges)
    return map(e -> getindex(g, e), Indices(edges))
end

vertex_data(dg::AbstractGraph) = VertexDataView(dg)
edge_data(dg::AbstractGraph) = EdgeDataView(dg)

function assigned_vertices(graph::AbstractGraph)
    return Indices(filter(v -> isassigned(graph, v), vertices(graph)))
end
function assigned_edges(graph::AbstractGraph)
    return Indices(filter(e -> isassigned(graph, e), edges(graph)))
end

Graphs.edgetype(graph::AbstractDataGraph) = edgetype(underlying_graph(graph))
function Graphs.edgetype(graph_type::Type{<:AbstractDataGraph})
    return edgetype(underlying_graph_type(graph_type))
end
function Graphs.is_directed(graph_type::Type{<:AbstractDataGraph})
    return Graphs.is_directed(underlying_graph_type(graph_type))
end

underlying_graph_type(graph::AbstractGraph) = typeof(underlying_graph(graph))
vertex_data_type(graph::AbstractGraph) = vertex_data_type(typeof(graph))
edge_data_type(graph::AbstractGraph) = edge_data_type(typeof(graph))

function NamedGraphs.encoded_graph_type(type::Type{<:AbstractDataGraph})
    return encoded_graph_type(underlying_graph_type(type))
end

function Base.copy(graph::AbstractDataGraph)
    copy_graph = similar_graph(graph)
    # Allow copies of graphs with undefined data.
    copyto!(copy_graph, graph, assigned_vertices(graph))
    copyto!(copy_graph, graph, assigned_edges(graph))
    return copy_graph
end

# Base method to specialize on.
function Base.copyto!(graph_dst::AbstractDataGraph, src, keys)
    for key in keys
        graph_dst[key] = src[key]
    end
    return graph_dst
end

function Base.copyto!(graph_dst::AbstractDataGraph, src)
    copyto!_datagraph(graph_dst, src)
    return graph_dst
end

# To prevent method ambiguities
function copyto!_datagraph(dst::AbstractDataGraph, src::AbstractDataGraph)
    if !issetequal(vertices(dst), vertices(src))
        throw(ArgumentError("destination and source graphs must have the same vertices"))
    end
    copyto!(dst, src, vertices(src))
    copyto!(dst, src, edges(src))
    return dst
end
function copyto!_datagraph(dst_graph::AbstractDataGraph, src)
    copyto!(dst_graph, src, keys(src))
    return dst_graph
end

# Graphs overloads
function Graphs.vertices(graph::AbstractDataGraph)
    return Graphs.vertices(underlying_graph(graph))
end
function Graphs.add_vertex!(graph::AbstractDataGraph, vertex)
    return Graphs.add_vertex!(underlying_graph(graph), vertex)
end

# Simple NamedGraphs overloads
NamedGraphs.encoded_graph(graph::AbstractDataGraph) = encoded_graph(underlying_graph(graph))
function NamedGraphs.encoded_vertex(graph::AbstractDataGraph, vertex)
    return encoded_vertex(underlying_graph(graph), vertex)
end
function NamedGraphs.decoded_vertex(graph::AbstractDataGraph, code::Integer)
    return decoded_vertex(underlying_graph(graph), code)
end

# These cannot be known abstractly.
NamedGraphs.directed_graph_type(::AbstractDataGraph) = not_implemented()
NamedGraphs.undirected_graph_type(::AbstractDataGraph) = not_implemented()

# Thase canot be implemented abstractly.
NamedGraphs.convert_vertextype(::Type, ::AbstractDataGraph) = not_implemented()

function Base.:(==)(dg1::AbstractDataGraph, dg2::AbstractDataGraph)
    underlying_graph(dg1) == underlying_graph(dg2) || return false
    # Dictionary `==` also requires the same order, so it is only a fast path: equal graphs
    # can list vertices and edges in a different order, and an undirected edge in either
    # orientation.
    vertex_data1 = assigned_vertex_data(dg1)
    vertex_data2 = assigned_vertex_data(dg2)
    if vertex_data1 != vertex_data2
        length(vertex_data1) == length(vertex_data2) || return false
        all(pairs(vertex_data1)) do (vertex, data)
            return isassigned(dg2, vertex) && dg2[vertex] == data
        end || return false
    end
    edge_data1 = assigned_edge_data(dg1)
    edge_data2 = assigned_edge_data(dg2)
    edge_data1 == edge_data2 && return true
    length(edge_data1) == length(edge_data2) || return false
    return all(pairs(edge_data1)) do (edge, data)
        return isassigned(dg2, edge) && dg2[edge] == data
    end
end

# Consistent with `==`, so vertex data is combined with a commutative sum. Edge data is
# left out since directional data differs between the two orientations an edge can be
# stored in. The graph itself is hashed with the `AbstractNamedGraph` method, which only
# needs vertices and neighbors, since not every data graph defines `underlying_graph`.
function Base.hash(graph::AbstractDataGraph, h::UInt)
    vertex_data_hash = zero(UInt)
    for vertex in vertices(graph)
        isassigned(graph, vertex) || continue
        vertex_data_hash += hash((vertex, graph[vertex]))
    end
    graph_hash = invoke(hash, Tuple{AbstractNamedGraph, UInt}, graph, h)
    return hash(vertex_data_hash, graph_hash)
end

# ============================ `similar_graph` (value domain) ============================ #

"""
    similar_graph(datagraph::AbstractDataGraph, D::Type)
    similar_graph(datagraph::AbstractDataGraph, D::Type, vertices)
    similar_graph(datagraph::AbstractDataGraph, D::VertexEdgeDataTypes)
    similar_graph(datagraph::AbstractDataGraph, D::VertexEdgeDataTypes, vertices)

Create an uninitialized data graph, similar to the provided `datagraph`, but with vertices
defined by `vertices` and a vertex and edge data type `D`. One may also provide separate
vertex and edge data types `VD` and `ED` by using the wrapper `VertexEdgeDataTypes(VD, ED)`.
If vertices are not provided, then the graph is constructed with the same vertices and edges
as the input graph.
"""

NamedGraphs.similar_graph(graph::AbstractDataGraph, D::Type) = similar_datagraph(graph, D)
function NamedGraphs.similar_graph(graph::AbstractDataGraph, D::VertexEdgeDataTypes)
    return similar_datagraph(graph, D)
end

function NamedGraphs.similar_graph(
        graph::AbstractDataGraph,
        vertices
    )
    VD = vertex_data_type(graph)
    ED = edge_data_type(graph)

    return similar_graph(graph, VertexEdgeDataTypes(VD, ED), vertices)
end

# Base case(s) (overload these if fallback not wanted).
function NamedGraphs.similar_graph(
        graph::AbstractDataGraph,
        D::Type,
        vertices
    )
    return similar_datagraph(graph, D, D, vertices)
end
function NamedGraphs.similar_graph(
        graph::AbstractDataGraph,
        D::VertexEdgeDataTypes,
        vertices
    )
    return similar_datagraph(graph, D.vertex_data_type, D.edge_data_type, vertices)
end

# Internal implementation functions,
function similar_datagraph(graph::AbstractGraph, D)
    new_graph = similar_graph(graph, D, vertices(graph))
    add_edges!(new_graph, edges(graph))

    return new_graph
end

@traitfn function similar_datagraph(
        graph::AbstractGraph::(!IsDirected),
        VD::Type,
        ED::Type,
        vertices
    )
    underlying_graph = similar_graph(NamedGraph, vertices)

    return DataGraph(underlying_graph; vertex_data_type = VD, edge_data_type = ED)
end
@traitfn function similar_datagraph(
        graph::AbstractGraph::IsDirected,
        VD::Type,
        ED::Type,
        vertices
    )
    underlying_graph = similar_graph(NamedDiGraph, vertices)

    return DataGraph(underlying_graph; vertex_data_type = VD, edge_data_type = ED)
end

@traitfn NamedGraphs.directed_graph(graph::AbstractDataGraph::IsDirected) = graph

reverse_data_direction(graph::AbstractGraph, data) = data

# Fallback to constructing a concrete `DataGraph`.
@traitfn function NamedGraphs.directed_graph(graph::AbstractDataGraph::(!IsDirected))
    underlying_digraph = similar_graph(NamedDiGraph, vertices(graph)) # edgeless

    VD = vertex_data_type(graph)
    ED = edge_data_type(graph)

    digraph = DataGraph(underlying_digraph; vertex_data_type = VD, edge_data_type = ED)

    for v in vertices(graph)
        # TODO: Only loop over `keys(vertex_data(graph))`
        if isassigned(graph, v)
            digraph[v] = graph[v]
        end
    end
    for e in edges(graph)
        # TODO: Only loop over `keys(edge_data(graph))`
        # TODO: Are these needed?
        add_edge!(digraph, e)
        add_edge!(digraph, reverse(e))
        if isassigned(graph, e)
            digraph[e] = graph[e]
            digraph[reverse(e)] = reverse_data_direction(graph, graph[e])
        end
    end
    return digraph
end

function NamedGraphs.rename_vertices(f::Function, graph::AbstractDataGraph)
    # Uses the two-argument `similar_graph` method so the new graph has correct vertex type
    renamed_vertices = map(f, vertices(graph))
    renamed_graph = similar_graph(graph, renamed_vertices)

    for vertex in vertices(graph)
        if isassigned(graph, vertex)
            renamed_graph[f(vertex)] = graph[vertex]
        end
    end

    for edge in edges(graph)
        renamed_edge = rename_vertices(f, edge)
        add_edge!(renamed_graph, renamed_edge)
        if isassigned(graph, edge)
            renamed_graph[renamed_edge] = graph[edge]
        end
    end

    return renamed_graph
end

function Base.reverse(graph::AbstractDataGraph)
    reversed_graph = rem_edges(graph, edges(graph))
    for e in edges(graph)
        add_edge!(reversed_graph, reverse(e))
        if isassigned(graph, e)
            reversed_graph[reverse(e)] = graph[e]
        end
    end
    return reversed_graph
end

function Graphs.merge_vertices(
        graph::AbstractDataGraph,
        merge_vertices;
        merge_data = (x, y) -> y,
        merge_vertex_data = merge_data,
        merge_edge_data = merge_data,
        kwargs...
    )
    return not_implemented()
end

function Graphs.merge_vertices!(
        graph::AbstractDataGraph,
        merge_vertices;
        merge_data = (x, y) -> y,
        merge_vertex_data = merge_data,
        merge_edge_data = merge_data,
        kwargs...
    )
    return not_implemented()
end

# Union the vertices and edges of the graphs and
# merge the vertex and edge metadata.
function Base.union(
        graph1::AbstractDataGraph,
        graph2::AbstractDataGraph;
        merge_data = (x, y) -> y,
        merge_vertex_data = merge_data,
        merge_edge_data = merge_data
    )
    underlying_graph_union = union(underlying_graph(graph1), underlying_graph(graph2))
    vertex_data_merge = mergewith(
        merge_vertex_data,
        assigned_vertex_data(graph1),
        assigned_vertex_data(graph2)
    )
    # Key both graphs' edge data by `graph1`'s stored orientation, so an undirected edge
    # shared by both isn't merged as two edges. Indexing in that orientation reverses the
    # data of `graph2` if needed.
    edge_keys1 = [stored_edge(graph1, edge) for edge in keys(assigned_edge_data(graph1))]
    edge_data1 = map(edge -> graph1[edge], Indices(edge_keys1))
    edge_keys2 =
        [
        something(stored_edge(graph1, edge), edge) for
            edge in keys(assigned_edge_data(graph2))
    ]
    edge_data2 = map(edge -> graph2[edge], Indices(edge_keys2))
    edge_data_merge = mergewith(merge_edge_data, edge_data1, edge_data2)
    # TODO: Convert to `promote_type(typeof(graph1), typeof(graph2))`
    return _DataGraph(underlying_graph_union, vertex_data_merge, edge_data_merge)
end

function Base.union(
        graph1::AbstractDataGraph,
        graph2::AbstractDataGraph,
        graph3::AbstractDataGraph,
        graphs_tail::AbstractDataGraph...;
        kwargs...
    )
    return union(union(graph1, graph2; kwargs...), graph3, graphs_tail...; kwargs...)
end

function Graphs.rem_vertex!(graph::AbstractDataGraph, vertex)
    return Graphs.rem_vertex!(underlying_graph(graph), vertex)
end
function Graphs.rem_edge!(graph::AbstractDataGraph, edge)
    return Graphs.rem_edge!(underlying_graph(graph), edge)
end

function map_vertex_data(f, graph::AbstractGraph; vertices = nothing)
    new_graph = copy(graph)
    vs = isnothing(vertices) ? Graphs.vertices(graph) : vertices
    for v in vs
        new_graph[v] = f(graph[v])
    end
    return new_graph
end

function map_edge_data(f, graph::AbstractGraph; edges = nothing)
    new_graph = copy(graph)
    es = isnothing(edges) ? Graphs.edges(graph) : edges
    for e in es
        if isassigned(graph, e)
            new_graph[e] = f(graph[e])
        end
    end
    return new_graph
end

function map_data(f, graph::AbstractGraph; vertices = nothing, edges = nothing)
    graph = map_vertex_data(f, graph; vertices)
    return map_edge_data(f, graph; edges)
end

Base.get!(graph::AbstractDataGraph, key, default) = get!(() -> default, graph, key)
function Base.get!(default::Base.Callable, graph::AbstractDataGraph, key)
    if isassigned(graph, key)
        return graph[key]
    else
        return graph[key] = default()
    end
end
Base.get(graph::AbstractDataGraph, key, default) = get(() -> default, graph, key)
function Base.get(default::Base.Callable, graph::AbstractDataGraph, key)
    if isassigned(graph, key)
        return graph[key]
    else
        return default()
    end
end

function NamedGraphs.induced_subgraph_from_vertices(graph::AbstractDataGraph, subvertices)
    subgraph, vlist = similar_induced_subgraph(graph, subvertices)

    for v in vertices(subgraph)
        if isassigned(graph, v)
            subgraph[v] = graph[v]
        end
    end
    for e in edges(subgraph)
        if isassigned(graph, e)
            subgraph[e] = graph[e]
        end
    end

    # TODO: It would be nice to have `copyto!(subgraph, graph)` do the above.

    return subgraph, vlist
end

function similar_induced_subgraph(graph::AbstractDataGraph, subvertices)
    underlying_subgraph, vlist = induced_subgraph(underlying_graph(graph), subvertices)

    VD = vertex_data_type(graph)
    ED = edge_data_type(graph)

    subgraph = DataGraph(underlying_subgraph; vertex_data_type = VD, edge_data_type = ED)

    return subgraph, vlist
end

# ======================================= printing ======================================= #

function Base.show(io::IO, mime::MIME"text/plain", graph::AbstractDataGraph)
    println(io, "$(typeof(graph)) with $(nv(graph)) vertices:")
    show(io, mime, vertices(graph))
    println(io, "\n")
    println(io, "and $(ne(graph)) edge(s):")
    for e in edges(graph)
        show(io, mime, e)
        println(io)
    end
    println(io)
    println(io, "with vertex data:")
    show(io, mime, vertex_data(graph))
    println(io)
    println(io)
    println(io, "and edge data:")
    show(io, mime, edge_data(graph))
    return nothing
end

Base.show(io::IO, graph::AbstractDataGraph) = show(io, MIME"text/plain"(), graph)
