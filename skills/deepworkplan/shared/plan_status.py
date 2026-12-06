#!/usr/bin/env python3
"""Report every plan's state for a daemon or a fleet view (read-only).

This is the stable read surface for tools outside the pack - the
herdr-peers autopilot and fleet map above all - so they never parse a
plan's internal files (spec/PLAN_STATE.md section 9). It prints one
`dwp-plan-status/v1` document (spec/schema/dwp-plan-status-v1.schema.json)
for every plan under `<dwp>/plans/`, or for one plan with --plan.

Each plan gets exactly one `state`, decided in this order:

    unknown          the records cannot be read (never guessed)
    completed        every task is complete
    blocked_human    an active blocker whose resolver is the human
    blocked_lead     an active blocker a lead may resolve
    pending_handoff  a handoff packet waits for a successor
    in_progress      some task started
    not_started      no task started

Beside the state, a contract plan reports what a loop needs to act on it
without reading plan files: `began` (a task start exists), `journal_seq` and
`last_activity` (the last journal event's sequence and UTC time, archives
included), `approved` bound to the live contract id (the start gate's rule),
and `orchestration` (the current task's routing, the account pool, worker
exhaustion - as declared, null when absent).

Liveness ("is anyone working on it now") is not a plan fact and is not
reported: it belongs to whoever watches the agents (herdr-peers' lead
record). Nothing is written, locked, repaired or cached: a torn journal
reads as `unknown` until the next ledger writer repairs it.

Stdlib only (Python 3.9+).

Usage:
  plan_status.py --dwp DWP_DIR [--plan PLAN] [--json]

Exit codes: 0 reported (an empty list when there are no plans) . 2 usage
or an unresolvable --plan.
"""
import argparse
import datetime
import json
import os
import re
import sys

sys.dont_write_bytecode = True  # never leave caches inside an installed pack

SCHEMA = 'https://deepworkplan.com/schema/dwp-plan-status/v1.json'
STATES = ('unknown', 'completed', 'blocked_human', 'blocked_lead',
          'pending_handoff', 'in_progress', 'not_started')
_CHECKBOX = re.compile(r'^\s*[-*] \[([ xX])\] ')
_FENCE = re.compile(r'^\s*(```|~~~)')
_MAX_ERROR = 300
_MAX_LANES = 64
# herdr-peers' pane address form; a delegation target that is not one (a
# headless lane's working directory) is never reported - no paths leave.
_PANE = re.compile(r'^(?:local|[A-Za-z0-9][A-Za-z0-9._-]{0,63}):'
                   r'[A-Za-z0-9]{1,32}:[A-Za-z0-9]{1,32}$')


def _now():
    return datetime.datetime.now(datetime.timezone.utc).strftime(
        '%Y-%m-%dT%H:%M:%SZ')


def _load_json(path):
    with open(path, encoding='utf-8') as handle:
        return json.load(handle)


def _one_line(text, limit=_MAX_ERROR):
    text = ' '.join(str(text or '').split())
    return text if len(text) <= limit else text[:limit - 3] + '...'


def _readme_tasks(plan_dir):
    """(total, completed) from README checkboxes outside code fences."""
    path = os.path.join(plan_dir, 'README.md')
    total = done = 0
    fenced = False
    with open(path, encoding='utf-8') as handle:
        for line in handle:
            if _FENCE.match(line):
                fenced = not fenced
                continue
            if fenced:
                continue
            match = _CHECKBOX.match(line)
            if match:
                total += 1
                done += match.group(1) in 'xX'
    return total, done


def _pending_handoff(plan_dir):
    """The newest pending dwp-handoff-v1 packet, summarised, or None."""
    try:
        import swarm  # sibling module; imported lazily (it is optional here)
    except ImportError:
        return None
    paths = swarm.pending(plan_dir)
    if not paths:
        return None
    newest = paths[-1]
    try:
        packet = _load_json(newest)
    except (OSError, ValueError):
        packet = {}
    origin = packet.get('from') if isinstance(packet.get('from'), dict) else {}
    return {
        'packet': os.path.relpath(newest, plan_dir),
        'task': packet.get('task'),
        'reason': packet.get('reason'),
        'from_pane': origin.get('pane'),
        'written_at': packet.get('written_at'),
    }


def _contract_pointer(plan_dir):
    """True when the plan is a v6+ plan (manifest pointer or contract)."""
    if os.path.isfile(os.path.join(plan_dir, 'contract.json')):
        return True
    manifest = os.path.join(plan_dir, 'manifest.json')
    if os.path.isfile(manifest):
        try:
            return bool(_load_json(manifest).get('contract'))
        except (OSError, ValueError, AttributeError):
            return False
    return False


