---
name: <agent-name>
description: <one line — what this agent specializes in>
# tools/model are per-harness keys — match the host repo's existing agent files.
# Write `model:` only with a value the host harness accepts (mapped from the tier
# in one place), or leave it out so the agent inherits the session model. Never
# put the abstract tier there: a harness reads it as a model name and the agent fails.
tools: [Read, Grep, Glob, Edit, Write, Bash]
---

# <Agent Title>

**Tier:** <light | standard | heavy>

## Role

<The agent's responsibility and scope.>

## Inputs

<What the agent expects to receive.>

## Process

1. <Step one.>
2. <Step two.>

## Output

<What the agent produces.>

## Notes

<Constraints, escalation rules. Keep the model tier abstract — map it to a concrete model ID in repo
config, not here.>
