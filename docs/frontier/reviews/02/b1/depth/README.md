# depth_unproved: how much stack a call takes with handlers

B1's measurement (RFC 02), kept for when it is taken again on a proved build.

## Running it

```sh
bazel build //docs/frontier/reviews/02/b1/depth:depth_unproved
bazel-bin/docs/frontier/reviews/02/b1/depth/depth_unproved
```

## How it is checked

It isn't: it prints a measurement, and [B1's page](../README.md) says how it was read.
