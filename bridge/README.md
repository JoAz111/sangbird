# The Ladybird bridge

This directory connects Sangbird to Ladybird. It is the only place for C++ and Rust.

- `ladybird.pin` holds the release and the exact commit we build. A weekly job proposes the
  newest release as a pull request.
- `patches/` holds our changes to Ladybird, applied in name order, such as
  `0001-short-reason.patch`. Start each with the reason and a link to the upstream change.
  There are none yet. Each patch makes updates harder, so offer it to Ladybird first.

## Get the source

From the repository root, clone the pinned release into `ladybird/`, which Git ignores here.
GitHub builds in the same place. It takes about 600 MB.

```sh
read -r tag commit < bridge/ladybird.pin
git clone --depth 1 --branch "$tag" https://github.com/LadybirdBrowser/ladybird.git ladybird
test "$(git -C ladybird rev-parse HEAD)" = "$commit" && echo "in sync"
```

After the pin moves, run
`git -C ladybird fetch --depth 1 origin "$commit" && git -C ladybird checkout "$commit"`.

We follow releases and not Ladybird's `master`. Each release has a branch that receives the
security fixes, while `master` is usually thousands of commits ahead and less tested.

[Building on Ladybird](../docs/ladybird.md) explains the plan.