def _from_records(plan_dir, entry):
    """Fill entry from a v6/v7/v8 plan's journal (read-only snapshot)."""
    import contract_v6  # noqa: E402  (sibling modules)
    import ledger  # noqa: E402
    records = ledger.PlanRecords(plan_dir)
    entry['generation'] = contract_v6.contract_generation(records.contract)
    events, torn, _framing = records.read_journal()
    if torn is not None:
        raise ValueError('journal has a torn tail (the next ledger write '
                         'repairs it)')
    events = records.archived_events() + events
    live_id = records.contract_id
    # The start gate's own rule: approved only when an approval cites the
    # live contract id (an amendment without its approval is not approved).
    entry['approved'] = any(e.get('type') == 'approval'
                            and e.get('contract_id') == live_id
                            for e in events)
    entry['began'] = any(e.get('type') == 'task_start' for e in events)
    last = max(events, key=lambda e: e.get('seq', 0)) if events else None
    entry['journal_seq'] = int(last.get('seq', 0)) if last else 0
    entry['last_activity'] = last.get('ts') if last else None
    entry['lanes'] = _lanes(events)
    snapshot = ledger.read_only_snapshot(records)
    tasks = snapshot.get('tasks') or []
    if entry['generation'] == 'v8':
        # a v8 task is closed only when the guarded closure would pass too
        # (invariants verified since its start, no delegation open): a plan
        # never reads completed with its completion check still owed
        for t in tasks:
            if t.get('status') == 'completed' and ledger.completion_findings(
                    records.contract, events, t.get('id')):
                t['status'] = 'in_progress'
    entry['tasks'] = {
        'total': len(tasks),
        'completed': sum(1 for t in tasks if t.get('status') == 'completed'),
    }
    blocker = snapshot.get('blocker')
    current = None
    if isinstance(blocker, dict):
        entry['blocker'] = {
            'task': blocker.get('task'),
            'class': blocker.get('class'),
            'resolver': blocker.get('resolver') or 'human',
            'needs': blocker.get('needs'),
            'since': blocker.get('since'),
        }
        current = blocker.get('task')
    if entry['blocker'] is None:
        waiting = _signoff_wait(records.contract, events, tasks, ledger)
        if waiting is not None:
            entry['blocker'] = waiting
            current = waiting['task']
    if current is None:
        current = next((t.get('id') for t in tasks
                        if t.get('status') != 'completed'), None)
    entry['current_task'] = current
    entry['orchestration'] = _orchestration(records.contract, current)
    started = any(t.get('status') != 'pending' for t in tasks)
    return started


def signoff_only(evidence):
    """True when a criterion closes on a human's sign-off alone: it accepts
    no `observed` evidence and at least one kind besides `imported`
    (migration-only). The one rule next_action.py shares."""
    kinds = set(evidence or [])
    return bool(kinds - {'imported'}) and 'observed' not in kinds


def _signoff_wait(contract, events, tasks, ledger):
    """A started task whose only unsatisfied criteria close on a human's
    sign-off alone (asserted evidence) waits on the human: reported as a
    blocker the human resolves, never as progress or completion."""
    accepted = {c.get('id'): set(c.get('accepted_evidence') or [])
                for c in contract['acceptance']['criteria']}
    for task in tasks:
        if task.get('status') != 'in_progress':
            continue
        open_ids = [s.get('criterion') for s in
                    ledger.criterion_states(contract, events, task.get('id'))
                    if not s.get('satisfied')]
        if open_ids and all(signoff_only(accepted.get(cid))
                            for cid in open_ids):
            return {'task': task.get('id'), 'class': 'C1',
                    'resolver': 'human',
                    'needs': 'sign-off: %s' % ', '.join(open_ids),
                    'since': None}
    return None


def _lanes(events):
    """Delegated lanes from the journal (latest record per delegation):
    open ones first, so a watcher never takes a worker for an orphan."""
    latest = {}
    order = []
    for event in events:
        if not isinstance(event, dict) or event.get('type') != 'delegation':
            continue
        did = event.get('delegation_id')
        if did not in latest:
            order.append(did)
        latest[did] = event
    lanes = []
    for did in order:
        event = latest[did]
        target = event.get('target')
        lanes.append({
            'id': did,
            'task': event.get('task'),
            'state': event.get('state'),
            'transport': event.get('transport'),
            'kind': event.get('kind'),
            'pane': target if isinstance(target, str) and _PANE.match(target)
            else None,
        })
    lanes.sort(key=lambda lane: lane['state'] != 'launched')  # stable
    return lanes[:_MAX_LANES]


