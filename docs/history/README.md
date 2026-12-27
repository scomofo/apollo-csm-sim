# CM-107 history

Development continues in [web/cm107](../../web/cm107). The import started with
the exact tree of [scomofo/apollo-cm107-simulator at 3c9413a](https://github.com/scomofo/apollo-cm107-simulator/commit/3c9413a0775a759cce9199927a41b50321a047f6).
The standalone repository has its own Git ancestry. The accompanying Git bundle
contains all eight commits reachable from its main branch, including the merge,
original messages, author information and signatures.

To inspect the original history offline, run these commands from the project root.

```sh
git bundle verify docs/history/cm107-3c9413a.bundle
git fetch ./docs/history/cm107-3c9413a.bundle refs/heads/main:refs/remotes/cm107/main
git log --graph --oneline cm107/main
git rev-parse 'cm107/main^{tree}'
git diff cm107/main HEAD:web/cm107
```

The original tree is `c678780748875f4f5e14ec92441f297a106b81f0`. The diff shows
the integration changes. Neither the web build nor Godot needs this archive.
See the [asset credits](../../web/cm107/CREDITS.md) and [NOTICE](../../NOTICE).
