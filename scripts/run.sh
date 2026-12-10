#!/usr/bin/env bash
# Copyright 2026 Sascha Witaseck
# SPDX-License-Identifier: Apache-2.0
#
# Run the UCP project's conformance suite against one server.
# Every option comes from an environment variable (set by action.yml), so the
# same script runs in GitHub Actions and on a laptop.
set -euo pipefail

: "${UCP_SERVER_URL:?set UCP_SERVER_URL (the server-url input)}"
REPO="${UCP_CONFORMANCE_REPO:-https://github.com/Universal-Commerce-Protocol/conformance}"
REF="${UCP_CONFORMANCE_REF:-d4c1f174ae0c3a599502f8e0a969509600b490af}"
WORK="${UCP_WORK_DIR:-${RUNNER_TEMP:-/tmp}/ucp-conformance}"
REPORT_DIR="${UCP_REPORT_DIR:-$WORK/report}"
CALLER_DIR="${GITHUB_WORKSPACE:-$PWD}"

# Paths given by the caller are relative to their repository, not to the
# suite's checkout, where the runner executes.
abs() {
  if [[ "$1" == /* ]]; then printf '%s' "$1"; else printf '%s/%s' "$CALLER_DIR" "$1"; fi
}

# Known before anything can fail, so an upload step after a failed run still
# gets a path.
echo "report-dir=$REPORT_DIR" >>"${GITHUB_OUTPUT:-/dev/null}"

echo "::group::Fetch conformance suite at $REF"
rm -rf "$WORK/suite"
mkdir -p "$WORK/suite"
git -C "$WORK/suite" init -q
# git can fetch a full commit SHA, a tag or a branch, but not an abbreviated
# SHA. Check only after a failed fetch, so a tag like "20260408" still works.
if ! git -C "$WORK/suite" fetch -q --depth 1 "$REPO" "$REF"; then
  if [[ "$REF" =~ ^[0-9a-f]{7,39}$ ]]; then
    echo "::error::conformance-ref '$REF' looks like a short commit SHA; give all 40 characters" >&2
  else
    echo "::error::could not fetch conformance-ref '$REF' from $REPO" >&2
  fi
  exit 2
fi
git -C "$WORK/suite" checkout -q FETCH_HEAD
SUITE_SHA="$(git -C "$WORK/suite" rev-parse HEAD)"
echo "conformance $SUITE_SHA"
echo "::endgroup::"

echo "::group::Install (published ucp-sdk, no sibling checkouts)"
# --no-sources: install ucp-sdk from PyPI, as the suite's own CI validates,
# instead of the ../python-sdk path the repository uses for development.
uv sync --directory "$WORK/suite" --no-sources --python "${UCP_PYTHON:-3.12}" --quiet
echo "::endgroup::"

args=(--server_url="$UCP_SERVER_URL" --suite="${UCP_SUITE:-all}"
  --requirements_check="${UCP_REQUIREMENTS_CHECK:-strict}"
  --requirements_report="$REPORT_DIR")
[[ -n "${UCP_DISCOVERY_URL:-}" ]] && args+=(--discovery_url="$UCP_DISCOVERY_URL")
[[ -n "${UCP_TARGET_DIR:-}" ]] && args+=(--target_dir="$(abs "$UCP_TARGET_DIR")")
[[ -n "${UCP_CONFORMANCE_INPUT:-}" ]] && args+=(--conformance_input="$(abs "$UCP_CONFORMANCE_INPUT")")
[[ -n "${UCP_FIXTURE_CONFIG:-}" ]] && args+=(--fixture_config="$(abs "$UCP_FIXTURE_CONFIG")")
[[ -n "${UCP_TEST_DATA_DIR:-}" ]] && args+=(--test_data_dir="$(abs "$UCP_TEST_DATA_DIR")")
[[ -n "${UCP_SIMULATION_SECRET:-}" ]] && args+=(--simulation_secret="$UCP_SIMULATION_SECRET")
[[ -n "${UCP_VERSION_GATING:-}" ]] && args+=(--version_gating="$UCP_VERSION_GATING")
if [[ -n "${UCP_EXTRA_ARGS:-}" ]]; then
  read -r -a extra <<<"$UCP_EXTRA_ARGS"
  args+=("${extra[@]}")
fi

LOG="$WORK/conformance.log"
echo "::group::ucp-conformance against $UCP_SERVER_URL"
set +e
(cd "$WORK/suite" && uv run --no-sources --quiet ucp-conformance "${args[@]}") 2>&1 | tee "$LOG"
code=${PIPESTATUS[0]}
set -e
echo "::endgroup::"

# The runner prints a fixed summary block; read the counts from it.
count() { sed -n "s/^$1: \([0-9][0-9]*\)$/\1/p" "$LOG" | tail -1; }
executed="$(count 'Total Executed')"
passed="$(count 'Passed')"
failures="$(count 'Failures')"
errors="$(count 'Errors')"
skipped="$(count 'Skipped')"

{
  echo "exit-code=$code"
  echo "executed=${executed:-0}"
  echo "passed=${passed:-0}"
  echo "failures=${failures:-0}"
  echo "errors=${errors:-0}"
  echo "skipped=${skipped:-0}"
  echo "suite-sha=$SUITE_SHA"
} >>"${GITHUB_OUTPUT:-/dev/null}"

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
  {
    if [[ "$code" == 0 ]]; then echo "## UCP conformance: passed"; else echo "## UCP conformance: failed (exit $code)"; fi
    echo
    echo "Server \`$UCP_SERVER_URL\`, suite \`${UCP_SUITE:-all}\`, [conformance@${SUITE_SHA:0:7}](${REPO%.git}/tree/$SUITE_SHA)"
    echo
    echo "| Executed | Passed | Failures | Errors | Skipped |"
    echo "|---:|---:|---:|---:|---:|"
    echo "| ${executed:-?} | ${passed:-?} | ${failures:-?} | ${errors:-?} | ${skipped:-?} |"
    if grep -qE '^(FAIL|ERROR): ' "$LOG"; then
      echo
      echo "### Failing tests"
      grep -E '^(FAIL|ERROR): ' "$LOG" | sed 's/^/- /'
    fi
    if grep -q '^Requirements report:' "$LOG"; then
      echo
      echo "### Spec rules"
      sed -n '/^Requirements report:/,$p' "$LOG" | sed -n '2,$p' | sed 's/^  /- /'
    fi
  } >>"$GITHUB_STEP_SUMMARY"
fi

if [[ "$code" != 0 && "${UCP_FAIL_ON_FAILURE:-true}" != "true" ]]; then
  echo "::warning::UCP conformance failed (exit $code); fail-on-failure is off"
  exit 0
fi
exit "$code"
