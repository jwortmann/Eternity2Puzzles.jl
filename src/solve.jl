"""
    SimpleBacktrackingSearch()
    SimpleBacktrackingSearch(; seed::Int=1, slip_array::Vector{Int}=[])

A simple backtracking search that can be used with arbitrary board sizes. Pre-placed pieces
on the board are considered to be additional constraints for a valid solution. This search
algorithm places pieces one after another onto the board and backtracks if no more matching
piece can be placed. The implementation favours flexibility over maximum performance.

# Examples

```julia-repl
julia> puzzle = Eternity2Puzzle(:clue1)
6×6 Eternity2Puzzle with 0 pieces:
...

julia> solve!(puzzle; alg=SimpleBacktrackingSearch())
6×6 Eternity2Puzzle with 36 pieces, 60 matching edge pairs and 0 errors:
  36/1   7/1  23/1  31/1  12/1  26/2
  25/0  35/3   4/3  29/2  27/1  22/2
  16/0   8/1   2/1   6/2   1/1  18/2
  10/0  30/3  32/1  24/2   3/0  13/2
  20/0  33/2   9/1  19/1   5/2  17/2
  34/0  21/3  11/3  15/3  28/3  14/3
```
"""
@kwdef struct SimpleBacktrackingSearch <: Eternity2Solver
    seed::Int = 1
    slip_array::Vector{Int} = Int[]
end

struct RotatedPiece2
    number::Int
    rotation::Int
    top::UInt8
    right::UInt8
    invalid_joins::Int
end

Broadcast.broadcastable(x::RotatedPiece2) = Ref(x)


function solve!(puzzle::Eternity2Puzzle, solver::SimpleBacktrackingSearch)
    @info "Solver parameters" seed=solver.seed slip_array=Tuple(solver.slip_array)
    Random.seed!(solver.seed)

    nrows, ncols = size(puzzle)
    npieces = size(puzzle.pieces, 1)
    ncolors = border_color = length(unique(puzzle.pieces))
    maxdepth = nrows * ncols

    @assert npieces >= nrows * ncols "Number of pieces is incompatible with the board dimensions"

    pieces, frame_colors_range, inner_colors_range = remap_piece_colors(puzzle)

    frame_colors = length(frame_colors_range)
    inner_colors = length(inner_colors_range)

    fixed_pieces = count(!iszero, puzzle.board)
    symmetries = symmetry_factor(puzzle)

    @info "Puzzle properties" frame_colors inner_colors fixed_pieces symmetries

    if fixed_pieces == nrows * ncols
        @warn "Puzzle already solved. Use reset! to clear the puzzle board."
        return
    end

    available = FixedSizeVector{Bool}(undef, npieces)
    fill!(available, true)
    available[filter(!iszero, puzzle.board .>> 2)] .= false

    constraints = NTuple{2, UInt8}[(0x00, 0x00)]
    rowcol = FixedSizeVector{NTuple{4, Int}}(undef, maxdepth)
    depth = fixed_pieces + 1
    for row = nrows:-1:1, col = 1:ncols
        iszero(puzzle.board[row, col]) || continue
        top = 0x00
        right = 0x00
        if row > 1
            piece, rotation = puzzle[row-1, col]
            if !iszero(piece)
                top = pieces[piece, mod1(1 - rotation, 4)]
            end
        end
        if col < ncols
            piece, rotation = puzzle[row, col+1]
            if !iszero(piece)
                right = pieces[piece, mod1(2 - rotation, 4)]
            end
        end
        constraint = findfirst(isequal((top, right)), constraints)
        if isnothing(constraint)
            push!(constraints, (top, right))
            constraint = length(constraints)
        end
        rowcol[depth] = (row, col+1, constraint, count(<=(depth), solver.slip_array))
        depth += 1
    end
    nconstraints = length(constraints)

    candidates_table = [RotatedPiece2[] for _ in 1:ncolors+1, _ in 1:ncolors+1, _ in 1:nconstraints]
    for (piece, piece_colors) in enumerate(eachrow(pieces))
        if !available[piece] continue end
        for rotation = 0:3
            bottom, left, top, right = circshift(piece_colors, rotation)
            for (constraint, (t, r)) in enumerate(constraints)
                # Check whether piece candidate satisfies the constraints from adjacent pieces
                # TODO if invalid joins are allowed, also consider candidates that don't satisfy
                # the constraints but set the corresponding number of invalid joins
                if (top != t > 0) || (right != r > 0) continue end
                # Piece candidates with 0 invalid joins
                push!(candidates_table[bottom, left, constraint], RotatedPiece2(piece, rotation, top, right, 0))
                if !isempty(solver.slip_array)
                    # Piece candidates with 1 invalid join
                    if left in inner_colors_range
                        for l in inner_colors_range
                            if l == left continue end
                            push!(candidates_table[bottom, l, constraint], RotatedPiece2(piece, rotation, top, right, 1))
                        end
                    end
                    if bottom in inner_colors_range
                        for b in inner_colors_range
                            if b == bottom continue end
                            push!(candidates_table[b, left, constraint], RotatedPiece2(piece, rotation, top, right, 1))
                        end
                    end
                    # Piece candidates with 2 invalid joins
                    if left in inner_colors_range && bottom in inner_colors_range
                        for l in inner_colors_range
                            if l == left continue end
                            for b in inner_colors_range
                                if b == bottom continue end
                                push!(candidates_table[b, l, constraint], RotatedPiece2(piece, rotation, top, right, 2))
                            end
                        end
                    end
                end
            end
        end
    end

    for idx in eachindex(IndexCartesian(), candidates_table)
        selected_candidates = candidates_table[idx]
        n = length(selected_candidates)
        if n > 1
            bottom = idx[1]
            left = idx[2]
            # Filter out rotationally symmetric individual piece candidates
            for k = n:-1:1
                p = selected_candidates[k]
                if p.top == bottom && p.right == left && p.rotation > ifelse(bottom == left, 0, 1)
                    deleteat!(selected_candidates, k)
                end
            end
            Random.shuffle!(selected_candidates)
            # Sort by number of invalid joins, in order to prefer pieces that match best.
            # Note that the random order from the shuffle is preserved between candidates
            # with the same number of invalid joins.
            sort!(selected_candidates; by=x->x.invalid_joins)
        end
    end

    ncandidates = mapreduce(length, +, candidates_table)
    @info "Pieces lookup table" ncandidates

    candidates = FixedSizeVector{RotatedPiece2}(undef, ncandidates)
    index_table = FixedSizeArray{UnitRange{Int}}(undef, ncolors+1, ncolors+1, nconstraints)
    idx = 1
    for constraint = 1:nconstraints, left = 1:ncolors+1, bottom = 1:ncolors+1
        start_idx = idx
        for candidate in candidates_table[bottom, left, constraint]
            candidates[idx] = candidate
            idx += 1
        end
        end_idx = idx - 1
        index_table[bottom, left, constraint] = start_idx:end_idx
    end

    board = FixedSizeMatrix{RotatedPiece2}(undef, nrows+1, ncols+1)
    empty_square = RotatedPiece2(0, 0, 0x00, 0x00, 0)
    edge_border = RotatedPiece2(0, 0, border_color, border_color, 0)
    corner_border = RotatedPiece2(0, 0, border_color+1, border_color+1, 0)
    board[1, 1] = corner_border
    board[nrows, 1] = corner_border
    board[nrows+1, 2] = corner_border
    board[nrows+1, ncols+1] = corner_border
    board[2:nrows-1, 1] .= edge_border
    board[nrows+1, 3:ncols] .= edge_border
    for col = 1:ncols, row = 1:nrows
        piece, rotation = puzzle[row, col]
        if iszero(piece)
            board[row, col+1] = empty_square
        else
            top = pieces[piece, mod1(3 - rotation, 4)]
            right = pieces[piece, 4 - rotation]
            board[row, col+1] = RotatedPiece2(piece, rotation, top, right, 0)
        end
    end

    idx_state = FixedSizeVector{UnitRange{Int}}(undef, maxdepth)
    invalid_joins = FixedSizeVector{Int}(undef, maxdepth)
    fill!(invalid_joins, 0)

    depth = fixed_pieces + 1
    best_depth = fixed_pieces
    current_invalid_joins = 0
    row, col, constraint, max_invalid_joins = rowcol[depth]
    idx_range = index_table[board[row+1, col].top, board[row, col-1].right, constraint]

    nodes = zeros(Int, maxdepth)
    nodes[1:fixed_pieces] .= 1
    solutions = 0

    _print_progress(puzzle; clear=false)

    @inbounds while true
        @label next
        for idx in idx_range
            candidate = candidates[idx]
            if !available[candidate.number] continue end
            if current_invalid_joins + candidate.invalid_joins > max_invalid_joins
                # Piece candidates are sorted by number of invalid joins, i.e. all folling
                # candidates are also not allowed
                break
            end
            current_invalid_joins += candidate.invalid_joins
            board[row, col] = candidate
            nodes[depth] += 1
            if depth > best_depth
                best_depth = depth
                for col = 1:ncols, row = 1:nrows
                    piece = board[row, col+1]
                    puzzle.board[row, col] = piece.number << 2 | piece.rotation
                end
                _print_progress(puzzle, sum(nodes))
                if depth == maxdepth
                    @info "Solution found after $(sum(nodes)) nodes"
                    return
                end
            end
            available[candidate.number] = false
            idx_state[depth] = idx+1:idx_range.stop
            invalid_joins[depth] = current_invalid_joins
            depth += 1
            row, col, constraint, max_invalid_joins = rowcol[depth]
            idx_range = index_table[board[row+1, col].top, board[row, col-1].right, constraint]
            @goto next
        end
        depth -= 1
        if depth == fixed_pieces
            @warn "Search finished with no valid solution found after $(sum(nodes)) nodes"
            return
        end
        row, col = rowcol[depth]
        available[board[row, col].number] = true
        idx_range = idx_state[depth]
        current_invalid_joins = invalid_joins[depth]
    end
