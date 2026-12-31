# matrix multiply with the original instructions, tuned
# C (rows x columns) = A (rows x k) * B (k x columns), matmul.py puts the matrices in memory
# works on blocks of 8 k and 16 columns: that much of B fits in 16 registers, so it is loaded once and used for every row
# one row of a block is 128 multiply-adds in 32 instructions
#
# $1 A pointer                  $5 lines in a row of C    $8 to $11 the sums for 16 columns
# $2 B pointer                  $6 rows left              $12 to $15 A values, 2 k each
# $3 C pointer                  $7 blocks of k left       $16 to $31 B values, 2 k and 4 columns each
# $4 where these columns of C start

        LD $8, 2($0)            # blocks of columns left are counted in line 7, there is no register left for it
        ST $8, 7($0)
        LD $2, 4($0)
        LD $4, 5($0)
        LD $5, 6($0)

# NEXT 16 COLUMNS
cols:   LD $1, 3($0)
        LD $7, 1($0)

# FIRST BLOCK OF K, the sums start from 0
        ADDI $3, $4, 0
        LD $6, 0($0)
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
        LD $13, 1($1)
        LD $14, 2($1)
        LD $15, 3($1)

        # k 0 and 1
        SIMALS $8, $0, $16, $12
        SIMALS $9, $0, $17, $12
        SIMALS $10, $0, $18, $12
        SIMALS $11, $0, $19, $12
        SIMAHS $8, $8, $16, $12
        SIMAHS $9, $9, $17, $12
        SIMAHS $10, $10, $18, $12
        SIMAHS $11, $11, $19, $12

        # k 2 and 3
        SIMALS $8, $8, $20, $13
        SIMALS $9, $9, $21, $13
        SIMALS $10, $10, $22, $13
        SIMALS $11, $11, $23, $13
        SIMAHS $8, $8, $20, $13
        SIMAHS $9, $9, $21, $13
        SIMAHS $10, $10, $22, $13
        SIMAHS $11, $11, $23, $13

        # k 4 and 5
        SIMALS $8, $8, $24, $14
        SIMALS $9, $9, $25, $14
        SIMALS $10, $10, $26, $14
        SIMALS $11, $11, $27, $14
        SIMAHS $8, $8, $24, $14
        SIMAHS $9, $9, $25, $14
        SIMAHS $10, $10, $26, $14
        SIMAHS $11, $11, $27, $14

        # k 6 and 7
        SIMALS $8, $8, $28, $15
        SIMALS $9, $9, $29, $15
        SIMALS $10, $10, $30, $15
        SIMALS $11, $11, $31, $15
        SIMAHS $8, $8, $28, $15
        SIMAHS $9, $9, $29, $15
        SIMAHS $10, $10, $30, $15
        SIMAHS $11, $11, $31, $15

        ST $8, 0($3)
        ST $9, 1($3)
        ST $10, 2($3)
        ST $11, 3($3)
        ADDI $1, $1, 4
        ADDI $6, $6, -1
        AU $3, $3, $5            # next row of C
        BNE $6, $0, first

        ADDI $7, $7, -1
        BEQ $7, $0, done

# THE OTHER BLOCKS OF K, the sums go on from what is in C
more:   ADDI $3, $4, 0
        LD $6, 0($0)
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
        LD $13, 1($1)
        LD $14, 2($1)
        LD $15, 3($1)
        LD $8, 0($3)
        LD $9, 1($3)
        LD $10, 2($3)
        LD $11, 3($3)

        # k 0 and 1
        SIMALS $8, $8, $16, $12
        SIMALS $9, $9, $17, $12
        SIMALS $10, $10, $18, $12
        SIMALS $11, $11, $19, $12
        SIMAHS $8, $8, $16, $12
        SIMAHS $9, $9, $17, $12
        SIMAHS $10, $10, $18, $12
        SIMAHS $11, $11, $19, $12

        # k 2 and 3
        SIMALS $8, $8, $20, $13
        SIMALS $9, $9, $21, $13
        SIMALS $10, $10, $22, $13
        SIMALS $11, $11, $23, $13
        SIMAHS $8, $8, $20, $13
        SIMAHS $9, $9, $21, $13
        SIMAHS $10, $10, $22, $13
        SIMAHS $11, $11, $23, $13

        # k 4 and 5
        SIMALS $8, $8, $24, $14
        SIMALS $9, $9, $25, $14
        SIMALS $10, $10, $26, $14
        SIMALS $11, $11, $27, $14
        SIMAHS $8, $8, $24, $14
        SIMAHS $9, $9, $25, $14
        SIMAHS $10, $10, $26, $14
        SIMAHS $11, $11, $27, $14

        # k 6 and 7
        SIMALS $8, $8, $28, $15
        SIMALS $9, $9, $29, $15
        SIMALS $10, $10, $30, $15
        SIMALS $11, $11, $31, $15
        SIMAHS $8, $8, $28, $15
        SIMAHS $9, $9, $29, $15
        SIMAHS $10, $10, $30, $15
        SIMAHS $11, $11, $31, $15

        ST $8, 0($3)
        ST $9, 1($3)
        ST $10, 2($3)
        ST $11, 3($3)
        ADDI $1, $1, 4
        ADDI $6, $6, -1
        AU $3, $3, $5            # next row of C
        BNE $6, $0, next

        ADDI $7, $7, -1
        BNE $7, $0, more

done:   ADDI $4, $4, 4
        LD $8, 7($0)
        ADDI $8, $8, -1
        ST $8, 7($0)
        BNE $8, $0, cols
        HALT
