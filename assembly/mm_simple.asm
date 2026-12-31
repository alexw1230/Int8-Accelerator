# matrix multiply with the original instructions, plain loops
# C (rows x columns) = A (rows x k) * B (k x columns), matmul.py puts the matrices in memory
# one pass of dot does 2 values of k for 4 columns, 8 multiply-adds in 9 cycles
#
# $1 rows left       $4 start of this row of A    $7 A pointer    $10 the 4 sums
# $2 columns left    $5 B pointer                 $8 A values
# $3 k left          $6 C pointer                 $9 B values

        LD $1, 0($0)
        LD $4, 3($0)
        LD $6, 5($0)

row:    LD $2, 2($0)
        LD $5, 4($0)            # every row goes through all of B

col:    LD $3, 1($0)
        ADDI $7, $4, 0          # and every 4 columns through the same row of A
        ADDI $10, $0, 0

dot:    LD $8, 0($7)
        LD $9, 0($5)
        ADDI $3, $3, -1
        SIMALS $10, $10, $9, $8
        SIMAHS $10, $10, $9, $8
        ADDI $7, $7, 1
        ADDI $5, $5, 1
        BNE $3, $0, dot

        ST $10, 0($6)
        ADDI $6, $6, 1
        ADDI $2, $2, -1
        BNE $2, $0, col

        ADDI $4, $7, 0          # $7 stopped at the next row of A
        ADDI $1, $1, -1
        BNE $1, $0, row
        HALT
