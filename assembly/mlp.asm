# neural network with int8 weights, any number of layers and images, mlp.py puts everything in memory
# a layer is a matrix multiply, rows are images: sums (images x outputs) = A (images x inputs) * B (inputs x outputs)
# it works like mm_int8, 16 outputs at a time. Then ReLU, divide by 2^shift and limit to 127 make them the A of the next layer
#
# the 16 lines that describe a layer, one layer after the other from line 0:
# 0 images    1 blocks of 16 inputs    2 blocks of 16 outputs    3 where A starts    4 where B starts    5 where the sums go
# 6 where A of the next layer starts, 0 for the last layer
# 7 biggest sum that stays under 128    8 to 11 how far to rotate    12 to 15 the byte to keep, a line for every 4 outputs
#
# $1 A pointer                  $5 next A pointer, 0 in the last layer   $12 A values, 16 inputs
# $2 B pointer                  $6 where a loop over the images ends     $13 images
# $3 sums pointer               $7 blocks of inputs left                 $14 blocks of outputs left
# $4 where these sums start     $8 to $11 the sums for 16 outputs        $15 lines that describe this layer
# $16 to $31 B values, 4 inputs and 4 outputs each, then what the scaling needs

layer:  LD $13, 0($15)
        LD $14, 2($15)
        LD $2, 4($15)
        LD $4, 5($15)
        LD $5, 6($15)

# NEXT 16 OUTPUTS
outs:   LD $1, 3($15)
        LD $7, 1($15)

# FIRST BLOCK OF INPUTS, the sums start from 0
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

        # inputs 0 to 3
        DP4SB $8, $0, $16, $12, 0
        DP4SB $9, $0, $17, $12, 0
        DP4SB $10, $0, $18, $12, 0
        DP4SB $11, $0, $19, $12, 0

        # inputs 4 to 7
        DP4SB $8, $8, $20, $12, 1
        DP4SB $9, $9, $21, $12, 1
        DP4SB $10, $10, $22, $12, 1
        DP4SB $11, $11, $23, $12, 1

        # inputs 8 to 11
        DP4SB $8, $8, $24, $12, 2
        DP4SB $9, $9, $25, $12, 2
        DP4SB $10, $10, $26, $12, 2
        DP4SB $11, $11, $27, $12, 2

        # inputs 12 to 15
        DP4SB $8, $8, $28, $12, 3
        DP4SB $9, $9, $29, $12, 3
        DP4SB $10, $10, $30, $12, 3
        DP4SB $11, $11, $31, $12, 3

        ST $8, 0($3)
        ST $9, 1($3)
        ST $10, 2($3)
        ST $11, 3($3)
        ADDI $3, $3, 4
        BNE $1, $6, first

        ADDI $7, $7, -1
        BEQ $7, $0, scale

# THE OTHER BLOCKS OF INPUTS, the sums go on from what is in memory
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

        # inputs 0 to 3
        DP4SB $8, $8, $16, $12, 0
        DP4SB $9, $9, $17, $12, 0
        DP4SB $10, $10, $18, $12, 0
        DP4SB $11, $11, $19, $12, 0

        # inputs 4 to 7
        DP4SB $8, $8, $20, $12, 1
        DP4SB $9, $9, $21, $12, 1
        DP4SB $10, $10, $22, $12, 1
        DP4SB $11, $11, $23, $12, 1

        # inputs 8 to 11
        DP4SB $8, $8, $24, $12, 2
        DP4SB $9, $9, $25, $12, 2
        DP4SB $10, $10, $26, $12, 2
        DP4SB $11, $11, $27, $12, 2

        # inputs 12 to 15
        DP4SB $8, $8, $28, $12, 3
        DP4SB $9, $9, $29, $12, 3
        DP4SB $10, $10, $30, $12, 3
        DP4SB $11, $11, $31, $12, 3

        ST $8, 0($3)
        ST $9, 1($3)
        ST $10, 2($3)
        ST $11, 3($3)
        ADDI $3, $3, 4
        BNE $1, $6, next

        ADDI $7, $7, -1
        BNE $7, $0, more

# SCALE THE SUMS, 4 lines of int32 become 1 line of int8
scale:  BEQ $5, $0, last
        LD $16, 7($15)
        LD $17, 8($15)
        LD $18, 9($15)
        LD $19, 10($15)
        LD $20, 11($15)
        LD $21, 12($15)
        LD $22, 13($15)
        LD $23, 14($15)
        LD $24, 15($15)
        ADDI $3, $4, 0
        AU $6, $5, $13

image:  LD $8, 0($3)
        LD $9, 1($3)
        LD $10, 2($3)
        LD $11, 3($3)
        ADDI $3, $3, 4

        # ReLU
        MAXWS $8, $8, $0
        MAXWS $9, $9, $0
        MAXWS $10, $10, $0
        MAXWS $11, $11, $0

        # limit
        MINWS $8, $8, $16
        MINWS $9, $9, $16
        MINWS $10, $10, $16
        MINWS $11, $11, $16

        # divide, nothing is negative anymore so a rotate is enough, and it puts the result in the right byte
        ROTW $8, $8, $17
        ROTW $9, $9, $18
        ROTW $10, $10, $19
        ROTW $11, $11, $20

        # throw away the remainder
        AND $8, $8, $21
        AND $9, $9, $22
        AND $10, $10, $23
        AND $11, $11, $24

        # all 16 into one register
        OR $8, $8, $9
        OR $10, $10, $11
        OR $8, $8, $10
        ST $8, 0($5)
        ADDI $5, $5, 1
        BNE $5, $6, image

        ADDI $14, $14, -1
        BNE $14, $0, outs
        ADDI $15, $15, 16
        J layer

# THE LAST LAYER, the sums are the answer and stay in memory
last:   ADDI $4, $3, 0
        ADDI $14, $14, -1
        BNE $14, $0, outs
        HALT