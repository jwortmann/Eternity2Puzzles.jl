set terminal svg size 752,400 font 'Lato' name 'Search_tree_estimates_6x6'
set encoding utf8
set output 'search_tree_6x6.svg'

set style line 3 lc rgb '#56b4e9' lw 1.5  # blue
set style line 2 lc rgb '#e69f00' lw 1.5  # yellow
set style line 1 lc rgb '#009e73' lw 1.5  # green
set style line 6 lc rgb '#56b4e9' lw 1.5 dt "-"  # blue
set style line 5 lc rgb '#e69f00' lw 1.5 dt "-"  # yellow
set style line 4 lc rgb '#009e73' lw 1.5 dt "-"  # green

# documenter-light
set lt 1 lw 1 lc rgb '#dbdbdb'  # border
set lt 2 lw 1 lc rgb '#707070'  # font
set lt 3 lw 1 lc rgb '#e4e4e4'  # grid-major
set lt 4 lw 1 lc rgb '#e9e9e9'  # grid-minor
set object 1 rectangle from graph 0,0 to graph 1,1 fillcolor rgb '#f5f5f5' behind
set key box lt 1 opaque fillcolor rgb '#ffffff' textcolor lt 2 top left samplen 2 Left reverse keywidth graph 0.23

# documenter-dark
# set lt 1 lw 1 lc rgb '#5e6d6f'  # border
# set lt 2 lw 1 lc rgb '#868c98'  # font
# set lt 3 lw 1 lc rgb '#3b4242'  # grid-major
# set lt 4 lw 1 lc rgb '#333a3a'  # grid-minor
# set object 1 rectangle from graph 0,0 to graph 1,1 fillcolor rgb '#282f2f' behind
# set key box lt 1 opaque fillcolor rgb '#1f2424' textcolor lt 2 top left samplen 2 Left reverse keywidth graph 0.23

set style data lines
set border lt 1
set grid xtics mxtics ytics mytics lt 3, lt 4

set xlabel 'Depth' textcolor lt 2
set xrange [0:38]
set xtics axis nomirror out scale 0.6,0.4 2 textcolor lt 2
set mxtics 2

set ylabel 'Nodes' textcolor lt 2
set logscale y
set yrange [1e0:1e12]
set format y '10^{%-02T}'
set ytics axis nomirror out scale 0.6,0.4 1e0,1e1,1e12 textcolor lt 2
unset mytics

$data << EOD
#  Depth     model_60 set_1_60 set_2_60     model_58     set_1_58     set_2_58
       1  4.00000e+00        4        4  4.00000e+00            4            4
       2  2.14400e+01       24       20  2.14400e+01           24           20
       3  1.08273e+02      118      105  1.08273e+02          118          105
       4  5.12904e+02      558      521  5.12904e+02          558          521
       5  2.26791e+03     2466     2380  2.26791e+03         2466         2380
       6  2.32681e+03     2548     2271  2.32681e+03         2548         2271
       7  9.60471e+03    11020     9007  9.60471e+03        11020         9007
       8  2.21927e+04    27781    21354  6.14702e+05       705280       576448
       9  4.83331e+04    60924    46432  6.10613e+06      7263470      5730713
      10  9.87235e+04   127902    94640  2.91880e+07     35998364     27337929
      11  1.88067e+05   256154   176150  1.00551e+08    128815626     92699535
      12  1.37276e+05   205714   128249  9.33520e+07    135708187     83323879
      13  4.78534e+05   710230   458941  3.25418e+08    467829548    297294081
      14  8.46392e+05  1229317   801426  8.65100e+08   1253272044    788555279
      15  1.37703e+06  2011744  1301581  1.97208e+09   2894133889   1803220381
      16  2.04314e+06  3036393  1934408  3.90159e+09   5808407220   3592561284
      17  2.73630e+06  4148004  2574270  6.71524e+09  10156899726   6181911570
      18  1.67055e+06  2457484  1590907  4.59642e+09   6791837809   4265491709
      19  4.73799e+06  6951552  4654688  1.30363e+10  19252905717  12505947115
      20  5.66272e+06  8588425  5506937  1.92302e+10  29016786703  18333694214
      21  5.93617e+06  8971875  5729268  2.43781e+10  36834961900  23217125405
      22  5.34577e+06  8097211  5095815  2.61063e+10  39646006883  24819384774
      23  4.02010e+06  6150583  3750057  2.30201e+10  35231541624  21709302798
      24  1.95651e+06  2993327  1898235  1.20761e+10  18435002827  11834411399
      25  4.25957e+06  6533605  4218723  2.62911e+10  40160983510  26313029234
      26  2.56998e+06  4127385  2466915  1.82814e+10  28833340444  17981806745
      27  1.16502e+06  1855696  1121722  9.45981e+09  14915322902   9301576396
      28  3.52987e+05   563413   344666  3.24155e+09   5157726333   3190042490
      29  5.43375e+04    88444    53285  5.52150e+08    891727543    537147936
      30  2.03162e+04    33158    20137  2.09619e+08    344203934    207680749
      31  1.52781e+04    26954    14423  1.57637e+08    277972204    148147341
      32  5.18686e+03     9576     4750  5.01733e+07     93658458     45960129
      33  1.63629e+03     2869     1532  1.25083e+07     23746643     11476265
      34  5.26132e+02      891      541  2.29025e+06      4669701      2188359
      35  2.47366e+02      494      329  3.16876e+05       725524       368988
      36  1.45510e+02      260      160  1.86398e+05       395784       171576
EOD

plot $data using 1:2 ls 1 title 'model', \
     $data using 1:3 ls 2 title 'Puzzle A', \
     $data using 1:4 ls 3 title 'Puzzle B', \
     $data using 1:5 ls 4 title 'model (2 breaks)', \
     $data using 1:6 ls 5 title 'Puzzle A (2 breaks)', \
     $data using 1:7 ls 6 title 'Puzzle B (2 breaks)'
