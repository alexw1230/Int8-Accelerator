"""Reference model of the 5 stage processor, for the expected results of a program.

python isa.py prog.mem      writes prog_exp.mem and prints the counters to expect

Starts with prog_data.mem in the data memory if that file exists.
Writes prog_data_exp.mem if there is anything in the data memory at the end.
Written from the ISA tables and shares nothing with asm.py, so one mistake can not hide in both.
"""
import sys
from pathlib import Path

DMEM_DEPTH = 1024
HALT = 0x7F << 25
MAX_CYCLES = 100000  # a program that is still running then is in a loop it never leaves


# LANES

def lanes(reg, width):
    """register to a list of lanes, lane 0 first"""
    return [reg >> low & (1 << width) - 1 for low in range(0, 128, width)]


def pack(values, width):
    """list of lanes back to a register"""
    return sum((value & (1 << width) - 1) << width * i for i, value in enumerate(values))


def signed(value, width):
    value &= (1 << width) - 1
    return value - (1 << width) if value >> (width - 1) else value


def sat(value, width):
    biggest = (1 << (width - 1)) - 1
    return max(-biggest - 1, min(biggest, value))


# INSTRUCTIONS

def multiply_add(op, rs1, rs2, rs3):
    """the 8 R4 instructions, op is {long, subtract, high}"""
    width = 64 if op & 4 else 32
    half = width // 2
    shift = half if op & 1 else 0
    sign = -1 if op & 2 else 1
    return pack([sat(signed(acc, width) + sign * signed(b >> shift, half) * signed(c >> shift, half), width)
                 for acc, b, c in zip(lanes(rs1, width), lanes(rs2, width), lanes(rs3, width))], width)


def dot_product(rs1, rs2, rs3, word=None):
    """DP4S, or DP4SB if there is a word of rs3 that everything uses"""
    b = [signed(byte, 8) for byte in lanes(rs2, 8)]
    c = [signed(byte, 8) for byte in lanes(rs3, 8)]
    sums = []
    for n, acc in enumerate(lanes(rs1, 32)):
        other = 4 * (n if word is None else word)
        sums.append(sat(signed(acc, 32) + sum(b[4 * n + k] * c[other + k] for k in range(4)), 32))
    return pack(sums, 32)


# op: (lane width, function of one lane of rs1 and rs2, sources it reads)
R3 = {
    1: (8, lambda a, b: abs(a - b), 2),  # ABSDB
    2: (32, lambda a, b: a + b, 2),  # AU
    3: (32, lambda a, b: bin(a).count("1"), 1),  # CNT1W
    4: (16, lambda a, b: sat(signed(a, 16) + signed(b, 16), 16), 2),  # AHS
    5: (32, lambda a, b: a & b, 2),  # AND
    7: (32, lambda a, b: max(signed(a, 32), signed(b, 32)), 2),  # MAXWS
    8: (32, lambda a, b: min(signed(a, 32), signed(b, 32)), 2),  # MINWS
    9: (32, lambda a, b: (a & 0xFFFF) * (b & 0xFFFF), 2),  # MLHU
    11: (32, lambda a, b: a | b, 2),  # OR
    12: (32, lambda a, b: 32 - a.bit_length(), 1),  # CNTLZ
    13: (32, lambda a, b: (a << 32 | a) >> (b & 31), 2),  # ROTW
    14: (32, lambda a, b: b - a, 2),  # SFWU
    15: (16, lambda a, b: sat(signed(b, 16) - signed(a, 16), 16), 2),  # SFHS
}


class Predictor:
    """the last 32 branches that were taken, each with a counter from 0 to 3, 2 and 3 predict taken"""

    def __init__(self):
        self.entries = {}  # low 5 bits of the pc: [pc, count]
        self.updates = []  # (first cycle that sees it, pc, taken)

    def lookup(self, pc, cycle):
        while self.updates and self.updates[0][0] <= cycle:
            _, branch, taken = self.updates.pop(0)
            entry = self.entries.get(branch % 32)
            if entry and entry[0] == branch:
                entry[1] = min(entry[1] + 1, 3) if taken else max(entry[1] - 1, 0)
            elif taken:
                self.entries[branch % 32] = [branch, 2]
        entry = self.entries.get(pc % 32)
        return bool(entry) and entry[0] == pc and entry[1] >= 2

    def learn(self, pc, taken, cycle):
        """a branch in EX, the table has it 2 cycles later"""
        self.updates.append((cycle + 2, pc, taken))


