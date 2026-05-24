# AGENTS.md (claritas fork)

> **You are in a vendor fork**, not the canonical claritas tree.
> The truth about why this branch exists lives over in the claritas
> repository.

This is `edu-ap/symphony`, a fork of `openai/symphony`. The active
branch — `claritas/prd-json-tracker` — adds a `Tracker.PrdJson` adapter
that the claritas project consumes via submodule. The base branch
(`main`) tracks upstream.

## Where the operational truth lives

This fork is consumed as a submodule of `edu-ap/claritas`. The pin is
recorded in claritas's parent index. **Read these files in the
claritas repo before making changes here:**

- `AGENTS.md` (claritas root)
- `vendor/AGENTS.md` (claritas) — pin policy
- `adapters/prd_json/AGENTS.md` (claritas) — adapter contract surface
- `adapters/prd_json/schema.json` (claritas) — canonical schema

## Branch policy

| Branch | Purpose | Push allowed? |
|---|---|---|
| `main` | Tracks upstream `openai/symphony` | No direct pushes; periodic rebase from upstream |
| `claritas/prd-json-tracker` | The `Tracker.PrdJson` adapter | Yes, via PR |
| `claritas/<other>` | Reserved for future claritas-namespaced features | Yes, via PR |

## How to land a change consumed by claritas

The pin-advancement ceremony is documented in claritas at
`vendor/AGENTS.md`. The short version:

1. PR your change to the `claritas/prd-json-tracker` branch here.
2. Merge.
3. In the claritas working tree:
   - `cd vendor/symphony && git pull --ff-only origin claritas/prd-json-tracker`
   - `cd ../.. && make demo && make webhook-test`
   - If both green: `git add vendor/symphony && git commit -m "vendor: advance symphony pin to <sha>"`
4. Push the pin commit to claritas.

Do **not** advance the pin if the green-gate is red. The pin is the
groundtrace of vendor state; a red pin would propagate a known-broken
state into claritas.

## What this fork must preserve

- **Upstream compatibility** of every file outside
  `elixir/lib/symphony_elixir/tracker/prd_json.ex` and the small set
  of touch points it requires. The claritas branch should rebase
  cleanly against upstream `main`.
- **Tracker plurality**: `tracker.kind: prd_json` is one option among
  many. The default behaviour with no `tracker.kind` set must remain
  identical to upstream.
- **Single-writer invariant**: `Tracker.PrdJson` mutates the PRD file
  through exactly one Agent process. Concurrent mutation is
  forbidden.

## Things you must not do here

- Do not modify upstream Symphony files outside the tracker touch
  points without explicit operator approval. Such changes belong
  upstream, not in this fork.
- Do not break the upstream test suite — the fork must continue to
  pass `cd elixir && mix test` on every commit.
- Do not commit secrets, even test placeholders that look real.

## Discovery for coding agents

If a coding agent is dropped into this directory without context,
this file is the entry point. The agent should:

1. Read this file.
2. `cd ../..` (back to the claritas root if cloned as a submodule).
3. Read `AGENTS.md` and `vendor/AGENTS.md` over there.
4. Decide whether the work belongs on this fork or in claritas
   proper.

If the agent has cloned this repo standalone (not via claritas), it
has lost the parent context. Surface that fact to the operator
before making changes — the work probably needs to start from the
claritas side.