end


############################################################################################


# Represents a pre-rotated piece candidate for the lookup table
@kwdef struct RotatedPiece
    number::Int = 0        # Piece number
    rotation::Int = 0      # Quarter-rotations in clockwise direction
    top::UInt8 = 0         # Color number of the top side
    left::UInt8 = 0        # Color number of the left side
    invalid_joins::Int = 0 # Number of mismatched edges (bottom and right sides): 0 or 1 or 2
end

Broadcast.broadcastable(x::RotatedPiece) = Ref(x)


"""
    ExhaustiveBacktrackingSearch()
    ExhaustiveBacktrackingSearch(; score::Int)

An exhaustive backtracking search that can be used with arbitrary board sizes. Pre-placed
pieces on the board are considered to be additional constraints for a valid solution. If the
`score` argument is provided, the algorithm searches for partial solutions with at least the
given score, where invalid inner joins are allowed anywhere on the board. Joins between
frame pieces must always match correctly.

# Examples

Find all solutions to a random 6x6-puzzle:
```julia-repl
julia> puzzle = Eternity2Puzzle(6, 6);

julia> reset!(puzzle);

julia> solve!(puzzle; alg=ExhaustiveBacktrackingSearch())
```
"""
@kwdef struct ExhaustiveBacktrackingSearch <: Eternity2Solver
    score::Int = 0
end


function solve!(puzzle::Eternity2Puzzle, solver::ExhaustiveBacktrackingSearch)
    nrows, ncols = size(puzzle)
    max_score = 2 * nrows * ncols - nrows - ncols  # Total number of joins on the board
    @assert solver.score >= 0 "Invalid score $(solver.score), must not be negative"
    @assert solver.score <= max_score "Invalid score $(solver.score), maximum possible score for this puzzle is $max_score"
    max_invalid_joins = solver.score == 0 ? 0 : max_score - solver.score
    npieces = size(puzzle.pieces, 1)
    @assert npieces >= nrows * ncols "Number of pieces is incompatible with the board dimensions"
    maxdepth = nrows * ncols
    pieces, frame_colors_range, inner_colors_range = remap_piece_colors(puzzle)
    frame_colors = length(frame_colors_range)
    inner_colors = length(inner_colors_range)
    ncolors = frame_colors + inner_colors
    fixed_pieces = count(!iszero, puzzle.board)
    symmetries = symmetry_factor(puzzle)
    @info "Puzzle properties" frame_colors inner_colors fixed_pieces symmetries
    if fixed_pieces == nrows * ncols
        @warn "Puzzle already solved. Use the `reset!` function to clear the puzzle board."
        return
    end
    available_pieces = FixedSizeVector{Bool}(undef, npieces)
    fill!(available_pieces, true)
    available_pieces[filter(!iszero, puzzle.board .>> 2)] .= false
    square_info, candidates, index_table = _prepare_candidates_table_with_constraints(puzzle, max_invalid_joins)
    # Prepare board with pre-placed pieces and with an additional row/column at the bottom
    # and right sides for the constraints of the frame pieces
    board = FixedSizeMatrix{RotatedPiece}(undef, nrows+1, ncols+1)
    for col = 1:ncols, row = 1:nrows
        piece, rotation = puzzle[row, col]
        if !iszero(piece)
            top = pieces[piece, mod1(3 - rotation, 4)]
            left = pieces[piece, mod1(2 - rotation, 4)]
            board[row, col] = RotatedPiece(piece, rotation, top, left, 0)
        end
    end
    board[nrows+1, 1] = RotatedPiece(top=ncolors+2)
    board[nrows+1, 2:ncols-1] .= RotatedPiece(top=ncolors+1)
    board[nrows+1, ncols] = RotatedPiece(top=ncolors+2)
    board[1, ncols+1] = RotatedPiece(left=ncolors+2)
    board[2:nrows-1, ncols+1] .= RotatedPiece(left=ncolors+1)
    board[nrows, ncols+1] = RotatedPiece(left=ncolors+2)
    # State vector which holds the current candidate index for each search depth
    backtracking_state = FixedSizeVector{Int}(undef, maxdepth)
    fill!(backtracking_state, 1)
    depth = fixed_pieces + 1
    current_invalid_joins = 0
    row, col, constraint_id = square_info[depth]
    idx = index_table[board[row+1, col].top, board[row, col+1].left, constraint_id]
    nodes = zeros(Int, maxdepth)
    nodes[1:fixed_pieces] .= 1
    progress_bar = MiniProgressBar(max=1000, header="Progress", color=:cyan)
    @inbounds while true
        candidate = candidates[idx]
        candidate_number = candidate.number
        if iszero(candidate_number) || current_invalid_joins + candidate.invalid_joins > max_invalid_joins
            # Piece candidates are sorted by number of invalid joins, i.e. all following
            # candidates are also not allowed
            depth -= 1
            if depth == fixed_pieces
                break
            end
            row, col, constraint_id = square_info[depth]
            piece = board[row, col]
            available_pieces[piece.number] = true
            current_invalid_joins -= piece.invalid_joins
            idx = backtracking_state[depth]
            continue
        end
        idx += 1
        if !available_pieces[candidate_number]
            continue
        end
        nodes[depth] += 1
        backtracking_state[depth] = idx
        if depth == maxdepth
            update_progress!(progress_bar, candidates, backtracking_state)
            continue
        end
        board[row, col] = candidate
        available_pieces[candidate_number] = false
        current_invalid_joins += candidate.invalid_joins
        depth += 1
        row, col, constraint_id = square_info[depth]
        idx = index_table[board[row+1, col].top, board[row, col+1].left, constraint_id]
    end
    end_progress(stdout, progress_bar)
    @info "Search finished with $(nodes[maxdepth]) solutions after $(sum(nodes)) nodes"
    @info "Nodes per depth" nodes=Tuple(nodes)
    @info "Nodes (cumulated sum)" nodes=Tuple(cumsum(nodes))
end


