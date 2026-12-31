# matrix multiply with the int8 instructions
# C (rows x columns) = A (rows x k) * B (k x columns), matmul.py puts the matrices in memory
# goes through the matrices like mm_tuned, but on blocks of 16 k: a whole row of a block of A is one register
# one row of a block is 256 multiply-adds in 16 instructions
#
# $1 A pointer                  $5 lines in a row of C             $12 A values, 16 k
# $2 B pointer                  $6 where this block of A ends      $13 rows
# $3 C pointer                  $7 blocks of k left                $14 blocks of columns left
# $4 where these columns of C start    $8 to $11 the sums for 16 columns    $16 to $31 B values, 4 k and 4 columns each

        LD $13, 0($0)
        LD $14, 2($0)
        LD $2, 4($0)
        LD $4, 5($0)
        LD $5, 6($0)

# NEXT 16 COLUMNS
cols:   LD $1, 3($0)
        LD $7, 1($0)

# FIRST BLOCK OF K, the sums start from 0
        ADDI $3, $4, 0
        AU $6, $1, $13
        LD $16, 0($2)
        LD $17, 1($2)
        LD $18, 2($2)
        LD $19, 3($2)
        LD $20, 4($2)
        LD $21, 5($2)
        LD $22, 6($2)
        LD $23, 7($2)
        LD $24, 8($2)
        LD $25, 9($2)
        LD $26, 10($2)
        LD $27, 11($2)
        LD $28, 12($2)
        LD $29, 13($2)
        LD $30, 14($2)
        LD $31, 15($2)
        ADDI $2, $2, 16

first:  LD $12, 0($1)
        ADDI $1, $1, 1

        # k 0 to 3
        DP4SB $8, $0, $16, $12, 0
        DP4SB $9, $0, $17, $12, 0
        DP4SB $10, $0, $18, $12, 0
        DP4SB $11, $0, $19, $12, 0

        # k 4 to 7
        DP4SB $8, $8, $20, $12, 1
        DP4SB $9, $9, $21, $12, 1
        DP4SB $10, $10, $22, $12, 1
        DP4SB $11, $11, $23, $12, 1

        # k 8 to 11
        DP4SB $8, $8, $24, $12, 2
        DP4SB $9, $9, $25, $12, 2
        DP4SB $10, $10, $26, $12, 2
        DP4SB $11, $11, $27, $12, 2

        # k 12 to 15
        DP4SB $8, $8, $28, $12, 3
        DP4SB $9, $9, $29, $12, 3
        DP4SB $10, $10, $30, $12, 3
        DP4SB $11, $11, $31, $12, 3

        ST $8, 0($3)
        ST $9, 1($3)
        ST $10, 2($3)
        ST $11, 3($3)
        AU $3, $3, $5            # next row of C
        BNE $1, $6, first

        ADDI $7, $7, -1
        BEQ $7, $0, done

# THE OTHER BLOCKS OF K, the sums go on from what is in C
more:   ADDI $3, $4, 0
        AU $6, $1, $13
        LD $16, 0($2)
        LD $17, 1($2)
        LD $18, 2($2)
        LD $19, 3($2)
        LD $20, 4($2)
        LD $21, 5($2)
        LD $22, 6($2)
        LD $23, 7($2)
        LD $24, 8($2)
        LD $25, 9($2)
        LD $26, 10($2)
        LD $27, 11($2)
        LD $28, 12($2)
        LD $29, 13($2)
        LD $30, 14($2)
        LD $31, 15($2)
        ADDI $2, $2, 16

next:   LD $12, 0($1)
        ADDI $1, $1, 1
        LD $8, 0($3)
        LD $9, 1($3)
        LD $10, 2($3)
        LD $11, 3($3)

        # k 0 to 3
        DP4SB $8, $8, $16, $12, 0
        DP4SB $9, $9, $17, $12, 0
        DP4SB $10, $10, $18, $12, 0
        DP4SB $11, $11, $19, $12, 0

        # k 4 to 7
        DP4SB $8, $8, $20, $12, 1
        DP4SB $9, $9, $21, $12, 1
        DP4SB $10, $10, $22, $12, 1
        DP4SB $11, $11, $23, $12, 1

        # k 8 to 11
        DP4SB $8, $8, $24, $12, 2
        DP4SB $9, $9, $25, $12, 2
        DP4SB $10, $10, $26, $12, 2
        DP4SB $11, $11, $27, $12, 2

        # k 12 to 15
        DP4SB $8, $8, $28, $12, 3
        DP4SB $9, $9, $29, $12, 3
        DP4SB $10, $10, $30, $12, 3
        DP4SB $11, $11, $31, $12, 3

        ST $8, 0($3)
        ST $9, 1($3)
        ST $10, 2($3)
        ST $11, 3($3)
        AU $3, $3, $5            # next row of C
        BNE $1, $6, next

        ADDI $7, $7, -1
        BNE $7, $0, more

done:   ADDI $4, $4, 4
        ADDI $14, $14, -1
        BNE $14, $0, cols
        HALT
