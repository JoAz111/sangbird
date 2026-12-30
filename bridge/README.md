# The Ladybird bridge

This directory connects Sangbird to Ladybird. It is the only place for C++ and Rust.

- `ladybird.pin` holds the release and the exact commit we build. A weekly job proposes the
  newest release as a pull request.
- `patches/` holds our changes to Ladybird, applied in name order, such as
  `0001-short-reason.patch`. Start each with the reason and a link to the upstream change.
  There are none yet. Each patch makes updates harder, so offer it to Ladybird first.

[Building on Ladybird](../docs/ladybird.md) explains the plan.