def run(program, data):
    """run until HALT, returns (registers, data memory, (cycles, retired, stalls, branches, mispredicts))

    data is {line: value}, lines that are not in it are 0
    """
    program = program + [HALT]
    regs, data = [0] * 32, dict(data)
    in_ex = []  # cycle each instruction is in EX
    cycle = 2  # cycle the previous instruction was in EX, slot 0 gets there in 3
    pc = stalls = branches = mispredicts = 0
    predictor = Predictor()
    wrong = False  # was the previous instruction a branch that was predicted wrong
    late_reg = 0  # register the previous instruction only has ready after MEM, 0 for none
    while cycle < MAX_CYCLES:
        instr = program[pc]
        major = instr >> 25
        rd, rs1, rs2, rs3 = (instr >> low & 31 for low in (0, 5, 10, 15))
        a, b, c = regs[rs1], regs[rs2], regs[rs3]
        imm = signed(instr >> 10, 15)
        result, needs, late = None, (), False  # needs is what has to be there in EX
        taken = False

        if major == 0 and not instr >> 24:  # LI
            low = 16 * (instr >> 21 & 7)
            result, needs = regs[rd] & ~(0xFFFF << low) | (instr >> 5 & 0xFFFF) << low, (rd,)
        elif major == 0 and not instr >> 23 & 1:  # R4, rs1 is the accumulator and is only needed in MEM
            result, needs, late = multiply_add(instr >> 20 & 7, a, b, c), (rs2, rs3), True
        elif major == 0:  # R3
            op = instr >> 15 & 15
            if op == 6:  # BCW
                result, needs = pack([a] * 4, 32), (rs1,)
            elif op == 10:  # MLHCU
                result, needs, late = pack([(word & 0xFFFF) * rs2 for word in lanes(a, 32)], 32), (rs1,), True
            elif op != 0:  # 0 is NOP
                width, function, sources = R3[op]
                result = pack([function(x, y) for x, y in zip(lanes(a, width), lanes(b, width))], width)
                needs, late = (rs1, rs2)[:sources], op == 9

        elif major == 0x01:  # ADDI
            result, needs = (a + imm) & 0xFFFFFFFF, (rs1,)
        elif major == 0x02:  # LD
            result, needs, late = data.get((a + imm) % DMEM_DEPTH, 0), (rs1,), True
        elif major == 0x03:  # ST, the value is only needed in MEM
            imm = signed((instr >> 15 & 0x3FF) << 5 | rd, 15)
            data[(a + imm) % DMEM_DEPTH] = b
            needs = (rs1,)
        elif major in (0x04, 0x05, 0x06, 0x07):  # BEQ BNE BLT BGE, word 0 and signed
            imm = signed((instr >> 15 & 0x3FF) << 5 | rd, 15)
            x, y = signed(a, 32), signed(b, 32)
            taken = {0x04: x == y, 0x05: x != y, 0x06: x < y, 0x07: x >= y}[major]
            needs = (rs1, rs2)
        elif major == 0x08:  # DP4S, rs1 is the accumulator here too
            result, needs, late = dot_product(a, b, c), (rs2, rs3), True
        elif major == 0x09:  # DP4SB
            result, needs, late = dot_product(a, b, c, instr >> 20 & 3), (rs2, rs3), True

        cycle += 1
        if late_reg and late_reg in needs:
            stalls += 1
            cycle += 1
        if major == 0x0A:  # RDCNT, two instructions ahead of it are not counted as retired yet
            retired = sum(earlier + 2 < cycle for earlier in in_ex)
            result = (cycle - 1, retired, stalls, branches, mispredicts)[instr >> 10 & 7]
        in_ex.append(cycle)

        if instr == HALT:
            return regs, data, (cycle + 2, len(in_ex), stalls, branches, mispredicts)
        if result is not None and rd != 0:
            regs[rd] = result
        late_reg = rd if late else 0
        predicted = False
        if major in (0x04, 0x05, 0x06, 0x07):
            branches += 1
            # fetched the cycle before the previous instruction was in EX, right behind a wrong one there is no lookup
            predicted = not wrong and len(in_ex) > 1 and predictor.lookup(pc, in_ex[-2] - 1)
            predictor.learn(pc, taken, in_ex[-1])
        wrong = taken != predicted
        if wrong:  # costs a cycle
            mispredicts += 1
            cycle += 1
        pc += imm if taken else 1
    sys.exit(f"no HALT after {MAX_CYCLES} cycles")


# FILES

def hex_groups(value):
    text = f"{value:032X}"
    return "_".join(text[i:i + 4] for i in range(0, 32, 4))


def regs_text(regs):
    return "".join(f"{hex_groups(value)} // ${n}\n" for n, value in enumerate(regs))


def data_text(data):
    """only the lines that are not 0"""
    return "".join(f"@{line:03X} {hex_groups(value)}\n" for line, value in sorted(data.items()) if value)


def read_program(path):
    lines = [line.split("//")[0].replace("_", "").strip() for line in path.read_text().splitlines()]
    return [int(line, 2) for line in lines if line]


def read_data(path):
    """lines of @ADDRESS VALUE, both in hex"""
    pairs = [line.split("//")[0].replace("_", "").split() for line in path.read_text().splitlines()]
    return {int(address[1:], 16): int(value, 16) for address, value in filter(None, pairs)}


def main():
    if len(sys.argv) != 2:
        sys.exit("usage: python isa.py prog.mem")
    source = Path(sys.argv[1])
    beside = lambda ending: source.with_name(source.stem + ending)
    data_file = beside("_data.mem")
    data = read_data(data_file) if data_file.exists() else {}
    if not data:
        print(f"no {data_file.name}, starting with an empty data memory")
    regs, data, (cycles, retired, stalls, branches, mispredicts) = run(read_program(source), data)

    beside("_exp.mem").write_text(regs_text(regs))
    if any(data.values()):
        beside("_data_exp.mem").write_text(data_text(data))
    print(f"{source.stem}: {cycles} cycles, {retired} retired, {stalls} stalls, {branches} branches, {mispredicts} mispredicts")


if __name__ == "__main__":
    main()
