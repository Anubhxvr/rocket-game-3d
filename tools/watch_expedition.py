#!/usr/bin/env python3
"""Read-only local acceptance watcher using macOS file/process notifications, not polling or cloud scheduling."""
import argparse
from contextlib import closing
import json
import os
from pathlib import Path
import select
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]


def summary(path):
    data = json.loads(path.read_text())
    job = data.get('evidence', {}).get('supply', {})
    craft = {int(c['id']): c for c in data['world']['campaign']['session']['craft']}
    phase = job.get('phase', '')
    actor = job.get('donor', 0) if phase.startswith('EARTH_') else job.get('carrier', 0)
    vehicle = craft.get(int(actor), {})
    guidance = vehicle.get('navigation', {}).get('phase') or vehicle.get('maneuver', {}).get('phase')
    if phase in ('CARRIER_ASCENT', 'DONOR_ASCENT'):
        guidance = data['world']['campaign'].get('ascent', {}).get('phase')
    signature = (data.get('stage'), phase, job.get('carrier'), job.get('donor'),
                 job.get('earth_transfers'), job.get('completed'), guidance)
    result = dict(zip(('stage', 'phase', 'carrier', 'donor', 'earth_transfers', 'completed_suppliers', 'guidance_phase'), signature))
    for name, vehicle in [('explorer', data['ship_id']), ('carrier', job.get('carrier', 0))]:
        if int(vehicle) in craft:
            result[name+'_fuel_t'] = round(craft[int(vehicle)]['fuel']/1000, 1)
    return signature, result


def tail_text(path, count=4096):
    with path.open('rb') as stream:
        stream.seek(max(0, os.fstat(stream.fileno()).st_size-count))
        return stream.read().decode('utf-8',errors='replace')


def watch(pid, checkpoint, log, timeout=21600):
    if not hasattr(select, 'kqueue'):
        raise RuntimeError('This local watcher requires macOS kqueue; it does not configure cloud continuation')
    directory = os.open(checkpoint.parent, os.O_RDONLY)
    output = os.open(log, os.O_RDONLY)
    last = None
    last_alert = None
    deadline = time.monotonic()+timeout
    try:
        with closing(select.kqueue()) as queue:
            events = [select.kevent(pid, filter=select.KQ_FILTER_PROC,
                                   flags=select.KQ_EV_ADD | select.KQ_EV_ONESHOT, fflags=select.KQ_NOTE_EXIT),
                      select.kevent(directory, filter=select.KQ_FILTER_VNODE,
                                   flags=select.KQ_EV_ADD | select.KQ_EV_CLEAR, fflags=select.KQ_NOTE_WRITE),
                      select.kevent(output, filter=select.KQ_FILTER_VNODE,
                                   flags=select.KQ_EV_ADD | select.KQ_EV_CLEAR, fflags=select.KQ_NOTE_WRITE)]
            queue.control(events, 0, 0)
            pending = True
            while True:
                if not pending:
                    remaining = deadline-time.monotonic()
                    if remaining <= 0: raise TimeoutError('Bounded watcher ended; inspect the live process/checkpoint before reattaching')
                    ready = queue.control([], 8, min(60, remaining))
                    pending = bool(ready)
                    for event in ready:
                        if event.filter == select.KQ_FILTER_PROC:
                            print('ACCEPTANCE PROCESS EXITED / '+tail_text(log,1600), flush=True)
                            return
                    continue
                try:
                    signature, state = summary(checkpoint)
                    if signature != last:
                        print(json.dumps(state), flush=True)
                        last = signature
                except (OSError, ValueError, KeyError) as error:
                    alert = 'CHECKPOINT READ ERROR: '+str(error)
                    if alert != last_alert: print(alert, flush=True); last_alert = alert
                tail = tail_text(log)
                if any(token in tail for token in ('SCRIPT ERROR:', 'ERROR:', 'CONTINUOUS EARTH–MARS FAIL')):
                    alert = tail[-1000:]
                    if alert != last_alert: print('ACCEPTANCE ALERT / '+alert, flush=True); last_alert = alert
                remaining = deadline-time.monotonic()
                if remaining <= 0: raise TimeoutError('Bounded watcher ended; inspect the live process/checkpoint before reattaching')
                ready = queue.control([], 8, min(60, remaining))
                pending = bool(ready)
                for event in ready:
                    if event.filter == select.KQ_FILTER_PROC:
                        print('ACCEPTANCE PROCESS EXITED / '+tail_text(log,1600), flush=True)
                        return
    finally:
        os.close(directory)
        os.close(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--pid', type=int)
    parser.add_argument('--self-test', action='store_true')
    args = parser.parse_args()
    if args.self_test:
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory)
            checkpoint = path/'checkpoint.json'; log = path/'run.log'; log.touch()
            checkpoint.write_text(json.dumps({'stage':'TEST', 'ship_id':3,
                                              'world':{'campaign':{'session':{'craft':[{'id':3,'fuel':20}]}}}}))
            child_code = ('import pathlib,time; p=pathlib.Path('+repr(str(checkpoint))+'); '
                          'time.sleep(0.2); s=p.read_text().replace("TEST","UPDATED"); '
                          'q=p.with_suffix(".tmp"); q.write_text(s); q.replace(p); time.sleep(0.2)')
            with subprocess.Popen([sys.executable, '-c', child_code]) as child:
                watch(child.pid, checkpoint, log, 5)
                assert child.wait(timeout=1) == 0
            assert json.loads(checkpoint.read_text())['stage'] == 'UPDATED'
        print('LOCAL EXPEDITION WATCHER SELF-TEST PASS', flush=True)
        return
    if not args.pid: parser.error('--pid is required')
    command = subprocess.run(['ps','-p',str(args.pid),'-o','command='], capture_output=True, text=True, check=True).stdout
    if 'tests/campaign_mars_expedition.gd' not in command or '--supply-return' not in command: raise RuntimeError('PID is not the expedition acceptance process')
    watch(args.pid, ROOT/'docs/validation/mars-expedition-checkpoint.json', ROOT/'docs/validation/continuous-mars-supply-return.log')


if __name__ == '__main__':
    main()
