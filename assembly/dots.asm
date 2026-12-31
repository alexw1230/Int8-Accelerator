# test program for DP4S and DP4SB: every way they can depend on something and on each other
# starts with data in lines 0 to 3, results go to registers and lines 16 to 18

        LD $1, 0($0)            # the bytes 1 to 16, byte 0 is 1
        LD $2, 1($0)            # 2 in every byte
        LD $3, 2($0)            # -128 in every byte
        LD $4, 3($0)            # sums close to the limits

# the two instructions, nothing in the way
        DP4S $5, $0, $1, $2     # 2 * (1+2+3+4) = 20, then 52, 84, 116
        DP4SB $6, $0, $2, $1, 0 # 20 in every word
        DP4SB $7, $0, $2, $1, 3 # 116 in every word
        DP4S $8, $1, $2, $2     # 16 added to the bytes of $1

# sums into the same register, no stalls
        DP4SB $9, $0, $2, $1, 0
        DP4SB $9, $9, $2, $1, 1
        DP4SB $9, $9, $2, $1, 2
        DP4S $9, $9, $2, $1     # 20+52+84 = 156, plus 20, 52, 84, 116
        SIMALS $9, $9, $2, $2   # an old one can go on with it, 514 * 514 = 264196 on top
        DP4S $9, $9, $2, $2     # and back, 16 more

# saturation
        DP4S $10, $4, $3, $3    # 65536 more in every word
        DP4SB $10, $10, $3, $2, 1 # 1024 less, from where it was clamped

# a load right ahead
        LD $11, 0($0)
        DP4S $12, $0, $11, $2   # stall, it multiplies the loaded line
        LD $13, 1($0)
        DP4SB $14, $0, $2, $13, 2 # stall, the same with rs3
        LD $15, 0($0)
        DP4S $15, $15, $2, $2   # no stall, the loaded line is only the sum so far

# the result used right behind
        DP4S $16, $0, $1, $2
        AU $17, $16, $16        # stall
        DP4S $18, $0, $1, $2
        ST $18, 16($0)          # no stall
        DP4S $19, $0, $1, $2
        DP4S $20, $0, $19, $2   # stall, it multiplies the last result
        DP4S $21, $0, $1, $2
        NOP
        ST $21, 17($0)          # one further behind
        DP4SB $22, $0, $2, $2, 0
        BNE $22, $0, taken      # stall, 16 is not 0
        ADDI $22, $0, 0
taken:  ADDI $23, $0, 5

# from an ALU op right ahead, no stalls
        ADDI $24, $0, 3
        DP4S $25, $0, $24, $1   # 3 * 1 in word 0
        ADDI $24, $0, 4
        DP4SB $26, $24, $24, $24, 0 # 4 + 4 * 4 in word 0, and all three are the same register

# $0
        DP4S $0, $1, $1, $1     # dropped
        AU $27, $0, $2          # so $27 = $2, no stall
        ST $25, 18($0)
