#!/usr/bin/env python3
"""The next-action step: what a nudged agent does next for a plan (read-only).

A looping agent that is told "continue the plan" runs this instead of the
whole resume flow: one small, bounded read that names exactly one action
(spec/PLAN_STATE.md section 10, schema dwp-next-action/v1):

    done            every task is complete; nothing to do
    blocked         an active blocker; `needs` says what unblocks it
    accept_handoff  a handoff packet waits; accept it with your own pane
    complete        a task's criteria are satisfied but its completion was
                    never checked: record the invariant observations, then
                    run the ledger's complete
    gate            a started task has unsatisfied criteria: run each check
    start           no task is in flight: start the scheduler's next task
    unknown         the records cannot be read, or the plan has no contract
                    (older generations): use the resume flow

The output carries only ids, the exact gate commands from the contract and
`needs` - never plan prose - and is bounded. Nothing is written.

Stdlib only (Python 3.9+).

Usage:
  next_action.py --plan PLAN_DIR [--json]

Exit codes: 0 an action was reported (unknown included) . 2 usage, or the
plan folder does not exist.
"""
import argparse
import json
import os
import sys

sys.dont_write_bytecode = True  # never leave caches inside an installed pack

SCHEMA = 'https://deepworkplan.com/schema/dwp-next-action/v1.json'
ACTIONS = ('done', 'blocked', 'accept_handoff', 'complete', 'gate', 'start',
           'unknown')
MAX_CRITERIA = 20
MAX_CHECK = 1000


def _clip(text, limit=MAX_CHECK):
    text = str(text)
    return text if len(text) <= limit else text[:limit - 3] + '...'


def _criteria(contract, events, task_id, ledger):
    accepted = {c['id']: (c.get('accepted_evidence') or [])
                for c in contract['acceptance']['criteria']}
    checks = {}
    for task in contract.get('tasks', []):
        if task.get('id') == task_id:
            checks = {g.get('criterion'): g.get('check')
                      for g in task.get('gate_intent', [])}
    out = []
    for state in ledger.criterion_states(contract, events, task_id):
        if state.get('satisfied'):
            continue
        cid = state.get('criterion')
        evidence = list(accepted.get(cid, []))
        out.append({
            'id': cid,
            'check': _clip(checks.get(cid) or ''),
            'evidence': evidence,
            # a criterion nothing but a human's sign-off can close
            'signoff': bool(evidence) and 'observed' not in evidence,
        })
    return out[:MAX_CRITERIA]


def next_action(plan_dir):
    here = os.path.dirname(os.path.abspath(__file__))
    if here not in sys.path:
        sys.path.insert(0, here)
    import plan_status  # noqa: E402  (sibling modules)
    plan_dir = os.path.abspath(plan_dir)
    dwp_dir = os.path.dirname(os.path.dirname(plan_dir))
    status = plan_status.plan_status(plan_dir, dwp_dir)
    doc = {
        'schema': SCHEMA,
        'plan': status['plan'],
        'state': status['state'],
        'journal_seq': status.get('journal_seq'),
        'action': 'unknown',
        'task': None,
        'criteria': [],
        'needs': None,
        'blocker': None,
        'handoff': None,
    }
    state = status['state']
    if state == 'unknown':
        doc['error'] = status.get('error') or 'the plan records cannot be read'
        return doc
    if state == 'completed':
        doc['action'] = 'done'
        return doc
    if state in ('blocked_human', 'blocked_lead'):
        blocker = status['blocker'] or {}
        doc.update(action='blocked', task=blocker.get('task'),
                   needs=blocker.get('needs'),
                   blocker={'class': blocker.get('class'),
                            'resolver': blocker.get('resolver')})
        return doc
    if state == 'pending_handoff':
        handoff = status['handoff'] or {}
        doc.update(action='accept_handoff', task=handoff.get('task'),
                   handoff={'packet': handoff.get('packet'),
                            'from_pane': handoff.get('from_pane')})
        return doc

    if status.get('generation') not in ('v6', 'v7', 'v8'):
        doc['error'] = ('not a contract plan (generation %s): use the resume '
                        'flow' % status.get('generation'))
        return doc
    import ledger  # noqa: E402
    import scheduler  # noqa: E402
    records = ledger.PlanRecords(plan_dir)
    contract = records.contract
    events, torn, _framing = records.read_journal()
    if torn is not None:
        doc['error'] = 'journal has a torn tail (the next ledger write repairs it)'
        return doc
    events = records.archived_events() + events
    tasks = [t.get('id') for t in contract.get('tasks', [])]
    # 1. a satisfied task whose completion check would still refuse
    for task_id in tasks:
        start = ledger.task_start_seq_of(events, task_id)
        if start is None or not ledger.task_complete(contract, events, task_id):
            continue
        if ledger.invariant_findings(contract, events, start):
            doc.update(action='complete', task=task_id)
            return doc
    # 2. a started task still short of evidence
    for task_id in tasks:
        if ledger.task_start_seq_of(events, task_id) is None or \
                ledger.task_complete(contract, events, task_id):
            continue
        doc.update(action='gate', task=task_id,
                   criteria=_criteria(contract, events, task_id, ledger))
        return doc
    # 3. the scheduler's next eligible task
    ready = scheduler.ready(contract, events)
    if ready:
        doc.update(action='start', task=ready[0]['task'],
                   criteria=_criteria(contract, events, ready[0]['task'],
                                      ledger))
        return doc
    doc['error'] = 'no task is eligible (prerequisites unmet)'
    return doc


def _text(doc):
    head = '%s %s' % (doc['action'], doc['task'] or '-')
    lines = [head]
    if doc['action'] == 'start':
        lines.append('  ledger.py start --task %s' % doc['task'])
    if doc['action'] in ('start', 'gate'):
        for c in doc['criteria']:
            if c['signoff']:
                lines.append('  %s: human sign-off (%s)' % (
                    c['id'], ', '.join(c['evidence'])))
            else:
                lines.append('  %s: %s' % (c['id'], c['check']))
        lines.append('  then: ledger.py complete --task %s' % doc['task'])
    elif doc['action'] == 'complete':
        lines.append('  record each invariant observation, then: '
                     'ledger.py complete --task %s' % doc['task'])
    elif doc['action'] == 'accept_handoff':
        lines.append('  swarm.py handoff accept --pane <own pane> '
                     '(refused for %s)' % doc['handoff']['from_pane'])
    elif doc['action'] == 'blocked':
        lines.append('  needs %s (%s): %s' % (doc['blocker']['class'],
                                              doc['blocker']['resolver'],
                                              doc['needs']))
    elif doc.get('error'):
        lines.append('  %s' % doc['error'])
    return '\n'.join(lines)


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--plan', required=True, help='the plan folder')
    parser.add_argument('--json', action='store_true')
    args = parser.parse_args(argv)
    if not os.path.isdir(args.plan):
        print('next_action: no plan folder %r' % args.plan, file=sys.stderr)
        return 2
    doc = next_action(args.plan)
    if args.json:
        print(json.dumps(doc, indent=2, sort_keys=True))
    else:
        print(_text(doc))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
