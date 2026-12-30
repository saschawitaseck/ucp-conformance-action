# ucp-conformance-action

An unofficial GitHub Action that runs the UCP project's own
[conformance suite](https://github.com/Universal-Commerce-Protocol/conformance),
the one its CI runs, against any UCP server URL. The job fails when the server
breaks a tested rule.

It does not reimplement any check. It fetches the suite at a pinned commit,
installs it with the published `ucp-sdk` from PyPI (no `python-sdk` or
`samples` checkout), runs `ucp-conformance`, and turns the result into job
outputs, a step summary and the suite's spec-rule report
(`matrix.md`, `matrix.html`, `matrix.json`).

Not affiliated with or endorsed by the UCP project. If you want an
independent suite rather than the project's own, see
[spck-conformance-action](https://github.com/vishkaty/spck-conformance-action).

## Try it on the official sample

You do not need your own UCP server for a first run. Copy [`examples/sample-server.yml`](examples/sample-server.yml) to `.github/workflows/sample-server.yml` in a repository you own, open the Actions tab, and run **UCP sample server**. That workflow starts the official UCP Python sample server with the flower shop fixtures, then runs this action against it. The sample secret in the file is only for that local sample server.

The same sample is what [`self-test.yml`](.github/workflows/self-test.yml) uses. On the latest self-test, the conforming sample passed and the deliberately broken copy failed, which is the check this action is for.

## Quick start

You need a UCP server running on the workflow runner, plus that server's conformance input and fixture files. Add this job to the workflow:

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
          fixture-config: ucp/test_fixtures.json          # your items, codes, customers
          test-data-dir: ucp/test_data                     # payment_instruments.csv, addresses.csv
          simulation-secret: ${{ secrets.UCP_SIMULATION_SECRET }}

      - uses: actions/upload-artifact@v4
        if: always()
        with:
          name: ucp-conformance-report
          path: ${{ steps.ucp.outputs.report-dir }}
```

Paths are relative to your repository. The suite's README explains what each
file holds. Set all three for your own server. Without `fixture-config` and
`test-data-dir`, the shopping tests use the bundled flower shop data, which
only fits the
[UCP sample server](https://github.com/Universal-Commerce-Protocol/samples).
Without `conformance-input`, at the pinned commit the core tests read no input
at all, so even the sample server fails `test_discovery_urls` on the payment
handler URLs the flower shop input allowlists.

The simulation secret is sent to `server-url`, so use a test-only value.
Workflows triggered by pull requests from forks get no secrets.

## Status

`v1` is the current release. `conformance-ref` is pinned to suite commit `d4c1f17`, so upstream changes reach you only when you bump it. The two captured runs in the table below (conforming and broken, suite `d4c1f17`) are in [`evidence/`](evidence/).

## Inputs

| Input | Default | What |
|---|---|---|
| `server-url` | required | Base URL of the server, reachable from the runner |
| `suite` | `all` | `all`, `core`, `common`, `shopping`, a comma-separated mix, or one test module |
| `conformance-ref` | `d4c1f174ae0c3a599502f8e0a969509600b490af` | Full 40-character commit SHA, tag or branch of the suite. Pinned, so upstream changes reach you when you bump it. A short SHA is refused |
| `conformance-repo` | the UCP conformance repo | Git URL of the suite, for forks |
| `target-dir` | | Folder with a `target.json` (the runner's `--target_dir`) |
| `conformance-input` | none | Conformance input JSON for your server (see above) |
| `fixture-config` | bundled sample | Test fixtures JSON |
| `test-data-dir` | bundled sample | CSV test data directory |
| `discovery-url` | | Discovery profile, if not at `/.well-known/ucp` |
| `simulation-secret` | | Secret for simulation endpoints; pass it from a secret |
| `requirements-check` | `strict` | `strict`, `warn` or `off` |
| `version-gating` | runner default | `on` or `off` |
| `extra-args` | | More runner flags, split on whitespace with no quoting, e.g. `-k checkout -v` |
| `fail-on-failure` | `true` | `false` reports without failing the step |
| `python-version` | `3.12` | Python for the suite |

## Outputs

`exit-code`, `executed`, `passed`, `failures`, `errors`, `skipped`,
`report-dir` and `suite-sha` (the suite commit that ran).

## How it is tested

[`self-test.yml`](.github/workflows/self-test.yml) runs the action twice
against the UCP Python sample server:

- **conforming**: the sample server as is. The action must pass with no
  failures.
- **broken**: the same server behind [`test/fault_proxy.py`](test/fault_proxy.py),
  which changes one thing: a reused `Idempotency-Key` with a different body
  gets `200` instead of `409`. The action must fail.

Both directions are checked, so the gate is shown to fail when it should.
Captured local runs of `scripts/run.sh` (suite `d4c1f17`, samples `389b9ef`):

| Case | Executed | Passed | Failures | Errors | Skipped | Exit |
|---|---:|---:|---:|---:|---:|---:|
| conforming | 115 | 90 | 0 | 0 | 22 | 0 |
| broken | 115 | 87 | 3 | 0 | 22 | 1 |

Executed includes 3 tests the suite marks not applicable, so passed,
failures, errors and skipped add up to 112, not 115. The three failures
are exactly the idempotency tests
(`test_idempotency_create`, `_update`, `_complete`). At `d4c1f17` these tests
cite no catalog rule, so the spec-rule report shows 0 failed rules even
for the broken run; the job fails on the test results. Full summaries are in
[`evidence/`](evidence/).

## Run it without GitHub

`scripts/run.sh` reads the same options from environment variables
(`UCP_SERVER_URL`, `UCP_SUITE`, `UCP_CONFORMANCE_INPUT`, …), so

```bash
UCP_SERVER_URL=http://localhost:8182 \
UCP_CONFORMANCE_INPUT=ucp/conformance_input.json \
  ./scripts/run.sh
```

runs the same thing on a laptop. It needs `git` and
[`uv`](https://docs.astral.sh/uv/).

## Security

Inputs reach the script only through environment variables, never through
`${{ }}` expansion inside shell code, and `extra-args` is split, not
evaluated. The actions this action and its self-test use are pinned to commit
SHAs. The snippet above uses version tags for readability; pin them too if
your policy asks for it. The action runs the suite code it fetches from
`conformance-repo` at `conformance-ref`, so only point those at code you
trust.

## License

Apache-2.0. Made by Sascha Witaseck, who is building [Carver](https://meetcarver.com), the all-in-one platform local businesses run on, starting with wedding venues.