function _prepare_candidates_table_with_constraints(puzzle::Eternity2Puzzle, max_invalid_joins::Int)
    nrows, ncols = size(puzzle)
    pieces, frame_colors_range, inner_colors_range = remap_piece_colors(puzzle)
    frame_colors = length(frame_colors_range)
    inner_colors = length(inner_colors_range)
    ncolors = frame_colors + inner_colors
    square_info = FixedSizeVector{NTuple{3, Int}}(undef, nrows * ncols)
    depth = count(!iszero, puzzle.board) + 1
    # Handle constraints from pre-placed pieces on adjacent squares
    constraints = NTuple{2, UInt8}[(0x00, 0x00)]
    # Search order: rowscan starting from the bottom-right corner
    for row = nrows:-1:1, col = ncols:-1:1
        # Skip squares with pre-placed pieces
        if !iszero(puzzle.board[row, col])
            continue
        end
        # By convention color 0 means no constraint (adjacent square is empty)
        top_edge_color = 0x00
        left_edge_color = 0x00
        if row > 1
            # Constraint for the top edge
            piece, rotation = puzzle[row-1, col]
            if !iszero(piece)
                top_edge_color = pieces[piece, mod1(1 - rotation, 4)]
            end
        end
        if col > 1
            # Constraint for the left edge
            piece, rotation = puzzle[row, col-1]
            if !iszero(piece)
                left_edge_color = pieces[piece, 4-rotation]
            end
        end
        constraint = (top_edge_color, left_edge_color)
        constraint_id = findfirst(isequal(constraint), constraints)
        if isnothing(constraint_id)
            push!(constraints, constraint)
            constraint_id = length(constraints)
        end
        square_info[depth] = (row, col, constraint_id)
        depth += 1
    end
    nconstraints = length(constraints)
    # Generate table of piece candidates for each combination of bottom/right edge color and constraint ID
    fixed_pieces = filter(!iszero, puzzle.board .>> 2)
    candidates_table = [RotatedPiece[] for _ in 1:ncolors+2, _ in 1:ncolors+2, _ in 1:nconstraints]
    for (piece, piece_colors) in enumerate(eachrow(pieces))
        if piece in fixed_pieces
            continue
        end
        for rotation = 0:3
            bottom, left, top, right = circshift(piece_colors, rotation)
            for (constraint_id, (t, l)) in enumerate(constraints)
                # Check whether piece candidate satisfies the constraints from adjacent pre-placed pieces
                violated_constraints = (top != t != 0) + (left != l != 0)
                if violated_constraints == 0
                    # Piece candidates with 0 invalid joins
                    push!(candidates_table[bottom, right, constraint_id], RotatedPiece(piece, rotation, top, left, 0))
                    if max_invalid_joins > 0
                        # Piece candidates with 1 invalid join
                        if bottom in inner_colors_range  # No invalid joins between frame pieces allowed
                            for b in inner_colors_range
                                if b == bottom
                                    continue
                                end
                                push!(candidates_table[b, right, constraint_id], RotatedPiece(piece, rotation, top, left, 1))
                            end
                        end
                        if right in inner_colors_range  # No invalid joins between frame pieces allowed
                            for r in inner_colors_range
                                if r == right
                                    continue
                                end
                                push!(candidates_table[bottom, r, constraint_id], RotatedPiece(piece, rotation, top, left, 1))
                            end
                        end
                        # Piece candidates with 2 invalid joins
                        if max_invalid_joins > 1 && bottom in inner_colors_range && right in inner_colors_range
                            for b in inner_colors_range, r in inner_colors_range
                                if b == bottom || r == right
                                    continue
                                end
                                push!(candidates_table[b, r, constraint_id], RotatedPiece(piece, rotation, top, left, 2))
                            end
                        end
                    end
                elseif max_invalid_joins > 0
                    if violated_constraints == 1
                        push!(candidates_table[bottom, right, constraint_id], RotatedPiece(piece, rotation, top, left, 1))
                        if bottom in inner_colors_range
                            for b in inner_colors_range
                                if b == bottom
                                    continue
                                end
                                push!(candidates_table[b, right, constraint_id], RotatedPiece(piece, rotation, top, left, 2))
                            end
                        end
                        if right in inner_colors_range
                            for r in inner_colors_range
                                if r == right
                                    continue
                                end
                                push!(candidates_table[bottom, r, constraint_id], RotatedPiece(piece, rotation, top, left, 2))
                            end
                        end
                    elseif max_invalid_joins > 1
                        push!(candidates_table[bottom, right, constraint_id], RotatedPiece(piece, rotation, top, left, 2))
                        if max_invalid_joins > 2
                            if bottom in inner_colors_range
                                for b in inner_colors_range
                                    if b == bottom
                                        continue
                                    end
                                    push!(candidates_table[b, right, constraint_id], RotatedPiece(piece, rotation, top, left, 3))
                                end
                            end
                            if right in inner_colors_range
                                for r in inner_colors_range
                                    if r == right
                                        continue
                                    end
                                    push!(candidates_table[bottom, r, constraint_id], RotatedPiece(piece, rotation, top, left, 3))
                                end
                            end
                            if max_invalid_joins > 3 && bottom in inner_colors_range && right in inner_colors_range
                                for b in inner_colors_range, r in inner_colors_range
                                    if b == bottom || r == right
                                        continue
                                    end
                                    push!(candidates_table[b, r, constraint_id], RotatedPiece(piece, rotation, top, left, 4))
                                end
                            end
                        end
                    end
                end
            end
        end
    end
    for idx in eachindex(IndexCartesian(), candidates_table)
        selected_candidates = candidates_table[idx]
        if length(selected_candidates) > 1
            Random.shuffle!(selected_candidates)
            if max_invalid_joins > 0
                # Sort by number of invalid joins, in order to try better matching pieces first
                sort!(selected_candidates; by=piece->piece.invalid_joins)
            end
        end
    end
    # Convert the lookup table into a flat array of piece candidates and another table which
    # holds the indices into that array
    maxindex = 1 + mapreduce(length, +, candidates_table) + mapreduce(!isempty, +, candidates_table)
    candidates = FixedSizeVector{RotatedPiece}(undef, maxindex)
    candidates[1] = RotatedPiece()
    index_table = FixedSizeArray{Int}(undef, ncolors+2, ncolors+2, nconstraints)
    idx = 2
    for bottom = 1:ncolors+2, right = 1:ncolors+2, constraint_id = 1:nconstraints
        matching_candidates = candidates_table[bottom, right, constraint_id]
        if isempty(matching_candidates)
            index_table[bottom, right, constraint_id] = 1
        else
            index_table[bottom, right, constraint_id] = idx
            for candidate in matching_candidates
                candidates[idx] = candidate
                idx += 1
            end
            # Add a special marker to signalize the end of the candidates sequence for this square
            candidates[idx] = RotatedPiece()
            idx += 1
        end
    end
    return square_info, candidates, index_table
end


############################################################################################


"""
    E2BacktrackingSearch(target_score::Int, seed::Int)

A backtracking algorithm for the original Eternity II puzzle that searches for arrangements
with a high number of matching edges, controlled by the `target_score` parameter.
"""
@kwdef struct E2BacktrackingSearch <: Eternity2Solver
    target_score::Int = 470
    seed::Int = 1
end


