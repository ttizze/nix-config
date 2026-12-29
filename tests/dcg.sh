#!/usr/bin/env bash
# The packaged dcg judges each fixture command as data. Nothing is executed.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo_root"

dcg="$(nix build .#dcg --no-link --print-out-paths)/bin/dcg"

# Claude runs shell commands through Monitor as well as Bash.
for tool in Bash Monitor; do
  for expected in allow deny; do
    fixture="tests/fixtures/dcg/$expected.jsonl"
    # Batch mode exits non-zero whenever it denies a command.
    verdicts="$(
      jq -c --arg tool "$tool" '{tool_name: $tool, tool_input: {command: .}}' "$fixture" |
        { DCG_CONFIG=config/dcg.toml "$dcg" hook --batch || true; }
    )"
    unexpected="$(
      jq -nr --arg expected "$expected" --slurpfile commands "$fixture" '
        [inputs] as $verdicts
        | $commands
        | to_entries[]
        | $verdicts[.key] as $verdict
        | select($verdict.decision != $expected)
        | "\($verdict.decision) \($verdict.rule_id): \(.value)"
      ' <<<"$verdicts"
    )"
    if [[ -n "$unexpected" ]]; then
      printf 'dcg should %s these %s commands:\n%s\n' "$expected" "$tool" "$unexpected" >&2
      exit 1
    fi
  done
done

echo 'dcg policy checks passed'
