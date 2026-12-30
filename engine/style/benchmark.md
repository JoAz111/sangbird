# Style rebuild timing

Run in a disposable checkout. The engine cannot ship a clock dependency, so the benchmark
driver is included here only for measurement. Use this same fixture on `a258bb4` for the
full-scan baseline. Each node has one class and matches exactly one of 1,000 rules.

```sh
sed -n '/^```blood$/,/^```$/p' engine/style/benchmark.md | sed '1d;$d' > engine/style/bench.blood
BLOOD_OFFLINE=1 BLOOD_JOBS=1 BLOOD_THREADS=1 nice -n 15 blood --frozen bench -k selectors_ --samples 3
rm engine/style/bench.blood
```

```blood
/// Compare complete style rebuilds with one of a thousand class rules matching each node.
namespace style

/// Construct the DOM and parse the rule set outside the measured loop.
priv fn thousand(mut b: std.perf.Bencher, n: u64) -> u64 {
    let doc = dom.document()
    let source = ""
    for i in 0..1000 { source.push(".c$i{height:${i % 15 + 1}px}") }
    for i in 0..n {
        let name = std.utf16.utf8_to_utf16("c${i % 1000}")
        if (try dom.insert(mut doc, .None, "div", "")) is .Err(_) { return 0 }
        if (try dom.set_attribute(mut doc, i, "class", name)) is .Err(_) { return 0 }
    }
    let sum: u64 = 0
    if (try css.parse(source)) is .Ok(rules) {
        assert rules.len() == 1000
        assert doc.nodes.len() == n
        // Ends: the benchmark driver supplies a finite iteration count.
        while b.step() {
            let styles = rebuild(doc, rules)
            sum += styles[n - 1].height ?? 0
        }
    }
    assert sum > 0
    sum
}

/// Quarter of the DOM capacity.
pub fn bench_selectors_4096(mut b: std.perf.Bencher) -> u64 { thousand(mut b, 4096) }
/// Half of the DOM capacity.
pub fn bench_selectors_8192(mut b: std.perf.Bencher) -> u64 { thousand(mut b, 8192) }
/// Full DOM capacity.
pub fn bench_selectors_16384(mut b: std.perf.Bencher) -> u64 { thousand(mut b, 16384) }
```