function solve!(puzzle::Eternity2Puzzle, solver::E2BacktrackingSearch)
    nrows, ncols = size(puzzle.board)
    npieces = size(puzzle.pieces, 1)

    @assert nrows == ncols == 16 "Incompatible board size"
    @assert npieces == 256 "Wrong number of pieces"
    @assert puzzle["I8"] == (139, 2) "Mandatory starter-piece not on square I8"
    @assert 450 <= solver.target_score <= 478 "Target score must be between 450 and 478"

    maximum_score = 480  # 2 * nrows * ncols - nrows - ncols

    @info "Parameters" solver.target_score solver.seed
    Random.seed!(solver.seed)

    # ============================== Phase 0: initialization ===============================

    # Remap the colors to consecutive numbers starting from 1, so that they can be used as
    # array indices.
    pieces, frame_colors, inner_colors = remap_piece_colors(puzzle)
    ncolors = length(frame_colors) + length(inner_colors)

    # Lookup table with the colors of the top and right edges for all pieces and rotations.
    colors = FixedSizeMatrix{UInt8}(undef, npieces << 2 | 3, 2)
    colors[0x0001, :] .= ncolors + 1  # Special value for the edge pieces
    colors[0x0002, :] .= ncolors + 2  # Special value for the corner pieces
    for (piece, piece_colors) in enumerate(eachrow(pieces)), rotation = 0:3, side = 3:4
        colors[piece << 2 | rotation, side - 2] = piece_colors[mod1(side - rotation, 4)]
    end

    STARTER_PIECE_BOTTOM_COLOR = puzzle.pieces[139, 3]
    STARTER_PIECE_LEFT_COLOR = puzzle.pieces[139, 4]

    path = ["I8", "P1", "P2", "O1", "O2", "P3", "O3", "N1", "N2", "N3", "P4", "O4", "N4", "M1", "M2", "M3", "M4", "P5", "O5", "N5", "M5", "L1", "L2", "L3", "L4", "L5", "P6", "O6", "N6", "M6", "L6", "K1", "K2", "K3", "K4", "K5", "K6", "P7", "O7", "N7", "M7", "L7", "K7", "J1", "J2", "J3", "J4", "J5", "J6", "J7", "P8", "O8", "N8", "M8", "L8", "K8", "J8", "I1", "I2", "I3", "I4", "I5", "I6", "I7", "P9", "P10", "P11", "P12", "P13", "P14", "P15", "P16", "O9", "O10", "O11", "O12", "O13", "O14", "O15", "O16", "N9", "N10", "N11", "N12", "N13", "N14", "N15", "N16", "M9", "M10", "M11", "M12", "M13", "M14", "M15", "M16", "L9", "L10", "L11", "L12", "L13", "L14", "L15", "L16", "K9", "K10", "K11", "K12", "K13", "K14", "K15", "K16", "J9", "J10", "J11", "J12", "J13", "J14", "J15", "J16", "I9", "I10", "I11", "I12", "I13", "I14", "I15", "I16", "H1", "H2", "H3", "H4", "H5", "H6", "H7", "H8", "H9", "H10", "H11", "H12", "H13", "H14", "H15", "H16", "G1", "G2", "G3", "G4", "G5", "G6", "G7", "G8", "G9", "G10", "G11", "G12", "G13", "G14", "G15", "G16", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "F13", "F14", "F15", "F16", "E1", "E2", "E3", "E4", "E5", "E6", "E7", "E8", "E9", "E10", "E11", "E12", "E13", "E14", "E15", "E16", "D1", "C1", "B1", "A1", "D2", "C2", "B2", "A2", "D3", "C3", "B3", "A3", "D4", "C4", "B4", "A4", "D5", "C5", "B5", "A5", "D6", "C6", "B6", "A6", "D7", "C7", "B7", "A7", "D8", "C8", "B8", "A8", "D9", "C9", "B9", "A9", "D10", "C10", "B10", "A10", "D11", "C11", "B11", "A11", "D12", "C12", "B12", "A12", "D13", "C13", "B13", "A13", "D14", "D15", "D16", "C14", "B14", "A14", "C15", "C16", "B15", "A15", "B16", "A16"]

    @assert length(path) == 256

    # Colors which should be eliminated early
    prioritized_colors = _prioritized_colors(puzzle)
    # prioritized_colors = [5, 7, 20]  # 94 pieces, 122 sides total
    # prioritized_colors = [5, 8, 9]   # 94 pieces, 120 sides total, 3 sides already part of the starter-piece

    prioritized_sides = vec(count(in(prioritized_colors), puzzle.pieces; dims=2))
    fixed_pieces = filter(!iszero, puzzle.board) .>> 2
    preplaced_prioritized_sides = count(in(prioritized_colors), puzzle.pieces[fixed_pieces, :])
    required_prioritized_sides = sum(prioritized_sides) + div(solver.target_score, 10) - 54

    # Parameters for the amount of allowed errors dependent on the number of placed pieces
    K = maximum_score - solver.target_score; B = 0.24; M = 224; nu = 3.8

    # Add one more row/column at the bottom and the right edge of the board, filled with
    # only the border color. Then the side color constraints for the pieces on row/column 16
    # can be obtained by indexing the 17th row/column and without the need to have a special
    # case for these edge pieces in the code. Furthermore, a different border color value is
    # assigned to the border sides of the corner pieces. This automatically prevents the
    # corner pieces from being placed at the non-corner positions of the frame and ensures
    # that only corner pieces are considered for the corner positions, without the need for
    # special cases for the corner positions within the loops.
    board = FixedSizeMatrix{UInt16}(undef, nrows+1, ncols+1)
    fill!(board, 0x0002)
    board[nrows+1, 3:ncols] .= 0x0001  # non-corner sides bottom frame pieces
    board[2:nrows-1, 1] .= 0x0001  # non-corner sides left frame pieces
    available = FixedSizeVector{Bool}(undef, npieces)  # tracks which pieces are already placed on the board
    fill!(available, true)
    state = FixedSizeVector{NTuple{4, Int}}(undef, 256)  # stores the current state for each level in the search tree

    node_count = 0  # counts the total number of placed pieces, i.e. half of the loop iterations
    restarts = 0
    best_score = 0

    # Precompute the row/column position for each search depth, as well as the amount of
    # required placed sides with the prioritized colors (for the first half) and allowed
    # errors (for the second half)
    board_position = FixedSizeVector{NTuple{3, Int}}(undef, 256)
    for depth = 2:128
        row, col = _parse_position(path[depth])
        min_placed_sides = floor(Int, clamp((required_prioritized_sides + 300)/(1 + exp(-0.02 * (depth + 22))) - 280, 0, required_prioritized_sides))
        board_position[depth] = (row, col + 1, min_placed_sides)
    end
    for depth = 129:256
        row, col = _parse_position(path[depth])
        max_errors = floor(Int, (K + 1)/(1 + exp(-B * (depth - M - K)))^(1/nu))
        board_position[depth] = (row, col + 1, max_errors)
    end

    slip_array = findall(>(0), diff(last.(board_position[129:256]))) .+ 130
    @info "Heuristics" prioritized_colors=Tuple(prioritized_colors) slip_array=Tuple(slip_array)

    _print_progress(puzzle; clear=false)

    while best_score - 32 < solver.target_score

        # ======================== Phase 1: bottom half of the board =======================

        # In this phase the bottom half of the board is filled with pieces in such a way
        # that an unequal color distribution is created, i.e. try to eliminate certain
        # colors early so that the remaining pieces for the upper half fit together better.
        # The pieces from the bottom half are then considered to be fixed, which allows to
        # eliminate them from the lookup tables for the candidate pieces of the second
        # phase. The backtracking search in phase 1 continues until a higher depth is
        # reached, to ensure that at least a required amount of pieces can be placed without
        # errors.

        @label restart

        board[1:nrows, 2:ncols+1] .= 0x0000
        board[9, 9] = 139 << 2 | 2  # Starter-piece
        fill!(available, true)
        available[139] = false

        placed_sides = preplaced_prioritized_sides
        candidates, index_table = _prepare_candidates_table(pieces, inner_colors, ncolors, available; prioritized_sides)

        depth = 2
        last_restart = node_count

        row, col, min_placed_sides = board_position[depth]
        left = colors[board[row, col-1], 2]
        bottom = colors[board[row+1, col], 1]
        start_index, end_index, _ = index_table[left, bottom]

        @inbounds while depth < slip_array[1]
            piece_found = false
            for idx = start_index:end_index
                value = candidates[idx]
                piece = value >> 2
                available[piece] || continue
                piece_sides = prioritized_sides[piece]
                placed_sides + piece_sides >= min_placed_sides || continue
                if (row, col) == (10, 9)
                    pieces[piece, mod1(3 - value & 3, 4)] == STARTER_PIECE_BOTTOM_COLOR || continue
                elseif (row, col) == (9, 8)
                    pieces[piece, 4 - value & 3] == STARTER_PIECE_LEFT_COLOR || continue
                end
                board[row, col] = value
                available[piece] = false
                state[depth] = (idx + 1, end_index, placed_sides, 0)
                placed_sides += piece_sides
                depth += 1
                node_count += 1
                row, col, min_placed_sides = board_position[depth]
                left = colors[board[row, col-1], 2]
                bottom = colors[board[row+1, col], 1]
                start_index, end_index, _ = index_table[left, bottom]
                piece_found = true
                break
            end
            if !piece_found
                # Usually it shouldn't take very long to fill the first half of the board,
                # but sometimes this phase can get stuck for a long time while searching
                # for a valid arrangement with the prioritized colors. In that case it is
                # better to restart this phase, which is done here if the number of visited
                # nodes exceed 1e10.
                depth -= 1
                if depth == 1
                    error("Could not fill bottom half with prioritized colors")
                elseif node_count - last_restart > 10_000_000_000
                    restarts += 1
                    _print_progress(puzzle, node_count, restarts)
                    @goto restart
                end
                row, col, min_placed_sides = board_position[depth]
                available[board[row, col] >> 2] = true
                start_index, end_index, placed_sides, _ = state[depth]
            end
        end

        # ========================= Phase 2: top half of the board =========================

        # Now the pieces on the bottom half of the board are fixed and the lookup table is
        # recomputed with only the remaining pieces. During this phase it is allowed to
        # place a piece even if there is one mismatched side (error), provided that the
        # total amount of errors is smaller than an upper bound, which depends on the number
        # of placed pieces.

        fill!(available, true)
        board[1:8, 2:17] .= 0x0000
        available[filter(!iszero, board .>> 2)] .= false

        # Note that for this phase the order of the candidates doesn't matter, because all
        # of them are tried exhaustively before the search is restarted.
        candidates, index_table = _prepare_candidates_table(pieces, inner_colors, ncolors, available; shuffle=false, allow_errors=true)

        depth = 129

        row, col, max_errors = board_position[depth]
        left = colors[board[row, col-1], 2]
        bottom = colors[board[row+1, col], 1]
        start_index, end_index1, end_index2 = index_table[left, bottom]
        errors = 0

        # This is the main backtracking loop; it should be as fast as possible, i.e. avoid
        # allocations, function calls and unnecessary operations.
        @inbounds while depth >= 129
            @label next_iter
            for idx = start_index:end_index2
                value = candidates[idx]
                piece = value >> 2
                available[piece] || continue
                board[row, col] = value
                available[piece] = false
                state[depth] = (idx+1, end_index1, end_index2, errors)
                node_count += 1
                if idx > end_index1
                    errors += 1
                elseif 2 * depth > best_score + errors
                    best_score = 2 * depth - errors  # The actual score is 32 lower, but we can ignore the constant
                    puzzle.board[:, :] = board[1:nrows, 2:ncols+1]
                    _print_progress(puzzle, node_count, restarts)
                    depth == 256 && return
                end
                depth += 1
                row, col, max_errors = board_position[depth]
                left = colors[board[row, col-1], 2]
                bottom = colors[board[row+1, col], 1]
                start_index, end_index1, end_index2 = index_table[left, bottom]
                if errors == max_errors
                    end_index2 = end_index1
                end
                @goto next_iter
            end
            depth -= 1
            row, col, max_errors = board_position[depth]
            available[board[row, col] >> 2] = true
            start_index, end_index1, end_index2, errors = state[depth]
        end
        restarts += 1
        _print_progress(puzzle, node_count, restarts)
    end

    nothing