def _orchestration(contract, current):
    """What the contract declares for picking an agent (absent = null):
    the current task's routing, the account pool, worker exhaustion."""
    scheduling = contract.get('scheduling')
    scheduling = scheduling if isinstance(scheduling, dict) else {}
    routing = None
    for task in contract.get('tasks') or []:
        if isinstance(task, dict) and task.get('id') == current:
            value = task.get('routing')
            routing = dict(value) if isinstance(value, dict) else None
            break
    pool = scheduling.get('pool')
    exhaustion = scheduling.get('worker_exhaustion')
    autonomy = contract.get('autonomy')
    autonomy = autonomy if isinstance(autonomy, dict) else {}
    appointment = autonomy.get('appointment')
    kinds = autonomy.get('successor_kinds')
    return {
        'routing': routing,
        'pool': list(pool) if isinstance(pool, list) else None,
        'worker_exhaustion': exhaustion if isinstance(exhaustion, str)
        else None,
        'appointment': appointment if isinstance(appointment, str) else None,
        'successor_kinds': list(kinds) if isinstance(kinds, list) else None,
    }


def _from_state(plan_dir, entry):
    """Fill entry from a v2/v5 plan's state.json, else its README."""
    state_path = os.path.join(plan_dir, 'state.json')
    started = False
    if os.path.isfile(state_path):
        state = _load_json(state_path)
        schema = str(state.get('schema') or '')
        match = re.search(r'plan-state/(v\d+)', schema)
        entry['generation'] = match.group(1) if match else 'v1'
        tasks = state.get('tasks') or []
        total = state.get('task_count', len(tasks))
        done = state.get('completed_count', sum(
            1 for t in tasks if t.get('status') == 'completed'))
        entry['tasks'] = {'total': int(total), 'completed': int(done)}
        if state.get('status') == 'completed':
            entry['tasks']['completed'] = entry['tasks']['total']
        blocked = state.get('blocked')
        if isinstance(blocked, dict) and (blocked.get('reason')
                                          or blocked.get('needs')):
            entry['blocker'] = {
                'task': None if blocked.get('task') is None
                else str(blocked.get('task')),
                'class': blocked.get('class'),
                'resolver': blocked.get('resolver') or 'human',
                'needs': blocked.get('needs'),
                'since': blocked.get('since'),
            }
        started = state.get('status') not in (None, 'pending') or any(
            t.get('status') not in (None, 'pending') for t in tasks)
        checkpoint = state.get('checkpoint')
        current = next((t.get('id') for t in tasks
                        if t.get('status') not in ('completed', 'skipped')),
                       None)
        if isinstance(checkpoint, dict) and checkpoint.get('task') is not None \
                and state.get('status') != 'completed':
            current = checkpoint.get('task')
        entry['current_task'] = None if current is None else str(current)
    else:
        entry['generation'] = 'legacy'
        total, done = _readme_tasks(plan_dir)
        entry['tasks'] = {'total': total, 'completed': done}
        started = done > 0
    return started


def plan_status(plan_dir, dwp_dir):
    entry = {
        'plan': os.path.basename(os.path.normpath(plan_dir)),
        'path': os.path.relpath(plan_dir, dwp_dir),
        'generation': None,
        'state': 'unknown',
        'approved': None,
        'tasks': None,
        'current_task': None,
        'blocker': None,
        'handoff': None,
        'began': None,
        'last_activity': None,
        'journal_seq': None,
        'orchestration': None,
        'lanes': None,
        'final': False,
    }
    try:
        if _contract_pointer(plan_dir):
            started = _from_records(plan_dir, entry)
        else:
            started = _from_state(plan_dir, entry)
            entry['began'] = bool(started)
        entry['handoff'] = _pending_handoff(plan_dir)
    except Exception as exc:  # any unreadable record is reported, not guessed
        entry['state'] = 'unknown'
        # Paths inside the message are made relative to the .dwp directory:
        # the report never discloses where the checkout lives.
        message = str(exc)
        for root in {os.path.abspath(dwp_dir), os.path.realpath(dwp_dir)}:
            message = message.replace(root + os.sep, '')
        entry['error'] = _one_line('%s: %s' % (type(exc).__name__, message))
        return entry
    tasks = entry['tasks'] or {'total': 0, 'completed': 0}
    if tasks['total'] > 0 and tasks['completed'] >= tasks['total']:
        entry['state'] = 'completed'
        entry['current_task'] = None
        entry['blocker'] = None  # a stale record on a finished plan
        entry['final'] = True
    elif entry['blocker'] is not None:
        entry['state'] = ('blocked_lead'
                          if entry['blocker']['resolver'] == 'lead'
                          else 'blocked_human')
    elif entry['handoff'] is not None:
        entry['state'] = 'pending_handoff'
    elif started:
        entry['state'] = 'in_progress'
    elif tasks['total'] == 0:
        entry['state'] = 'unknown'
        entry['error'] = 'no tasks found in the plan records'
    else:
        entry['state'] = 'not_started'
    return entry


