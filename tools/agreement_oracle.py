"""Exact rational, quadratic-overlap oracle for the public agreement API.
Python standard library only. Original synthetic cases; no external source copied.
Runs in a disposable module, never rewrites project files. --published tests an
exact registry version with a new, credential-free MOON_HOME and dependency dir.
"""
import argparse
from collections import defaultdict
from fractions import Fraction as F
import itertools
import json
import math
import os
from pathlib import Path
import random
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]


def vectors():
    def model(r, h):
        return dict(schema='moontextgrid/1', start=r[0][0], end=r[-1][1], tiers=[
            dict(kind='interval', name=n, start=z[0][0], end=z[-1][1], entries=z)
            for n, z in [('r', r), ('h', h)]])

    def partition(times, labels):
        return [[a, b, c] for a, b, c in zip(times, times[1:], labels)]

    # Exhaustive independent label paths, including constant/disjoint/negative kappa.
    paths = list(itertools.product(['', '语音'], repeat=4))
    for r, h in itertools.product(paths, repeat=2):
        yield model(partition([0., .25, .5, .75, 1.], r),
                    partition([0., .25, .5, .75, 1.], h))
    rng = random.Random(20261205)
    for k in range(80):
        a, b = (-4.1, 97.36) if k % 2 else (0., 1.)
        rtimes = [a] + sorted(rng.uniform(a, b) for _ in range(6)) + [b]
        htimes = [a] + sorted(rng.uniform(a, b) for _ in range(7)) + [b]
        r = partition(rtimes, [rng.choice(['', 'a', '语音']) for _ in range(7)])
        h = partition(htimes, [rng.choice(['', 'a', '语音']) for _ in range(8)])
        yield model(r, h)
        yield model(h, r)
        # Semantically equal but differently fragmented on both sides.
        r = partition(rtimes, ['a'] * 3 + ['b'] * 4)
        same = [[a, rtimes[3], 'a'], [rtimes[3], b, 'b']]
        yield model(r, same)
        yield model(partition(rtimes, ['a'] * 7), partition(htimes, ['a'] * 8))
    for end in [1., 1e308, 1e-300]:
        for small in [end * 1e-20, end * 1e-300, math.ulp(0.)]:
            if not 0 < small < end:
                continue
            r = [[0., small, ''], [small, end, 'a']]
            flat = [[0., end, 'a']]
            yield model(r, r)
            yield model(r, flat)
            yield model(flat, r)
    # Subnormal *domains* (not only rare categories in a normal domain):
    # raw chance-disagreement time products may round to zero or lose bits.
    for unit in [math.ulp(0.), 1e-320, 1e-308]:
        end = 6 * unit
        r = [[0., 2 * unit, 'a'], [2 * unit, end, 'b']]
        h = [[0., 2 * unit, 'b'], [2 * unit, end, 'a']]
        yield model(r, r)
        yield model(r, h)
        yield model(h, r)
        yield model(r, [[0., end, 'a']])
    # Extremely rare classes in a larger domain. Dividing each overlap by
    # the domain first can quantize the two weights in different directions.
    tick = math.ulp(0.)
    for end in [.7, .75, .8, .6, .5, 1., 2.]:
        for step in [1, 2, 3, 4, 5, 6, 9, 15, 30]:
            r = partition([0., tick, end], 'ab')
            h = partition([0., tick * step, end], 'ab')
            yield model(r, h)
            yield model(h, r)
    # Differences that look tied after binary64 subtraction; true ties must
    # remain stable. Include full and partial coverage with multiple labels.
    for times in [[1e-17, 1., 2.], [-2., -1., -1e-17], [0., .05, .21],
                  [-tick, 0., tick], [-1e308, -tick, 0.], [0., 1., 2.]]:
        yield model(partition(times, 'ab'), partition(times, ['a', '']))
    # Repeated disjoint occurrences test cell/marginal summation.
    times = [i / 1000 for i in range(1001)]
    r = partition(times, ['a' if i % 2 else '' for i in range(1000)])
    h = partition(times, ['a' if i % 3 else 'b' for i in range(1000)])
    yield model(r, h)


def oracle(g):
    r, h = [t['entries'] for t in g['tiers']]
    duration = F(g['end']) - F(g['start'])
    cells = defaultdict(F)
    # Deliberately quadratic cartesian intersections: no production sweep,
    # coalescing, integer time accumulator or cleared-denominator formula.
    for a, b, x in r:
        for c, d, y in h:
            overlap = min(F(b), F(d)) - max(F(a), F(c))
            if overlap > 0:
                cells[x, y] += overlap
    rc, hc = defaultdict(F), defaultdict(F)
    match = F(0)
    for (x, y), d in cells.items():
        rc[x] += d
        hc[y] += d
        if x == y:
            match += d
    observed = match / duration
    expected = sum((d * hc[x] for x, d in rc.items()), F(0)) / duration**2
    kappa = None if expected == 1 else (observed - expected) / (1 - expected)
    return dict(duration=duration, matching_duration=match, observed=observed,
                expected=expected, kappa=kappa), cells


