"""Tests for asm.py, run with: python test_asm.py

Expected words are written out field by field from the ISA tables, not taken from asm.py.
"""
from asm import AsmError, assemble

num_tests = num_errors = 0


def check(name, source, expected, ta=False):
    """expected is a list of binary strings, or part of an error message"""
    global num_tests, num_errors
    num_tests += 1
    try:
        got = [f"{word:032b}" for word, _, _ in assemble(source, ta)]
    except AsmError as error:
        got = str(error)
    if isinstance(expected, str):
        ok = isinstance(got, str) and expected in got
    else:
        ok = got == [word.replace("_", "") for word in expected]
    num_errors += not ok
    print("PASS" if ok else "FAIL", name)
    if not ok:
        print("    got", got)
        print("    exp", expected)


HALT = "1111111_0000000000000000000000000"

# FORMATS

# a) normal: one of each, rd 1, rs1 2, rs2 4, rs3 8 so a swapped field shows
check("LI", "LI $1, 5, 0x1234", ["0000000_0_101_0001001000110100_00001", HALT])
check("R4", "SLMAHS $1, $2, $4, $8", ["0000000_10_101_01000_00100_00010_00001", HALT])
check("R3", "ROTW $1, $2, $4", ["0000000_11_00001101_00100_00010_00001", HALT])
check("R3 one source", "CNTLZ $1, $2", ["0000000_11_00001100_00000_00010_00001", HALT])
check("MLHCU", "MLHCU $1, $2, 19", ["0000000_11_00001010_10011_00010_00001", HALT])
check("NOP", "NOP", ["0000000_11_00000000_00000_00000_00000", HALT])

# b) normal: the memory ones, 0x1234 has different bits in both halves of the split ST immediate
check("ADDI", "ADDI $1, $2, 0x1234", ["0000001_001001000110100_00010_00001", HALT])
check("LD", "LD $1, 0x1234($2)", ["0000010_001001000110100_00010_00001", HALT])
check("ST", "ST $4, 0x1234($2)", ["0000011_0010010001_00100_00010_10100", HALT])
check("RDCNT", "RDCNT $1, 2", ["0001010_000000000000010_00000_00001", HALT])

# c) normal: the dot products, word 2 of rs3 for DP4SB
check("DP4S", "DP4S $1, $2, $4, $8", ["0001000_00000_01000_00100_00010_00001", HALT])
check("DP4SB", "DP4SB $1, $2, $4, $8, 2", ["0001001_00010_01000_00100_00010_00001", HALT])

# d) edge: biggest register, index, constant and immediate
check("LI max", "LI $31, 7, 0xFFFF", ["0000000_0_111_1111111111111111_11111", HALT])
check("R4 max", "SLMSHS $31, $31, $31, $31", ["0000000_10_111_11111_11111_11111_11111", HALT])
check("MLHCU max", "MLHCU $31, $31, 31", ["0000000_11_00001010_11111_11111_11111", HALT])

# e) edge: a negative immediate is two's complement, 16 bits in LI and 15 in the others
check("LI negative", "LI $1, 0, -2", ["0000000_0_000_1111111111111110_00001", HALT])
check("ADDI negative", "ADDI $1, $2, -2", ["0000001_111111111111110_00010_00001", HALT])
check("LD negative", "LD $1, -2($2)", ["0000010_111111111111110_00010_00001", HALT])
check("ST negative", "ST $4, -2($2)", ["0000011_1111111111_00100_00010_11110", HALT])

# f) edge: both ends of the 15 bit immediate
check("LD ends", "LD $31, 16383($31)\nLD $0, -16384($0)",
      ["0000010_011111111111111_11111_11111", "0000010_100000000000000_00000_00000", HALT])
check("ST ends", "ST $31, 16383($31)\nST $0, -16384($0)",
      ["0000011_0111111111_11111_11111_11111", "0000011_1000000000_00000_00000_00000", HALT])

# BRANCHES AND LABELS

NOP = "0000000_11_00000000_00000_00000_00000"

# a) normal: each branch jumps ahead by 2, rs1 is 2 and rs2 is 4
check("BEQ", "BEQ $2, $4, end\nNOP\nend: HALT", ["0000100_0000000000_00100_00010_00010", NOP, HALT])
check("BNE", "BNE $2, $4, end\nNOP\nend: HALT", ["0000101_0000000000_00100_00010_00010", NOP, HALT])
check("BLT", "BLT $2, $4, end\nNOP\nend: HALT", ["0000110_0000000000_00100_00010_00010", NOP, HALT])
check("BGE", "BGE $2, $4, end\nNOP\nend: HALT", ["0000111_0000000000_00100_00010_00010", NOP, HALT])

# b) normal: the shortcuts, BGT is a BLT with the registers swapped and BLE is a BGE
check("J", "J end\nNOP\nend: HALT", ["0000100_0000000000_00000_00000_00010", NOP, HALT])
check("BGT", "BGT $2, $4, end\nNOP\nend: HALT", ["0000110_0000000000_00010_00100_00010", NOP, HALT])
check("BLE", "BLE $2, $4, end\nNOP\nend: HALT", ["0000111_0000000000_00010_00100_00010", NOP, HALT])

