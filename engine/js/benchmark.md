# Compact value timing harness

`std.perf` is forbidden in engine packages by the repository gate. For a local benchmark
only, extract this fenced block as `engine/js/bench_tests.blood` on either revision:

```sh
sed -n '/^```blood$/,/^```$/p' engine/js/benchmark.md | sed '1d;$d' > engine/js/bench_tests.blood
blood --frozen bench engine/js --samples 5 --warmup-ms 100 --min-ms 100
rm engine/js/bench_tests.blood
```

```blood
/// Script benchmarks exclude file I/O, rendering and process startup.
namespace js

/// Include realm construction, compilation, execution, allocation pressure and result checks.
priv fn measured(source: str, expected: u64) -> u64 fails { Fault } {
    let vm = realm_with_limit(64000000)
    start(mut vm, source)?
    for _ in 0..64000000 {
        if run(mut vm, 256)? is .Done {
            let .Number { value } = global(vm, "result") else { fail Fault { reason: "result" } }
            assert value == expected.to_f64()
            assert idle(vm)
            return value.to_u64()
        }
        if pressed(vm) { let _ = collect(mut vm, []) }
    }
    fail Fault { reason: "benchmark timeout" }
}

/// The harness decides the sample count. A failed run must never look like a faster result.
priv fn measure_script(mut b: std.perf.Bencher, source: str, expected: u64) -> u64 {
    let sum: u64 = 0
    // Ends: the Blood benchmark harness supplies a finite iteration count.
    while b.step() {
        let result = measured(source, expected) ?? 0
        assert result != 0
        sum = sum.wrapping_add(result)
    }
    sum
}

priv const FIB: str = "function fib(n){return n<2?n:fib(n-1)+fib(n-2)}"

/// Short recursive calls dominate this case.
pub fn bench_fib20(mut b: std.perf.Bencher) -> u64 {
    measure_script(mut b, "$FIB var result=fib(20);", 6765)
}

/// Exercise the same dispatch path over a larger call tree.
pub fn bench_fib25(mut b: std.perf.Bencher) -> u64 {
    measure_script(mut b, "$FIB var result=fib(25);", 75025)
}

/// One million integer additions with a loop-carried dependency.
pub fn bench_integer_loop(mut b: std.perf.Bencher) -> u64 {
    let source = "var result=0;for(var i=0;i<1000000;i++)result+=i;"
    measure_script(mut b, source, 499999500000)
}
```
