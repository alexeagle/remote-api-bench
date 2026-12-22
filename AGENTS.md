# Working on the benchmark suite

Read [README.md](README.md) for the audience, goals, and initial scope.

- Keep benchmarks orthogonal. Give each one a clear performance question and
  enough context to understand what it measures on its own. Run only the
  combinations of clients, versions, and deployments that help answer that
  question. Avoid a full Cartesian product.
- Treat the client, its version, and the backend deployment as distinct parts of
  a run. Record which ones a result represents. A single backend implementation
  can have multiple deployment entries.
- Use the Abseil hello-world build named in the README as the first workload.
  Prefer existing projects with `BUILD` files when selecting workloads. Seek out
  common build journeys from the community across a variety of language rules.
- For head-to-head comparisons, use deployments with similar infrastructure
  costs. Document the basis for the cost estimates so readers can judge whether
  the deployments are comparable.
- When a comparison is challenged, consider changes to the workload and to the
  backend configuration. Document what makes the chosen setup representative.
- Study how compiler benchmark suites are written, maintained, and evolved to
  inform this suite's design. Distributed incremental builds share many of the
  same benchmarking concerns.

## References

https://github.com/bazelbuild/bazel-bench has benchmarking for the Bazel client - but this project aims to be client-agnostic, so we don't simply augment this Bazel benchmark. Also, we are mostly disinterested in client-side features, though it's impossible to measure the backend without a client.

Buildbarn has an e2e performance check in https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3/tools/test-deployment-docker-compose.sh#L35-L77 which builds a small Abseil project.
