"""Differential risk checks against the bundled Rust implementation.

The library is copied unchanged into a temporary directory, then two tiny
same-module visibility shims are appended for private methods. No expressions
in the source methods are rewritten. rustc builds it without Cargo/network.
"""
import os
from pathlib import Path
import random
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / "skills/qedgen/examples/rust/percolator/src"
RUSTC = os.environ.get("RUSTC", "rustc")
LIMIT = 2**128
IMAX = 2**127 - 1

SHIMS = r'''
pub fn oracle_bilateral(m: &RiskEngine, a:i128, b:i128, c:i128, d:i128) -> Result<(u128,u128)> {
    m.bilateral_oi_after(&a,&b,&c,&d)
}
pub fn oracle_gate(m: &RiskEngine, a:i128, b:i128, c:i128, d:i128) -> Result<()> {
    m.check_side_mode_for_trade(&a,&b,&c,&d)
}
'''

def cases():
    base = [1000,100,400,500,1000000,1000000,0,0,100,100,0,0,500,1000,1,2,
            100,50,10,-5,1000000,1000000,0,1000,10,20,-10,-20]
    yield base
    for index, values in {
        0:[0,499,500,1000,LIMIT-1], 1:[0,100,LIMIT-1], 2:[0,400,LIMIT-1],
        3:[0,1,500,LIMIT-1], 4:[0,500000,1000000], 5:[0,500000,1000000],
        6:[0,1], 7:[0,1], 8:[0,9,10,100,LIMIT-1], 9:[0,9,10,100,LIMIT-1],
        10:[0,1,2], 11:[0,1,2], 14:[0,1,IMAX,IMAX+1], 15:[0,2,IMAX,IMAX+1],
        16:[0,1,IMAX,LIMIT-1], 17:[-IMAX-1,-IMAX,-1,0,1,IMAX],
        18:[0,10,50,51,LIMIT-1], 19:[-IMAX-1,-1,0,1,IMAX],
        20:[-IMAX, -1000000,-1,0,1,1000000,IMAX], 21:[0,1000000,2000000],
        22:[0,1], 23:[0,1,1000,1000000000000],
        24:[-100,0,100],25:[-200,0,200],26:[-100,0,100],27:[-200,0,200],
    }.items():
        for value in values:
            row = base.copy()
            row[index] = value
            yield row
    # Boundary equality distinguishes strict maintenance from inclusive initial.
    for capital in [0,1,2,49,50,51,99,100,101]:
        row = base.copy()
        row[16:23] = [capital,0,0,0,1000000,1000000,0]
        yield row
    for capital,pnl,fee in [(0,-IMAX-1,-IMAX-1),(LIMIT-1,IMAX,0),
                            (0,-IMAX-1,0),(0,-IMAX,-1)]:
        row = base.copy()
        row[16],row[17],row[19] = capital,pnl,fee
        yield row
    # Representable effective-position product, overflow later in notional.
    for position,price in [(IMAX,1000000000000),(IMAX,1)]:
        row = base.copy()
        row[4:6] = [1,1]
        row[20:24] = [position,1,0,price]
        yield row
    rng = random.Random(86)
    for _ in range(600):
        row = base.copy()
        row[0:4] = [rng.randrange(10000) for _ in range(4)]
        row[4:6] = [rng.randrange(1000001) for _ in range(2)]
        row[6:8] = [rng.randrange(2),rng.randrange(2)]
        row[8:10] = [rng.randrange(1000),rng.randrange(1000)]
        row[10:12] = [rng.randrange(3),rng.randrange(3)]
        row[16:23] = [rng.randrange(10000),rng.randrange(-10000,10000),
                      rng.randrange(10000),rng.randrange(-10000,10000),
                      rng.randrange(-10000000,10000000),rng.choice([0,500000,1000000]),rng.randrange(2)]
        row[24:28] = [rng.randrange(-1000,1000) for _ in range(4)]
        yield row


def main():
    rows = list(cases())
    data = "".join(" ".join(map(str,row)) + "\n" for row in rows)
    with tempfile.TemporaryDirectory(prefix="solanaos-percolator-") as directory:
        tmp = Path(directory)
        for source in SOURCE.glob("*.rs"):
            shutil.copy2(source,tmp / source.name)
        with (tmp / "percolator.rs").open("a") as file:
            file.write(SHIMS)
        subprocess.run([RUSTC,"--edition=2021","--crate-name=percolator","--crate-type=rlib",
            "--cfg",'feature="test"',"-A","warnings",str(tmp / "percolator.rs"),
            "-o",str(tmp / "libpercolator.rlib")],check=True)
        subprocess.run([RUSTC,"--edition=2021",str(ROOT / "lean/tests/risk_oracle.rs"),
            "--extern",f"percolator={tmp / 'libpercolator.rlib'}","-o",str(tmp / "oracle")],check=True)
        expected = subprocess.check_output([str(tmp / "oracle")],input=data,text=True).splitlines()
    actual = subprocess.check_output([str(ROOT / "lean/.lake/build/bin/riskOracle")],input=data,text=True).splitlines()
    assert len(actual) == len(expected) == len(rows)
    for index,(got,want) in enumerate(zip(actual,expected)):
        assert got == want, f"case {index}: {rows[index]}\nLean: {got}\nRust: {want}"
    print(f"{len(rows)} Rust/Lean risk differential cases passed (14 outputs each)")


if __name__ == "__main__":
    main()
