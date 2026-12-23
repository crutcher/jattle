# iotoy_driver_unproved: the partial loop that runs iotoy and does its IO

The driver half of RFC 02's IO spike. It is unproved: its contract would be cat's (the bytes written are
the trace's events, in order), and the spike only needed to show that such a driver is short and that the
machine under it is total.

## Running it

```bash
bazel build //docs/frontier/reviews/02/io/driver:iotoy_driver_unproved
echo 3 | bazel-bin/docs/frontier/reviews/02/io/driver/iotoy_driver_unproved
```

The program prints a prompt (`0`), reads a number `n`, then prints `n`, `n - 1`, …, `1`. The driver runs
the machine three moves at a time, writes the trace's new events after each chunk, and reads a line of
standard input when the machine stops for a read.

## How it is checked

It isn't proved (`proved = False`). The machine it calls is: see [../README.md](../README.md).