PROBE = r'''
///|
fn main {
  try {
    for text in INPUTS {
      let g = @tg.parse_json(text)
      let a = @tg.agreement(g.tiers[0], g.tiers[1])
      println(Json::object({
        "input": @tg.to_json(g),
        "longest": Json::array(g.tiers.map(fn(t) raise @tg.GridError {
          Json::array(@tg.longest_intervals(t, 5).map(fn(x) { Json::number(x.start) }))
        })),
        "summary": Json::array(g.tiers.map(fn(t) raise @tg.GridError {
          let summary = @tg.summarize(t)
          Json::array([Json::number(summary.labelled_duration), Json::number(summary.coverage),
            Json::array(@tg.label_statistics(t).map(fn(s) {
              Json::array([Json::string(s.label), Json::number(s.duration), Json::number(s.entries.to_double())])
            }))])
        })),
        "duration": Json::number(a.duration),
        "matching_duration": Json::number(a.matching_duration),
        "observed": Json::number(a.observed),
        "expected": Json::number(a.expected),
        "kappa": match a.kappa {Some(k) => Json::number(k); None => Json::null()},
        "confusion": Json::array(a.confusion.map(fn(c) {
          Json::array([Json::string(c.reference), Json::string(c.hypothesis), Json::number(c.duration)])
        })),
      }).stringify())
    }
  } catch { e => abort("\{e.to_repr()}") }
}
'''


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--target', default='wasm-gc', choices=['wasm-gc', 'wasm', 'js', 'native'])
    ap.add_argument('--published')
    ap.add_argument('--module-root', type=Path, default=ROOT)
    ap.add_argument('--dump', type=Path)
    args = ap.parse_args()
    cases = list(vectors())
    with tempfile.TemporaryDirectory(prefix='textgrid-exact-oracle-') as tmp:
        root = Path(tmp)
        env = dict(os.environ)
        if args.published:
            for key in ['GH_TOKEN', 'GITHUB_TOKEN', 'MOONCAKES_TOKEN', 'MOON_REGISTRY', 'MOON_CORE_OVERRIDE']:
                env.pop(key, None)
            env['MOON_HOME'] = str(root / 'home')
            (root / 'moon.mod').write_text('name = "verify/exact_consumer"\nversion = "0.0.1"\nimport { "Zh666-lab/moontextgrid@%s", }\n' % args.published)
            probe = root
            subprocess.run(['moon', 'update'], cwd=root, env=env, check=True, timeout=300)
        else:
            source = args.module_root.resolve()
            for f in source.iterdir():
                if f.name in ['moon.mod', 'moon.pkg'] or (f.suffix == '.mbt' and not f.name.endswith('_wbtest.mbt')):
                    shutil.copyfile(f, root / f.name)
            probe = root / 'probe'
            probe.mkdir()
        (probe / 'moon.pkg').write_text('import { "Zh666-lab/moontextgrid" @tg, }\npkgtype(kind: "executable")\n')
        inputs = '[' + ',\n'.join(json.dumps(json.dumps(g, ensure_ascii=False), ensure_ascii=False) for g in cases) + ']'
        (probe / 'main.mbt').write_text(PROBE.replace('INPUTS', inputs), encoding='utf-8')
        command = ['moon', 'run', '.' if args.published else 'probe', '--deny-warn', '--target', args.target]
        result = subprocess.run(command, cwd=root, env=env, capture_output=True, text=True, encoding='utf-8', timeout=300)
        if result.returncode:
            raise RuntimeError(result.stdout + result.stderr)
        if args.dump:
            args.dump.write_text(result.stdout, encoding='utf-8')
        rows = [json.loads(line, parse_int=float) for line in result.stdout.splitlines()]
        assert len(rows) == len(cases), (len(rows), len(cases))
        for i, row in enumerate(rows):
            assert row['input'] == cases[i], (i, 'input changed', row['input'], cases[i])
            want, cells = oracle(cases[i])
            assert len(row['longest']) == len(row['summary']) == 2, i
            for tier, ranked in zip(cases[i]['tiers'], row['longest']):
                entries = [e for e in tier['entries'] if e[2]]
                ordered = sorted(entries, key=lambda e: F(e[0]) - F(e[1]))
                assert ranked == [e[0] for e in ordered[:5]], (i, 'rank', ranked)
            for t, (labelled, coverage, statistics) in zip(cases[i]['tiers'], row['summary']):
                ds, ns = defaultdict(F), defaultdict(int)
                for a, b, label in t['entries']:
                    ds[label] += F(b) - F(a)
                    ns[label] += 1
                duration = F(t['end']) - F(t['start'])
                covered = sum((d for label, d in ds.items() if label), F(0))
                assert 0 <= coverage <= 1, (i, 'coverage bounds', coverage)
                assert labelled == float(covered), (i, 'labelled_duration')
                assert coverage == float(covered / duration), (i, 'coverage')
                assert [label for label, _, _ in statistics] == list(ds), i
                for label, d, n in statistics:
                    assert n == ns[label] and d == float(ds[label]), (i, 'statistics', label)

            for key, value in want.items():
                got = row[key]
                if value is None:
                    assert got is None, (i, key, got, value)
                else:
                    assert got is not None and math.isfinite(got), (i, key, got, value)
                    assert got == float(value), (i, key, got, float(value))
            actual = {(x, y): d for x, y, d in row['confusion']}
            assert len(actual) == len(row['confusion']) and actual.keys() == cells.keys(), i
            for pair, value in cells.items():
                assert actual[pair] == float(value), (i, pair)
            assert 0 <= row['observed'] <= 1 and 0 <= row['expected'] <= 1, i
            if row['kappa'] is not None:
                assert -1 <= row['kappa'] <= 1, i
        print(json.dumps(dict(oracle='Python Fraction exact rational, quadratic intersection', cases=len(rows), target=args.target, published=args.published, status='PASS')))


if __name__ == '__main__':
    main()