end


# Edge colors which should be eliminated early during the search. Returns a vector of three
# colors, with one of the frame colors 1..5 that occurs least often on the corner pieces
# (to prevent that some of the corner pieces are never used in the last side of the frame),
# and two inner colors 6..22 that result in the smallest number of pieces containing these
# three colors (so that the colors can be eliminated by using fewer pieces).
function _prioritized_colors(puzzle::Eternity2Puzzle)
    frame_colors, inner_colors = _get_colors(puzzle)
    corner_pieces = findall(isequal(2), vec(count(iszero, puzzle.pieces; dims=2)))
    c1 = argmin(color -> count(isequal(color), puzzle.pieces[corner_pieces, :]), frame_colors)
    domain = [(c2, c3) for (idx, c2) in enumerate(inner_colors[1:end-1]) for c3 = inner_colors[idx+1:end]]
    c2, c3 = argmin(c -> count(any(in((c1, c[1], c[2])), puzzle.pieces; dims=2)), domain)
    return Int[c1, c2, c3]
end


# Precompute a lookup table to quickly obtain the piece candidates which satisfy given color
# constraints for the right side (first index) and bottom side (second index). Note that
# mismatched colors between the frame pieces (color numbers 1 to 5) are not allowed, because
# there are only 5 different frame colors (4 if one color was already eliminated), so the
# frame pieces are expected to tile relatively well.
function _prepare_candidates_table(
    pieces::AbstractMatrix{UInt8},
    inner_colors::UnitRange{Int},
    ncolors::Int,
    available::AbstractVector{Bool};
    prioritized_sides::Vector{Int} = Int[],
    shuffle::Bool = true,
    allow_errors::Bool = false
)
    # For the second phase (top half of the board) we don't need to consider the edge border
    # color and corner border color for the bottom side in the lookup table.
    bottom_colors = allow_errors ? ncolors : ncolors + 2
    candidates_table = [UInt16[] for _ in 1:ncolors+2, _ in 1:bottom_colors, _ in 1:2]

    for (piece, colors) in enumerate(eachrow(pieces))
        available[piece] || continue
        for rotation = 0:3
            value = piece << 2 | rotation
            bottom = colors[mod1(1 - rotation, 4)]
            left = colors[mod1(2 - rotation, 4)]
            if allow_errors
                bottom > ncolors && continue
                push!(candidates_table[left, bottom, 1], value)
                # Consider pieces with one wrong color, except for the frame colors (frame
                # should always match exactly).
                if left in inner_colors
                    for idx in inner_colors
                        idx == left && continue
                        push!(candidates_table[idx, bottom, 2], value)
                    end
                end
                if bottom in inner_colors
                    for idx in inner_colors
                        idx == bottom && continue
                        push!(candidates_table[left, idx, 2], value)
                    end
                end
            else
                push!(candidates_table[left, bottom, 1], value)
            end
        end
    end

    prioritized_pieces = findall(!iszero, prioritized_sides)
    has_prioritized_pieces = !isempty(prioritized_pieces)

    for idx in eachindex(candidates_table)
        len = length(candidates_table[idx])
        len > 1 || continue
        if shuffle
            Random.shuffle!(candidates_table[idx])
        end
        if has_prioritized_pieces
            for i = 2:len
                if candidates_table[idx][i] >> 2 in prioritized_pieces
                    pushfirst!(candidates_table[idx], popat!(candidates_table[idx], i))
                end
            end
        end
    end

    # The array of piece candidate lists is converted to a vector holding all candidates and
    # an index table with the start and end indices into this vector. Furthermore the
    # inexact matches for given color constraints are ordered directly after the exact
    # matches to improve memory locality. The tuple values of the index table are the start
    # index, the end index for the exactly matching pieces, and the end index for the partly
    # matching pieces.
    candidates = FixedSizeVector{UInt16}(undef, mapreduce(length, +, candidates_table))
    index_table = FixedSizeMatrix{NTuple{3, Int}}(undef, ncolors+2, bottom_colors)
    idx = 1
    for left = 1:ncolors+2, bottom = 1:bottom_colors
        idx1 = idx
        for candidate in candidates_table[left, bottom, 1]
            candidates[idx] = candidate
            idx += 1
        end
        idx2 = idx - 1
        for candidate in candidates_table[left, bottom, 2]
            candidates[idx] = candidate
            idx += 1
        end
        idx3 = idx - 1
        index_table[left, bottom] = (idx1, idx2, idx3)
    end

    return candidates, index_table
end


############################################################################################


"""
A backtracking search using pre-computed 2x2 compound pieces for the original Eternity II
puzzle.
"""
@kwdef struct E2BacktrackingSearch2x2 <: Eternity2Solver
    seed::Int = 1
end

""" 2x2 compound piece with a fixed rotation. """
struct CompoundPiece
    top::Int
    right::Int
    pieces_bitmask::UInt256
    pieces::NTuple{4, UInt16}
