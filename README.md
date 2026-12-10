# ucp-conformance-action

A GitHub Action that runs the **official**
[Universal Commerce Protocol conformance suite](https://github.com/Universal-Commerce-Protocol/conformance)
against any UCP server URL and fails the job when the server breaks a tested
rule.

It does not reimplement any check. It fetches the suite at a pinned commit,
installs it with the published `ucp-sdk` from PyPI (no `python-sdk` or
`samples` checkout), runs `ucp-conformance`, and turns the result into job
outputs, a step summary and the suite's spec-rule report
(`matrix.md`, `matrix.html`, `matrix.json`).

Unofficial: not affiliated with or endorsed by the UCP project.

## Usage

```yaml
jobs:
  ucp-conformance:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v5
      - name: Start your UCP server
        run: ./scripts/start-server.sh   # serves http://localhost:8182

      - uses: saschawitaseck/ucp-conformance-action@v1
        id: ucp
        with:
          server-url: http://localhost:8182
          conformance-input: ucp/conformance_input.json   # your server's values
          test-data-dir: ucp/test_data                     # payment_instruments.csv, addresses.csv
          simulation-secret: ${{ secrets.UCP_SIMULATION_SECRET }}

      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: ucp-conformance-report
          path: ${{ steps.ucp.outputs.report-dir }}
```

Paths are relative to your repository. Without `conformance-input`,
`fixture-config` and `test-data-dir`, the suite uses its bundled flower-shop
sample data, which only fits the
[official sample server](https://github.com/Universal-Commerce-Protocol/samples).
See the suite's README for what each file holds.

## Inputs

| Input | Default | What |
|---|---|---|
| `server-url` | required | Base URL of the server, reachable from the runner |
| `suite` | `all` | `all`, `core`, `common`, `shopping`, a comma-separated mix, or one test module |
| `conformance-ref` | `d4c1f17…` | Suite commit, tag or branch. Pinned, so upstream changes reach you when you bump it |
| `conformance-repo` | official repo | Git URL of the suite, for forks |
| `target-dir` | | Folder with a `target.json` (the runner's `--target_dir`) |
| `conformance-input` | bundled sample | Conformance input JSON for your server |
| `fixture-config` | bundled sample | Test fixtures JSON |
| `test-data-dir` | bundled sample | CSV test data directory |
| `discovery-url` | | Discovery profile, if not at `/.well-known/ucp` |
| `simulation-secret` | | Secret for simulation endpoints; pass it from a secret |
| `requirements-check` | `strict` | `strict`, `warn` or `off` |
| `version-gating` | runner default | `on` or `off` |
| `extra-args` | | More runner flags, space-separated, e.g. `-k checkout -v` |
| `fail-on-failure` | `true` | `false` reports without failing the step |
| `python-version` | `3.12` | Python for the suite |

## Outputs

`exit-code`, `executed`, `passed`, `failures`, `errors`, `skipped`,
`report-dir` and `suite-sha` (the suite commit that ran).

## How it is tested

[`self-test.yml`](.github/workflows/self-test.yml) runs the action twice
against the official Python sample server:

- **conforming**: the sample server as is. The action must pass with no
  failures.
- **broken**: the same server behind [`test/fault_proxy.py`](test/fault_proxy.py),
  which changes one thing: a reused `Idempotency-Key` with a different body
  gets `200` instead of `409`. The action must fail.

A gate that cannot fail proves nothing, so both directions are checked.
Captured local runs of `scripts/run.sh` (suite `d4c1f17`, samples `389b9ef`):

| Case | Executed | Passed | Failures | Errors | Skipped | Exit |
|---|---:|---:|---:|---:|---:|---:|
| conforming | 115 | 90 | 0 | 0 | 22 | 0 |
| broken | 115 | 87 | 3 | 0 | 22 | 1 |

The three failures are exactly the idempotency tests
(`test_idempotency_create`, `_update`, `_complete`). Full summaries are in
[`evidence/`](evidence/).

## Run it without GitHub

`scripts/run.sh` reads the same options from environment variables
(`UCP_SERVER_URL`, `UCP_SUITE`, `UCP_CONFORMANCE_INPUT`, …), so

```bash
UCP_SERVER_URL=http://localhost:8182 ./scripts/run.sh
```

runs the same thing on a laptop. It needs `git` and
[`uv`](https://docs.astral.sh/uv/).

## Security

Inputs reach the script only through environment variables, never through
`${{ }}` expansion inside shell code. Third-party actions are pinned to
commit SHAs.

## License

Apache-2.0. Made by Sascha Witaseck at [Carver](https://meetcarver.com),
whose goal is to be the thing every local business runs on.
