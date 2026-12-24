# Benchmark suite for Remote-API

Remote-API is a protocol for distributed builds used by Bazel, Buck2, and others.

This suite specifies representative build journeys and measures backend cluster
performance. The Buildbarn SIG will use it to evaluate performance improvements
and compare Buildbarn with commercial remote build execution (RBE) services.
Deployment operators can also use it to measure how well their own clusters are
functioning.

## Benchmark approach

Published comparisons often measure the benefits of adding remote workers. In
Gerrit's comparison of two remote deployments, the authors attributed much of
the observed difference to network latency and predictability. To compare
deployments, we hold the workload, client, and toolchain steady and report the
worker capacity, infrastructure cost, and network placement for each run.
[Gerrit deployment comparison](https://gitenterprise.me/2024/06/26/gerrit-code-review-rbe-moving-to-buildbuddy-on-prem/)

Abseil hello-world gives us a small latency and correctness probe. The first
comparison milestone is repeatable cold-action-cache and warm-cache trials
across two deployments, with wall time, action counts, and available server
phase timings. A cold action cache can still reuse input blobs from the
content-addressable store (CAS). A real build with wide action fan-out can
measure throughput, and an incremental edit can measure rebuild latency.

The suite owns deployment configuration and shared result definitions so Bazel
and Buck2 can answer the same performance questions. For Bazel trials,
`bazel-bench` is a candidate driver because it already interleaves trials and
collects Build Event Protocol metrics.
[bazel-bench](https://github.com/bazelbuild/bazel-bench/tree/e10f39e874a8d9a81a12339653a62aee163e8332)

## Initial scope

- Start with the Abseil hello-world build from [Buildbarn's end-to-end deployment check](https://github.com/buildbarn/bb-deployments/blob/8a81733e6fb3/tools/test-deployment-docker-compose.sh#L35-L77).
  Learn which build journeys are common in the community and cover a variety of
  language rules over time.
- Support Bazel and Buck2 early, with multiple versions of each. Keep room for
  other clients.
- Allow multiple deployments of the same backend to appear in a comparison.
  For example, Buildbarn on Amazon EKS and Buildbarn on bare metal are distinct
  deployments of the same RBE implementation.
- Compare deployments with similar infrastructure costs so differences in
  spending do not dominate price-performance comparisons. Match worker
  capacity when the question is how backend behavior differs at a given
  capacity.

## Run Abseil hello-world

Use Bazelisk on Linux x86-64 and a running RBE deployment that accepts the
Ubuntu 22.04 execution platform in [the benchmark](benchmarks/abseil-hello/BUILD.bazel).
The workspace pins Bazel 10.0.0rc4 and uses the same Abseil sample revision and
test target as Buildbarn's check.

```sh
./benchmarks/abseil-hello/run.sh grpc://localhost:8980 --remote_instance_name=fuse
```

Replace the endpoint and instance name for your deployment. The script clears
Bazel's local build state, disables its disk cache, and prints Bazel's elapsed
time and process summary. With Bazelisk, prefix the command with
`USE_BAZEL_VERSION=9.4.0` to reproduce the Bazel 9 trial. Start against an empty
remote action cache and verify that the summary shows remote executions and
zero remote cache hits. Repeat the same command and verify that the summary
shows remote cache hits and zero remote executions. To include Buildbarn's
restart check, restart the deployment between runs while preserving remote
storage.

The local workspace adapts the workload and platform settings from
[Buildbarn bb-deployments at 8a81733e6fb3](https://github.com/buildbarn/bb-deployments/tree/8a81733e6fb3)
under the [Apache 2.0 license](benchmarks/abseil-hello/LICENSE.buildbarn).

### Abseil hello-world results

Both Bazel versions ran on the same Linux x86-64 Coder workspace with 16 vCPUs
and Buildbarn's Docker Compose deployment at `8a81733e6fb3` with FUSE workers.

| Bazel version | Remote action cache | Bazel elapsed | Remote executions | Remote cache hits |
| --- | --- | ---: | ---: | ---: |
| 10.0.0rc4 | Cold | 113.245 s | 602 | 0 |
| 10.0.0rc4 | Warm | 3.108 s | 0 | 602 |
| 9.4.0 | Cold | 111.504 s | 602 | 0 |
| 9.4.0 | Warm | 2.729 s | 0 | 602 |

Each row is one passing trial. The cold timings include first-run Bazel setup.
Buildbarn started fresh for each version and stayed up for its warm trial. The
runner cleared Bazel's local build state before every trial.

## Contributing benchmarks

Each benchmark should stand on its own and answer a useful performance question.
If a benchmark seems unfair, propose an improvement to the workload or explain
what backend configuration would make the run representative of a real deployment.

