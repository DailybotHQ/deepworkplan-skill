#!/usr/bin/env python3
"""The next-action step: what a nudged agent does next for a plan (read-only).

A looping agent that is told "continue the plan" runs this instead of the
whole resume flow: one small, bounded read that names exactly one action
(spec/PLAN_STATE.md section 10, schema dwp-next-action/v1):

    done            every task is complete; for a v8 plan `final_review`
                    says whether the Final Review is still owed (then
                    `needs` names it and the Completion section runs next)
    blocked         an active blocker; `needs` says what unblocks it
    accept_handoff  a handoff packet waits; accept it with your own pane
    complete        a task's criteria are satisfied but its completion was
                    never checked: record the invariant observations, then
                    run the ledger's complete
    gate            a started task has unsatisfied criteria: run each check
    start           no task is in flight: start the scheduler's next task
    stalled         (--nudge only) this is the stall_budget-th continue
                    prompt with no plan progress: record a blocker
                    (class, resolver, needs) through the ledger and stop
    unknown         the records cannot be read, or the plan has no contract
                    (older generations): use the resume flow

Every report also says whether a host loop goes on: `loop` is
{"continue": true, "reason": null} while there is work an agent can do, and
{"continue": false, "reason": <action>} on done, blocked, stalled and
unknown - the one place a loop (Claude Code /loop, Codex /goal, a headless
shell loop, shared/loop.sh) learns to stop (guide/loops.md). The text form
ends with `loop: continue` or `loop: stop (<reason>)`.

The output carries only ids, the exact gate commands from the contract and
`needs` - never plan prose - and is bounded. Nothing is written, except that
--nudge (a continue prompt arrived) keeps one counter file,
`analysis_results/loop-nudges.json`: consecutive nudges at the same
progress fingerprint (tasks started, criteria satisfied, tasks closed,
blocker, handoff - not the bare journal_seq, which refusals and failing gate
runs move). Any real progress resets it (spec/LOOP_ENGINEERING.md 3.4).

Stdlib only (Python 3.9+).

Usage:
  next_action.py --plan PLAN_DIR [--json] [--nudge]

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
           'stalled', 'unknown')
NUDGES = os.path.join('analysis_results', 'loop-nudges.json')
DEFAULT_STALL_BUDGET = 3  # spec/LOOP_ENGINEERING.md section 2
MAX_CRITERIA = 20
MAX_CHECK = 1000
# actions that end a host loop: nothing left, only someone else can unblock
# it, it spun, or the records need the resume flow
STOP_ACTIONS = ('done', 'blocked', 'stalled', 'unknown')


def _criteria(contract, events, task_id, ledger, signoff_only):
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
        check = str(checks.get(cid) or '')
        entry = {
            'id': cid,
            # an executable command is never clipped: a prefix could pass
            # where the real check fails, so a long one is withheld
            'check': check if len(check) <= MAX_CHECK else None,
            'evidence': evidence,
            # a criterion nothing but a human's sign-off can close
            'signoff': signoff_only(evidence),
        }
        if entry['check'] is None:
            entry['truncated'] = True
        out.append(entry)
    return out[:MAX_CRITERIA]


def _progress(status, started=None, satisfied=None, owed=None):
    """A small fingerprint of real progress: what a stall is measured
    against. The journal sequence is not enough - a refused complete or a
    failing gate run appends an event without moving the plan."""
    handoff = status.get('handoff') or {}
    blocker = status.get('blocker') or {}
    tasks = status.get('tasks') or {}
    return '|'.join(str(part) for part in (
        status.get('state'), tasks.get('completed'), status.get('current_task'),
        status.get('approved'), handoff.get('packet'), blocker.get('task'),
        blocker.get('needs'), started, satisfied, owed))[:200]


def final_review_owed(plan_dir):
    """Why a v8 plan's Final Review is still owed ('' when it is recorded).

    The same rule conformance applies to a completed plan
    (verify/plan_contract.py security_findings): SECURITY_REVIEW.md exists
    and reports no unresolved critical finding."""
    verify = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                          os.pardir, 'verify')
    if verify not in sys.path:
        sys.path.insert(0, verify)
    from pathlib import Path
    import plan_contract  # noqa: E402  (the conformance rule, not a copy)
    findings = plan_contract.security_findings(Path(plan_dir))
    return findings[0] if findings else ''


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
        'progress': _progress(status),
    }
    state = status['state']
    if state == 'unknown':
        doc['error'] = status.get('error') or 'the plan records cannot be read'
        return doc
    if state == 'completed':
        doc['action'] = 'done'
        if status.get('generation') == 'v8':
            # every task closed is not the plan finished: the Final Review
            # (security pass with the local review, final-state validation,
            # reconciliation) leaves analysis_results/SECURITY_REVIEW.md.
            # Until it does, `done` carries final_review: owed and `needs`
            # (dwp-next-action/v1 adds no action value; loop.sh and the
            # host loops read the field - guide/loops.md).
            owed = final_review_owed(plan_dir)
            doc['final_review'] = 'owed' if owed else 'recorded'
            if owed:
                doc['needs'] = ('Final Review owed: %s - run the execute '
                                'Completion section, then this step again'
                                % owed)[:300]
        return doc
    if status.get('approved') is False:
        # the start gate would refuse every task: the human approves first
        doc.update(action='blocked', task=status.get('current_task'),
                   needs='approval of the live contract',
                   blocker={'class': 'C1', 'resolver': 'human'})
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
    doc['progress'] = _progress(
        status,
        started=sum(1 for t in tasks
                    if ledger.task_start_seq_of(events, t) is not None),
        satisfied=sum(1 for t in tasks
                      for c in ledger.criterion_states(contract, events, t)
                      if c.get('satisfied')),
        # what the guarded closure still owes (invariant evaluations, open
        # delegations): settling one of several is progress too
        owed=sum(len(ledger.completion_findings(contract, events, t))
                 for t in tasks
                 if ledger.task_start_seq_of(events, t) is not None))
    # 1. a satisfied task whose completion check would still refuse
    for task_id in tasks:
        start = ledger.task_start_seq_of(events, task_id)
        if start is None or not ledger.task_complete(contract, events, task_id):
            continue
        findings = ledger.completion_findings(contract, events, task_id)
        if findings:
            failed = [f for f in findings if ' failed (' in f]
            still_open = [f for f in findings if f.startswith('delegation')]
            doc.update(action='complete', task=task_id)
            if failed:
                # never a fresh `pass` over a recorded fail: fix it first
                doc['needs'] = ('%s: fix the violation, then record a '
                                'fresh evaluation' % '; '.join(failed))[:300]
            elif still_open:
                doc['needs'] = ('%s: close or settle them first'
                                % '; '.join(still_open))[:300]
            else:
                # never evaluated, or evaluated only before the task's
                # start: a consumer that reads only `needs` learns what is
                # owed instead of calling `complete` to be refused
                doc['needs'] = ('%s: record each evaluation at or after '
                                'the task start' % '; '.join(findings))[:300]
            return doc
    # 2. a started task still short of evidence
    for task_id in tasks:
        if ledger.task_start_seq_of(events, task_id) is None or \
                ledger.task_complete(contract, events, task_id):
            continue
        doc.update(action='gate', task=task_id,
                   criteria=_criteria(contract, events, task_id, ledger,
                                      plan_status.signoff_only))
        return doc
    # 3. the scheduler's next eligible task
    ready = scheduler.ready(contract, events)
    if ready:
        doc.update(action='start', task=ready[0]['task'],
                   criteria=_criteria(contract, events, ready[0]['task'],
                                      ledger, plan_status.signoff_only))
        return doc
    doc['error'] = 'no task is eligible (prerequisites unmet)'
    return doc


def _stall_budget(plan_dir):
    try:
        import ledger  # noqa: E402  (the live revision, when amended)
        contract = ledger.PlanRecords(plan_dir).contract
    except Exception:  # no readable contract: the recorded default
        return DEFAULT_STALL_BUDGET
    autonomy = contract.get('autonomy')
    budget = autonomy.get('stall_budget') if isinstance(autonomy, dict) else None
    if isinstance(budget, int) and not isinstance(budget, bool) and budget >= 1:
        return budget
    return DEFAULT_STALL_BUDGET


def record_nudge(plan_dir, doc):
    """Count this continue prompt; turn the action into `stalled` at the
    budget. Only plans that could progress are counted. A pending handoff
    counts too: any other pane accepts it (progress resets the count), so
    only its writer, which may not accept it, ever reaches the budget."""
    if doc['action'] in ('done', 'blocked', 'unknown'):
        return doc
    path = os.path.join(os.path.abspath(plan_dir), NUDGES)
    seq = doc.get('journal_seq')
    progress = doc.get('progress')
    count = 1
    try:
        with open(path, encoding='utf-8') as handle:
            prior = json.load(handle)
        # progress is the plan's fingerprint (tasks started, criteria
        # satisfied, tasks closed, blocker, handoff), never the bare
        # journal sequence: refusals and failing gate runs move the
        # sequence without moving the plan
        if isinstance(prior, dict) and prior.get('progress') == progress \
                and isinstance(prior.get('count'), int):
            count = prior['count'] + 1
    except (OSError, ValueError):
        pass
    budget = _stall_budget(os.path.abspath(plan_dir))
    try:
        import tempfile
        os.makedirs(os.path.dirname(path), exist_ok=True)
        # a unique temp name per writer: two panes nudging at once never
        # share one (mkstemp files are 0600)
        fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path),
                                   prefix='.loop-nudges.', suffix='.tmp')
        try:
            with os.fdopen(fd, 'w', encoding='utf-8') as handle:
                json.dump({'journal_seq': seq, 'progress': progress,
                           'count': count}, handle)
                handle.write('\n')
            os.replace(tmp, path)
        except BaseException:
            if os.path.exists(tmp):
                os.unlink(tmp)
            raise
    except OSError:
        return doc  # cannot count here: report the action, never crash
    doc['nudges'] = {'count': count, 'budget': budget}
    if count >= budget:
        doc['action'] = 'stalled'
    return doc


def with_loop(doc):
    """Attach the host-loop verdict; call last (after record_nudge)."""
    stop = doc['action'] in STOP_ACTIONS
    doc['loop'] = {'continue': not stop,
                   'reason': doc['action'] if stop else None}
    return doc


def _text(doc):
    head = '%s %s' % (doc['action'], doc['task'] or '-')
    lines = [head]
    # every ledger.py / swarm.py command below takes --plan <plan-dir>
    if doc['action'] == 'start':
        lines.append('  ledger.py start --task %s  (then implement the task)'
                     % doc['task'])
    if doc['action'] in ('start', 'gate'):
        for c in doc['criteria']:
            if c['signoff']:
                lines.append('  %s: human sign-off (%s)' % (
                    c['id'], ', '.join(c['evidence'])))
            elif c['check'] is None:
                lines.append('  %s: check longer than %d characters - read it '
                             'from the contract' % (c['id'], MAX_CHECK))
            else:
                lines.append('  %s: %s' % (c['id'], c['check']))
                lines.append('    ledger.py gate --task %s --criterion %s '
                             '--json <the check above as a JSON string>'
                             % (doc['task'], c['id']))
        lines.append('  then: ledger.py complete --task %s' % doc['task'])
    elif doc['action'] == 'stalled':
        lines.append('  %d continue prompts with no plan progress: record '
                     'a blocker (class, resolver, needs) with ledger.py block '
                     '--task %s, then stop' % (doc['nudges']['count'],
                                               doc['task'] or '<task>'))
    elif doc['action'] == 'complete':
        if doc.get('needs'):
            lines.append('  %s' % doc['needs'])
        lines.append('  record each invariant observation, then: '
                     'ledger.py complete --task %s' % doc['task'])
    elif doc['action'] == 'accept_handoff':
        lines.append('  swarm.py handoff accept --pane <own pane> '
                     '(refused for %s)' % (doc['handoff']['from_pane'] or '-'))
    elif doc['action'] == 'blocked':
        lines.append('  needs %s (%s): %s' % (doc['blocker']['class'],
                                              doc['blocker']['resolver'],
                                              doc['needs']))
    elif doc['action'] == 'done' and doc.get('final_review') == 'owed':
        lines.append('  final review: owed - %s' % doc['needs'])
    elif doc.get('error'):
        lines.append('  %s' % doc['error'])
    loop = doc.get('loop') or {}
    if loop.get('continue'):
        lines.append('loop: continue')
    elif loop:
        lines.append('loop: stop (%s)' % loop.get('reason'))
    return '\n'.join(lines)


def main(argv):
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--plan', required=True, help='the plan folder')
    parser.add_argument('--json', action='store_true')
    parser.add_argument('--nudge', action='store_true',
                        help='a continue prompt arrived: count it')
    args = parser.parse_args(argv)
    if not os.path.isdir(args.plan):
        print('next_action: no plan folder %r' % args.plan, file=sys.stderr)
        return 2
    doc = next_action(args.plan)
    if args.nudge:
        doc = record_nudge(args.plan, doc)
    doc = with_loop(doc)
    if args.json:
        print(json.dumps(doc, indent=2, sort_keys=True))
    else:
        print(_text(doc))
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