def plan_dirs(plans_root):
    if not os.path.isdir(plans_root):
        return []
    return [os.path.join(plans_root, name) for name in sorted(os.listdir(plans_root))
            if name.startswith('PLAN_')
            and os.path.isdir(os.path.join(plans_root, name))]


def _queue_module():
    """shared/queue.py, loaded by path: the name `queue` is also a
    standard-library module, so a plain import could pick the wrong one."""
    import importlib.util
    path = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'queue.py')
    spec = importlib.util.spec_from_file_location('dwp_shared_queue', path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def queue_status(dwp_dir, known):
    """The plan queue (read through shared/queue.py) with a `ready`
    verdict per item, or None when there is no valid queue. `known` maps
    plan name -> its status entry; missing ones are read on demand."""
    try:
        doc = _queue_module().read(dwp_dir)
    except Exception:  # a damaged queue is a quiet none (LOOP_ENGINEERING 4)
        return None
    if doc is None:
        return None
    plans_root = os.path.join(dwp_dir, 'plans')

    def status_of(name):
        if name not in known:
            path = os.path.join(plans_root, name)
            known[name] = plan_status(path, dwp_dir) \
                if os.path.isdir(path) else None
        return known[name]

    items = []
    for item in doc['items']:
        mine = status_of(item['plan'])
        after = item['after']
        after_done = after is None or (
            (status_of(after) or {}).get('state') == 'completed')
        items.append({
            'plan': item['plan'],
            'start': item['start'],
            'after': after,
            'state': item['state'],
            'lead': item['lead'],
            'approved': None if mine is None else mine.get('approved'),
            'ready': item['state'] == 'queued' and after_done
            and mine is not None and mine.get('approved') is True,
        })
    return {'parallel': bool(doc.get('parallel', False)), 'items': items}


def report(dwp_dir, only=None):
    plans_root = os.path.join(dwp_dir, 'plans')
    dirs = plan_dirs(plans_root)
    if only is not None:
        dirs = [d for d in dirs if os.path.basename(d) == only]
    plans = [plan_status(d, dwp_dir) for d in dirs]
    known = {p['plan']: p for p in plans}
    return {
        'schema': SCHEMA,
        'generated_at': _now(),
        'plans': plans,
        'queue': queue_status(dwp_dir, known),
    }


def _text(doc):
    lines = []
    for p in doc['plans']:
        tasks = p['tasks'] or {}
        extra = ''
        if p['blocker']:
            extra = ' - needs %s (%s): %s' % (p['blocker']['class'],
                                             p['blocker']['resolver'],
                                             p['blocker']['needs'])
        elif p['handoff']:
            extra = ' - packet %s' % p['handoff']['packet']
        elif p.get('error'):
            extra = ' - %s' % p['error']
        lines.append('%s  %s  %s/%s  %s%s' % (
            p['plan'], p['state'], tasks.get('completed', '?'),
            tasks.get('total', '?'), p['current_task'] or '-', extra))
    return '\n'.join(lines) if lines else 'no plans'


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--dwp', required=True,
                        help='the .dwp directory (context.sh dwp_dir)')
    parser.add_argument('--plan', help='one plan folder name')
    parser.add_argument('--json', action='store_true')
    args = parser.parse_args(argv)
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    dwp_dir = os.path.abspath(args.dwp)
    if args.plan is not None:
        name = os.path.basename(os.path.normpath(args.plan))
        if not os.path.isdir(os.path.join(dwp_dir, 'plans', name)):
            print('plan_status: no plan %r under %s/plans' % (name, dwp_dir),
                  file=sys.stderr)
            return 2
        args.plan = name
    doc = report(dwp_dir, args.plan)
    if args.json:
        print(json.dumps(doc, indent=2, sort_keys=True))
    else:
        print(_text(doc))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