end

Broadcast.broadcastable(x::CompoundPiece) = Ref(x)


function solve!(puzzle::Eternity2Puzzle, solver::E2BacktrackingSearch2x2)
    @assert size(puzzle.board) == (16, 16) "This algorithm is only compatible with boad size 16x16"
    @assert puzzle["I8"] == (139, 2) "Expected starter-piece on square I8"
    @assert size(puzzle.pieces, 1) == 256 "This algorithm is only compatible with the original Eternity II pieces"

    pieces, frame_colors, inner_colors = remap_piece_colors(puzzle)

    @assert length(frame_colors) == 5 "This algorithm is only compatible with the original Eternity II pieces"
    @assert length(inner_colors) == 17 "This algorithm is only compatible with the original Eternity II pieces"

    @info "Parameters" solver.seed
    Random.seed!(solver.seed)

    # Number of border edges for each piece
    border_edges = vec(count(iszero, puzzle.pieces; dims=2))

    # Piece numbers of the corner, edge and inner pieces
    corner_pieces = findall(isequal(2), border_edges)  # 1:4
    edge_pieces = findall(isequal(1), border_edges)    # 5:60
    inner_pieces = findall(iszero, border_edges)       # 61:256

    # Exclude the pre-placed starter-piece from the list of inner pieces
    filter!(!isequal(139), inner_pieces)

    # compound_colors_unsorted = [0 0 0 0 0 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 0 0; 0 0 0 0 0 18 19 20 21 22 23 24 25 26 27 28 29 30 31 32 33 34 0 0; 0 0 0 0 0 35 36 37 38 39 40 41 42 43 44 45 46 47 48 49 50 51 0 0; 0 0 0 0 0 52 53 54 55 56 57 58 59 60 61 62 63 64 65 66 67 68 0 0; 0 0 0 0 0 69 70 71 72 73 74 75 76 77 78 79 80 81 82 83 84 85 0 0; 86 87 88 89 90 91 92 93 94 95 96 97 98 99 100 101 102 103 104 105 106 107 0 0; 108 109 110 111 112 113 114 115 116 117 118 119 120 121 122 123 124 125 126 127 128 129 0 0; 130 131 132 133 134 135 136 137 138 139 140 141 142 143 144 145 146 147 148 149 150 151 0 0; 152 153 154 155 156 157 158 159 160 161 162 163 164 165 166 167 168 169 170 171 172 173 0 0; 174 175 176 177 178 179 180 181 182 183 184 185 186 187 188 189 190 191 192 193 194 195 0 0; 196 197 198 199 200 201 202 203 204 205 206 207 208 209 210 211 212 213 214 215 216 217 0 0; 218 219 220 221 222 223 224 225 226 227 228 229 230 231 232 233 234 235 236 237 238 239 0 0; 240 241 242 243 244 245 246 247 248 249 250 251 252 253 254 255 256 257 258 259 260 261 0 0; 262 263 264 265 266 267 268 269 270 271 272 273 274 275 276 277 278 279 280 281 282 283 0 0; 284 285 286 287 288 289 290 291 292 293 294 295 296 297 298 299 300 301 302 303 304 305 0 0; 306 307 308 309 310 311 312 313 314 315 316 317 318 319 320 321 322 323 324 325 326 327 0 0; 328 329 330 331 332 333 334 335 336 337 338 339 340 341 342 343 344 345 346 347 348 349 0 0; 350 351 352 353 354 355 356 357 358 359 360 361 362 363 364 365 366 367 368 369 370 371 0 0; 372 373 374 375 376 377 378 379 380 381 382 383 384 385 386 387 388 389 390 391 392 393 0 0; 394 395 396 397 398 399 400 401 402 403 404 405 406 407 408 409 410 411 412 413 414 415 0 0; 416 417 418 419 420 421 422 423 424 425 426 427 428 429 430 431 432 433 434 435 436 437 0 0; 438 439 440 441 442 443 444 445 446 447 448 449 450 451 452 453 454 455 456 457 458 459 0 0; 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 460 461; 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 0 461 0]

    # Table with compound color IDs, sorted by frequency of 2x2 blocks, but ignoring the
    # contribution from the 2x2 blocks which contain the starter-piece. There are in total
    # 17*17 + 5*17 + 17*5 = 459 compound inner colors, plus the border colors for the edge
    # blocks and for the corner blocks.
    compound_colors = [
           0   0   0   0   0  31 140  85  63 137 102  88 130  62 159  74 133 109  97 169 115 128   0   0
           0   0   0   0   0  13  11   2  94 117  25  60 155   3 168 108 114 111  46  91 121 149   0   0
           0   0   0   0   0 136  21  28  20  10  52  90  64   8  24  40 106  41   5  70  67  16   0   0
           0   0   0   0   0 152  44  57  56 123 100 151 150  33   1 110 157 112  39  23   6 163   0   0
           0   0   0   0   0  42 125 126  99 132 145 144  92 160  59 129  80 164 156  26 119 127   0   0
          18 103  50 134  55 229 176 192 228 364 378 224 391 294 197 253 425 239 213 295 271 347   0   0
          75  43  89 167 143 174 371 172 207 238 219 317 306 297 417 267 237 272 266 220 376 283   0   0
           9  77  34   7  72 206 195 268 185 375 431 186 180 373 232 307 243 211 321 234 406 233   0   0
          35  82 120 154 118 212 235 173 226 287 215 304 299 314 178 179 424 262 171 326 227 411   0   0
          95  79 113 131  81 419 275 315 281 305 412 448 368 242 241 420 278 445 273 342 292 377   0   0
          36 107 105 165 122 264 276 309 339 439 434 350 444 388 366 415 450 421 257 413 416 432   0   0
         138  96 141  51 146 312 319 199 208 418 427 254 344 216 296 430 356 310 320 340 446 458   0   0
          65  53  87 170  84 256 252 357 374 367 337 454 362 380 204 203 402 435 218 397 259 423   0   0
          15  48  45  38  98 363 341 447 182 308 453 329 303 392 221 194 429 214 255 381 316 345   0   0
          29 101  12 142  61 177 190 181 230 382 311 291 403 301 198 285 231 284 298 318 336 348   0   0
          22  86  58 139  17 387 222 244 280 286 399 436 263 390 240 372 327 401 396 209 410 202   0   0
         166  71 153 162 148 351 175 201 282 404 354 394 459 265 261 379 407 443 400 200 325 457   0   0
          14  54  78 135  76 193 405 349 302 288 455 383 184 437 269 343 324 386 210 251 433 290   0   0
          30  47  68 104  49 313 217 322 196 245 293 385 346 270 408 249 248 223 328 338 274 187   0   0
          73 116  32   4 147 323 358 360 205 355 452 414 258 188 236 333 331 247 246 426 289 441   0   0
          27  93  69  19 158 191 398 395 250 330 451 365 300 389 183 449 370 384 359 352 332 369   0   0
          37 124  83  66 161 334 279 225 260 438 440 277 422 428 393 353 456 189 335 409 361 442   0   0
           0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0 460 461
           0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0   0 461   0
    ]


    bit1 = UInt256(1)

    _candidates = [CompoundPiece[] for _ in 1:461, _ in 1:461, _ in 1:2]

    num_corner_blocks = 0
    num_edge_blocks = 0
    num_inner_blocks = 0

    compound_edges = zeros(Int, 461)

    @info "Generating 2x2 compound pieces"

    #  p3 p4
    #  p1 p2

    # Generate 2x2 compound pieces for the corner positions
    for p1 in corner_pieces
        p1b, p1l, p1t, p1r = pieces[p1, :]
        for p2 in edge_pieces
            p2b, p2l, p2t, p2r = pieces[p2, :]
            if p2l != p1r continue end
            for p3 in edge_pieces
                if p3 == p2 continue end
                p3l, p3t, p3r, p3b = pieces[p3, :]
                if p3b != p1t continue end
                for p4 in inner_pieces
                    v4 = view(pieces, p4, :)
                    pieces_bitmask = bit1 << (p1-1) | bit1 << (p2-1) | bit1 << (p3-1) | bit1 << (p4-1)
                    for r4 = 0:3
                        p4b, p4l, p4t, p4r = circshift(v4, r4)
                        if p4b != p2t || p4l != p3r continue end
                        push!(_candidates[compound_colors[p1b, p2b], compound_colors[p3l, p1l], 1], CompoundPiece(compound_colors[p3t, p4t], compound_colors[p4r, p2r], pieces_bitmask, (UInt16(p1 << 2 | 0), UInt16(p2 << 2 | 0), UInt16(p3 << 2 | 1), UInt16(p4 << 2 | r4))))
                        push!(_candidates[compound_colors[p2r, p4r], compound_colors[p1b, p2b], 1], CompoundPiece(compound_colors[p1l, p3l], compound_colors[p3t, p4t], pieces_bitmask, (UInt16(p2 << 2 | 1), UInt16(p4 << 2 | mod(r4+1, 4)), UInt16(p1 << 2 | 1), UInt16(p3 << 2 | 2))))
                        push!(_candidates[compound_colors[p4t, p3t], compound_colors[p2r, p4r], 1], CompoundPiece(compound_colors[p2b, p1b], compound_colors[p1l, p3l], pieces_bitmask, (UInt16(p4 << 2 | mod(r4+2, 4)), UInt16(p3 << 2 | 3), UInt16(p2 << 2 | 2), UInt16(p1 << 2 | 2))))
                        push!(_candidates[compound_colors[p3l, p1l], compound_colors[p4t, p3t], 1], CompoundPiece(compound_colors[p4r, p2r], compound_colors[p2b, p1b], pieces_bitmask, (UInt16(p3 << 2 | 0), UInt16(p1 << 2 | 3), UInt16(p4 << 2 | mod(r4+3, 4)), UInt16(p2 << 2 | 3))))
                        compound_edges[compound_colors[p1b, p2b]] += 1
                        compound_edges[compound_colors[p2r, p4r]] += 1
                        compound_edges[compound_colors[p4t, p3t]] += 1
                        compound_edges[compound_colors[p3l, p1l]] += 1
                        num_corner_blocks += 1
                    end
                end
            end
        end
    end

    # Generate 2x2 compound pieces for the edge positions
    for p1 in edge_pieces
        p1b, p1l, p1t, p1r = pieces[p1, :]
        for p2 in edge_pieces
            if p2 == p1 continue end
            p2b, p2l, p2t, p2r = pieces[p2, :]
            if p2l != p1r continue end
            for p3 in inner_pieces
                v3 = view(pieces, p3, :)
                for r3 = 0:3
                    p3b, p3l, p3t, p3r = circshift(v3, r3)
                    if p3b != p1t continue end
                    for p4 in inner_pieces
                        if p4 == p3 continue end
                        v4 = view(pieces, p4, :)
                        pieces_bitmask = bit1 << (p1-1) | bit1 << (p2-1) | bit1 << (p3-1) | bit1 << (p4-1)
                        for r4 = 0:3
                            p4b, p4l, p4t, p4r = circshift(v4, r4)
                            if p4b != p2t || p4l != p3r continue end
                            push!(_candidates[compound_colors[p1b, p2b], compound_colors[p3l, p1l], 1], CompoundPiece(compound_colors[p3t, p4t], compound_colors[p4r, p2r], pieces_bitmask, (UInt16(p1 << 2 | 0), UInt16(p2 << 2 | 0), UInt16(p3 << 2 | r3), UInt16(p4 << 2 | r4))))
                            push!(_candidates[compound_colors[p2r, p4r], compound_colors[p1b, p2b], 1], CompoundPiece(compound_colors[p1l, p3l], compound_colors[p3t, p4t], pieces_bitmask, (UInt16(p2 << 2 | 1), UInt16(p4 << 2 | mod(r4+1, 4)), UInt16(p1 << 2 | 1), UInt16(p3 << 2 | mod(r3+1, 4)))))
                            push!(_candidates[compound_colors[p4t, p3t], compound_colors[p2r, p4r], 1], CompoundPiece(compound_colors[p2b, p1b], compound_colors[p1l, p3l], pieces_bitmask, (UInt16(p4 << 2 | mod(r4+2, 4)), UInt16(p3 << 2 | mod(r3+2, 4)), UInt16(p2 << 2 | 2), UInt16(p1 << 2 | 2))))
                            push!(_candidates[compound_colors[p3l, p1l], compound_colors[p4t, p3t], 1], CompoundPiece(compound_colors[p4r, p2r], compound_colors[p2b, p1b], pieces_bitmask, (UInt16(p3 << 2 | mod(r3+3, 4)), UInt16(p1 << 2 | 3), UInt16(p4 << 2 | mod(r4+3, 4)), UInt16(p2 << 2 | 3))))
                            compound_edges[compound_colors[p1b, p2b]] += 1
                            compound_edges[compound_colors[p2r, p4r]] += 1
                            compound_edges[compound_colors[p4t, p3t]] += 1
                            compound_edges[compound_colors[p3l, p1l]] += 1
                            num_edge_blocks += 1
                        end
                    end
                end
            end
        end
    end

    # Generate 2x2 compound pieces for the inner positions (excluding the starter-piece)
    for p1 = 61:253
        if p1 == 139 continue end
        v1 = view(pieces, p1, :)
        for r1 = 0:3
            p1b, p1l, p1t, p1r = circshift(v1, r1)
            for p2 = p1+1:256
                if p2 == 139 continue end
                v2 = view(pieces, p2, :)
                for r2 = 0:3
                    p2b, p2l, p2t, p2r = circshift(v2, r2)
                    if p2l != p1r continue end
                    for p3 = p1+1:256
                        if p3 == 139 || p3 == p2 continue end
                        v3 = view(pieces, p3, :)
                        for r3 = 0:3
                            p3b, p3l, p3t, p3r = circshift(v3, r3)
                            if p3b != p1t continue end
                            for p4 = p1+1:256
                                if p4 == 139 || p4 == p2 || p4 == p3 continue end
                                v4 = view(pieces, p4, :)
                                pieces_bitmask = bit1 << (p1-1) | bit1 << (p2-1) | bit1 << (p3-1) | bit1 << (p4-1)
                                for r4 = 0:3
                                    p4b, p4l, p4t, p4r = circshift(v4, r4)
                                    if p4b != p2t || p4l != p3r continue end
                                    push!(_candidates[compound_colors[p1b, p2b], compound_colors[p3l, p1l], 1], CompoundPiece(compound_colors[p3t, p4t], compound_colors[p4r, p2r], pieces_bitmask, (UInt16(p1 << 2 | r1), UInt16(p2 << 2 | r2), UInt16(p3 << 2 | r3), UInt16(p4 << 2 | r4))))
                                    push!(_candidates[compound_colors[p2r, p4r], compound_colors[p1b, p2b], 1], CompoundPiece(compound_colors[p1l, p3l], compound_colors[p3t, p4t], pieces_bitmask, (UInt16(p2 << 2 | mod(r2+1, 4)), UInt16(p4 << 2 | mod(r4+1, 4)), UInt16(p1 << 2 | mod(r1+1, 4)), UInt16(p3 << 2 | mod(r3+1, 4)))))
                                    push!(_candidates[compound_colors[p4t, p3t], compound_colors[p2r, p4r], 1], CompoundPiece(compound_colors[p2b, p1b], compound_colors[p1l, p3l], pieces_bitmask, (UInt16(p4 << 2 | mod(r4+2, 4)), UInt16(p3 << 2 | mod(r3+2, 4)), UInt16(p2 << 2 | mod(r2+2, 4)), UInt16(p1 << 2 | mod(r1+2, 4)))))
                                    push!(_candidates[compound_colors[p3l, p1l], compound_colors[p4t, p3t], 1], CompoundPiece(compound_colors[p4r, p2r], compound_colors[p2b, p1b], pieces_bitmask, (UInt16(p3 << 2 | mod(r3+3, 4)), UInt16(p1 << 2 | mod(r1+3, 4)), UInt16(p4 << 2 | mod(r4+3, 4)), UInt16(p2 << 2 | mod(r2+3, 4)))))
                                    compound_edges[compound_colors[p1b, p2b]] += 1
                                    compound_edges[compound_colors[p2r, p4r]] += 1
                                    compound_edges[compound_colors[p4t, p3t]] += 1
                                    compound_edges[compound_colors[p3l, p1l]] += 1
                                    num_inner_blocks += 1
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    # Generate 2x2 compound pieces that contain the starter-piece
    p4t, p4r, p4b, p4l = pieces[139, :]
    for p3 in inner_pieces
        v3 = view(pieces, p3, :)
        for r3 = 0:3
            p3b, p3l, p3t, p3r = circshift(v3, r3)
            if p3r != p4l continue end
            for p1 in inner_pieces
                if p1 == p3 continue end
                v1 = view(pieces, p1, :)
                for r1 = 0:3
                    p1b, p1l, p1t, p1r = circshift(v1, r1)
                    if p1t != p3b continue end
                    for p2 in inner_pieces
                        if p2 == p1 || p2 == p3 continue end
                        v2 = view(pieces, p2, :)
                        pieces_bitmask = bit1 << (p1-1) | bit1 << (p2-1) | bit1 << (p3-1) | bit1 << 138
                        for r2 = 0:3
                            p2b, p2l, p2t, p2r = circshift(v2, r2)
                            if p1r != p2l || p2t != p4b continue end
                            push!(_candidates[compound_colors[p1b, p2b], compound_colors[p3l, p1l], 2], CompoundPiece(compound_colors[p3t, p4t], compound_colors[p4r, p2r], pieces_bitmask, (UInt16(p1 << 2 | r1), UInt16(p2 << 2 | r2), UInt16(p3 << 2 | r3), UInt16(139 << 2 | 2))))
                            num_inner_blocks += 1
                        end
                    end
                end
            end
        end
    end

    @info "Number of 2x2 compound pieces" num_corner_blocks num_edge_blocks num_inner_blocks
    # @show pairs(compound_edges)

    for idx in eachindex(_candidates)
        if length(_candidates[idx]) > 1
            Random.shuffle!(_candidates[idx])
            # sort!(_candidates[idx]; by=x->compound_edges[x.top]*compound_edges[x.right], rev=true)
        end
    end

    candidates = FixedSizeVector{CompoundPiece}(undef, mapreduce(length, +, _candidates))
    index_table = FixedSizeArray{UnitRange{Int}}(undef, 461, 461, 2)
    idx = 1
    for type = 1:2, left = 1:461, bottom = 1:461
        start_idx = idx
        for candidate in _candidates[bottom, left, type]
            candidates[idx] = candidate
            idx += 1
        end
        end_idx = idx - 1
        index_table[bottom, left, type] = start_idx:end_idx
    end

    board = Matrix{CompoundPiece}(undef, 9, 9)
    fill!(board, CompoundPiece(461, 461, UInt256(0), (UInt16(0), UInt16(0), UInt16(0), UInt16(0))))
    board[2:7, 1] .= CompoundPiece(460, 460, UInt256(0), (UInt16(0), UInt16(0), UInt16(0), UInt16(0)))
    board[9, 3:8] .= CompoundPiece(460, 460, UInt256(0), (UInt16(0), UInt16(0), UInt16(0), UInt16(0)))

    used_pieces = UInt256(0)
    index_state = FixedSizeVector{UnitRange{Int}}(undef, 64)

    rowcol = [(row, col+1, (row, col) == (5, 4) ? 2 : 1) for row = 8:-1:1 for col = 1:8]

    depth = 1
    best_depth = 1
    nodes = 0

    row, col, type = rowcol[1]
    index_range = index_table[461, 461, 1]
    piece_found = false

    _print_progress(puzzle; clear=false)

    @inbounds while true
        for idx in index_range
            candidate = candidates[idx]
            if used_pieces & candidate.pieces_bitmask != 0 continue end
            board[row, col] = candidate
            nodes += 1
            if depth > best_depth
                for row = 1:8, col = 1:8
                    p1, p2, p3, p4 = board[row, col+1].pieces
                    puzzle.board[2row, 2col-1] = p1
                    puzzle.board[2row, 2col] = p2
                    puzzle.board[2row-1, 2col-1] = p3
                    puzzle.board[2row-1, 2col] = p4
                end
                _print_progress(puzzle, nodes)
                if depth == 64 return end
                best_depth = depth
            end
            used_pieces |= candidate.pieces_bitmask
            index_state[depth] = idx+1:index_range.stop
            depth += 1
            row, col, type = rowcol[depth]
            index_range = index_table[board[row+1, col].top, board[row, col-1].right, type]
            piece_found = true
            break
        end
        if !piece_found
            depth -= 1
            if depth == 0 return end
            row, col, type = rowcol[depth]
            used_pieces ⊻= board[row, col].pieces_bitmask
            index_range = index_state[depth]
        else
            piece_found = false
        end
    end
