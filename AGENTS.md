# Working on the benchmark suite

Read [README.md](README.md) for the audience, goals, and initial scope.

- Keep benchmarks orthogonal. Give each one a clear performance question and
  enough context to understand what it measures on its own. Run only the
  combinations of clients, versions, and deployments that help answer that
  question. Avoid a full Cartesian product.
- Treat the client, its version, and the backend deployment as distinct parts of
  a run. Record which ones a result represents. A single backend implementation
  can have multiple deployment entries.
- Use Abseil hello-world first to verify cold remote execution and warm action
  cache hits and to probe latency. For throughput, select a real build with wide
  action fan-out. For rebuild latency, define a reproducible incremental edit.
  Prefer existing projects with `BUILD` files and seek common build journeys
  across a variety of language rules.
- Use deployments with similar infrastructure costs for price-performance
  comparisons and document the basis for the estimates. Match worker capacity
  for comparisons of backend behavior at a given capacity. Record worker
  count, machine type, region, and client-to-backend network placement.
- For each backend comparison, pin the workload revision, client version,
  toolchain, concurrency, and output download policy. Keep Build Event Service
  uploads out of timed runs unless the benchmark measures their cost. Use a
  dedicated runner when possible and repeat and interleave trials across
  deployments.
- Record local cache, remote action cache, and CAS state independently. Verify
  the intended cache behavior from action results. Record remote executions,
  cache hits, retries, and local fallbacks where observable. Compare output
  digests for reproducible outputs.
- Report client wall time alongside server-side queue, input fetch, execution,
  and output upload times where exposed through REAPI action metadata. Report
  p50 and p95 for available phases and identify missing phases. Keep one-time
  client setup out of timed comparisons unless the benchmark measures it.
- When a comparison is challenged, consider changes to the workload and to the
  backend configuration. Document what makes the chosen setup representative.
- Study how compiler benchmark suites are written, maintained, and evolved to
  inform this suite's design. Distributed incremental builds share many of the
  same benchmarking concerns.

## References

- Evaluate `bazel-bench` interleaving and Build Event Protocol collection before
  implementing either for Bazel. Keep deployment configuration and result
  definitions shared across clients in this suite.
  [bazel-bench](https://github.com/bazelbuild/bazel-bench/tree/e10f39e874a8d9a81a12339653a62aee163e8332)

- Buildbarn's deployment check supplies the Abseil workload and verifies remote
  execution and cache hits. A deployment restart tests storage persistence and
  is optional for warm-cache trials.
  [Buildbarn end-to-end deployment check](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3/tools/test-deployment-docker-compose.sh#L35-L77)

- DataDog's worker-mode comparison reports phase percentiles and checks output
  digests.
  [DataDog Buildbarn comparison](https://github.com/DataDog/datadog-agent/pull/62719)
