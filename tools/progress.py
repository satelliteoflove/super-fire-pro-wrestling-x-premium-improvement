#!/usr/bin/env python3
"""Feed the progress page (progress/, served on port 8100).  Three append-only data files:

  progress/data/runs.jsonl     one line per benchmark run of one build in one scenario
  progress/data/journal.jsonl  one line per note: what was tried, found or decided
  progress/data/status.json    where the work stands right now

  tools/progress.py run BUILD SCENARIO build/dir/load.csv [--note TEXT]
      BUILD is a short name for the ROM that was measured ('original', 'v1-sprites', ...);
      SCENARIO is the match and Shadows setting (br_on, tag_on, br_auto, tag_auto, 1v1_on, ...)
  tools/progress.py note KIND "text"       KIND: step | finding | problem | decision | milestone
  tools/progress.py status --phase "..." --doing "..." [--next "a" --next "b"] [--done "..."]
"""
import argparse, json, os, subprocess, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
D = os.path.join(ROOT, 'progress', 'data')


def now(): return time.strftime('%Y-%m-%dT%H:%M:%S%z')


def commit():
    try: return subprocess.check_output(['git', '-C', ROOT, 'rev-parse', '--short', 'HEAD'], text=True).strip()
    except Exception: return ''


def append(name, obj):
    os.makedirs(D, exist_ok=True)
    with open(os.path.join(D, name), 'a') as f: f.write(json.dumps(obj, separators=(',', ':')) + '\n')


def run(a):
    import summarize
    s = summarize.one(a.csv)
    s.pop('whatif', None)
    s.update(ts=a.ts or now(), commit=commit(), build=a.build, scenario=a.scenario, note=a.note or '')
    append('runs.jsonl', s)
    print('%s %s: speed %.3f, long passes %.1f%%, slowest minute %.2f, load mean %.2f' % (a.build, a.scenario, s['speed'], 100 * s['late'], s['worst60'] or 0, s['load']['mean']))


def note(a):
    append('journal.jsonl', dict(ts=now(), commit=commit(), kind=a.kind, text=a.text))


def status(a):
    p = os.path.join(D, 'status.json')
    s = json.load(open(p)) if os.path.exists(p) else {}
    if a.phase: s['phase'] = a.phase
    if a.doing: s['doing'] = a.doing
    if a.next is not None: s['next'] = a.next
    if a.done: s.setdefault('done', []).append(dict(ts=now(), text=a.done))
    s['updated'] = now()
    os.makedirs(D, exist_ok=True); json.dump(s, open(p, 'w'), indent=1)


def main():
    ap = argparse.ArgumentParser(); sub = ap.add_subparsers(dest='cmd', required=True)
    r = sub.add_parser('run'); r.add_argument('build'); r.add_argument('scenario'); r.add_argument('csv'); r.add_argument('--note'); r.add_argument('--ts'); r.set_defaults(f=run)
    n = sub.add_parser('note'); n.add_argument('kind', choices=['step', 'finding', 'problem', 'decision', 'milestone']); n.add_argument('text'); n.set_defaults(f=note)
    s = sub.add_parser('status'); s.add_argument('--phase'); s.add_argument('--doing'); s.add_argument('--next', action='append'); s.add_argument('--done'); s.set_defaults(f=status)
    a = ap.parse_args(); a.f(a)


if __name__ == '__main__':
    main()
