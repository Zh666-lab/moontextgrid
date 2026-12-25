"""Check public time transforms against exact arithmetic on binary64 inputs."""
import argparse
from fractions import Fraction
import math
from pathlib import Path
import random
import shutil
import struct
import subprocess
import tempfile


ROOT = Path(__file__).resolve().parents[1]
PROBE = r'''
fn probe(row : Array[Int64]) -> Bool {
  let v = row.map(fn(bits) { bits.reinterpret_as_double() })
  let result = try {
    let g = @tg.grid(v[0], v[2], [
      @tg.point_tier("p", v[0], v[2], [{ time: v[1], label: "event" }]),
    ])
    let out = if v[4] == 0 {
      @tg.rebase(g, v[5])
    } else {
      @tg.affine(g, v[3], v[4], v[5])
    }
    let point = @tg.points_between(out.tiers[0], out.start, out.end)[0]
    Some((out.start, point.time, out.end))
  } catch { _ => None }
  if v[6] == v[8] { result == None } else { result == Some((v[6], v[7], v[8])) }
}
fn main {
  let rows : Array[Array[Int64]] = [INPUTS]
  for i, row in rows {
    if !probe(row) { println("mismatch at case \{i}") }
  }
  println(rows.length())
}
'''


def expected(times, origin, factor, offset):
    # factor zero is the probe's rebase selector, never passed to affine.
    k = Fraction(factor or 1)
    c = Fraction(offset) + (Fraction(origin) * (1 - k) if factor else -Fraction(times[0]))
    try:
        a, t, b = (float(Fraction(x) * k + c) for x in times)
        if a < t < b and math.isfinite(b - a):
            return [a, t, b]
    except OverflowError:
        pass
    return [0, 0, 0]  # an invalid grid is the sentinel for a required error


def vectors(seed):
    rng = random.Random(seed)
    for i in range(512):
        unit = math.ldexp(1.0, rng.randint(-1074, 1010))
        times = [x * unit for x in sorted(rng.sample(range(-100, 101), 3))]
        origin = math.ldexp(rng.uniform(-1, 1), rng.randint(-1074, 1023))
        factor = [0, 2, 0.5, 1.5, rng.uniform(0.1, 4),
                  math.ldexp(1.0, rng.randint(-1074, 1023))][i % 6]
        offset = (origin if factor == 2 else
                  -origin * 0.5 if factor == 0.5 else
                  rng.uniform(-100, 100) * unit if i % 5 else origin)
        yield times + [origin, factor, offset] + expected(times, origin, factor, offset)


def literal(x):
    # Transport the original bits, not an implementation's decimal rendition.
    return str(struct.unpack('>q', struct.pack('>d', x or 0.0))[0]) + 'L'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--target', default='wasm-gc', choices=['wasm-gc', 'wasm', 'js', 'native'])
    ap.add_argument('--seed', type=int, default=12345)
    args = ap.parse_args()
    cases = list(vectors(args.seed))
    with tempfile.TemporaryDirectory(prefix='timeline-oracle-') as tmp:
        root = Path(tmp)
        for f in ROOT.iterdir():
            if f.name in ['moon.mod', 'moon.pkg'] or (f.suffix == '.mbt' and not f.name.endswith('_wbtest.mbt')):
                shutil.copyfile(f, root / f.name)
        d = root / 'probe'
        d.mkdir()
        (d / 'moon.pkg').write_text('import { "Zh666-lab/moontextgrid" @tg, }\npkgtype(kind: "executable")\n')
        inputs = ',\n'.join('[' + ','.join(map(literal, row)) + ']' for row in cases)
        (d / 'main.mbt').write_text(PROBE.replace('INPUTS', inputs), encoding='utf-8')
        result = subprocess.run(['moon', 'run', 'probe', '--deny-warn', '--target', args.target],
                                cwd=root, check=True, stdout=subprocess.PIPE, text=True, timeout=300)
        if result.stdout.strip() != str(len(cases)):
            raise AssertionError(result.stdout[:1000])
        rejected = sum(row[6] == row[8] for row in cases)
        print(f'timeline: {len(cases)} PASS, required errors: {rejected}, seed: {args.seed}, target: {args.target}')


if __name__ == '__main__':
    main()