# c) normal: backwards, comments and a label on its own line do not take a slot, 0 - 1 = -1
check("back", "loop:  # top\n\n# add\nNOP\nBEQ $2, $4, loop", [NOP, "0000100_1111111111_00100_00010_11111", HALT])

# d) edge: a branch to itself is offset 0, and to the next slot it is 1
check("self", "here: J here\nJ next\nnext: HALT",
      ["0000100_0000000000_00000_00000_00000", "0000100_0000000000_00000_00000_00001", HALT])

# e) edge: 40 ahead needs both halves of the split offset, 40 = 1_01000
check("far", "J end\n" + "NOP\n" * 39 + "end: HALT", ["0000100_0000000001_00000_00000_01000"] + [NOP] * 39 + [HALT])

# f) edge: two labels on one slot, and names are case sensitive
check("two labels", "a:\nA: NOP\nB: b: J A\nJ b", [NOP, "0000100_1111111111_00000_00000_11111",
      "0000100_1111111111_00000_00000_11111", HALT])

# g) edge: a label at the very end points to the HALT that gets added
check("end label", "J end\nend:", ["0000100_0000000000_00000_00000_00001", HALT])
check("end after HALT", "J end\nHALT\nend:", ["0000100_0000000000_00000_00000_00010", HALT, HALT])

# LAYOUT

# a) normal: comments, blank lines, lower case and no spaces after commas
check("spacing", "# title\n\n  au $1,$2,$4  # add\n\tnop\n",
      ["0000000_11_00000010_00100_00010_00001", "0000000_11_00000000_00000_00000_00000", HALT])

# HALT

# a) normal: a HALT at the end is not doubled
check("HALT written", "NOP\nHALT", ["0000000_11_00000000_00000_00000_00000", HALT])

# b) edge: a HALT in the middle still gets one at the end
check("HALT inside", "HALT\nNOP", [HALT, "0000000_11_00000000_00000_00000_00000", HALT])

# c) edge: an empty program is just HALT
check("HALT alone", "# nothing here", [HALT])

# TA SYNTAX

# a) normal: immediate before index, and the W names
check("TA LI", "LI $1, 0x1234, 5", ["0000000_0_101_0001001000110100_00001", HALT], ta=True)
check("TA names", "SIMSLW $1, $2, $4, $8", ["0000000_10_010_01000_00100_00010_00001", HALT], ta=True)

# b) edge: the TA's file without --ta is an error and not a wrong program
check("TA LI without --ta", "LI $1, 0x1234, 5", "line 1: '0x1234' does not fit")

# ERRORS

# a) normal: the line number counts comments and blank lines
check("unknown name", "# title\n\nADDD $1, $2, $3", "line 3: unknown instruction 'ADDD'")

# b) normal: one of each mistake
check("register too big", "AU $1, $2, $32", "'$32' does not fit")
check("index too big", "LI $1, 8, 5", "'8' does not fit")
check("immediate too big", "LI $1, 0, 65536", "'65536' does not fit")
check("constant too big", "MLHCU $1, $2, 32", "'32' does not fit")
check("operand missing", "AU $1, $2", "AU takes 3 operands")
check("operand extra", "CNTLZ $1, $2, $3", "CNTLZ takes 2 operands")
check("register missing $", "AU $1, 2, $3", "expected a register")
check("$ on a constant", "MLHCU $1, $2, $3", "expected a number")

# c) normal: mistakes in the memory ones
check("offset too big", "LD $1, 16384($2)", "'16384' does not fit")
check("offset too small", "ST $1, -16385($2)", "'-16385' does not fit")
check("ADDI too big", "ADDI $1, $2, 16384", "'16384' does not fit")
check("word too big", "DP4SB $1, $2, $4, $8, 4", "'4' does not fit")
check("word missing", "DP4SB $1, $2, $4, $8", "DP4SB takes 5 operands")
check("counter too big", "RDCNT $1, 5", "'5' does not fit")
check("offset missing", "LD $1, ($2)", "LD needs an address like 4($2)")
check("base missing", "ST $1, 4", "ST needs an address like 4($2)")
check("base without $", "LD $1, 4(2)", "expected a register")

# d) normal: mistakes with labels
check("no such label", "NOP\nJ nowhere", "line 2: there is no label 'nowhere'")
check("label twice", "a: NOP\na: NOP", "line 2: label 'a' is already used")
check("number as label", "BEQ $1, $2, 5", "there is no label '5'")
check("label missing", "BNE $1, $2", "BNE takes 3 operands")
check("too far ahead", "J end\n" + "NOP\n" * 16383 + "end: HALT", "'16384' does not fit")

# e) edge: every bad line is reported at once, not just the first
check("two errors", "AU $1\nNOP\nBAD", "line 1: AU takes 3 operands (rd, rs1, rs2), got 1\nline 3: unknown instruction 'BAD'")

print("------------------------------------------------")
print(f"{num_tests} tests, {num_errors} errors -> {'FAILURES' if num_errors else 'ALL PASSED'}")
print("------------------------------------------------")
