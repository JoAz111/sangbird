# Full layout, excluding style matching

Run in a disposable checkout. Extract the Blood block to `engine/layout/bench.blood`
for measurement only, since the engine cannot ship a clock dependency. Run
`blood --frozen bench -k bench_flow_ --samples 7` with one worker and thread.
Use the same fixture on `52f2743` for the baseline.

```blood
/// Layout a flat block tree with one of 1000 class rules matching each child.
namespace layout

/// Build the document and compute styles once, outside the measured iterations.
priv fn measure_flow(mut b: std.perf.Bencher, n: u64) -> u64 {
    let doc = dom.document()
    let source = ""
    for i in 0..1000 { source.push(".c$i{height:${i % 15 + 1}px}") }
    if (try dom.insert(mut doc, .None, "main", "")) is .Err(_) { return 0 }
    for i in 1..n {
        let name = std.utf16.utf8_to_utf16("c${i % 1000}")
        if (try dom.insert(mut doc, .Some(0), "div", "")) is .Err(_) { return 0 }
        if (try dom.set_attribute(mut doc, i, "class", name)) is .Err(_) { return 0 }
    }
    let styles = style.from_sheet(doc, source) ?? return 0
    let sum: u64 = 0
    // Ends: the benchmark driver supplies a finite iteration count.
    while b.step() {
        let scene = flow_viewport(doc, styles, 800, 600) ?? return 0
        assert scene.boxes.len() == n
        sum += scene.boxes[n - 1].y
    }
    assert sum > 0
    sum
}

/// Quarter capacity.
pub fn bench_flow_4096(mut b: std.perf.Bencher) -> u64 { measure_flow(mut b, 4096) }
/// Half capacity.
pub fn bench_flow_8192(mut b: std.perf.Bencher) -> u64 { measure_flow(mut b, 8192) }
/// Full capacity.
pub fn bench_flow_16384(mut b: std.perf.Bencher) -> u64 { measure_flow(mut b, 16384) }
```
