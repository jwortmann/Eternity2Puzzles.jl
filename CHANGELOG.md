Eternity2Puzzles.jl Changelog
=============================

v0.4.0 (unreleased)
-------------------

Breaking changes:

* The `estimate_solutions` function now only returns the estimated number of
  solutions (as Float64), instead of the former tuple, which also included the
  estimated search tree size for a backtracking algorithm. The latter is now
  available in form of a new function `estimate_search_tree`.

* Removed the `exhaustive_search` keyword argument for `SimpleBacktrackingSearch`
  in favour of a new solver type `ExhaustiveBacktrackingSearch`. This new
  exhaustive solver also accepts a `score` keyword argument to search for all
  partial solutions with at least the given score, where invalid joins are allowed
  between two inner pieces or between one inner piece and one frame piece.
  The solver only outputs the number of solutions, but doesn't print or save the
  solved boards.


v0.3.1 (2026-09-19)
-------------------

New features and improvements:

* The `play!` function now supports puzzles with arbitrary board sizes (up to
  16 rows and columns) and with up to 264 pieces.

* Improved GUI rendering and added animation when rotating the active piece.


Fixes:

* Fixed `estimate_solutions` giving wrong results for puzzles with multiple
  pre-placed pieces on adjacent board squares.


v0.3.0 (2026-08-12)
-------------------

Breaking changes:

* The `play` function was renamed to `play!` and the rendering backend for the
  GUI was completely rewritten using GLFW and low-level OpenGL calls. The GUI is
  now compatible with Julia 1.12 (or newer).


New features and improvements:

* Added support for the clue 3 puzzle; use `play!(:clue3)` to play it in the
  interactive GUI. All 6x6 and 6x12 clue puzzles are available now: `play!(:clue1)`,
  `play!(:clue2)`, `play!(:clue3)`, `play!(:clue4)`

* Added a `symmetries` keyword argument (default `false`) for the `Eternity2Puzzle`
  constructor, which controls whether symmetric and identical pieces are allowed
  when generating a puzzle with random pieces. This makes it possible to generate
  puzzle instances with a low number of different edge colors, for example:
  ```julia
  puzzle = Eternity2Puzzle(16, 16, frame_colors=3, inner_colors=5, symmetries=true)
  ```

* Added a new `E2BacktrackingSearch2x2` solver for the original Eternity II puzzle
  using 2-by-2 compound pieces.


v0.2.0 (2025-08-04)
-------------------

Breaking changes:

* The required minimum Julia version is now 1.10.

* Changed some of the arguments of the `Eternity2Puzzle` type constructor;
  the argument to specify the piece definitions is now a positional argument
  and to load a puzzle board from a file, the `load!` function must be used.
  See the docstring of `Eternity2Puzzle` for more details and examples.

* The `initialize_pieces` function has been removed. You can now use the
  `Eternity2Puzzle` constructor without arguments to create a puzzle with the
  original Eternity II pieces.

* The `generate_pieces` function has been removed. Instead, the `Eternity2Puzzle`
  constructor can be used directly to create a puzzle instance with randomly
  generated pieces for a given board size. The number of frame and inner colors
  can be adjusted with the `frame_colors` and `inner_colors` keyword arguments.
  The puzzle board is automatically filled with a valid piece configuration for
  a full solution and you can use the `reset!` function to clear the board.

* Renamed the included solvers `BacktrackingSearch` to `E2BacktrackingSearch`
  and `BacktrackingSearchRecursive` to `SimpleBacktrackingSearch` (using a loop
  instead of recursive function calls now).

* Changed the numbering convention for the color patterns and the edge order
  in input files. This change should not affect solver algorithms, but the
  visualization for puzzles from custom input files may be different now.


New features and improvements:

* Added the ability to play the smaller 6x6 Clue Puzzle 1 with `play(:clue1)`
  and the 6x12 Clue Puzzles 2 and 4 with `play(:clue2)` or `play(:clue4)`.
  These puzzles can be solved by hand. More general, you can now play any
  given puzzle with a board size of either 16x16, 6x6, or 6x12 via
  `play(puzzle::Eternity2Puzzle)`.

* Added a new `estimate_solutions` function to estimate the number of valid
  solutions for any given `Eternity2Puzzle`.

* An `Eternity2Puzzle` can now be created with more puzzle pieces than are
  necessary to fill the entire board. This allows, for example, to solve a
  smaller sized board using only a subset of the original Eternity II pieces.

* Added support for the `preview` function to render puzzles that use more
  than the 22 standard color patterns. In this case the patterns are replaced
  by plain colors.

* Added the ability to display an `Eternity2Puzzle` in form of an image directly
  in the REPL. This only works for terminals with Sixel graphics support. To
  enable this feature, install the ImageInTerminal.jl package and load it in
  your REPL session via `using ImageInTerminal`. You can toggle between text
  output and image rendering with the `ImageInTerminal.disable_encoding()` and
  `ImageInTerminal.enable_encoding()` functions.


v0.1.0 (2024-07-20)
-------------------

* Initial release.
