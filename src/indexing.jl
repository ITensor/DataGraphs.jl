using Dictionaries: AbstractIndices, getindices
using Graphs: dst, has_vertex, is_directed, src
using NamedGraphs: AbstractEdges, AbstractGraphIndices, AbstractVertices, encoded_vertex,
    subgraph, to_graph_index

# ====================================== getindex ======================================= #

NamedGraphs.get_graph_index(graph::AbstractDataGraph, index) = get_index_data(graph, index)
# If unknown, treat like  single vertex
get_index_data(graph::AbstractGraph, vertex) = _get_index_data(graph, vertex)

# _get_index_data exists to avoid method ambiguity when overloading get_index_data
function _get_index_data(graph::AbstractGraph, vertex)
    isassigned(graph, vertex) || throw(IndexError("Vertex $vertex not assigned"))
    return get_vertex_data(graph, vertex)
end
function _get_index_data(graph::AbstractGraph, edge::AbstractEdge)
    edge = edgetype(graph)(edge)
    stored = stored_edge(graph, edge)
    isnothing(stored) && throw(IndexError("Edge $edge not assigned"))
    data = get_edge_data(graph, stored)
    return stored == edge ? data : reverse_data_direction(graph, data)
end

# The orientation the data of `edge` is stored under, or `nothing` if it has no data.
# Undirected edge data is looked up in both orientations, since removing a vertex shifts
# vertex codes and can flip the orientation `edges(graph)` gives an edge stored earlier.
function stored_edge(graph::AbstractGraph, edge)
    is_edge_assigned(graph, edge) && return edge
    is_directed(graph) && return nothing
    is_edge_assigned(graph, reverse(edge)) && return reverse(edge)
    return nothing
end

# New undirected edge data is stored in the orientation `edges(graph)` lists the edge,
# which follows vertex codes.
function insertion_edge(graph::AbstractGraph, edge)
    if !(has_vertex(graph, src(edge)) && has_vertex(graph, dst(edge)))
        throw(IndexError("Graph does not contain the vertices of edge $edge"))
    end
    is_directed(graph) && return edge
    is_ordered = encoded_vertex(graph, src(edge)) <= encoded_vertex(graph, dst(edge))
    return is_ordered ? edge : reverse(edge)
end

# For graphs that store edge data in an `edge_data` dictionary.
function unset_edge_data!(graph::AbstractGraph, edge)
    stored = stored_edge(graph, edge)
    isnothing(stored) || delete!(graph.edge_data, stored)
    return graph
end

# ====================================== isassigned ====================================== #

function Base.isassigned(graph::AbstractDataGraph, index)
    return isassigned_datagraph(graph, to_graph_index(graph, index))
end

isassigned_datagraph(graph::AbstractGraph, ind) = is_graph_index_assigned(graph, ind)
function isassigned_datagraph(graph::AbstractGraph, inds::AbstractGraphIndices)
    return all(ind -> isassigned(graph, ind), inds)
end

function is_graph_index_assigned(graph::AbstractGraph{V}, vertex) where {V}
    return is_vertex_assigned(graph, convert(V, vertex))
end

function is_graph_index_assigned(graph::AbstractGraph, edge::AbstractEdge)
    return !isnothing(stored_edge(graph, edgetype(graph)(edge)))
end

# ====================================== setindex! ======================================= #

function Base.setindex!(graph::AbstractDataGraph, data, index)
    setindex!_datagraph(graph, data, to_graph_index(graph, index))
    return graph
end

function setindex!_datagraph(graph::AbstractGraph, data, vertex)
    set_index_data!(graph, data, vertex)
    return graph
end

function setindex!_datagraph(graph::AbstractGraph, data, edge::AbstractEdge)
    edge = edgetype(graph)(edge)
    stored = @something(stored_edge(graph, edge), insertion_edge(graph, edge))
    stored_data = stored == edge ? data : reverse_data_direction(graph, data)
    set_index_data!(graph, stored_data, stored)
    return graph
end

function setindex!_datagraph(graph::AbstractGraph, val, vertices::AbstractVertices)
    return set_indices_data!(graph, val, vertices)
end
function setindex!_datagraph(graph::AbstractGraph, val, edges::AbstractEdges)
    return set_indices_data!(graph, val, edges)
end

function set_index_data!(g::AbstractGraph, val, vertex)
    if !has_vertex(g, vertex)
        add_vertex!(g, vertex)
    end
    set_vertex_data!(g, val, vertex)
    return g
end
function set_index_data!(g::AbstractGraph, val, edge::AbstractEdge)
    if !has_edge(g, edge)
        add_edge!(g, edge)
    end
    set_edge_data!(g, val, edge)
    return g
end

function set_indices_data!(g::AbstractGraph, val, vertices::AbstractVertices)
    set_vertices_data!(g, val, vertices)
    return g
end
function set_indices_data!(g::AbstractGraph, val, edges::AbstractEdges)
    set_edges_data!(g, val, edges)
    return g
end
function set_vertices_data!(g::AbstractGraph, val, vertices)
    for v in vertices
        g[v] = val[v]
    end
    return g
end
function set_edges_data!(g::AbstractGraph, val, edges)
    for e in edges
        g[e] = val[e]
    end
    return g
end

# ======================================== Other ========================================= #

# Support syntax `g[1, 2] = g[(1, 2)]`
function Base.getindex(graph::AbstractDataGraph, i1, i2, i...)
    return graph[(i1, i2, i...)]
end

# Support syntax `g[1, 2] = g[(1, 2)]`
function Base.setindex!(graph::AbstractDataGraph, x, i1, i2, i...)
    graph[(i1, i2, i...)] = x
    return graph
end

# ====================================== getindices ====================================== #

function Dictionaries.getindices(graph::AbstractDataGraph, inds::Indices)
    return map(ind -> graph[ind], inds)
end

# ========================================= view ========================================= #

Base.view(graph::AbstractDataGraph, inds::Indices) = view(vertex_data(graph), inds)
Base.view(graph::AbstractDataGraph, inds::Indices{<:Pair}) = view(edge_data(graph), inds)
function Base.view(graph::AbstractDataGraph, inds::Indices{<:AbstractEdge})
    return view(edge_data(graph), inds)
end