end


############################################################################################


"""
    solve!(puzzle::Eternity2Puzzle)
    solve!(puzzle::Eternity2Puzzle; alg::Eternity2Solver)

Search for a solution of the given [`Eternity2Puzzle`](@ref).

# Examples

```julia-repl
julia> puzzle = Eternity2Puzzle();

julia> solve!(puzzle)
```
"""
function solve!(
    puzzle::Eternity2Puzzle;
    alg::Union{Eternity2Solver, Nothing} = nothing
)
    t0 = time()

    if isnothing(alg)
        seed = floor(Int, 1000 * t0)
        alg = if size(puzzle) == (16, 16) && puzzle["I8"] == (139, 2)
            E2BacktrackingSearch(target_score=460, seed=seed)
        else
            SimpleBacktrackingSearch(seed=seed)
        end
    end

    try
        @time solve!(puzzle, alg)
        return puzzle
    catch ex
        elapsed_time = round(time() - t0, digits=1)
        if ex isa InterruptException
            println("Search aborted after $elapsed_time seconds")
        else
            showerror(stdout, ex, catch_backtrace())
        end
    end
    nothing
end


function update_progress!(
    progress_bar::MiniProgressBar,
    candidates::AbstractVector{RotatedPiece},
    backtracking_state::AbstractVector{Int}
)
    # Estimate backtracking progress based on the number of feasible and already checked
    # piece candidates for each search depth.
    maxdepth = length(backtracking_state)
    domain = ones(maxdepth)
    checked = zeros(maxdepth)
    for (depth, idx) in enumerate(backtracking_state)
        idx -= 1
        # Skip pre-placed pieces
        if iszero(idx)
            continue
        end
        # Determine index range for current candidates
        min_idx = idx
        while !iszero(candidates[min_idx].number)
            min_idx -= 1
        end
        min_idx += 1
        max_idx = idx + 1
        while !iszero(candidates[max_idx].number)
            max_idx += 1
        end
        domain[depth] = max_idx - min_idx
        checked[depth] = idx - min_idx
    end
    progress_bar.current = floor(Int, 1000 * sum(checked[i] / prod(domain[j] for j = 1:i) for i = 1:maxdepth))
    show_progress(stdout, progress_bar)
end


function _print_progress(
    puzzle::Eternity2Puzzle,
    nodes::Int = 0,
    restarts::Int = 0,
    solutions::Int = 0;
    verbose::Bool = true,
    clear::Bool = true
)
    nrows, ncols = size(puzzle.board)
    show_board = verbose && !displayable("image/png")
    if clear
        clear_lines = ifelse(show_board, nrows+3, 1)
        print("\e[$(clear_lines)F\e[0J")
    end
    if show_board
        display(puzzle)
    end
    pieces_str = "Pieces: $(count(!iszero, puzzle.board))/$(nrows*ncols)"
    iterations_str = "   Nodes: $(round(nodes/1_000_000_000, digits=2)) B"
    restarts_str = iszero(restarts) ? "" : "   Restarts: $restarts"
    solutions_str = iszero(solutions) ? "" : "   Solutions: $solutions"
    println(pieces_str, iterations_str, restarts_str, solutions_str)
end
