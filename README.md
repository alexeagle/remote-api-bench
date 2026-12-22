# Benchmark suite for Remote-API

Remote-API is a protocol for distributed builds used by Bazel, Buck2, and others.

This suite specifies representative build journeys and measures backend cluster
performance. The Buildbarn SIG will use it to evaluate performance improvements
and compare Buildbarn with commercial remote build execution (RBE) services.
Deployment operators can also use it to measure how well their own clusters are
functioning.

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
  spending do not dominate the performance comparison.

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
time and process summary. Start against an empty remote action cache and verify
that the summary shows remote executions and zero remote cache hits. Repeat the
same command and verify that the summary shows remote cache hits and zero remote
executions. To include Buildbarn's restart check, restart the deployment between
runs while preserving remote storage.

The local workspace adapts the workload and platform settings from
[Buildbarn bb-deployments at 8a81733e6fb3](https://github.com/buildbarn/bb-deployments/tree/8a81733e6fb3)
under the [Apache 2.0 license](benchmarks/abseil-hello/LICENSE.buildbarn).

### Initial benchmark results

Both runs passed on a single Linux x86-64 Coder devbox with 16 vCPUs, using
Bazel 10.0.0rc4 and Buildbarn's Docker Compose deployment with FUSE workers.

| Run | Bazel elapsed | Remote executions | Remote cache hits |
| --- | ---: | ---: | ---: |
| Cold | 113.245 s | 602 | 0 |
| Warm | 3.108 s | 0 | 602 |

The cold timing includes first-run Bazel setup. Buildbarn stayed up between
runs, and the runner cleared Bazel's local build state before each run.

## Contributing benchmarks

Each benchmark should stand on its own and answer a useful performance question.
If a benchmark seems unfair, propose an improvement to the workload or explain
what backend configuration would make the run representative of a real deployment.

