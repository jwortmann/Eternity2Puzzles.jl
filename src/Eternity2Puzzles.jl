module Eternity2Puzzles

import DelimitedFiles
import PNGFiles
import Random
using BitIntegers: UInt256
using Colors: @colorant_str, distinguishable_colors, RGBA
using FixedPointNumbers: N0f8
using FixedSizeArrays: FixedSizeArray, FixedSizeMatrix, FixedSizeVector
using Pkg.MiniProgressBars: MiniProgressBar, end_progress, show_progress
using PrecompileTools: @compile_workload
using Printf: @printf
using Quadmath: Float128
using Scratch: @get_scratch!
using ZeroOrigin: @origin

export Eternity2Puzzle
export Eternity2Solver
export SimpleBacktrackingSearch
export ExhaustiveBacktrackingSearch
export E2BacktrackingSearch
export E2BacktrackingSearch2x2
export estimate_solutions
export estimate_search_tree
export play!
export preview
export solve!
export reset!
export load!
export save


const BOARD_BACKGROUND_IMG = PNGFiles.load(normpath("$(@__FILE__)/../../assets/textures/board.png"))
const COLOR_PATTERNS_IMG = PNGFiles.load(normpath("$(@__FILE__)/../../assets/textures/colors.png"))

include("core.jl")
include("solve.jl")
include("gui.jl")

@compile_workload begin
    puzzle = Eternity2Puzzle(3, 3)
    estimate_solutions(puzzle)
end

end
